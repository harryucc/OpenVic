class_name OrnatePieChart
extends Control

## A pie chart in a gold ring, for the slices made by GFXPieChartTexture::distribution_to_slices_array.

## Another slice is under the mouse
signal hovered_slice_changed

const _POINTS: int = 72
const _RING: float = 3.0

var slices: Array:
	set(value):
		if slices != value:
			slices = value
			_update_hovered_slice()
			queue_redraw()

## The number of the slice under the mouse, -1 if there is none
var hovered_slice: int = -1:
	set(value):
		if hovered_slice != value:
			hovered_slice = value
			queue_redraw()
			hovered_slice_changed.emit()


func _init(diameter: float) -> void:
	custom_minimum_size = Vector2.ONE * diameter
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resized.connect(queue_redraw)
	mouse_exited.connect(func() -> void: hovered_slice = -1)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_update_hovered_slice()


func _has_point(point: Vector2) -> bool:
	return point.distance_to(size / 2) <= _get_radius() + _RING


func get_total_weight() -> float:
	var total: float = 0.0
	for slice: Dictionary in slices:
		total += slice[&"weight"]
	return total


func _get_radius() -> float:
	return minf(size.x, size.y) / 2 - _RING


func _update_hovered_slice() -> void:
	var position_from_centre: Vector2 = get_local_mouse_position() - size / 2
	if position_from_centre.length() > _get_radius() + _RING:
		hovered_slice = -1
		return
	# Clockwise from the top, like the slices
	var share: float = fposmod(position_from_centre.angle() + PI / 2, TAU) / TAU * get_total_weight()
	for index: int in slices.size():
		share -= slices[index][&"weight"]
		if share <= 0.0:
			hovered_slice = index
			return
	hovered_slice = -1


func _draw() -> void:
	var centre: Vector2 = size / 2
	var radius: float = _get_radius()
	draw_circle(centre, radius, OrnatePanel.PARCHMENT_EDGE_COLOUR)

	var total: float = get_total_weight()
	if total > 0.0:
		var start: float = -PI / 2
		for index: int in slices.size():
			var angle: float = slices[index][&"weight"] / total * TAU
			var colour: Color = slices[index][&"colour"]
			if index == hovered_slice:
				colour = colour.lightened(0.25)
			_draw_slice(centre, radius, start, angle, colour)
			start += angle
		if slices.size() > 1:
			start = -PI / 2
			for slice: Dictionary in slices:
				draw_line(centre, centre + Vector2.from_angle(start) * radius, Color(OrnatePanel.INK, 0.5), 1.0, true)
				start += slice[&"weight"] / total * TAU

	# Light from the top left, and the ring
	draw_circle(centre + Vector2(-0.22, -0.28) * radius, radius * 0.6, Color(1.0, 1.0, 1.0, 0.09), true, -1.0, true)
	draw_arc(centre, radius - 1.0, 0.0, TAU, _POINTS, Color(0.0, 0.0, 0.0, 0.25), 2.0, true)
	draw_arc(centre, radius + 0.5, 0.0, TAU, _POINTS, OrnatePanel.OUTLINE, 1.0, true)
	draw_arc(centre, radius + 1.5, 0.0, TAU, _POINTS, OrnatePanel.GOLD, 1.5, true)
	draw_arc(centre, radius + 2.6, 0.0, TAU, _POINTS, OrnatePanel.GOLD_DARK, 0.8, true)


func _draw_slice(centre: Vector2, radius: float, start: float, angle: float, colour: Color) -> void:
	# As triangles, because very thin slices aren't valid polygons
	var steps: int = maxi(ceili(angle / TAU * _POINTS), 1)
	for step: int in steps:
		draw_primitive(
			[
				centre, centre + Vector2.from_angle(start + angle * step / steps) * radius,
				centre + Vector2.from_angle(start + angle * (step + 1) / steps) * radius,
			],
			[colour, colour, colour], []
		)
