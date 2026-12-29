shader_type spatial;

render_mode unshaded;

#include "res://src/Systems/Session/Map/ProvinceIndexSampler.gdshaderinc"

// The samplers below do not have the source_color hint because we do not want them
// to be converted from sRGB to linear colour space, we do that manually at the end.

// Province colour texture
uniform sampler2D province_colour_tex: repeat_enable, filter_nearest;
// Province owner texture: country index plus 1 as a (lower byte, upper byte) pair, or 0 if unowned
uniform sampler2D province_owner_tex: repeat_enable, filter_nearest;
// Whether to draw lines along the borders between countries
uniform bool draw_country_borders;
// Index of the mouse over the map mesh
uniform uint hover_index;
// Index of the currently selected province
uniform uint selected_index;
// How much to mix between the near detailed map (0) and the far parchment map (1)
uniform float parchment_mix;
// Cosmetic terrain textures
uniform sampler2DArray terrain_tex: repeat_enable, filter_linear;
// Factor converting pixels to terrain tile size
uniform float terrain_tile_factor;
// Map stripe mask texture
uniform sampler2D stripe_tex: repeat_enable, filter_linear;
// Factor converting pixels to stripe tile size
uniform float stripe_tile_factor;
// Map parchment overlay texture
uniform sampler2D overlay_tex: repeat_enable, filter_linear;
// Factor converting pixels to overlay tile size
uniform float overlay_tile_factor;
// Land map tint
uniform sampler2D colormap_land_tex: repeat_enable, filter_linear;
// Water map tint
uniform sampler2D colormap_water_tex: repeat_enable, filter_linear;
// Overlay map tint
uniform sampler2D colormap_overlay_tex: repeat_enable, filter_linear;

struct corner_args_t {
	vec2 uv, half_pixel_size; // Components for calculating a corner's sampling UV
	vec2 terrain_uv; // UV coordinates scaled for terrain texture tiling
	vec3 land_tint_colour, water_tint_colour; // Colours for tinting the terrain
	float stripe_mask; // Weight for mixing base and stripe province colours
};

struct corner_ret_t {
	vec3 terrain_colour;
	vec4 province_colour;
	float highlight_mix_val;
};

// Calculate terrain colour at the specified corner of the current pixel
corner_ret_t get_corner_colour(const corner_args_t corner_args, const vec2 corner) {
	corner_ret_t ret;

	uvec3 province_data = read_uvec3(fma(corner, corner_args.half_pixel_size, corner_args.uv));

	// Find the terrain index at the specified corner of the current pixel
	uint terrain_index = province_data.z;

	// Get the tinted land colour at the current position
	vec3 land_colour = texture(terrain_tex, vec3(corner_args.terrain_uv, float(terrain_index))).rgb;
	land_colour = mix(land_colour, corner_args.land_tint_colour, 0.3);

	// TODO - proper water texture
	vec3 water_colour = corner_args.water_tint_colour;

	// Select land or water colour based on the terrain index (0 is water, otherwise land)
	ret.terrain_colour = mix(land_colour, water_colour, float(terrain_index == 0u));

	uint province_index = uvec2_to_uint(province_data.xy);

	// Get base and stripe colours for province at the current position
	province_data.x *= 2u; // Double "x coordinate" as colours come in (base, stripe) pairs
	vec4 province_base_colour = texelFetch(province_colour_tex, ivec2(province_data.xy), 0);

	province_data.x += 1u; // Add 1 to "x coordinate" to move from base to strip colour
	vec4 province_stripe_colour = texelFetch(province_colour_tex, ivec2(province_data.xy), 0);

	// Blend the base and stripe colours according to the current position's stripe mask value
	ret.province_colour = mix(province_base_colour, province_stripe_colour, corner_args.stripe_mask);

	ret.province_colour = mix(ret.province_colour, vec4(corner_args.water_tint_colour, 0.0), float(terrain_index == 0u));

	ret.highlight_mix_val = 0.4 * (
		float(province_index == hover_index) + float(province_index == selected_index)
	) * float(province_index != 0u);

	return ret;
}

// Blend together terrain colours from the four corners of the current pixel
corner_ret_t mix_terrain_colour(const corner_args_t corner_args, const vec2 pixel_offset) {
	corner_ret_t mm = get_corner_colour(corner_args, vec2(-1, -1));
	corner_ret_t pm = get_corner_colour(corner_args, vec2(+1, -1));
	corner_ret_t mp = get_corner_colour(corner_args, vec2(-1, +1));
	corner_ret_t pp = get_corner_colour(corner_args, vec2(+1, +1));

	corner_ret_t ret;

	ret.terrain_colour = mix(
		mix(mm.terrain_colour, pm.terrain_colour, pixel_offset.x),
		mix(mp.terrain_colour, pp.terrain_colour, pixel_offset.x),
		pixel_offset.y
	);

	ret.province_colour = mix(
		mix(mm.province_colour, pm.province_colour, pixel_offset.x),
		mix(mp.province_colour, pp.province_colour, pixel_offset.x),
		pixel_offset.y
	);

	ret.highlight_mix_val = mix(
		mix(mm.highlight_mix_val, pm.highlight_mix_val, pixel_offset.x),
		mix(mp.highlight_mix_val, pp.highlight_mix_val, pixel_offset.x),
		pixel_offset.y
	);

	return ret;
}

// Mix overlay and base colours, used for the parchment map
vec3 mix_overlay(const vec3 overlay_colour, const vec3 base_colour) {
	return mix(
		2.0 * overlay_colour * base_colour,
		1.0 - 2.0 * (1.0 - overlay_colour) * (1.0 - base_colour),
		greaterThanEqual(overlay_colour.rrb, vec3(0.5))
	);
}

// Calculate how much of the current pixel is covered by a border line between two countries, from 0 to 1.
// pixel_size is the size of a screen pixel, measured in map pixels.
float get_country_border(const vec2 uv, const vec2 map_size, const float pixel_size) {
	const float LINE_HALF_WIDTH = 1.4; // In screen pixels
	const float MIN_HALF_WIDTH = 0.08; // In map pixels, so that lines get thicker when zoomed in very close
	const float MAX_HALF_WIDTH = 1.2; // In map pixels, limited by the 3x3 neighbourhood sampled below

	vec2 map_pos = uv * map_size;
	vec2 centre = floor(map_pos) + 0.5;

	uvec3 centre_data = read_uvec3(centre / map_size);
	// Terrain index 0 is water, which has no country borders
	if (centre_data.z == 0u) {
		return 0.0;
	}
	vec2 centre_owner = texelFetch(province_owner_tex, ivec2(centre_data.xy), 0).rg;

	// Quadratic B-spline weights of the 3 nearest columns (x) and rows (y) of map pixels. Smoothing ownership
	// like this turns the jagged edges of the map pixels into smooth lines.
	vec2 offset = map_pos - centre;
	vec2 weights[3];
	weights[0] = 0.5 * (0.5 - offset) * (0.5 - offset);
	weights[1] = 0.75 - offset * offset;
	weights[2] = 0.5 * (0.5 + offset) * (0.5 + offset);

	float same_weight = weights[1].x * weights[1].y;
	float other_weight = 0.0;
	for (int y = 0; y < 3; y++) {
		for (int x = 0; x < 3; x++) {
			if (x == 1 && y == 1) {
				continue;
			}
			vec2 neighbour = centre + vec2(float(x - 1), float(y - 1));
			// The map wraps around horizontally, but not vertically
			neighbour.y = clamp(neighbour.y, 0.5, map_size.y - 0.5);
			uvec3 data = read_uvec3(neighbour / map_size);
			if (data.z == 0u) {
				continue;
			}
			float weight = weights[x].x * weights[y].y;
			if (data.xy == centre_data.xy || texelFetch(province_owner_tex, ivec2(data.xy), 0).rg == centre_owner) {
				same_weight += weight;
			} else {
				other_weight += weight;
			}
		}
	}
	if (other_weight == 0.0) {
		return 0.0;
	}

	// 0.5 on the border, going up to 1 at 1.5 map pixels away from it
	float fraction = other_weight / (same_weight + other_weight);
	fraction = max(fraction, 1.0 - fraction);
	// Distance to the border in map pixels, from inverting the (integrated) weights of a straight border
	float border_distance = fraction < 0.8333
		? (fraction - 0.5) * 1.4
		: 1.5 - pow(6.0 * (1.0 - fraction), 1.0 / 3.0);

	float half_width = clamp(LINE_HALF_WIDTH * pixel_size, MIN_HALF_WIDTH, MAX_HALF_WIDTH);
	float softness = min(0.5 * pixel_size, 0.4);
	return 1.0 - smoothstep(half_width - softness, half_width + softness, border_distance);
}

// Calculate map colour at specified UV coordinates, combining terrain, province base and stripe colour,
// parchment overlay, and highlighting the result if it is a hovered over and/or selected province.
vec3 get_map_colour(vec2 uv) {
	vec2 map_size = vec2(textureSize(province_shape_tex, 0).xy) * province_shape_subdivisions;
	vec2 uv_map_pixels = fma(uv, map_size, vec2(0.5));
	// Size of a screen pixel in map pixels
	float pixel_size = 0.5 * (length(dFdx(uv_map_pixels)) + length(dFdy(uv_map_pixels)));
	// Offset of uv_map_pixels from the top left corner of the current pixel
	vec2 pixel_offset = fract(uv_map_pixels);

	corner_args_t corner_args;
	corner_args.uv = uv;
	corner_args.half_pixel_size = 0.49 / map_size;
	// Terrain texture tiling UV
	corner_args.terrain_uv = 0.5 - uv_map_pixels * terrain_tile_factor;

	vec2 stripe_uv = uv_map_pixels * stripe_tile_factor;
	// Stripe mask value - between 0 (base) and 1 (stripe)
	corner_args.stripe_mask = texture(stripe_tex, stripe_uv).b;

	vec2 colormap_uv = vec2(uv.x, 1.0 - uv.y);
	// Terrain tinting colours
	corner_args.land_tint_colour = texture(colormap_land_tex, colormap_uv).rgb;
	corner_args.water_tint_colour = texture(colormap_water_tex, colormap_uv).rgb;
	// Parchment tint colour
	vec3 overlay_tint_colour = texture(colormap_overlay_tex, colormap_uv).rgb;

	corner_ret_t colours = mix_terrain_colour(corner_args, pixel_offset);

	// Blended terrain colour (average of four corners of current pixel)
	vec3 terrain_colour = colours.terrain_colour;

	vec2 overlay_uv = vec2(uv_map_pixels.x, map_size.y - uv_map_pixels.y) * overlay_tile_factor;
	// Parchment overlay colour
	vec3 overlay_colour = texture(overlay_tex, overlay_uv).rgb;

	vec4 province_colour = colours.province_colour;
	// Darken the province colour
	province_colour.rgb -= 0.7;

	// Rec.709 luma coefficients
	const vec3 luma_weights = vec3(0.2126, 0.7152, 0.0722);
	float terrain_luma = dot(terrain_colour, luma_weights);

	// Near colour is either the terrain's luma component tinted with the province colour and brightened,
	// or the normal terrain colour
	vec3 near_province_colour = mix(vec3(terrain_luma), province_colour.rgb, 0.3) * 1.5;
	vec3 near_colour = mix(terrain_colour, near_province_colour, province_colour.a);

	// Far colour is either the province colour mixed with the overlay texture, tinted with the overlay colormap and brightened,
	// or the normal terrain colour mixed with the overlay texture (primarily for water)
	vec3 far_province_colour = mix_overlay(overlay_colour, province_colour.rgb);
	far_province_colour = mix(overlay_tint_colour, far_province_colour, 0.3) * 1.5;
	vec3 far_terrain_colour = mix_overlay(overlay_colour, terrain_colour);
	vec3 far_colour = mix(far_terrain_colour, far_province_colour, province_colour.a);

	// Blend the near (detailed terrain) and far (parchment) colours according to the parchment mix factor (0 for near, 1 for far)
	vec3 final_colour = mix(near_colour, far_colour, parchment_mix);

	// Significantly brighted the colour if it is hovered over and/or selected, but not if it has province index 0 (all invalid pixels)
	const vec3 highlight_colour = vec3(1.0);
	vec3 highlighted_colour = mix(final_colour, highlight_colour, colours.highlight_mix_val);

	if (draw_country_borders) {
		const vec3 border_colour = vec3(0.09, 0.06, 0.05);
		const float border_opacity = 0.85;
		highlighted_colour = mix(
			highlighted_colour, border_colour, border_opacity * get_country_border(uv, map_size, pixel_size)
		);
	}

	return highlighted_colour;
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

	// TODO - add province borders, coastlines, rivers, fog of war

	ALBEDO = srgb_to_linear(get_map_colour(UV));
}
