extends GUINode

## The military screen: generals and admirals, the country's military figures, armies, fleets, mobilisation and
## recruiting. Everything on it is our own, only names and the explanations of figures come from the loaded game files.

enum Tab {
	ARMIES, FLEETS, RECRUIT_BRIGADES, BUILD_SHIPS,
}

const _screen: NationManagement.Screen = NationManagement.Screen.MILITARY
# Other windows open the recruiting tabs with this group, see open
const RECRUITMENT_GROUP: StringName = &"recruitment_window"

const MARGIN: float = 8.0
const MAX_SIZE := Vector2(1130, 720)
const LEFT_WIDTH: float = 400.0
const TAB_KEYS: Array[StringName] = [
	&"MILSCREEN_ARMIES", &"MILSCREEN_FLEETS", &"MILSCREEN_RECRUIT", &"MILSCREEN_BUILD_SHIPS",
]

# Text, key in the info, how it's written and the key of its explanation
const FIGURES: Array[Array] = [
	[&"MILSCREEN_WAR_EXHAUSTION", &"war_exhaustion", "%s", &"war_exhaustion_tooltip"],
	[&"MILSCREEN_RECRUIT_TIME", &"recruit_time", "%d%%", &"recruit_time_tooltip"],
	[&"MILSCREEN_SUPPLY_CONSUMPTION", &"supply_consumption", "%d%%", &"supply_consumption_tooltip"],
	[&"MILSCREEN_COMBAT_WIDTH", &"combat_width", "%d", &"combat_width_tooltip"],
	[&"MILSCREEN_LAND_ORGANISATION", &"land_organisation", "%d%%", &"land_organisation_tooltip"],
	[&"MILSCREEN_DIG_IN_CAP", &"dig_in_cap", "%d", &""],
	[&"MILSCREEN_NAVAL_ORGANISATION", &"naval_organisation", "%d%%", &"naval_organisation_tooltip"],
	[&"MILSCREEN_TACTICS", &"military_tactics", "%d%%", &""],
	[&"MILSCREEN_ORGANISATION_REGAIN", &"organisation_regain", "%d%%", &"organisation_regain_tooltip"],
	[&"MILSCREEN_EXPERIENCE", &"", "%s", &"unit_start_experience_tooltip"],
]

var _active: bool = false
var _tab: Tab = Tab.ARMIES

var _window: OrnatePanel
var _title_label: Label
# Next to the left and to the right sheet
var _left_popup: OrnatePopup
var _right_popup: OrnatePopup
var _leader_list: LeaderList
var _figure_labels: Array[Label]
var _tab_buttons: Array[Button]
var _pages: Array[Control]
var _mobilise_button: Button
var _mobilise_labels: Array[Label]


func _ready() -> void:
	# This covers the whole game view, so only the window itself may catch clicks
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_to_group(RECRUITMENT_GROUP)

	GameSingleton.gamestate_updated.connect(_update_info)
	Events.NationManagementScreens.update_active_nation_management_screen.connect(
		_on_update_active_nation_management_screen
	)
	resized.connect(_update_layout)

	_create_window()
	_update_info()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_TRANSLATION_CHANGED:
			_update_info()


## Opens the screen where regiments are raised or ships are built. Called through RECRUITMENT_GROUP.
func open(is_navy: bool) -> void:
	_tab = Tab.BUILD_SHIPS if is_navy else Tab.RECRUIT_BRIGADES
	Events.NationManagementScreens.open_nation_management_screen(_screen)
	_update_info()


func _on_update_active_nation_management_screen(active_screen: NationManagement.Screen) -> void:
	_active = active_screen == _screen
	_update_info()
	if _active:
		_update_layout()

# Setup


func _create_window() -> void:
	_window = OrnatePanel.new(OrnatePanel.Style.WINDOW, 14)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	OrnatePanel.apply_theme(_window)
	add_child(_window)
	# Controls grow by themselves when their contents need it, but never shrink back
	_window.minimum_size_changed.connect(_update_layout, CONNECT_DEFERRED)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 6)
	_window.add_child(rows)
	rows.add_child(_create_header())

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override(&"separation", 6)
	rows.add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = LEFT_WIDTH
	left.add_theme_constant_override(&"separation", 6)
	columns.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 6)
	columns.add_child(right)

	_left_popup = OrnatePopup.new(left)
	add_child(_left_popup)
	_right_popup = OrnatePopup.new(right)
	add_child(_right_popup)

	var leader_sheet := OrnatePanel.new(OrnatePanel.Style.PARCHMENT, 10)
	leader_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(leader_sheet)
	_leader_list = LeaderList.new(_left_popup)
	leader_sheet.add_child(_leader_list)
	left.add_child(_create_figures())

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override(&"separation", 6)
	right.add_child(tab_row)
	for tab: int in Tab.size():
		var button: Button = MilitaryParts.create_tab(_set_tab.bind(tab), 16)
		button.custom_minimum_size.y = 32
		tab_row.add_child(button)
		_tab_buttons.push_back(button)
	var sheet := OrnatePanel.new(OrnatePanel.Style.PARCHMENT, 11)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(sheet)
	for is_navy: bool in [false, true]:
		var groups := UnitGroupList.new(is_navy, _right_popup)
		groups.group_picked.connect(_show_group)
		_pages.push_back(groups)
	for is_navy: bool in [false, true]:
		_pages.push_back(RecruitmentPanel.new(is_navy, _right_popup))
	for page: Control in _pages:
		sheet.add_child(page)
	right.add_child(_create_mobilisation())


func _create_header() -> Control:
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	# As wide as the close button on the other side, to keep the title in the middle
	var space := Control.new()
	space.custom_minimum_size.x = 66
	header.add_child(space)
	var middle := CenterContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(middle)
	var plaque := OrnatePanel.new(OrnatePanel.Style.PLAQUE, 5)
	plaque.custom_minimum_size = Vector2(230, 38)
	middle.add_child(plaque)
	_title_label = MilitaryParts.create_bold_label("", 23)
	_title_label.add_theme_color_override(&"font_color", OrnatePanel.GOLD_LIGHT)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plaque.add_child(_title_label)
	var close_button: Button = MilitaryParts.create_button(
		"X", Events.NationManagementScreens.close_nation_management_screen.bind(_screen), 16
	)
	close_button.custom_minimum_size = Vector2(32, 32)
	header.add_child(close_button)
	var ornament_space := Control.new()
	ornament_space.custom_minimum_size.x = 34
	header.add_child(ornament_space)
	return header


func _create_figures() -> Control:
	var sheet := OrnatePanel.new(OrnatePanel.Style.PARCHMENT, 10)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 14)
	grid.add_theme_constant_override(&"v_separation", 0)
	sheet.add_child(grid)
	for figure: Array in FIGURES:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		grid.add_child(row)
		row.add_child(MilitaryParts.create_label("", OrnatePanel.INK, MilitaryParts.SMALL_TEXT_SIZE))
		var value: Label = MilitaryParts.create_bold_label("", MilitaryParts.SMALL_TEXT_SIZE)
		value.clip_text = false
		value.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		value.size_flags_horizontal = Control.SIZE_SHRINK_END
		row.add_child(value)
		_left_popup.watch(row)
		_figure_labels.push_back(value)
	return sheet


func _create_mobilisation() -> Control:
	var sheet := OrnatePanel.new(OrnatePanel.Style.PARCHMENT, 9)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 14)
	sheet.add_child(row)
	_mobilise_button = MilitaryParts.create_button("", _toggle_mobilisation, 15)
	_mobilise_button.custom_minimum_size.x = 130
	row.add_child(_mobilise_button)
	_right_popup.watch(_mobilise_button)
	for index: int in 2:
		var label: Label = MilitaryParts.create_label()
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		row.add_child(label)
		_mobilise_labels.push_back(label)
		_right_popup.watch(label)
	return sheet


# Below the country's flag and the date
func _update_layout() -> void:
	if not _window:
		return
	var top: float = ScreenLayout.get_top(self)
	_window.position = Vector2(MARGIN, top)
	_window.size = Vector2(minf(size.x - 2 * MARGIN, MAX_SIZE.x), minf(size.y - top - MARGIN, MAX_SIZE.y))

# Updates


func _update_info() -> void:
	if not _active or not _window:
		hide()
		return
	var info: Dictionary = MenuSingleton.get_military_menu_info()
	if info.is_empty():
		hide()
		return

	_title_label.text = tr(&"MILSCREEN_TITLE")
	_leader_list.update(info)
	_update_figures(info)

	var armies: Array[Dictionary] = info.get(&"armies", [] as Array[Dictionary])
	var fleets: Array[Dictionary] = info.get(&"navies", [] as Array[Dictionary])
	var brigades_on_the_way: Array = info.get(&"in_progress_brigades", [])
	var ships_on_the_way: Array = info.get(&"in_progress_ships", [])
	var counts: Array[int] = [armies.size(), fleets.size(), brigades_on_the_way.size(), ships_on_the_way.size()]
	for tab: int in _tab_buttons.size():
		var key: StringName = TAB_KEYS[tab]
		_tab_buttons[tab].text = tr(key)
		if tab < Tab.RECRUIT_BRIGADES or counts[tab] > 0:
			_tab_buttons[tab].text += " (%d)" % counts[tab]
		_tab_buttons[tab].disabled = tab == _tab
		_pages[tab].visible = tab == _tab

	match _tab:
		Tab.ARMIES:
			(_pages[_tab] as UnitGroupList).update(armies)
		Tab.FLEETS:
			(_pages[_tab] as UnitGroupList).update(fleets)
		_:
			(_pages[_tab] as RecruitmentPanel).update(info.get(&"is_disarmed", false))
	_update_mobilisation(info)
	show()


func _update_figures(info: Dictionary) -> void:
	for index: int in FIGURES.size():
		var figure: Array = FIGURES[index]
		var value: Variant = info.get(figure[1], 0)
		if figure[1] == &"":
			value = "%.1f / %.1f" % [
				info.get(&"land_unit_start_experience", 0.0), info.get(&"naval_unit_start_experience", 0.0),
			]
		elif figure[2] == "%d%%":
			value = roundi(value * 100)
		_figure_labels[index].text = figure[2] % value
		var row: Control = _figure_labels[index].get_parent()
		(row.get_child(0) as Label).text = tr(figure[0])
		var details: String = tr(StringName(figure[0] + "_DETAILS"))
		if figure[3]:
			var explanation: String = MilitaryParts.convert_details(info.get(figure[3], ""))
			if explanation:
				details += "\n\n" + explanation
		_left_popup.set_text(row, tr(figure[0]), details)


func _update_mobilisation(info: Dictionary) -> void:
	var is_mobilised: bool = info.get(&"is_mobilised", false)
	_mobilise_button.set_meta(&"is_mobilised", is_mobilised)
	_mobilise_button.text = tr(&"MILSCREEN_DEMOBILISE" if is_mobilised else &"MILSCREEN_MOBILISE")
	var details: String = tr(&"MILSCREEN_MOBILISE_DETAILS")
	var impact: String = MilitaryParts.convert_details(info.get(&"mobilisation_impact_tooltip", ""))
	if impact:
		details += "\n\n" + impact
	_right_popup.set_text(_mobilise_button, _mobilise_button.text, details)

	_mobilise_labels[0].text = tr(&"MILSCREEN_MOBILISATION_SIZE").format({ "count": info.get(&"mobilisation_size", 0) })
	_right_popup.set_text(
		_mobilise_labels[0], "", MilitaryParts.convert_details(info.get(&"mobilisation_size_tooltip", ""))
	)
	_mobilise_labels[1].text = tr(&"MILSCREEN_MOBILISATION_IMPACT").format({
		"impact": "%d%%" % roundi(info.get(&"mobilisation_economy_impact", 0.0) * 100),
	})
	_right_popup.set_text(
		_mobilise_labels[1], "", MilitaryParts.convert_details(info.get(&"mobilisation_economy_impact_tooltip", ""))
	)


func _set_tab(tab: Tab) -> void:
	_tab = tab
	_right_popup.close()
	_update_info()


func _toggle_mobilisation() -> void:
	PlayerSingleton.set_mobilise(not _mobilise_button.get_meta(&"is_mobilised", false))


func _show_group(group_id: int) -> void:
	Events.NationManagementScreens.close_nation_management_screen(_screen)
	get_tree().call_group(&"unit_control", &"show_group", group_id)
