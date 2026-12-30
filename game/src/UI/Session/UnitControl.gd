class_name UnitControl
extends Control

## Counters for armies and navies on the map, and the mouse controls for the player's own ones:
## click a battle to see it, click or drag a box to select, hold Shift to select more, right click to move,
## Shift and right click to add a stop.

const COUNTER_SIZE := Vector2(46, 20)
const COUNTER_SPACING: float = 3.0
const COUNTRY_BLOCK_WIDTH: float = 11.0
const ORGANISATION_BAR_HEIGHT: float = 3.0
const FONT_SIZE: int = 13
const ARROW_SIZE: float = 10.0

const BODY_COLOUR := Color(0.16, 0.15, 0.13, 0.92)
const PLAYER_BODY_COLOUR := Color(0.2, 0.27, 0.19, 0.95)
const TEXT_COLOUR := Color(0.96, 0.93, 0.85)
const OUTLINE_COLOUR := Color(0.05, 0.05, 0.04)
const SELECTED_COLOUR := Color(1.0, 0.83, 0.25)
const LOW_ORGANISATION_COLOUR := Color(0.82, 0.22, 0.15)
const HIGH_ORGANISATION_COLOUR := Color(0.38, 0.75, 0.3)
const PATH_COLOUR := Color(0.98, 0.8, 0.25, 0.9)
const PATH_OUTLINE_COLOUR := Color(0.1, 0.08, 0.05, 0.8)
const REFUSED_COLOUR := Color(0.9, 0.15, 0.1)

const BATTLE_RADIUS: float = 13.0
const BATTLE_COLOUR := Color(0.55, 0.13, 0.1, 0.95)
const BATTLE_ATTACKER_COLOUR := Color(0.9, 0.5, 0.2)
const BATTLE_DEFENDER_COLOUR := Color(0.35, 0.55, 0.85)

const MIN_DRAG_DISTANCE: float = 8.0
const REFUSED_SECONDS: float = 1.5

@export var _map_view: MapView
@export var _army_panel: ArmyPanel
@export var _battle_window: BattleWindow

var _is_detailed_view: bool = false
var _is_parchment_view: bool = false

# Groups of one country in the same place share a counter. Each has:
# ids: Array[int], position: Vector2, slot: int, colour: Color, count: int, organisation: float,
# is_player: bool, is_navy: bool, is_moving: bool
var _stacks: Array[Dictionary]
# What was drawn last, topmost last: { rect: Rect2, stack: Dictionary }
var _drawn_counters: Array[Dictionary]

# See BattleSingleton.get_map_battles
var _battles: Array[Dictionary]
# { centre: Vector2, id: int }
var _drawn_battles: Array[Dictionary]

var _selected_ids: Array[int]
# Map coordinates, one path for each selected group which is moving
var _selected_paths: Array[PackedVector2Array]

var _drag_start: Vector2
var _is_drag_possible: bool = false
var _is_dragging: bool = false

var _refused_position: Vector2
var _refused_seconds_left: float = 0.0

var _last_camera_transform: Transform3D


func _ready() -> void:
	add_to_group(&"unit_control")
	GameSingleton.gamestate_updated.connect(_update_info)
	PlayerSingleton.province_selected.connect(_on_province_selected)
	_army_panel.selection_changed.connect(select)
	resized.connect(queue_redraw)
	# The game session is only started after this
	_update_info.call_deferred()


func set_detailed_view(is_detailed_view: bool) -> void:
	_is_detailed_view = is_detailed_view
	queue_redraw()


func set_parchment_view(is_parchment_view: bool) -> void:
	_is_parchment_view = is_parchment_view
	queue_redraw()


func select(ids: Array[int]) -> void:
	_selected_ids = ids
	if not ids.is_empty() and PlayerSingleton.get_selected_province_number() != 0:
		PlayerSingleton.unset_selected_province()
	_update_selection()


## Selects one of the player's armies or navies and moves the view to it. Called through the group unit_control.
func show_group(id: int) -> void:
	for stack: Dictionary in _stacks:
		if stack[&"is_player"] and id in stack[&"ids"]:
			_map_view.look_at_map_position(stack[&"position"])
			select([id])
			return


# The province panel and the army panel are in the same corner
func _on_province_selected(province_number: int) -> void:
	if province_number != 0 and not _selected_ids.is_empty():
		select([])


func _update_info() -> void:
	_update_stacks()
	_battles = BattleSingleton.get_map_battles()
	_update_selection()


func _update_stacks() -> void:
	_stacks.clear()
	var units: Dictionary = UnitSingleton.get_map_units()
	if units.is_empty():
		return
	var ids: PackedInt64Array = units[&"ids"]
	var provinces: PackedInt32Array = units[&"provinces"]
	var positions: PackedVector2Array = units[&"positions"]
	var colours: PackedColorArray = units[&"colours"]
	var unit_counts: PackedInt32Array = units[&"unit_counts"]
	var organisations: PackedFloat32Array = units[&"organisations"]
	var flags: PackedInt32Array = units[&"flags"]

	var stacks_by_key: Dictionary
	var stacks_by_position: Dictionary
	for i: int in ids.size():
		var is_player: bool = (flags[i] & UnitSingleton.FLAG_PLAYER) != 0
		var is_navy: bool = (flags[i] & UnitSingleton.FLAG_NAVY) != 0
		var key: Array = [provinces[i], is_navy, is_player, colours[i]]
		var stack: Dictionary = stacks_by_key.get(key, {})
		if stack.is_empty():
			var slot: int = stacks_by_position.get(positions[i], 0)
			stacks_by_position[positions[i]] = slot + 1
			var stack_ids: Array[int] = []
			stack = {
				ids = stack_ids,
				position = positions[i],
				slot = slot,
				colour = colours[i],
				count = 0,
				organisation = 0.0,
				is_player = is_player,
				is_navy = is_navy,
				is_moving = false,
			}
			stacks_by_key[key] = stack
			_stacks.push_back(stack)
		stack.ids.push_back(ids[i])
		# Average of all units, for now as a sum
		stack.organisation += organisations[i] * unit_counts[i]
		stack.count += unit_counts[i]
		if (flags[i] & UnitSingleton.FLAG_MOVING) != 0:
			stack.is_moving = true
	for stack: Dictionary in _stacks:
		stack.organisation /= maxi(stack.count, 1)


# Drops groups which don't exist any more
func _update_selection() -> void:
	var groups: Array[Dictionary]
	_selected_paths.clear()
	var ids: Array[int]
	for id: int in _selected_ids:
		var group: Dictionary = UnitSingleton.get_group(id)
		if group.is_empty():
			continue
		ids.push_back(id)
		groups.push_back(group)
		var path: PackedVector2Array = UnitSingleton.get_group_path(id)
		if path.size() > 1:
			_selected_paths.push_back(path)
	_selected_ids = ids
	_army_panel.show_groups(groups)
	queue_redraw()


func _process(delta: float) -> void:
	# Counters stay at their place on the map
	var camera_transform: Transform3D = _map_view._camera.global_transform
	if camera_transform != _last_camera_transform:
		_last_camera_transform = camera_transform
		queue_redraw()

	if _is_dragging:
		queue_redraw()

	if _refused_seconds_left > 0.0:
		_refused_seconds_left -= delta
		queue_redraw()


func _input(event: InputEvent) -> void:
	# Here and not in _unhandled_input, as the button may be released over a panel
	if event.is_action_released(&"map_click"):
		_is_drag_possible = false
		if _is_dragging:
			_is_dragging = false
			_select_box(Rect2(_drag_start, _get_mouse_position() - _drag_start).abs(), event.shift_pressed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _is_drag_possible and not _is_dragging:
			_is_dragging = _drag_start.distance_to(_get_mouse_position()) >= MIN_DRAG_DISTANCE
		return
	if not event is InputEventMouseButton:
		return

	# Clicks on the map pick a state then
	if StatePicker.is_picking:
		return

	if event.is_action_pressed(&"map_click"):
		_drag_start = _get_mouse_position()
		for battle: Dictionary in _drawn_battles:
			if battle.centre.distance_to(_drag_start) <= BATTLE_RADIUS:
				_battle_window.open(battle.id)
				get_viewport().set_input_as_handled()
				return
		_is_drag_possible = true
		var clicked_ids: Array[int] = _get_player_ids_at(_drag_start)
		if clicked_ids.is_empty():
			# The map selects the province
			if not event.shift_pressed:
				select([])
			else:
				get_viewport().set_input_as_handled()
			return
		if event.shift_pressed:
			_toggle_selected(clicked_ids)
		else:
			select(clicked_ids)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed(&"map_right_click") and not _selected_ids.is_empty() and not event.ctrl_pressed:
		_order_move(event.shift_pressed)
		get_viewport().set_input_as_handled()


func _get_mouse_position() -> Vector2:
	# The map gets this from input events, as the viewport's own mouse position can be off
	return _map_view.get_mouse_position()


func _order_move(append: bool) -> void:
	var mouse_position: Vector2 = _get_mouse_position()
	var map_position: Vector2 = _map_view._viewport_to_map_coords(mouse_position)
	var province_number: int = GameSingleton.get_province_number_from_uv_coords(map_position)
	if province_number != 0 and UnitSingleton.move_groups(PackedInt64Array(_selected_ids), province_number, append):
		_refused_seconds_left = 0.0
	else:
		_refused_position = map_position
		_refused_seconds_left = REFUSED_SECONDS
	queue_redraw()


func _get_player_ids_at(pos: Vector2) -> Array[int]:
	for index: int in range(_drawn_counters.size() - 1, -1, -1):
		var counter: Dictionary = _drawn_counters[index]
		if counter.stack.is_player and counter.rect.has_point(pos):
			return counter.stack.ids.duplicate()
	return []


func _toggle_selected(ids: Array[int]) -> void:
	var new_ids: Array[int] = _selected_ids.duplicate()
	if ids.all(func(id: int) -> bool: return id in new_ids):
		for id: int in ids:
			new_ids.erase(id)
	else:
		_add_missing(new_ids, ids)
	select(new_ids)


func _select_box(box: Rect2, add: bool) -> void:
	var new_ids: Array[int]
	if add:
		new_ids = _selected_ids.duplicate()
	for counter: Dictionary in _drawn_counters:
		if counter.stack.is_player and box.intersects(counter.rect):
			_add_missing(new_ids, counter.stack.ids)
	if not new_ids.is_empty():
		select(new_ids)
	queue_redraw()


static func _add_missing(ids: Array[int], new_ids: Array[int]) -> void:
	for id: int in new_ids:
		if id not in ids:
			ids.push_back(id)


# The part of the map which can be seen. It goes below 0 or above 1 where the map repeats.
func _get_visible_map_rect() -> Rect2:
	var rect := Rect2(_map_view._viewport_to_map_coords(Vector2.ZERO), Vector2.ZERO)
	for corner: Vector2 in [Vector2(size.x, 0), Vector2(0, size.y), size]:
		rect = rect.expand(_map_view._viewport_to_map_coords(corner))
	# Counters just outside may reach into view
	return rect.grow_individual(rect.size.x * 0.03, rect.size.y * 0.03, rect.size.x * 0.03, rect.size.y * 0.03)


func _map_to_screen(map_position: Vector2) -> Vector2:
	return _map_view.map_to_viewport_coords(map_position)


func _draw() -> void:
	_drawn_counters.clear()
	_drawn_battles.clear()
	var visible_rect: Rect2 = _get_visible_map_rect()

	for path: PackedVector2Array in _selected_paths:
		_draw_path(path, visible_rect)

	if not _is_parchment_view:
		for stack: Dictionary in _stacks:
			if not stack.is_player and not _is_detailed_view:
				continue
			var map_position: Vector2 = _wrap_into(stack.position, visible_rect)
			if visible_rect.has_point(map_position):
				var top_left: Vector2 = _map_to_screen(map_position) - Vector2(COUNTER_SIZE.x / 2, 0)
				top_left.y += 6.0 + stack.slot * (COUNTER_SIZE.y + COUNTER_SPACING)
				var rect := Rect2(top_left.round(), COUNTER_SIZE)
				_draw_counter(rect, stack)
				_drawn_counters.push_back({ rect = rect, stack = stack })
		for battle: Dictionary in _battles:
			if not battle[&"is_player"] and not _is_detailed_view:
				continue
			var map_position: Vector2 = _wrap_into(battle[&"position"], visible_rect)
			if visible_rect.has_point(map_position):
				# Above the counters
				var centre: Vector2 = (_map_to_screen(map_position) - Vector2(0, BATTLE_RADIUS + 2.0)).round()
				_draw_battle(centre, battle[&"progress"])
				_drawn_battles.push_back({ centre = centre, id = battle[&"id"] })

	if _refused_seconds_left > 0.0:
		_draw_refusal(visible_rect)

	if _is_dragging:
		var box: Rect2 = Rect2(_drag_start, _get_mouse_position() - _drag_start).abs()
		draw_rect(box, Color(SELECTED_COLOUR, 0.15))
		draw_rect(box, SELECTED_COLOUR, false, 1.0)


# The repetition of a map position which is furthest left without being left of the visible part
static func _wrap_into(map_position: Vector2, visible_rect: Rect2) -> Vector2:
	map_position.x += ceilf(visible_rect.position.x - map_position.x)
	return map_position


func _draw_counter(rect: Rect2, stack: Dictionary) -> void:
	var is_selected: bool = stack.is_player and stack.ids.any(func(id: int) -> bool: return id in _selected_ids)
	var border_colour: Color = SELECTED_COLOUR if is_selected else OUTLINE_COLOUR
	var border: Rect2 = rect.grow(2.0 if is_selected else 1.0)

	if stack.is_navy:
		# A bow at each side
		var middle: float = border.get_center().y
		draw_colored_polygon(PackedVector2Array([
			border.position,
			Vector2(border.end.x, border.position.y),
			Vector2(border.end.x + 7, middle),
			border.end,
			Vector2(border.position.x, border.end.y),
			Vector2(border.position.x - 7, middle),
		]), border_colour)
	else:
		draw_rect(border, border_colour)

	draw_rect(rect, PLAYER_BODY_COLOUR if stack.is_player else BODY_COLOUR)
	draw_rect(Rect2(rect.position, Vector2(COUNTRY_BLOCK_WIDTH, rect.size.y)), stack.colour)

	var bar_width: float = rect.size.x - COUNTRY_BLOCK_WIDTH
	var bar_position := Vector2(rect.position.x + COUNTRY_BLOCK_WIDTH, rect.end.y - ORGANISATION_BAR_HEIGHT)
	var organisation: float = clampf(stack.organisation, 0.0, 1.0)
	draw_rect(Rect2(bar_position, Vector2(bar_width, ORGANISATION_BAR_HEIGHT)), OUTLINE_COLOUR)
	draw_rect(
		Rect2(bar_position, Vector2(bar_width * organisation, ORGANISATION_BAR_HEIGHT)),
		LOW_ORGANISATION_COLOUR.lerp(HIGH_ORGANISATION_COLOUR, organisation)
	)

	draw_string(
		get_theme_default_font(),
		Vector2(rect.position.x + COUNTRY_BLOCK_WIDTH, rect.position.y + 13),
		str(stack.count),
		HORIZONTAL_ALIGNMENT_CENTER,
		bar_width - (8.0 if stack.is_moving else 0.0),
		FONT_SIZE,
		TEXT_COLOUR
	)
	if stack.is_moving:
		var tip := Vector2(rect.end.x - 3, rect.position.y + 8.5)
		draw_colored_polygon(
			PackedVector2Array([tip, tip + Vector2(-6, -4), tip + Vector2(-6, 4)]), PATH_COLOUR
		)


# Crossed swords in a ring, which shows how much organisation each side has left
func _draw_battle(centre: Vector2, progress: float) -> void:
	draw_circle(centre, BATTLE_RADIUS, OUTLINE_COLOUR)
	draw_circle(centre, BATTLE_RADIUS - 4.0, BATTLE_COLOUR)
	var middle: float = -PI / 2.0 + TAU * progress
	if progress > 0.0:
		draw_arc(centre, BATTLE_RADIUS - 2.5, -PI / 2.0, middle, 24, BATTLE_ATTACKER_COLOUR, 3.0, true)
	if progress < 1.0:
		draw_arc(centre, BATTLE_RADIUS - 2.5, middle, PI * 1.5, 24, BATTLE_DEFENDER_COLOUR, 3.0, true)
	for side: float in [-1.0, 1.0]:
		draw_line(centre + Vector2(-5 * side, 5), centre + Vector2(5 * side, -5), TEXT_COLOUR, 2.0, true)
		draw_line(centre + Vector2(-5 * side, 1), centre + Vector2(-1 * side, 5), TEXT_COLOUR, 2.0, true)


func _draw_path(path: PackedVector2Array, visible_rect: Rect2) -> void:
	var points: PackedVector2Array
	var map_position: Vector2 = _wrap_into(path[0], visible_rect)
	for step: Vector2 in path:
		# The shorter way around the world
		step.x += roundf(map_position.x - step.x)
		map_position = step
		if _map_view._camera.is_position_behind(_map_view._map_to_world_coords(map_position)):
			break
		points.push_back(_map_to_screen(map_position))
	if points.size() < 2:
		return

	var tip: Vector2 = points[-1]
	var direction: Vector2 = points[-2].direction_to(tip)
	if direction == Vector2.ZERO:
		return
	var base: Vector2 = tip - direction * ARROW_SIZE * 1.5
	var side: Vector2 = direction.orthogonal() * ARROW_SIZE * 0.8
	draw_polyline(points, PATH_OUTLINE_COLOUR, 6.0, true)
	draw_polyline(points, PATH_COLOUR, 3.0, true)
	draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), PATH_COLOUR)


func _draw_refusal(visible_rect: Rect2) -> void:
	var centre: Vector2 = _map_to_screen(_wrap_into(_refused_position, visible_rect))
	draw_line(centre - Vector2(8, 8), centre + Vector2(8, 8), REFUSED_COLOUR, 4.0, true)
	draw_line(centre - Vector2(8, -8), centre + Vector2(8, -8), REFUSED_COLOUR, 4.0, true)
	var font: Font = get_theme_default_font()
	var text: String = tr(&"ARMY_NO_ROUTE")
	var text_position: Vector2 = centre + Vector2(14, 5)
	draw_string_outline(font, text_position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 5, OUTLINE_COLOUR)
	draw_string(font, text_position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOUR)
