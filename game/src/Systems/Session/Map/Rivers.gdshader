shader_type spatial;

render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;

// The width of the widest rivers in screen pixels
const float MAX_WIDTH = 1.6;
const float MIN_WIDTH = 0.9;
// Room at each side for a soft edge, in screen pixels
const float EDGE = 0.75;
// The largest size a river can have
const float MAX_SIZE = 10.0;

varying float half_width;

void vertex() {
	vec4 view_position = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float pixel_size = 2.0 * -view_position.z / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	half_width = 0.5 * mix(MIN_WIDTH, MAX_WIDTH, clamp(UV.y / MAX_SIZE, 0.0, 1.0));
	VERTEX += NORMAL * abs(pixel_size) * (half_width + EDGE);
}

void fragment() {
	// Distance from the middle of the river in screen pixels
	float river_distance = abs(UV.x) * (half_width + EDGE);
	ALBEDO = vec3(0.09, 0.21, 0.27);
	ALPHA = 0.6 * clamp(half_width + 0.5 - river_distance, 0.0, 1.0);
}
