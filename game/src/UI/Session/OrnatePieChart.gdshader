shader_type canvas_item;

// A pie chart in a gold ring. Everything is measured in screen pixels, so that the edges are smooth at every size.

const int MAX_SLICES = 64;
const int SAMPLES = 4;

// Where each slice ends, as a share of the whole circle
uniform float ends[MAX_SLICES];
uniform vec4 colours[MAX_SLICES];
uniform int slice_count = 0;
uniform int hovered_slice = -1;
uniform vec4 empty_colour : source_color;
uniform vec4 ink : source_color;
uniform vec4 outline : source_color;
uniform vec4 gold_light : source_color;
uniform vec4 gold : source_color;
uniform vec4 gold_dark : source_color;
// The ring's width as a share of the diameter
uniform float ring = 0.055;

vec3 get_colour(vec2 place, float pixel) {
	if (slice_count == 0) {
		return empty_colour.rgb;
	}
	// Clockwise from the top
	float share = fract(atan(place.x, -place.y) / TAU + 1.0);
	int index = 0;
	while (index < slice_count - 1 && share > ends[index]) {
		index++;
	}
	vec3 colour = colours[index].rgb;
	if (index == hovered_slice) {
		colour = mix(colour, vec3(1.0), 0.25);
	}
	if (slice_count > 1) {
		float start = index == 0 ? 0.0 : ends[index - 1];
		float nearest = min(share - start, ends[index] - share) * TAU;
		if (length(place) * sin(min(nearest, PI / 2.0)) < pixel * 0.5) {
			colour = mix(colour, ink.rgb, 0.45);
		}
	}
	return colour;
}

void fragment() {
	vec2 pixel_size = vec2(dFdx(UV.x), dFdy(UV.y));
	float pixel = max(abs(pixel_size.x), abs(pixel_size.y));
	vec3 colour = vec3(0.0);
	for (int x = 0; x < SAMPLES; x++) {
		for (int y = 0; y < SAMPLES; y++) {
			vec2 offset = (vec2(float(x), float(y)) + 0.5) / float(SAMPLES) - 0.5;
			colour += get_colour(UV - 0.5 + offset * pixel_size, pixel);
		}
	}
	colour /= float(SAMPLES * SAMPLES);

	vec2 place = UV - 0.5;
	float from_centre = length(place);
	float pie_radius = 0.5 - ring;
	// Light from the top left and shade at the edge
	float light = dot(place, normalize(vec2(-0.6, -0.8))) / pie_radius;
	colour = mix(colour, vec3(1.0), 0.13 * smoothstep(-0.2, 1.0, light));
	colour = mix(colour, vec3(0.0), 0.12 * smoothstep(-0.2, 1.0, -light));
	colour *= 1.0 - 0.28 * smoothstep(pie_radius * 0.84, pie_radius, from_centre);

	// The ring: dark, gold which is brighter at the top left, dark
	float along = (from_centre - pie_radius) / ring;
	vec3 metal = mix(gold_dark.rgb, mix(gold.rgb, gold_light.rgb, clamp(0.5 + light * 0.6, 0.0, 1.0)),
			1.0 - smoothstep(0.35, 0.85, abs(along - 0.5) * 2.0));
	float blur = pixel / ring;
	vec3 band = mix(outline.rgb, metal, smoothstep(0.12 - blur * 0.5, 0.12 + blur * 0.5, along));
	band = mix(band, outline.rgb, smoothstep(0.88 - blur * 0.5, 0.88 + blur * 0.5, along));
	colour = mix(colour, band, clamp((from_centre - pie_radius) / pixel + 0.5, 0.0, 1.0));

	COLOR = vec4(colour, COLOR.a * clamp((0.5 - from_centre) / pixel, 0.0, 1.0));
}
