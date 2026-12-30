shader_type spatial;

// Draws the rivers made by GameSingleton.generate_river_mesh: light blue water between thin dark banks, so that rivers
// can be seen on both light and dark countries. They widen a little when zoomed in, within limits on their screen width.
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;

// The smallest and largest sizes a river in the river map can have
const float SMALLEST_SIZE = 2.0;
const float LARGEST_SIZE = 10.0;

// Widths of the water, for rivers of the smallest and largest size
const vec2 WORLD_WIDTH = vec2(0.0032, 0.0075);
const vec2 MIN_PIXEL_WIDTH = vec2(0.7, 1.6);
const vec2 MAX_PIXEL_WIDTH = vec2(2.2, 5.0);

const float BANK_WIDTH = 0.7; // in screen pixels
const float EDGE = 0.75; // room for antialiasing, in screen pixels

const vec3 WATER_COLOUR = vec3(0.38, 0.56, 0.69);
const vec3 BANK_COLOUR = vec3(0.10, 0.20, 0.28);
const float BANK_OPACITY = 0.7;

// Half of the water's width, in screen pixels
varying float half_width;

void vertex() {
	vec4 view_position = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float pixel_size = abs(2.0 * view_position.z / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));

	float size = clamp((UV.y - SMALLEST_SIZE) / (LARGEST_SIZE - SMALLEST_SIZE), 0.0, 1.0);
	half_width = 0.5 * clamp(
		mix(WORLD_WIDTH.x, WORLD_WIDTH.y, size) / pixel_size,
		mix(MIN_PIXEL_WIDTH.x, MIN_PIXEL_WIDTH.y, size),
		mix(MAX_PIXEL_WIDTH.x, MAX_PIXEL_WIDTH.y, size)
	);
	VERTEX += NORMAL * pixel_size * (half_width + BANK_WIDTH + EDGE);
}

void fragment() {
	float river_distance = abs(UV.x) * (half_width + BANK_WIDTH + EDGE);
	float water = clamp(half_width + 0.5 - river_distance, 0.0, 1.0);
	float bank = clamp(half_width + BANK_WIDTH + 0.5 - river_distance, 0.0, 1.0);
	ALBEDO = mix(BANK_COLOUR, WATER_COLOUR, water);
	ALPHA = bank * mix(BANK_OPACITY, 1.0, water);
}
