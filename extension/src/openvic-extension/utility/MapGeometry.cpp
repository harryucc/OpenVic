#include "MapGeometry.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>

using namespace OpenVic;

/* Distance from every pixel to the nearest pixel for which is_target is the given value, limited to MAX_COAST_DISTANCE + 1. */
static std::vector<float> calculate_distances_to(
	std::span<const uint8_t> is_water, bool target, int32_t width, int32_t height
) {
	static constexpr int32_t LIMIT = MapGeometry::MAX_COAST_DISTANCE + 1;
	const size_t row_size = static_cast<size_t>(width);

	/* Vertical distance to the nearest target pixel in the same column. */
	std::vector<uint8_t> vertical(is_water.size());
	for (int32_t y = 0; y < height; ++y) {
		const size_t row = y * row_size;
		for (size_t x = 0; x < row_size; ++x) {
			const int32_t above = y > 0 ? vertical[row - row_size + x] + 1 : LIMIT;
			vertical[row + x] = (is_water[row + x] != 0) == target ? 0 : std::min(above, LIMIT);
		}
	}
	for (int32_t y = height - 2; y >= 0; --y) {
		const size_t row = y * row_size;
		for (size_t x = 0; x < row_size; ++x) {
			vertical[row + x] = std::min<int32_t>(vertical[row + x], vertical[row + row_size + x] + 1);
		}
	}

	std::vector<float> distances(is_water.size());
	std::vector<int32_t> squares(row_size + 2 * LIMIT);
	std::vector<int32_t> best(row_size);
	for (int32_t y = 0; y < height; ++y) {
		const size_t row = y * row_size;
		/* Repeat the ends of the row, as the map wraps around. */
		for (int32_t x = -LIMIT; x < width + LIMIT; ++x) {
			const int32_t distance = vertical[row + ((x % width) + width) % width];
			squares[x + LIMIT] = distance * distance;
		}
		std::fill(best.begin(), best.end(), LIMIT * LIMIT);
		for (int32_t dx = -LIMIT; dx <= LIMIT; ++dx) {
			int32_t const* const source = squares.data() + LIMIT + dx;
			const int32_t dx_squared = dx * dx;
			for (size_t x = 0; x < row_size; ++x) {
				best[x] = std::min(best[x], source[x] + dx_squared);
			}
		}
		for (size_t x = 0; x < row_size; ++x) {
			distances[row + x] = std::sqrt(static_cast<float>(best[x]));
		}
	}
	return distances;
}

std::vector<float> MapGeometry::calculate_coast_distances(std::span<const uint8_t> is_water, int32_t width, int32_t height) {
	if (width <= 0 || height <= 0 || is_water.size() != static_cast<size_t>(width) * height) {
		return {};
	}

	const std::vector<float> to_land = calculate_distances_to(is_water, false, width, height);
	const std::vector<float> to_water = calculate_distances_to(is_water, true, width, height);

	static constexpr float LIMIT = MAX_COAST_DISTANCE;
	std::vector<float> signed_distances(is_water.size());
	for (size_t i = 0; i < is_water.size(); ++i) {
		/* The coast is half way between the centres of a land pixel and a water pixel. */
		signed_distances[i] = std::clamp(is_water[i] != 0 ? to_land[i] - 0.5f : 0.5f - to_water[i], -LIMIT, LIMIT);
	}

	/* Take the edge off the steps between pixels, without losing islands which are a single pixel. */
	static constexpr float SIDE_WEIGHT = 0.125f, MIDDLE_WEIGHT = 1.0f - 2.0f * SIDE_WEIGHT;
	const size_t row_size = static_cast<size_t>(width);
	std::vector<float> smoothed_rows(is_water.size());
	for (int32_t y = 0; y < height; ++y) {
		float const* const source = signed_distances.data() + y * row_size;
		float* const target = smoothed_rows.data() + y * row_size;
		for (int32_t x = 0; x < width; ++x) {
			const float left = source[x > 0 ? x - 1 : width - 1], right = source[x + 1 < width ? x + 1 : 0];
			target[x] = SIDE_WEIGHT * (left + right) + MIDDLE_WEIGHT * source[x];
		}
	}
	for (int32_t y = 0; y < height; ++y) {
		float const* const above = smoothed_rows.data() + std::max(y - 1, 0) * row_size;
		float const* const middle = smoothed_rows.data() + y * row_size;
		float const* const below = smoothed_rows.data() + std::min(y + 1, height - 1) * row_size;
		float* const target = signed_distances.data() + y * row_size;
		for (int32_t x = 0; x < width; ++x) {
			target[x] = SIDE_WEIGHT * (above[x] + below[x]) + MIDDLE_WEIGHT * middle[x];
		}
	}
	return signed_distances;
}

std::vector<MapGeometry::point_t> MapGeometry::smooth_pixel_line(std::span<const point_t> corners) {
	/* First get a point for every pixel, so that long straight parts keep their shape. */
	std::vector<point_t> pixels;
	for (size_t i = 0; i < corners.size(); ++i) {
		if (i > 0) {
			const point_t from = corners[i - 1], to = corners[i];
			const int32_t steps = static_cast<int32_t>(std::max(std::abs(to.x - from.x), std::abs(to.y - from.y)));
			for (int32_t step = 1; step < steps; ++step) {
				const float t = static_cast<float>(step) / steps;
				pixels.push_back({ from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t });
			}
		}
		pixels.push_back(corners[i]);
	}

	/* Then average each point with those around it, using fewer near the ends so that those stay in place. */
	static constexpr size_t MAX_REACH = 3;
	std::vector<point_t> smoothed;
	smoothed.reserve(pixels.size());
	for (size_t i = 0; i < pixels.size(); ++i) {
		const size_t reach = std::min({ MAX_REACH, i, pixels.size() - 1 - i });
		point_t sum { 0.0f, 0.0f };
		for (size_t j = i - reach; j <= i + reach; ++j) {
			sum.x += pixels[j].x;
			sum.y += pixels[j].y;
		}
		const float count = static_cast<float>(2 * reach + 1);
		smoothed.push_back({ sum.x / count, sum.y / count });
	}
	return smoothed;
}

MapGeometry::name_position_t MapGeometry::calculate_name_position(
	std::span<const point_t> points, float spacing, int32_t letter_count
) {
	static constexpr size_t MIN_POINTS = 4;
	if (points.size() < MIN_POINTS || letter_count < 1 || !(spacing > 0.0f)) {
		return {};
	}

	/* The direction in which the area is longest. */
	double mean_x = 0.0, mean_y = 0.0;
	for (point_t const& point : points) {
		mean_x += point.x;
		mean_y += point.y;
	}
	mean_x /= points.size();
	mean_y /= points.size();
	double xx = 0.0, xy = 0.0, yy = 0.0;
	for (point_t const& point : points) {
		const double x = point.x - mean_x, y = point.y - mean_y;
		xx += x * x;
		xy += x * y;
		yy += y * y;
	}
	const double middle = (xx + yy) / 2.0, difference = std::hypot((xx - yy) / 2.0, xy);
	/* Names of areas which are about as wide as they are high are easiest to read if they are horizontal. */
	static constexpr double ROUND_AREA_RATIO = 0.6;
	double angle = 0.0;
	if (middle - difference < ROUND_AREA_RATIO * (middle + difference)) {
		angle = 0.5 * std::atan2(2.0 * xy, xx - yy); /* Between -90 and 90 degrees, so never upside down. */
	}
	const float axis_x = static_cast<float>(std::cos(angle)), axis_y = static_cast<float>(std::sin(angle));

	/* Coordinates along (u) and across (v) that direction. */
	std::vector<point_t> rotated;
	rotated.reserve(points.size());
	float min_u = 0.0f, max_u = 0.0f;
	for (point_t const& point : points) {
		const float x = point.x - static_cast<float>(mean_x), y = point.y - static_cast<float>(mean_y);
		rotated.push_back({ x * axis_x + y * axis_y, y * axis_x - x * axis_y });
		min_u = std::min(min_u, rotated.back().x);
		max_u = std::max(max_u, rotated.back().x);
	}

	/* Cut the area into slices, and find the longest part of each slice without a gap. */
	static constexpr int32_t MAX_SLICES = 32;
	const int32_t slice_count =
		std::clamp(static_cast<int32_t>((max_u - min_u) / (1.5f * spacing)), 1, MAX_SLICES);
	const float slice_width = (max_u - min_u + spacing) / slice_count;
	const float start_u = min_u - spacing / 2.0f;
	std::array<std::vector<float>, MAX_SLICES> slices;
	for (point_t const& point : rotated) {
		const int32_t slice = std::clamp(static_cast<int32_t>((point.x - start_u) / slice_width), 0, slice_count - 1);
		slices[slice].push_back(point.y);
	}
	struct run_t {
		float low = 0.0f, high = 0.0f;
	};
	std::array<run_t, MAX_SLICES> runs {};
	for (int32_t i = 0; i < slice_count; ++i) {
		std::vector<float>& slice = slices[i];
		std::sort(slice.begin(), slice.end());
		for (size_t start = 0; start < slice.size();) {
			size_t end = start;
			while (end + 1 < slice.size() && slice[end + 1] - slice[end] < 1.8f * spacing) {
				++end;
			}
			const run_t run { slice[start] - spacing / 2.0f, slice[end] + spacing / 2.0f };
			if (run.high - run.low > runs[i].high - runs[i].low) {
				runs[i] = run;
			}
			start = end + 1;
		}
	}

	/* Fit v = c0 + c1 * t + c2 * t^2 through the middles of the slices, where t goes from -1 to 1 and wide slices count more. */
	const float half_length = slice_width * slice_count / 2.0f, centre_u = start_u + half_length;
	const auto slice_to_t = [slice_count](float slice) -> float {
		return 2.0f * slice / slice_count - 1.0f;
	};
	std::array<double, 5> sums {};
	std::array<double, 3> targets {};
	for (int32_t i = 0; i < slice_count; ++i) {
		const double t = slice_to_t(i + 0.5f), weight = runs[i].high - runs[i].low;
		const double v = (runs[i].low + runs[i].high) / 2.0;
		double power = weight;
		for (size_t j = 0; j < sums.size(); ++j, power *= t) {
			sums[j] += power;
			if (j < targets.size()) {
				targets[j] += power * v;
			}
		}
	}
	/* Prefer straighter lines, which also keeps this solvable when there are fewer than three slices. */
	sums[2] += 0.001 * sums[0];
	const double curve_weight = sums[4] + 0.03 * sums[0];
	const double determinant = sums[0] * (sums[2] * curve_weight - sums[3] * sums[3]) -
		sums[1] * (sums[1] * curve_weight - sums[3] * sums[2]) + sums[2] * (sums[1] * sums[3] - sums[2] * sums[2]);
	float c0 = 0.0f, c1 = 0.0f, c2 = 0.0f;
	if (std::abs(determinant) > 1e-9) {
		c0 = static_cast<float>(
			(targets[0] * (sums[2] * curve_weight - sums[3] * sums[3]) -
			 sums[1] * (targets[1] * curve_weight - sums[3] * targets[2]) +
			 sums[2] * (targets[1] * sums[3] - sums[2] * targets[2])) / determinant
		);
		c1 = static_cast<float>(
			(sums[0] * (targets[1] * curve_weight - sums[3] * targets[2]) -
			 targets[0] * (sums[1] * curve_weight - sums[3] * sums[2]) +
			 sums[2] * (sums[1] * targets[2] - targets[1] * sums[2])) / determinant
		);
		c2 = static_cast<float>(
			(sums[0] * (sums[2] * targets[2] - targets[1] * sums[3]) -
			 sums[1] * (sums[1] * targets[2] - targets[1] * sums[2]) +
			 targets[0] * (sums[1] * sums[3] - sums[2] * sums[2])) / determinant
		);
	}
	c1 = std::clamp(c1, -0.5f * half_length, 0.5f * half_length);
	c2 = std::clamp(c2, -0.4f * half_length, 0.4f * half_length);
	const auto curve_v = [c0, c1, c2](float t) -> float {
		return c0 + (c1 + c2 * t) * t;
	};

	/* Twice the distance from the curve to the edge of the area in each slice. */
	std::array<float, MAX_SLICES> space {};
	for (int32_t i = 0; i < slice_count; ++i) {
		const float v = curve_v(slice_to_t(i + 0.5f));
		space[i] = std::max(2.0f * std::min(v - runs[i].low, runs[i].high - v), 0.0f);
	}

	/* Choose the part of the curve which allows the largest letters, preferring longer parts. */
	static constexpr float LETTER_WIDTH = 0.95f; /* Including the space between letters, relative to their height. */
	static constexpr float SPACE_USED = 0.6f;
	float best_score = 0.0f, best_height = 0.0f;
	int32_t best_first = 0, best_last = 0;
	for (int32_t first = 0; first < slice_count; ++first) {
		float narrowest = space[first];
		for (int32_t last = first; last < slice_count; ++last) {
			narrowest = std::min(narrowest, space[last]);
			const float length = (last - first + 1) * slice_width;
			const float height = std::min(narrowest * SPACE_USED, length / ((letter_count + 1) * LETTER_WIDTH));
			const float score = height * std::sqrt(length);
			if (score > best_score) {
				best_score = score;
				best_height = height;
				best_first = first;
				best_last = last;
			}
		}
	}
	if (!(best_height > 0.0f)) {
		return {};
	}

	static constexpr int32_t CURVE_POINTS = 25;
	name_position_t result;
	result.letter_height = best_height;
	result.curve.reserve(CURVE_POINTS);
	for (int32_t i = 0; i < CURVE_POINTS; ++i) {
		const float slice = best_first + (best_last + 1 - best_first) * (static_cast<float>(i) / (CURVE_POINTS - 1));
		const float t = slice_to_t(slice);
		const float u = centre_u + t * half_length, v = curve_v(t);
		result.curve.push_back({
			static_cast<float>(mean_x) + u * axis_x - v * axis_y, static_cast<float>(mean_y) + u * axis_y + v * axis_x
		});
	}
	return result;
}
