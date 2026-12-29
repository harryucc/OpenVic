shader_type spatial;

render_mode unshaded;

#include "res://src/Systems/Session/Map/ProvinceIndexSampler.gdshaderinc"

// The map has two looks: detailed terrain, for the terrain map mode, and a drawn map with flat colours,
// outlined coasts and paper grain, for every map mode which colours provinces.

// The samplers below do not have the source_color hint because we do not want them
// to be converted from sRGB to linear colour space, we do that manually at the end.

// Province colour texture
uniform sampler2D province_colour_tex: repeat_enable, filter_nearest;
// Province owner texture: country index plus 1 as a (lower byte, upper byte) pair, or 0 if unowned
uniform sampler2D province_owner_tex: repeat_enable, filter_nearest;
// Distance to the nearest coast in map pixels, positive in water and negative on land
uniform sampler2D coast_distance_tex: repeat_enable, filter_linear;
// Whether to use the drawn map rather than the terrain
uniform bool drawn_map;
// Whether to draw lines along the borders between countries
uniform bool draw_country_borders;
// Index of the mouse over the map mesh
uniform uint hover_index;
// Index of the currently selected province
uniform uint selected_index;
// Cosmetic terrain textures
uniform sampler2DArray terrain_tex: repeat_enable, filter_linear;
// Factor converting pixels to terrain tile size
uniform float terrain_tile_factor;
// Land map tint
uniform sampler2D colormap_land_tex: repeat_enable, filter_linear;
// Water map tint
uniform sampler2D colormap_water_tex: repeat_enable, filter_linear;

const float HIGHLIGHT_STRENGTH = 0.4;

float get_highlight(const uint province_index) {
	return HIGHLIGHT_STRENGTH * (
		float(province_index == hover_index) + float(province_index == selected_index)
	) * float(province_index != 0u);
}

// Terrain colour (rgb) and highlight strength (a) at the specified corner of the current pixel
vec4 get_terrain_corner(
	const vec2 uv, const vec2 terrain_uv, const vec3 land_tint_colour, const vec3 water_tint_colour
) {
	uvec3 province_data = read_uvec3(uv);
	// Terrain index 0 is water, otherwise land
	uint terrain_index = province_data.z;

	vec3 land_colour = texture(terrain_tex, vec3(terrain_uv, float(terrain_index))).rgb;
	land_colour = mix(land_colour, land_tint_colour, 0.3);

	// TODO - proper water texture
	return vec4(
		mix(land_colour, water_tint_colour, float(terrain_index == 0u)),
		get_highlight(uvec2_to_uint(province_data.xy))
	);
}

vec3 get_terrain_colour(vec2 uv, vec2 map_size) {
	vec2 uv_map_pixels = fma(uv, map_size, vec2(0.5));
	// Offset of uv_map_pixels from the top left corner of the current pixel
	vec2 pixel_offset = fract(uv_map_pixels);
	vec2 half_pixel_size = 0.49 / map_size;
	vec2 terrain_uv = 0.5 - uv_map_pixels * terrain_tile_factor;

	vec2 colormap_uv = vec2(uv.x, 1.0 - uv.y);
	vec3 land_tint_colour = texture(colormap_land_tex, colormap_uv).rgb;
	vec3 water_tint_colour = texture(colormap_water_tex, colormap_uv).rgb;

	vec4 mm = get_terrain_corner(uv + vec2(-1, -1) * half_pixel_size, terrain_uv, land_tint_colour, water_tint_colour);
	vec4 pm = get_terrain_corner(uv + vec2(+1, -1) * half_pixel_size, terrain_uv, land_tint_colour, water_tint_colour);
	vec4 mp = get_terrain_corner(uv + vec2(-1, +1) * half_pixel_size, terrain_uv, land_tint_colour, water_tint_colour);
	vec4 pp = get_terrain_corner(uv + vec2(+1, +1) * half_pixel_size, terrain_uv, land_tint_colour, water_tint_colour);

	vec4 colour = mix(mix(mm, pm, pixel_offset.x), mix(mp, pp, pixel_offset.x), pixel_offset.y);
	return mix(colour.rgb, vec3(1.0), colour.a);
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value_noise(const vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(cell), hash(cell + vec2(1, 0)), f.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x),
		f.y
	);
}

// Smooth (cubic B-spline) interpolation, so that coasts don't show the pixels of the map
float get_coast_distance(const vec2 map_pos, const vec2 map_size) {
	vec2 p = map_pos - 0.5;
	vec2 f = fract(p);
	p -= f;
	vec2 g = 1.0 - f;
	vec2 w0 = g * g * g / 6.0;
	vec2 w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
	vec2 w3 = f * f * f / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec2 s0 = w0 + w1;
	vec2 s1 = w2 + w3;
	vec2 t0 = (p - 0.5 + w1 / s0) / map_size;
	vec2 t1 = (p + 1.5 + w3 / s1) / map_size;
	return s0.y * (s0.x * texture(coast_distance_tex, t0).r + s1.x * texture(coast_distance_tex, vec2(t1.x, t0.y)).r)
		+ s1.y * (s0.x * texture(coast_distance_tex, vec2(t0.x, t1.y)).r + s1.x * texture(coast_distance_tex, t1).r);
}

// How much of a screen pixel is covered by a line. All sizes are in map pixels.
float line_coverage(const float line_distance, const float half_width, const float pixel_size) {
	return clamp((half_width - line_distance) / pixel_size + 0.5, 0.0, 1.0);
}

// Distance in map pixels to a border, given the share of the smoothed surroundings on this side of it
float share_to_distance(const float share) {
	float s = max(share, 1.0 - share);
	return s < 0.8333 ? (s - 0.5) * 1.4 : 1.5 - pow(6.0 * (1.0 - s), 1.0 / 3.0);
}

// The colour of a province, with stripes if it has a second colour
vec3 get_province_colour(uvec2 province_data, const float stripe_mask) {
	ivec2 coords = ivec2(province_data) * ivec2(2, 1); // Colours come in (base, stripe) pairs
	vec4 base = texelFetch(province_colour_tex, coords, 0);
	vec4 stripe = texelFetch(province_colour_tex, coords + ivec2(1, 0), 0);
	vec4 colour = mix(base, stripe, stripe_mask);
	return mix(vec3(0.85), colour.rgb, colour.a);
}

// pixel_size is the size of a screen pixel, measured in map pixels
vec3 get_drawn_colour(vec2 uv, vec2 map_size, float pixel_size) {
	const vec3 SEA_COLOUR = vec3(0.79, 0.82, 0.825);
	const vec3 SHALLOW_COLOUR = vec3(0.86, 0.895, 0.90);
	const vec3 PAPER_TINT = vec3(1.0, 0.965, 0.89);
	const vec3 INK_COLOUR = vec3(0.09, 0.09, 0.10);

	vec2 map_pos = uv * map_size;
	vec2 centre = floor(map_pos) + 0.5;
	float coast_distance = get_coast_distance(map_pos, map_size);

	// Quadratic B-spline weights of the 3 nearest columns (x) and rows (y) of map pixels. Choosing colours by
	// their total weight turns the jagged edges of the map pixels into smooth lines which stay sharp when zooming.
	vec2 offset = map_pos - centre;
	vec2 weights[3];
	weights[0] = 0.5 * (0.5 - offset) * (0.5 - offset);
	weights[1] = 0.75 - offset * offset;
	weights[2] = 0.5 * (0.5 + offset) * (0.5 + offset);

	float stripe_mask = clamp((abs(fract((map_pos.x + map_pos.y) / 8.0) - 0.5) - 0.25) * 8.0 / pixel_size + 0.5, 0.0, 1.0);

	uvec2 provinces[4];
	vec3 colours[4];
	vec2 owners[4];
	float shares[4];
	int count = 0;
	float land_weight = 0.0;
	float land_highlight = 0.0;
	float water_highlight = 0.0;

	for (int y = 0; y < 3; y++) {
		for (int x = 0; x < 3; x++) {
			vec2 neighbour = centre + vec2(float(x - 1), float(y - 1));
			// The map wraps around horizontally, but not vertically
			neighbour.y = clamp(neighbour.y, 0.5, map_size.y - 0.5);
			uvec3 data = read_uvec3(neighbour / map_size);
			float weight = weights[x].x * weights[y].y;
			float highlight = weight * get_highlight(uvec2_to_uint(data.xy));
			if (data.z == 0u) {
				water_highlight += highlight;
				continue;
			}
			land_weight += weight;
			land_highlight += highlight;
			int slot = 0;
			while (slot < count && provinces[slot] != data.xy) {
				slot++;
			}
			if (slot < count) {
				shares[slot] += weight;
			} else if (count < 4) {
				provinces[count] = data.xy;
				colours[count] = get_province_colour(data.xy, stripe_mask);
				owners[count] = texelFetch(province_owner_tex, ivec2(data.xy), 0).rg;
				shares[count] = weight;
				count++;
			}
		}
	}

	float grain = 0.045 * (value_noise(map_pos * 0.9) - 0.5) * clamp(1.6 - pixel_size, 0.0, 1.0)
		+ 0.04 * (value_noise(map_pos * vec2(0.05, 0.09)) - 0.5) + 0.03 * (value_noise(map_pos * 0.013) - 0.5);

	// Water, with thin lines following the coast
	vec3 water_colour = mix(SHALLOW_COLOUR, SEA_COLOUR, smoothstep(1.0, 5.5, coast_distance));
	float ripple_half_width = max(0.4 * pixel_size, 0.05);
	float ripples = 0.0;
	for (int i = 0; i < 3; i++) {
		float ripple_distance = abs(coast_distance - 2.2 - 1.15 * float(i));
		ripples = max(ripples, line_coverage(ripple_distance, ripple_half_width, pixel_size) * (0.6 - 0.12 * float(i)));
	}
	// When zoomed out the lines would merge into a grey band
	ripples *= 1.0 - smoothstep(0.7, 1.3, pixel_size);
	water_colour = mix(water_colour, INK_COLOUR, ripples);
	water_colour = mix(water_colour, vec3(1.0), water_highlight / max(1.0 - land_weight, 0.001));

	vec3 colour = water_colour;
	if (count > 0) {
		// For each colour and owner around here, find the total share of the provinces which have it
		int best = 0;
		int second = -1;
		float best_share = 0.0;
		float second_share = 0.0;
		float owner_share = 0.0;
		for (int i = 0; i < count; i++) {
			float share = 0.0;
			bool is_first = true;
			for (int j = 0; j < count; j++) {
				if (colours[j] == colours[i]) {
					share += shares[j];
					is_first = is_first && j >= i;
				}
			}
			if (!is_first) {
				continue;
			}
			if (share > best_share) {
				second = best_share > 0.0 ? best : -1;
				second_share = best_share;
				best = i;
				best_share = share;
			} else if (share > second_share) {
				second = i;
				second_share = share;
			}
		}
		int main_province = 0;
		for (int i = 0; i < count; i++) {
			owner_share += owners[i] == owners[best] ? shares[i] : 0.0;
			main_province = shares[i] > shares[main_province] ? i : main_province;
		}

		vec3 land_colour = colours[best];
		if (second >= 0) {
			float edge_distance = share_to_distance(best_share / (best_share + second_share));
			land_colour = mix(land_colour, colours[second], clamp(0.5 - edge_distance / pixel_size, 0.0, 0.5));
		}
		land_colour *= PAPER_TINT;

		// Faint lines between provinces, only when zoomed in
		float province_lines = 0.35 * (1.0 - smoothstep(0.15, 0.3, pixel_size));
		if (province_lines > 0.0 && count > 1) {
			float province_distance = share_to_distance(shares[main_province] / land_weight);
			land_colour = mix(
				land_colour, INK_COLOUR,
				province_lines * line_coverage(province_distance, max(0.5 * pixel_size, 0.025), pixel_size)
			);
		}

		if (draw_country_borders && owner_share < land_weight - 0.001) {
			float half_width = clamp(0.8 * pixel_size, 0.07, 1.0);
			float border_distance = share_to_distance(owner_share / land_weight);
			land_colour = mix(land_colour, INK_COLOUR, 0.75 * line_coverage(border_distance, half_width, pixel_size));
		}

		land_colour = mix(land_colour, vec3(1.0), land_highlight / land_weight);
		colour = mix(water_colour, land_colour, clamp(0.5 - coast_distance / pixel_size, 0.0, 1.0));
	}

	// Coastline
	float coast_half_width = clamp(1.1 * pixel_size, 0.11, 0.9);
	colour = mix(colour, INK_COLOUR, 0.9 * line_coverage(abs(coast_distance + 0.15), coast_half_width, pixel_size));

	return colour * (1.0 + grain);
}

// Convert from standard RGB to linear colour space (Godot requires the output to be linear)
vec3 srgb_to_linear(vec3 srgb) {
	return mix(
		srgb * (1.0 / 12.92),
		pow((srgb + vec3(0.055)) * (1.0 / (1.0 + 0.055)), vec3(2.4)),
		greaterThan(srgb, vec3(0.04045))
	);
}

void fragment() {

	// TODO - rivers, fog of war

	vec2 map_size = vec2(textureSize(province_shape_tex, 0).xy) * province_shape_subdivisions;
	vec2 map_pos = UV * map_size;
	float pixel_size = max(0.5 * (length(dFdx(map_pos)) + length(dFdy(map_pos))), 0.001);

	ALBEDO = srgb_to_linear(
		drawn_map ? get_drawn_colour(UV, map_size, pixel_size) : get_terrain_colour(UV, map_size)
	);
}
