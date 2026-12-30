class_name ArmyPanel
extends PanelContainer

## The armies and navies selected with UnitControl, and buttons to split, merge and stop them.

## The player picked other groups, or none, in the panel
signal selection_changed(ids: Array[int])

const BACKGROUND_COLOUR := Color(0.87, 0.85, 0.79)
const BORDER_COLOUR := Color(0.35, 0.3, 0.24)
const TEXT_COLOUR := Color(0.1, 0.08, 0.06)
const NOTE_COLOUR := Color(0.4, 0.36, 0.3)

const PANEL_WIDTH: float = 380.0
const LIST_HEIGHT: float = 190.0

# See UnitSingleton.get_group
var _groups: Array[Dictionary]
# Ids of the listed units (one group) or groups (several), to only make new rows when they change
var _listed_ids: Array[int]
var _is_listing_units: bool = false
# Same order as _listed_ids: CheckBox for units and Button for groups
var _rows: Array[Button]
# Type of unit - row above its units, which is a CheckBox for all of them if only one group is selected
var _type_rows: Dictionary

var _title_label: Label
var _status_label: Label
var _movement_label: Label
var _list: VBoxContainer
var _split_button: Button
var _detach_button: Button
var _merge_button: Button
var _stop_button: Button


func _init() -> void:
	custom_minimum_size.x = PANEL_WIDTH
	var box := StyleBoxFlat.new()
	box.bg_color = BACKGROUND_COLOUR
	box.border_color = BORDER_COLOUR
	box.set_border_width_all(2)
	box.set_content_margin_all(8)
	add_theme_stylebox_override(&"panel", box)

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 4)
	add_child(column)

	var title_row := HBoxContainer.new()
	column.add_child(title_row)
	_title_label = _add_label(title_row, 16, TEXT_COLOUR)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.clip_text = true
	var close_button: Button = _add_button(title_row, "X", _close)
	close_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

	_status_label = _add_label(column, 13, TEXT_COLOUR)
	_movement_label = _add_label(column, 13, NOTE_COLOUR)
	_movement_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = LIST_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 1)
	scroll.add_child(_list)

	var button_row := HFlowContainer.new()
	column.add_child(button_row)
	_split_button = _add_button(button_row, "ARMY_SPLIT", _split)
	_split_button.tooltip_text = "ARMY_SPLIT_TOOLTIP"
	_detach_button = _add_button(button_row, "ARMY_DETACH", _detach)
	_detach_button.tooltip_text = "ARMY_DETACH_TOOLTIP"
	_merge_button = _add_button(button_row, "ARMY_MERGE", _merge)
	_merge_button.tooltip_text = "ARMY_MERGE_TOOLTIP"
	_stop_button = _add_button(button_row, "ARMY_STOP", _stop)


func show_groups(groups: Array[Dictionary]) -> void:
	_groups = groups
	visible = not groups.is_empty()
	if not visible:
		_listed_ids.clear()
		_clear_rows()
		return

	if groups.size() == 1:
		_update_single(groups[0])
	else:
		_update_several()
	_stop_button.visible = groups.any(
		func(group: Dictionary) -> bool: return &"destination" in group and not group[&"is_retreating"]
	)
	# Shrink to the content again, upwards from the bottom left corner
	reset_size()


func _update_single(group: Dictionary) -> void:
	var units: Array[Dictionary] = group[&"units"]
	_title_label.text = group[&"name"]
	_status_label.text = "%s\n%s" % [
		_describe_leader(group),
		tr(&"ARMY_STATUS").format({
			"size": _describe_size(group),
			"organisation": _to_percent(group[&"organisation"]),
			"strength": _to_percent(group[&"strength"]),
		}),
	]
	if group[&"is_fighting"]:
		_movement_label.text = tr(&"ARMY_FIGHTING").format({ "location": group[&"location"] })
	elif group[&"is_retreating"] and &"destination" in group:
		_movement_label.text = tr(&"ARMY_RETREATING").format({
			"destination": group[&"destination"],
			"date": group[&"arrival_date"],
		})
	elif &"destination" in group:
		_movement_label.text = tr(&"ARMY_MOVING").format({
			"location": group[&"location"],
			"destination": group[&"destination"],
			"date": group[&"arrival_date"],
		})
	elif &"siege_progress" in group:
		_movement_label.text = tr(&"ARMY_OCCUPYING").format({
			"location": group[&"location"],
			"progress": _to_percent(group[&"siege_progress"]),
		})
	else:
		_movement_label.text = tr(&"ARMY_STANDING").format({ "location": group[&"location"] })

	var units_by_type: Dictionary = _group_by_type(units)
	units = []
	for type: String in units_by_type:
		units.append_array(units_by_type[type])
	_prepare_rows(units, units_by_type, true)
	for type: String in units_by_type:
		_update_type_row(type, units_by_type[type])
	for index: int in units.size():
		var unit: Dictionary = units[index]
		_rows[index].text = tr(&"ARMY_UNIT").format({
			"name": unit[&"name"] if unit[&"name"] else unit[&"type"],
			"organisation": _to_percent(unit[&"organisation"]),
			"strength": _to_percent(unit[&"strength"]),
		})
	var can_split: bool = units.size() > 1 and not group[&"is_fighting"] and not group[&"is_retreating"]
	_split_button.visible = can_split
	_detach_button.visible = can_split
	_merge_button.visible = false
	_update_detach_button()


func _update_several() -> void:
	_title_label.text = tr(&"ARMY_SEVERAL").format({ "count": _groups.size() })
	var men: int = 0
	var ships: int = 0
	for group: Dictionary in _groups:
		if group[&"is_navy"]:
			ships += group[&"units"].size()
		else:
			men += group[&"men"]
	var sizes: PackedStringArray
	if men > 0 or ships == 0:
		sizes.push_back(tr(&"ARMY_MEN").format({ "count": GUINode.int_to_string_commas(men) }))
	if ships > 0:
		sizes.push_back(tr(&"ARMY_SHIPS").format({ "count": ships }))
	_status_label.text = ", ".join(sizes)
	_movement_label.text = tr(&"ARMY_SEVERAL_HINT")

	var units: Array[Dictionary]
	for group: Dictionary in _groups:
		units.append_array(group[&"units"])
	var units_by_type: Dictionary = _group_by_type(units)
	_prepare_rows(_groups, units_by_type, false)
	for type: String in units_by_type:
		_update_type_row(type, units_by_type[type])
	for index: int in _groups.size():
		var group: Dictionary = _groups[index]
		_rows[index].text = tr(&"ARMY_GROUP").format({
			"name": group[&"name"],
			"size": _describe_size(group),
			"location": group[&"location"],
		})
	_split_button.visible = false
	_detach_button.visible = false
	_merge_button.visible = _can_merge()


# Type - units of it, with the most common type first
static func _group_by_type(units: Array[Dictionary]) -> Dictionary:
	var units_by_type: Dictionary
	for unit: Dictionary in units:
		var type: String = unit[&"type"]
		if type not in units_by_type:
			var no_units: Array[Dictionary] = []
			units_by_type[type] = no_units
		units_by_type[type].push_back(unit)

	var types: Array = units_by_type.keys()
	types.sort_custom(func(left: String, right: String) -> bool:
		var left_count: int = units_by_type[left].size()
		var right_count: int = units_by_type[right].size()
		return left_count > right_count if left_count != right_count else left < right
	)
	var sorted: Dictionary
	for type: String in types:
		sorted[type] = units_by_type[type]
	return sorted


func _update_type_row(type: String, units: Array[Dictionary]) -> void:
	var organisation: float = 0.0
	var strength: float = 0.0
	for unit: Dictionary in units:
		organisation += unit[&"organisation"]
		strength += unit[&"strength"]
	_type_rows[type].text = tr(&"ARMY_TYPE").format({
		"count": units.size(),
		"type": type,
		"organisation": _to_percent(organisation / units.size()),
		"strength": _to_percent(strength / units.size()),
	})


func _add_type_row(type: String) -> void:
	if _is_listing_units:
		var check_box := CheckBox.new()
		check_box.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		check_box.clip_text = true
		check_box.tooltip_text = tr(&"ARMY_TYPE_TOOLTIP")
		_style_button(check_box)
		_list.add_child(check_box)
		_type_rows[type] = check_box
	else:
		_type_rows[type] = _add_label(_list, 14, TEXT_COLOUR)


func _tick_units(is_ticked: bool, rows: Array[Button]) -> void:
	for row: Button in rows:
		row.set_pressed_no_signal(is_ticked)
	_update_detach_button()


# The items are units if there is only one group, sorted the same way as units_by_type
func _prepare_rows(items: Array[Dictionary], units_by_type: Dictionary, is_listing_units: bool) -> void:
	var ids: Array[int]
	for item: Dictionary in items:
		ids.push_back(item[&"id"])
	if (
		ids == _listed_ids and is_listing_units == _is_listing_units
		and units_by_type.keys() == _type_rows.keys()
	):
		return
	_listed_ids = ids
	_is_listing_units = is_listing_units
	_clear_rows()

	if is_listing_units:
		for type: String in units_by_type:
			_add_type_row(type)
			var type_rows: Array[Button] = []
			for unit: Dictionary in units_by_type[type]:
				var row := CheckBox.new()
				row.toggled.connect(_update_detach_button.unbind(1))
				# Indented below the type
				var margin := MarginContainer.new()
				margin.add_theme_constant_override(&"margin_left", 20)
				_list.add_child(margin)
				_add_row(margin, row)
				type_rows.push_back(row)
			_type_rows[type].toggled.connect(_tick_units.bind(type_rows))
	else:
		for type: String in units_by_type:
			_add_type_row(type)
		for id: int in ids:
			var row := Button.new()
			var row_ids: Array[int] = [id]
			row.pressed.connect(func() -> void: selection_changed.emit(row_ids))
			_add_row(_list, row)


func _add_row(parent: Control, row: Button) -> void:
	row.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.clip_text = true
	_style_button(row)
	parent.add_child(row)
	_rows.push_back(row)


func _clear_rows() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	_type_rows.clear()


# Two of them are in the same place
func _can_merge() -> bool:
	var places: Array[Array]
	for group: Dictionary in _groups:
		if group[&"is_fighting"] or group[&"is_retreating"]:
			continue
		var place: Array = [group[&"is_navy"], group[&"province"]]
		if place in places:
			return true
		places.push_back(place)
	return false


func _get_ticked_ids() -> PackedInt64Array:
	var ids: PackedInt64Array
	if _is_listing_units:
		for index: int in _rows.size():
			if _rows[index].button_pressed:
				ids.push_back(_listed_ids[index])
	return ids


func _update_detach_button() -> void:
	var ticked_count: int = _get_ticked_ids().size()
	_detach_button.disabled = ticked_count == 0 or ticked_count == _rows.size()


func _get_group_ids() -> PackedInt64Array:
	var ids: PackedInt64Array
	for group: Dictionary in _groups:
		ids.push_back(group[&"id"])
	return ids


func _close() -> void:
	var no_ids: Array[int] = []
	selection_changed.emit(no_ids)


func _split() -> void:
	UnitSingleton.split_group(_groups[0][&"id"])


func _detach() -> void:
	UnitSingleton.detach_units(_get_ticked_ids())


func _merge() -> void:
	UnitSingleton.merge_groups(_get_group_ids())


func _stop() -> void:
	UnitSingleton.stop_groups(_get_group_ids())


func _describe_leader(group: Dictionary) -> String:
	if group[&"leader"]:
		return tr(&"ARMY_LEADER").format({ "name": group[&"leader"] })
	return tr(&"ARMY_NO_LEADER")


func _describe_size(group: Dictionary) -> String:
	if group[&"is_navy"]:
		return tr(&"ARMY_SHIPS").format({ "count": group[&"units"].size() })
	return tr(&"ARMY_MEN").format({ "count": GUINode.int_to_string_commas(group[&"men"]) })


static func _to_percent(proportion: float) -> String:
	return "%d%%" % roundi(proportion * 100.0)


func _add_label(parent: Control, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_color_override(&"font_color", colour)
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


func _add_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	_style_button(button)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _style_button(button: Button) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 13)
	if button is CheckBox:
		for colour_name: StringName in [
			&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color",
		]:
			button.add_theme_color_override(colour_name, TEXT_COLOUR)
