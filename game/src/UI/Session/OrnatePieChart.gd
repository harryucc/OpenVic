class_name OrnatePieChart
extends Control

## A pie chart in a gold ring, for the slices made by GFXPieChartTexture::distribution_to_slices_array.

## Another slice is under the mouse
signal hovered_slice_changed

const _SHADER: Shader = preload("res://src/UI/Session/OrnatePieChart.gdshader")
# The same number as in the shader
const _MAX_SLICES: int = 64

var _material := ShaderMaterial.new()

var slices: Array:
	set(value):
		if slices != value:
			slices = value
			_update_hovered_slice()
			_update_slices()

## The number of the slice under the mouse, -1 if there is none
var hovered_slice: int = -1:
	set(value):
		if hovered_slice != value:
			hovered_slice = value
			_material.set_shader_parameter(&"hovered_slice", value)
			hovered_slice_changed.emit()


func _init(diameter: float) -> void:
	custom_minimum_size = Vector2.ONE * diameter
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_material.shader = _SHADER
	_material.set_shader_parameter(&"empty_colour", OrnatePanel.PARCHMENT_EDGE_COLOUR)
	_material.set_shader_parameter(&"ink", OrnatePanel.INK)
	_material.set_shader_parameter(&"outline", OrnatePanel.OUTLINE)
	_material.set_shader_parameter(&"gold_light", OrnatePanel.GOLD_LIGHT)
	_material.set_shader_parameter(&"gold", OrnatePanel.GOLD)
	_material.set_shader_parameter(&"gold_dark", OrnatePanel.GOLD_DARK)
	material = _material
	resized.connect(queue_redraw)
	mouse_exited.connect(func() -> void: hovered_slice = -1)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_update_hovered_slice()


func _has_point(point: Vector2) -> bool:
	return point.distance_to(size / 2) <= _get_radius()


func get_total_weight() -> float:
	var total: float = 0.0
	for slice: Dictionary in slices:
		total += slice[&"weight"]
	return total


func _get_radius() -> float:
	return minf(size.x, size.y) / 2


func _update_hovered_slice() -> void:
	var position_from_centre: Vector2 = get_local_mouse_position() - size / 2
	if position_from_centre.length() > _get_radius():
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


func _update_slices() -> void:
	var ends: PackedFloat32Array
	var colours: PackedColorArray
	var total: float = get_total_weight()
	if total > 0.0:
		var end: float = 0.0
		# If there are ever more slices than this, the last one that fits takes the rest of the circle
		for slice: Dictionary in slices.slice(0, _MAX_SLICES):
			end += slice[&"weight"] / total
			ends.push_back(end)
			colours.push_back(slice[&"colour"])
	_material.set_shader_parameter(&"slice_count", ends.size())
	ends.resize(_MAX_SLICES)
	colours.resize(_MAX_SLICES)
	_material.set_shader_parameter(&"ends", ends)
	_material.set_shader_parameter(&"colours", colours)


func _draw() -> void:
	var radius: float = _get_radius()
	draw_rect(Rect2(size / 2 - Vector2.ONE * radius, Vector2.ONE * radius * 2), Color.WHITE)
