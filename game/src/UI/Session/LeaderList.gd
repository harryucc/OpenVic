class_name LeaderList
extends VBoxContainer

## The generals or admirals of the player's country, with the army or fleet they lead, and buttons for new ones.

enum Sorting {
	PRESTIGE, NAME, ASSIGNMENT,
}

const SORTING_KEYS: Array[StringName] = [
	&"MILSCREEN_SORT_PRESTIGE", &"MILSCREEN_SORT_NAME", &"MILSCREEN_SORT_ASSIGNMENT",
]
const NAVAL_BRANCH: int = 2
const NO_GROUP: int = 0

var _is_naval: bool = false
var _sorting: Sorting = Sorting.PRESTIGE
var _is_reversed: bool = false
var _info: Dictionary

var _popup: OrnatePopup
var _tabs: Array[Button]
var _sort_buttons: Array[Button]
var _list: VBoxContainer
var _empty_label: Label
var _points_label: Label
var _create_button: Button
var _auto_create_box: CheckBox
var _auto_assign_box: CheckBox


func _init(details_popup: OrnatePopup) -> void:
	_popup = details_popup
	add_theme_constant_override(&"separation", 4)
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	var tab_row := HBoxContainer.new()
	add_child(tab_row)
	for is_naval: bool in [false, true]:
		var tab: Button = MilitaryParts.create_tab(_set_branch.bind(is_naval), 15)
		tab_row.add_child(tab)
		_tabs.push_back(tab)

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

	add_child(MilitaryParts.create_line())
	var create_row := HBoxContainer.new()
	add_child(create_row)
	_points_label = MilitaryParts.create_label("", OrnatePanel.FAINT_INK, MilitaryParts.SMALL_TEXT_SIZE)
	_points_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup.watch(_points_label)
	create_row.add_child(_points_label)
	_create_button = MilitaryParts.create_button("", _create_leader)
	_popup.watch(_create_button)
	create_row.add_child(_create_button)

	var auto_row := HBoxContainer.new()
	add_child(auto_row)
	_auto_create_box = MilitaryParts.create_check_box("", PlayerSingleton.set_auto_create_leaders)
	_auto_assign_box = MilitaryParts.create_check_box("", PlayerSingleton.set_auto_assign_leaders)
	for check_box: CheckBox in [_auto_create_box, _auto_assign_box]:
		check_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_popup.watch(check_box)
		auto_row.add_child(check_box)


## [param info] is from MenuSingleton.get_military_menu_info.
func update(info: Dictionary) -> void:
	_info = info
	_update()


func _update() -> void:
	var counts: Array[int] = [_info.get(&"general_count", 0), _info.get(&"admiral_count", 0)]
	for index: int in _tabs.size():
		_tabs[index].text = tr(&"MILSCREEN_ADMIRALS" if index == 1 else &"MILSCREEN_GENERALS").format(
			{ "count": counts[index] }
		)
		_tabs[index].disabled = (index == 1) == _is_naval
	for sorting: int in _sort_buttons.size():
		var mark: String = ""
		if sorting == _sorting:
			mark = " ▲" if _is_reversed else " ▼"
		_sort_buttons[sorting].text = tr(SORTING_KEYS[sorting]) + mark

	_update_rows()
	_update_new_leaders()


func _update_rows() -> void:
	var leaders: Array[Dictionary]
	for leader: Dictionary in _info.get(&"leaders_list", []):
		if (leader[&"leader_branch"] == NAVAL_BRANCH) == _is_naval:
			leaders.push_back(leader)
	leaders.sort_custom(_is_before)

	# What can be picked in the lists of armies, in the same order as there
	var group_ids: Array[int] = [NO_GROUP]
	var group_names: Array[String] = [tr(&"MILSCREEN_NO_FLEET" if _is_naval else &"MILSCREEN_NO_ARMY")]
	for group: Dictionary in _info.get(&"navies" if _is_naval else &"armies", []):
		group_ids.push_back(group[&"unit_group_id"])
		group_names.push_back(group[&"unit_group_name"])

	MilitaryParts.shorten(_list, leaders.size())
	while _list.get_child_count() < leaders.size():
		_list.add_child(LeaderRow.new(_popup))
	for index: int in leaders.size():
		(_list.get_child(index) as LeaderRow).update(leaders[index], group_ids, group_names)

	_empty_label.text = tr(&"MILSCREEN_NO_ADMIRALS" if _is_naval else &"MILSCREEN_NO_GENERALS")
	_empty_label.visible = leaders.is_empty()


func _is_before(left: Dictionary, right: Dictionary) -> bool:
	if _is_reversed:
		var other: Dictionary = left
		left = right
		right = other
	match _sorting:
		Sorting.PRESTIGE:
			if left[&"leader_prestige"] != right[&"leader_prestige"]:
				return left[&"leader_prestige"] > right[&"leader_prestige"]
		Sorting.ASSIGNMENT:
			var left_group: String = left.get(&"leader_assignment", "")
			var right_group: String = right.get(&"leader_assignment", "")
			if left_group != right_group:
				# Those without an army last
				return right_group.is_empty() or (not left_group.is_empty() and left_group < right_group)
	if left[&"leader_name"] != right[&"leader_name"]:
		return left[&"leader_name"] < right[&"leader_name"]
	return left[&"leader_id"] < right[&"leader_id"]


func _update_new_leaders() -> void:
	var points: float = _info.get(&"leadership_points", 0.0)
	var cost: float = _info.get(&"create_leader_cost", 0.0)
	var monthly: float = _info.get(&"monthly_leadership_points", 0.0)
	var count: int = _info.get(&"create_leader_count", 0)
	_points_label.text = tr(&"MILSCREEN_LEADERSHIP").format({ "points": "%.1f" % points, "monthly": "%.2f" % monthly })
	_popup.set_text(
		_points_label, tr(&"MILSCREEN_LEADERSHIP_TITLE"),
		tr(&"MILSCREEN_LEADERSHIP_DETAILS").format({ "cost": "%.0f" % cost })
	)

	_create_button.text = tr(&"MILSCREEN_NEW_ADMIRAL" if _is_naval else &"MILSCREEN_NEW_GENERAL").format(
		{ "count": count }
	)
	_create_button.disabled = count < 1
	var details: String = tr(&"MILSCREEN_NEW_LEADER_READY").format({ "count": count, "cost": "%.0f" % cost })
	if count < 1:
		if monthly > 0.0:
			details = tr(&"MILSCREEN_NEW_LEADER_WAIT").format({
				"missing": "%.1f" % (cost - points), "cost": "%.0f" % cost, "months": ceili((cost - points) / monthly),
			})
		else:
			details = tr(&"MILSCREEN_NEW_LEADER_NEVER").format({ "cost": "%.0f" % cost })
	_popup.set_text(_create_button, tr(&"MILSCREEN_NEW_LEADER_TITLE"), details)

	_auto_create_box.text = tr(&"MILSCREEN_AUTO_CREATE")
	_auto_create_box.set_pressed_no_signal(_info.get(&"auto_create_leaders", false))
	_popup.set_text(_auto_create_box, tr(&"MILSCREEN_AUTO_CREATE"), tr(&"MILSCREEN_AUTO_CREATE_DETAILS"))
	_auto_assign_box.text = tr(&"MILSCREEN_AUTO_ASSIGN")
	_auto_assign_box.set_pressed_no_signal(_info.get(&"auto_assign_leaders", false))
	_popup.set_text(_auto_assign_box, tr(&"MILSCREEN_AUTO_ASSIGN"), tr(&"MILSCREEN_AUTO_ASSIGN_DETAILS"))


func _set_branch(is_naval: bool) -> void:
	_is_naval = is_naval
	_update()


func _set_sorting(sorting: Sorting) -> void:
	_is_reversed = sorting == _sorting and not _is_reversed
	_sorting = sorting
	_update()


func _create_leader() -> void:
	PlayerSingleton.create_leader(not _is_naval)


class LeaderRow:
	extends HBoxContainer

	const GROUP_WIDTH: float = 128.0

	var _popup: OrnatePopup
	var _leader_id: int = 0
	var _group_ids: Array[int]
	var _group_names: Array[String]

	var _portrait: TextureRect
	var _name_label: Label
	var _traits_label: Label
	var _prestige_bar: ProgressBar
	var _group_button: OptionButton
	var _location_label: Label
	var _use_box: CheckBox


	func _init(details_popup: OrnatePopup) -> void:
		_popup = details_popup
		mouse_filter = Control.MOUSE_FILTER_PASS
		add_theme_constant_override(&"separation", 6)

		_portrait = MilitaryParts.create_icon(MilitaryParts.PORTRAIT_SIZE)
		_portrait.mouse_filter = Control.MOUSE_FILTER_PASS
		add_child(_portrait)
		_popup.watch(_portrait)

		var texts := VBoxContainer.new()
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		texts.mouse_filter = Control.MOUSE_FILTER_PASS
		texts.add_theme_constant_override(&"separation", -1)
		add_child(texts)
		_popup.watch(texts)
		_name_label = MilitaryParts.create_bold_label()
		texts.add_child(_name_label)
		_traits_label = MilitaryParts.create_label("", OrnatePanel.FAINT_INK, MilitaryParts.SMALL_TEXT_SIZE)
		texts.add_child(_traits_label)
		_prestige_bar = MilitaryParts.create_bar(OrnatePanel.GOLD, Vector2(0, 5))
		texts.add_child(_prestige_bar)

		var group_box := VBoxContainer.new()
		group_box.custom_minimum_size.x = GROUP_WIDTH
		group_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		group_box.add_theme_constant_override(&"separation", -1)
		add_child(group_box)
		_group_button = OptionButton.new()
		_group_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_group_button.focus_mode = Control.FOCUS_NONE
		_group_button.fit_to_longest_item = false
		_group_button.clip_text = true
		_group_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_group_button.add_theme_font_size_override(&"font_size", MilitaryParts.SMALL_TEXT_SIZE)
		OrnatePanel.style_button(_group_button, OrnatePanel.BUTTON_COLOUR, OrnatePanel.GOLD, 1, 2)
		for box_name: StringName in [&"normal", &"hover", &"pressed"]:
			_group_button.get_theme_stylebox(box_name).content_margin_left = 7
		var popup_menu: PopupMenu = _group_button.get_popup()
		popup_menu.add_theme_stylebox_override(
			&"panel", OrnatePanel.make_box(OrnatePanel.PARCHMENT_COLOUR, OrnatePanel.GOLD_DARK, 5, 1)
		)
		popup_menu.add_theme_stylebox_override(
			&"hover", OrnatePanel.make_box(Color(OrnatePanel.GOLD_DARK, 0.3), Color.TRANSPARENT, 0, 0)
		)
		for colour_name: StringName in [&"font_color", &"font_hover_color"]:
			popup_menu.add_theme_color_override(colour_name, OrnatePanel.INK)
		popup_menu.add_theme_font_size_override(&"font_size", MilitaryParts.TEXT_SIZE)
		_group_button.item_selected.connect(_assign)
		group_box.add_child(_group_button)
		_location_label = MilitaryParts.create_label("", OrnatePanel.FAINT_INK, MilitaryParts.SMALL_TEXT_SIZE)
		group_box.add_child(_location_label)

		_use_box = MilitaryParts.create_check_box("", _set_can_be_used)
		_popup.watch(_use_box)
		add_child(_use_box)


	func update(leader: Dictionary, group_ids: Array[int], group_names: Array[String]) -> void:
		_leader_id = leader[&"leader_id"]
		var is_admiral: bool = leader[&"leader_branch"] == NAVAL_BRANCH
		_portrait.texture = MilitaryParts.get_portrait(_leader_id, is_admiral)
		_name_label.text = leader[&"leader_name"]
		_traits_label.text = "%s, %s" % [leader[&"leader_background"], leader[&"leader_personality"]]
		_prestige_bar.value = leader[&"leader_prestige"]
		var details: String = MilitaryParts.convert_details(leader[&"leader_tooltip"])
		_popup.set_text(_portrait, "", details)
		_popup.set_text(_traits_label.get_parent(), "", details)

		# Filling the list again would close it while the player picks from it
		if group_ids != _group_ids or group_names != _group_names:
			_group_ids = group_ids.duplicate()
			_group_names = group_names.duplicate()
			_group_button.clear()
			for index: int in group_ids.size():
				_group_button.add_item(group_names[index])
				_group_button.get_popup().set_item_as_radio_checkable(index, false)
		var group_index: int = maxi(group_ids.find(leader[&"leader_group_id"]), 0)
		if _group_button.selected != group_index:
			_group_button.select(group_index)

		var location: String = leader.get(&"leader_location", "")
		_location_label.text = tr(GUINode.format_province_name(location)) if location else ""
		_use_box.set_pressed_no_signal(leader[&"leader_can_be_used"])
		_popup.set_text(_use_box, tr(&"MILSCREEN_USE_LEADER"), tr(&"MILSCREEN_USE_LEADER_DETAILS"))


	func _assign(index: int) -> void:
		PlayerSingleton.assign_leader(_leader_id, _group_ids[index])


	func _set_can_be_used(can_be_used: bool) -> void:
		PlayerSingleton.set_can_use_leader(_leader_id, can_be_used)
