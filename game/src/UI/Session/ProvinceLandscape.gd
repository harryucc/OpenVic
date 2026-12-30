extends Control

## A painted view of the province's terrain in a gold frame. Everything is drawn in code, and the same province always looks
## the same.

enum Plants {
	NONE, LEAFY_TREES, FIR_TREES, PALMS, REEDS, CACTI, FIELDS, SHRUBS,
}

const _GRID: float = 100.0 # height of the drawing, the width follows from the size
const _STEP: float = 4.0

# Colours of the sky (top and bottom), the hills far away, in the middle and near, how high they are, and what grows there
const _LOOKS: Dictionary = {
	&"plains": ["7fa6bd", "e9e2c4", "93a888", "93a35c", "6f8a3e", 10.0, Plants.LEAFY_TREES, 5],
	&"farmlands": ["86acc0", "efe6c6", "9aab84", "b5ab57", "8b9a45", 9.0, Plants.FIELDS, 4],
	&"forest": ["6f93a3", "d3d9c0", "6d8a78", "4d6f4a", "3a5a34", 14.0, Plants.FIR_TREES, 26],
	&"woods": ["7b9fae", "dfe0c4", "7f9a7c", "658548", "4c6f36", 12.0, Plants.LEAFY_TREES, 18],
	&"hills": ["7fa6bd", "ece2c2", "8ba08c", "7f9550", "66823c", 26.0, Plants.LEAFY_TREES, 6],
	&"mountain": ["7f9db8", "e6dfd0", "8d95a3", "7c8468", "66744a", 52.0, Plants.FIR_TREES, 7],
	&"desert": ["8db0bf", "f3dfb4", "d9b581", "d6a866", "c18f4d", 13.0, Plants.CACTI, 5],
	&"steppe": ["8fb0bd", "efe4c0", "b0ac83", "b5a65f", "988b48", 8.0, Plants.SHRUBS, 12],
	&"jungle": ["6f9b96", "d9dfb4", "5f8f6b", "3d7a42", "275c2e", 16.0, Plants.PALMS, 14],
	&"marsh": ["7f97a0", "d9d8bd", "7f917c", "6f8258", "586c43", 5.0, Plants.REEDS, 26],
	&"arctic": ["8fb0c9", "eef1f2", "bccbd8", "dde7ee", "f2f6f8", 20.0, Plants.FIR_TREES, 3],
}
const _OUTLINE := Color("2c1c10", 0.35)

var _terrain: StringName
var _seed: int
var _random := RandomNumberGenerator.new()


func _init() -> void:
	clip_contents = true
	resized.connect(queue_redraw)


## [param terrain] is the identifier of the terrain type. The numbers decide where the hills and trees are.
func set_landscape(terrain: StringName, province_number: int) -> void:
	if not _LOOKS.has(terrain):
		terrain = &"plains"
	if terrain == _terrain and province_number == _seed:
		return
	_terrain = terrain
	_seed = province_number
	queue_redraw()


func _draw() -> void:
	if not _LOOKS.has(_terrain) or size.y <= 0.0:
		return
	var look: Array = _LOOKS[_terrain]
	_random.seed = _seed
	var scale_factor: float = size.y / _GRID
	var width: float = size.x / scale_factor
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * scale_factor)

	draw_polygon(
		[Vector2.ZERO, Vector2(width, 0), Vector2(width, 75), Vector2(0, 75)],
		[Color(look[0]), Color(look[0]), Color(look[1]), Color(look[1])]
	)
	_draw_clouds(width)

	var relief: float = look[5]
	if relief > 40.0:
		_draw_peaks(width, relief, Color(look[2]))
	else:
		_draw_hills(width, 52.0, relief, Color(look[2]))
	_draw_hills(width, 66.0, relief * 0.45, Color(look[3]))
	if look[6] == Plants.FIELDS:
		_draw_fields(width)
	var near: PackedFloat32Array = _draw_hills(width, 80.0, relief * 0.3, Color(look[4]))
	_draw_plants(width, near, look[6], look[7], Color(look[4]))

	draw_set_transform(Vector2.ZERO)
	_draw_frame()


# With an edge that isn't jagged
func _draw_smooth_polygon(points: PackedVector2Array, colour: Color) -> void:
	draw_colored_polygon(points, colour)
	points.push_back(points[0])
	draw_polyline(points, colour, 0.5, true)


func _draw_clouds(width: float) -> void:
	for cloud: int in 5:
		var centre := Vector2(_random.randf_range(0.0, width), _random.randf_range(8.0, 34.0))
		for puff: int in 6:
			var offset := Vector2(_random.randf_range(-24.0, 24.0), _random.randf_range(-2.0, 2.0))
			draw_set_transform_matrix(
				Transform2D(0.0, Vector2(2.6, 0.8) * size.y / _GRID, 0.0, (centre + offset) * size.y / _GRID)
			)
			draw_circle(Vector2.ZERO, _random.randf_range(3.0, 6.0), Color(1.0, 0.98, 0.92, 0.16), true, -1.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * size.y / _GRID)


# Returns the height of the ground at every step
func _draw_hills(width: float, base: float, relief: float, colour: Color) -> PackedFloat32Array:
	var phases: Array[float] = [_random.randf() * TAU, _random.randf() * TAU, _random.randf() * TAU]
	var heights: PackedFloat32Array
	for index: int in ceili(width / _STEP) + 1:
		var x: float = index * _STEP
		heights.push_back(base - relief * (
			0.55 * sin(x / 47.0 + phases[0]) + 0.3 * sin(x / 21.0 + phases[1]) + 0.12 * sin(x / 9.0 + phases[2])
		))
	var bottom: Color = colour.darkened(0.22)
	var ridge: PackedVector2Array
	for index: int in heights.size() - 1:
		var left: float = index * _STEP
		draw_polygon(
			[
				Vector2(left, heights[index]), Vector2(left + _STEP, heights[index + 1]), Vector2(left + _STEP, _GRID),
				Vector2(left, _GRID),
			],
			[colour.lightened(0.1), colour.lightened(0.1), bottom, bottom]
		)
		ridge.push_back(Vector2(left, heights[index]))
	draw_polyline(ridge, _OUTLINE, 0.7, true)
	return heights


func _draw_peaks(width: float, relief: float, colour: Color) -> void:
	var x: float = -20.0
	while x < width + 20.0:
		var height: float = relief * _random.randf_range(0.65, 1.05)
		var half: float = height * _random.randf_range(0.75, 1.05)
		var top := Vector2(x, 66.0 - height)
		var left := Vector2(x - half, 70.0)
		var right := Vector2(x + half, 70.0)
		var middle := Vector2(x + half * 0.15, 70.0)
		_draw_smooth_polygon([top, middle, left], colour.lightened(0.15))
		_draw_smooth_polygon([top, right, middle], colour.darkened(0.2))
		# Snow
		_draw_smooth_polygon(
			[top, top.lerp(middle, 0.42), top.lerp(left, 0.2), top.lerp(left, 0.36)], Color("f4f2ea")
		)
		_draw_smooth_polygon([top, top.lerp(right, 0.33), top.lerp(right, 0.2), top.lerp(middle, 0.42)], Color("c9d0d8"))
		x += _random.randf_range(24.0, 44.0)


func _draw_fields(width: float) -> void:
	var colours: Array[Color] = [Color("d9b64c"), Color("a9a04a"), Color("c79a45"), Color("8f9f4d")]
	var x: float = -10.0
	while x < width:
		var field_width: float = _random.randf_range(22.0, 44.0)
		var field: PackedVector2Array = [
			Vector2(x + 6, 71), Vector2(x + field_width + 4, 71), Vector2(x + field_width - 2, 82), Vector2(x - 4, 82),
		]
		_draw_smooth_polygon(field, colours[_random.randi() % colours.size()])
		for row: int in 5:
			var share: float = (row + 1) / 6.0
			draw_line(field[0].lerp(field[1], share), field[3].lerp(field[2], share), Color(0.3, 0.2, 0.05, 0.25), 0.7, true)
		field.push_back(field[0])
		draw_polyline(field, _OUTLINE, 0.6, true)
		x += field_width + 2.0


func _draw_plants(width: float, heights: PackedFloat32Array, plants: Plants, count: int, ground: Color) -> void:
	var places: Array[Vector2]
	for index: int in count:
		var x: float = _random.randf_range(4.0, width - 4.0)
		places.push_back(Vector2(x, heights[int(x / _STEP)] + _random.randf_range(1.0, 13.0)))
	# Those further down are nearer
	places.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	for place: Vector2 in places:
		var plant_size: float = _random.randf_range(0.8, 1.2) * (place.y - 40.0) / 40.0
		var shade: float = _random.randf_range(-0.08, 0.1)
		match plants:
			Plants.LEAFY_TREES, Plants.FIELDS:
				_draw_leafy_tree(place, plant_size, ground.darkened(0.25 + shade))
			Plants.FIR_TREES:
				_draw_fir_tree(place, plant_size, Color("35543f").lightened(maxf(shade, 0.0)))
			Plants.PALMS:
				_draw_palm(place, plant_size, Color("2f6b35").lightened(maxf(shade, 0.0)))
			Plants.REEDS:
				_draw_reeds(place, plant_size)
			Plants.CACTI:
				_draw_cactus(place, plant_size)
			Plants.SHRUBS:
				draw_circle(place, 2.2 * plant_size, ground.darkened(0.2 + shade), true, -1.0, true)
				draw_circle(place + Vector2(2.4, 0.4) * plant_size, 1.6 * plant_size, ground.darkened(0.3 + shade), true, -1.0, true)


func _draw_leafy_tree(place: Vector2, plant_size: float, colour: Color) -> void:
	draw_line(place, place - Vector2(0, 8) * plant_size, Color("4a3322"), 1.4 * plant_size, true)
	draw_circle(place + Vector2(1.2, -9.5) * plant_size, 5.2 * plant_size, colour.darkened(0.2), true, -1.0, true)
	draw_circle(place + Vector2(-2.4, -10) * plant_size, 4.0 * plant_size, colour, true, -1.0, true)
	draw_circle(place + Vector2(0.4, -13) * plant_size, 4.0 * plant_size, colour.lightened(0.12), true, -1.0, true)


func _draw_fir_tree(place: Vector2, plant_size: float, colour: Color) -> void:
	draw_line(place, place - Vector2(0, 4) * plant_size, Color("4a3322"), 1.4 * plant_size, true)
	for layer: int in 3:
		var bottom: Vector2 = place - Vector2(0, 3.0 + layer * 5.0) * plant_size
		var half: float = (5.4 - layer * 1.3) * plant_size
		var top: Vector2 = bottom - Vector2(0, 8) * plant_size
		_draw_smooth_polygon([top, bottom, bottom - Vector2(half, 0)], colour.lightened(0.1))
		_draw_smooth_polygon([top, bottom + Vector2(half, 0), bottom], colour.darkened(0.2))


func _draw_palm(place: Vector2, plant_size: float, colour: Color) -> void:
	var top: Vector2 = place + Vector2(2.0, -17.0) * plant_size
	draw_polyline([place, place + Vector2(0.4, -9) * plant_size, top], Color("6b4a2a"), 1.5 * plant_size, true)
	for leaf: int in 7:
		var direction := Vector2.from_angle(PI + leaf * PI / 6.0)
		var middle: Vector2 = top + direction * 5.0 * plant_size
		draw_polyline(
			[top, middle, middle + Vector2(direction.x * 3.4, 3.6) * plant_size],
			colour.darkened(0.1 * (leaf % 3)), 1.9 * plant_size, true
		)


func _draw_reeds(place: Vector2, plant_size: float) -> void:
	draw_set_transform_matrix(Transform2D(0.0, Vector2(2.4, 0.4) * size.y / _GRID, 0.0, place * size.y / _GRID))
	draw_circle(Vector2.ZERO, 3.4 * plant_size, Color("8fa9ad", 0.7), true, -1.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * size.y / _GRID)
	for reed: int in 4:
		var bottom: Vector2 = place + Vector2(reed * 1.6 - 2.4, 0.4) * plant_size
		var top: Vector2 = bottom + Vector2(reed * 0.5 - 0.8, -7.0 - reed % 2 * 2.0) * plant_size
		draw_line(bottom, top, Color("4d5f33"), 0.6 * plant_size, true)
		draw_line(top, top.lerp(bottom, 0.28), Color("6b4a2a"), 1.3 * plant_size, true)


func _draw_cactus(place: Vector2, plant_size: float) -> void:
	var colour := Color("5b7a45")
	draw_line(place, place - Vector2(0, 11) * plant_size, colour, 2.2 * plant_size, true)
	draw_polyline(
		[place + Vector2(0, -5) * plant_size, place + Vector2(3.4, -5) * plant_size, place + Vector2(3.4, -9) * plant_size],
		colour, 1.6 * plant_size, true
	)
	draw_polyline(
		[place + Vector2(0, -4) * plant_size, place + Vector2(-3, -4) * plant_size, place + Vector2(-3, -7.5) * plant_size],
		colour.darkened(0.12), 1.6 * plant_size, true
	)


func _draw_frame() -> void:
	var area := Rect2(Vector2.ZERO, size)
	draw_rect(area.grow(-0.5), OrnatePanel.OUTLINE, false, 1.0)
	draw_rect(area.grow(-1.5), OrnatePanel.GOLD_LIGHT, false, 1.0)
	draw_rect(area.grow(-2.5), OrnatePanel.GOLD_DARK, false, 1.0)
	draw_rect(area.grow(-3.5), OrnatePanel.OUTLINE, false, 1.0)
