class_name UnitGroupList
extends VBoxContainer

## The player's armies or fleets. Clicking one closes the screen and shows it on the map.

signal group_picked(group_id: int)

enum Sorting {
	NAME, LOCATION, SIZE, STRENGTH,
}

const SORTING_KEYS: Array[StringName] = [
	&"MILSCREEN_SORT_NAME", &"MILSCREEN_SORT_LOCATION", &"MILSCREEN_SORT_SIZE", &"MILSCREEN_SORT_STRENGTH",
]

var _is_navy: bool
var _sorting: Sorting = Sorting.NAME
var _is_reversed: bool = false
var _groups: Array[Dictionary]

var _popup: OrnatePopup
var _sort_buttons: Array[Button]
var _list: VBoxContainer
var _empty_label: Label


func _init(is_navy: bool, details_popup: OrnatePopup) -> void:
	_is_navy = is_navy
	_popup = details_popup
	add_theme_constant_override(&"separation", 4)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sort_row := HBoxContainer.new()
	sort_row.add_theme_constant_override(&"separation", 3)
	add_child(sort_row)
	for sorting: int in Sorting.size():
		var button: Button = MilitaryParts.create_tab(_set_sorting.bind(sorting), MilitaryParts.SMALL_TEXT_SIZE)
		sort_row.add_child(button)
		_sort_buttons.push_back(button)
	_list = MilitaryParts.add_scrolling_list(self, 3)
	_empty_label = MilitaryParts.create_label("", OrnatePanel.FAINT_INK)
	add_child(_empty_label)


## [param groups] is from MenuSingleton.get_military_menu_info.
func update(groups: Array[Dictionary]) -> void:
	_groups = groups
	_update()


func _update() -> void:
	for sorting: int in _sort_buttons.size():
		var mark: String = ""
		if sorting == _sorting:
			mark = " ▲" if _is_reversed else " ▼"
		_sort_buttons[sorting].text = tr(SORTING_KEYS[sorting]) + mark

	var groups: Array[Dictionary] = _groups.duplicate()
	groups.sort_custom(_is_before)
	MilitaryParts.shorten(_list, groups.size())
	while _list.get_child_count() < groups.size():
		var row := GroupRow.new(_is_navy, _popup)
		row.picked.connect(group_picked.emit)
		_list.add_child(row)
	for index: int in groups.size():
		(_list.get_child(index) as GroupRow).update(groups[index])
	_empty_label.text = tr(&"MILSCREEN_NO_FLEETS" if _is_navy else &"MILSCREEN_NO_ARMIES")
	_empty_label.visible = groups.is_empty()


static func _get_location(group: Dictionary, translator: Object) -> String:
	return translator.tr(GUINode.format_province_name(group[&"unit_group_location"]))


func _is_before(left: Dictionary, right: Dictionary) -> bool:
	if _is_reversed:
		var other: Dictionary = left
		left = right
		right = other
	match _sorting:
		Sorting.NAME:
			# "2nd Division" comes before "10th Division"
			var order: int = String(left[&"unit_group_name"]).naturalnocasecmp_to(right[&"unit_group_name"])
			if order != 0:
				return order < 0
		Sorting.LOCATION:
			var left_location: String = _get_location(left, self)
			var right_location: String = _get_location(right, self)
			if left_location != right_location:
				return left_location < right_location
		Sorting.SIZE:
			if left[&"unit_group_unit_count"] != right[&"unit_group_unit_count"]:
				return left[&"unit_group_unit_count"] > right[&"unit_group_unit_count"]
		Sorting.STRENGTH:
			if left[&"unit_group_strength"] != right[&"unit_group_strength"]:
				return left[&"unit_group_strength"] > right[&"unit_group_strength"]
	return left[&"unit_group_id"] < right[&"unit_group_id"]


func _set_sorting(sorting: Sorting) -> void:
	_is_reversed = sorting == _sorting and not _is_reversed
	_sorting = sorting
	_update()


class GroupRow:
	extends Button

	signal picked(group_id: int)

	const HEIGHT: float = 46.0

	var _is_navy: bool
	var _popup: OrnatePopup
	var _group_id: int = 0

	var _portrait: TextureRect
	var _name_label: Label
	var _location_label: Label
	var _units_label: Label
	var _status_label: Label
	var _size_label: Label
	var _organisation_bar: ProgressBar
	var _strength_bar: ProgressBar


	func _init(is_navy: bool, details_popup: OrnatePopup) -> void:
		_is_navy = is_navy
		_popup = details_popup
		custom_minimum_size.y = HEIGHT
		focus_mode = Control.FOCUS_NONE
		var clear_colour := Color(OrnatePanel.GOLD_DARK, 0.1)
		OrnatePanel.style_button(self, clear_colour, Color(OrnatePanel.GOLD_DARK, 0.4), 1, 4)
		add_theme_stylebox_override(
			&"hover", OrnatePanel.make_box(Color(OrnatePanel.GOLD_DARK, 0.25), OrnatePanel.GOLD_DARK, 4, 1)
		)
		pressed.connect(func() -> void: picked.emit(_group_id))
		_popup.watch(self)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", 8)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
		add_child(row)
		_portrait = MilitaryParts.create_icon(MilitaryParts.PORTRAIT_SIZE)
		row.add_child(_portrait)

		_name_label = MilitaryParts.create_bold_label("", 15)
		_location_label = MilitaryParts.create_label("", OrnatePanel.FAINT_INK, MilitaryParts.SMALL_TEXT_SIZE)
		_add_column(row, [_name_label, _location_label], 1.0)
		_units_label = MilitaryParts.create_label()
		_status_label = MilitaryParts.create_label("", InfoWindow.BAD_COLOUR, MilitaryParts.SMALL_TEXT_SIZE)
		_add_column(row, [_units_label, _status_label], 1.5)
		_size_label = MilitaryParts.create_bold_label("", 15)
		_size_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_add_column(row, [_size_label], 0.0).custom_minimum_size.x = 86.0
		_organisation_bar = MilitaryParts.create_bar(Color("4d8a3a"), Vector2(70, 9))
		_strength_bar = MilitaryParts.create_bar(OrnatePanel.GOLD, Vector2(70, 9))
		_add_column(row, [_organisation_bar, _strength_bar], 0.0).add_theme_constant_override(&"separation", 4)


	func _add_column(row: Control, controls: Array[Control], stretch: float) -> VBoxContainer:
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override(&"separation", -3)
		if stretch > 0.0:
			column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			column.size_flags_stretch_ratio = stretch
		for control: Control in controls:
			column.add_child(control)
		row.add_child(column)
		return column


	func update(group: Dictionary) -> void:
		_group_id = group[&"unit_group_id"]
		var leader_id: int = group.get(&"unit_group_leader_id", 0)
		_portrait.texture = MilitaryParts.get_portrait(leader_id, _is_navy) if leader_id != 0 else null
		_name_label.text = group[&"unit_group_name"]
		_location_label.text = UnitGroupList._get_location(group, self)

		var units: PackedStringArray
		for type: Dictionary in group[&"unit_group_types"]:
			units.push_back("%d %s" % [type[&"count"], type[&"name"]])
		_units_label.text = ", ".join(units)

		var statuses: PackedStringArray
		if group.get(&"unit_group_combat", false):
			statuses.push_back(tr(&"MILSCREEN_FIGHTING"))
		if group.has(&"unit_group_moving_tooltip"):
			statuses.push_back(tr(&"MILSCREEN_MOVING"))
		if group.has(&"unit_group_dig_in_tooltip"):
			statuses.push_back(tr(&"MILSCREEN_DUG_IN"))
		_status_label.text = ", ".join(statuses)
		_status_label.visible = not statuses.is_empty()
		_status_label.add_theme_color_override(
			&"font_color", InfoWindow.BAD_COLOUR if group.get(&"unit_group_combat", false) else OrnatePanel.FAINT_INK
		)

		var organisation: float = group[&"unit_group_organisation"]
		var strength: float = group[&"unit_group_strength"]
		_organisation_bar.value = organisation
		_strength_bar.value = strength
		if _is_navy:
			_size_label.text = str(group[&"unit_group_unit_count"])
		else:
			_size_label.text = GUINode.int_to_string_commas(group[&"unit_group_men_count"])

		var details: PackedStringArray
		details.push_back(tr(&"MILSCREEN_GROUP_LEADER").format({
			"name": group.get(&"unit_group_leader_name", tr(&"MILSCREEN_GROUP_NO_LEADER")),
		}))
		for unit: String in units:
			details.push_back(unit)
		if not _is_navy:
			details.push_back(tr(&"MILSCREEN_GROUP_MEN").format({
				"men": GUINode.int_to_string_commas(group[&"unit_group_men_count"]),
				"max": GUINode.int_to_string_commas(group[&"unit_group_max_men_count"]),
			}))
		details.push_back(tr(&"MILSCREEN_GROUP_STATUS").format({
			"organisation": "%d%%" % roundi(organisation * 100), "strength": "%d%%" % roundi(strength * 100),
		}))
		var text: String = OrnatePanel.escape("\n".join(details))
		for key: StringName in [&"unit_group_moving_tooltip", &"unit_group_dig_in_tooltip"]:
			if group.has(key):
				text += "\n" + MilitaryParts.convert_details(group[key])
		text += "\n[i]%s[/i]" % OrnatePanel.escape(tr(&"MILSCREEN_GROUP_CLICK"))
		_popup.set_text(self, group[&"unit_group_name"], text)
