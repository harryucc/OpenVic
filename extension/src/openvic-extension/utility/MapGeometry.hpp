#pragma once

#include <cstdint>
#include <span>
#include <vector>

/* Calculations on the shape of the map, used for drawing it. They only use plain types so that they can be tested without
 * running Godot or loading the game's data. */
namespace OpenVic::MapGeometry {
	struct point_t {
		float x, y;
	};

	/* The distance from the centre of each pixel to the coast in pixels, slightly smoothed. Positive in water, negative on
	 * land and limited to +/- MAX_COAST_DISTANCE. The map repeats horizontally. is_water has width * height elements. */
	inline constexpr int32_t MAX_COAST_DISTANCE = 8;
	std::vector<float> calculate_coast_distances(std::span<const uint8_t> is_water, int32_t width, int32_t height);

	/* Turns a line drawn with pixels, given by its corners, into a smooth line with the same ends. */
	std::vector<point_t> smooth_pixel_line(std::span<const point_t> corners);

	/* Where to write a name across an area. */
	struct name_position_t {
		std::vector<point_t> curve; /* The line through the middle of the letters, in reading direction. Empty if there's no space. */
		float letter_height = 0.0f;
	};

	/* Finds the longest gently curved line through the middle of the area made up of the points, which lie on a grid with the
	 * given spacing, and the largest letters which fit along it. */
	name_position_t calculate_name_position(std::span<const point_t> points, float spacing, int32_t letter_count);
}
