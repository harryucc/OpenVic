extends Control

## A drawing of a factory in the colour of what it makes. It only smokes while people are working there.

const WALL_COLOUR := Color(0.55, 0.3, 0.22)
const OUTLINE_COLOUR := Color(0.2, 0.13, 0.1)
const WINDOW_COLOUR := Color(0.95, 0.85, 0.5)
const DARK_WINDOW_COLOUR := Color(0.3, 0.28, 0.27)
const SMOKE_COLOUR := Color(0.45, 0.43, 0.42, 0.7)
const UNFINISHED_ALPHA: float = 0.4

var _colour := Color.WHITE
var _is_working: bool = false
var _is_built: bool = true


func _init() -> void:
	custom_minimum_size = Vector2(56, 56)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_factory(colour: Color, is_working: bool, is_built: bool) -> void:
	if colour == _colour and is_working == _is_working and is_built == _is_built:
		return
	_colour = colour
	_is_working = is_working
	_is_built = is_built
	modulate.a = 1.0 if is_built else UNFINISHED_ALPHA
	queue_redraw()


func _draw() -> void:
	# Drawn on a grid of 14 by 14
	var unit: float = minf(size.x, size.y) / 14.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(unit, unit))

	if _is_working:
		draw_circle(Vector2(3.2, 2.6), 0.9, SMOKE_COLOUR)
		draw_circle(Vector2(4.6, 1.8), 1.1, SMOKE_COLOUR)
		draw_circle(Vector2(6.4, 1.2), 1.0, SMOKE_COLOUR)

	_draw_shape([Vector2(1.8, 3.5), Vector2(3.6, 3.5), Vector2(4, 13), Vector2(1.4, 13)], WALL_COLOUR)
	# A sawtooth roof
	_draw_shape([
		Vector2(4, 13), Vector2(4, 8), Vector2(7, 5.5), Vector2(7, 8), Vector2(10, 5.5), Vector2(10, 8), Vector2(13, 5.5),
		Vector2(13, 13),
	], _colour)

	for index: int in 3:
		var window := Rect2(4.9 + index * 2.8, 9.4, 1.5, 1.6)
		draw_rect(window, WINDOW_COLOUR if _is_working else DARK_WINDOW_COLOUR)
		draw_rect(window, OUTLINE_COLOUR, false, 0.2)


func _draw_shape(points: PackedVector2Array, colour: Color) -> void:
	draw_colored_polygon(points, colour)
	points.push_back(points[0])
	draw_polyline(points, OUTLINE_COLOUR, 0.35)
