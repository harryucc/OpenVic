shader_type spatial;

render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;

// The outlines of letters as a multichannel signed distance field, which keeps them sharp at any size
uniform sampler2D glyph_tex: filter_linear;
// Range of distances in the texture, in its pixels
uniform float distance_range;

void fragment() {
	vec3 distances = texture(glyph_tex, UV).rgb;
	float median = max(min(distances.r, distances.g), min(max(distances.r, distances.g), distances.b));
	vec2 texture_pixels_per_pixel = fwidth(UV) * vec2(textureSize(glyph_tex, 0));
	float pixel_range = max(distance_range / max(texture_pixels_per_pixel.x, texture_pixels_per_pixel.y), 1.0);

	ALBEDO = vec3(0.005);
	ALPHA = 0.88 * clamp((median - 0.5) * pixel_range + 0.5, 0.0, 1.0);
}
