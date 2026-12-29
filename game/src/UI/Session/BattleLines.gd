class_name BattleLines
extends Control

## The regiments of a battle: the attacker's support and front on top, the defender's front and support below.

const PLACE_WIDTH: float = 17.0
const PLACE_HEIGHT: float = 16.0
const SPACING: float = 2.0
const FRONT_GAP: float = 8.0
const EMPTY_COLOUR := Color(0.35, 0.3, 0.24, 0.15)

# Organisation of each place in each line from top to bottom, below 0 if it's empty
var _lines: Array[PackedFloat32Array]
var _colours: PackedColorArray


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = 4.0 * (PLACE_HEIGHT + SPACING) + FRONT_GAP


func show_lines(attacker: Dictionary, defender: Dictionary) -> void:
	_lines = [attacker[&"back"], attacker[&"front"], defender[&"front"], defender[&"back"]]
	_colours = [attacker[&"colour"], attacker[&"colour"], defender[&"colour"], defender[&"colour"]]
	queue_redraw()


func _draw() -> void:
	for index: int in _lines.size():
		var line: PackedFloat32Array = _lines[index]
		if line.is_empty():
			continue
		var place_width: float = minf(PLACE_WIDTH, size.x / line.size() - SPACING)
		var left: float = (size.x - line.size() * (place_width + SPACING)) / 2.0
		var top: float = index * (PLACE_HEIGHT + SPACING) + (FRONT_GAP if index >= 2 else 0.0)
		for place: int in line.size():
			var rect := Rect2(left + place * (place_width + SPACING), top, place_width, PLACE_HEIGHT)
			if line[place] < 0.0:
				draw_rect(rect, EMPTY_COLOUR)
				continue
			draw_rect(rect, UnitControl.OUTLINE_COLOUR)
			rect = rect.grow(-1.0)
			draw_rect(rect, _colours[index])
			var organisation: float = clampf(line[place], 0.0, 1.0)
			# Fills up from the bottom like a gauge
			var gauge := Rect2(rect.end.x - 5.0, rect.position.y, 5.0, rect.size.y)
			draw_rect(gauge, UnitControl.OUTLINE_COLOUR)
			gauge.position.y += gauge.size.y * (1.0 - organisation)
			gauge.size.y *= organisation
			draw_rect(gauge, UnitControl.LOW_ORGANISATION_COLOUR.lerp(UnitControl.HIGH_ORGANISATION_COLOUR, organisation))
