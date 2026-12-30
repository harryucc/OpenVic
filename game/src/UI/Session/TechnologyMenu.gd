extends GUINode

## The research screen. Everything on it is our own, only the names and numbers of the technologies come from the loaded
## game files.

# Matches technology_state_t in TechnologyMenu.cpp
enum State {
	RESEARCHED, RESEARCHING, AVAILABLE, TOO_EARLY, NEEDS_PREVIOUS, UNCIVILISED,
}

enum InventionTab {
	POSSIBLE, DISCOVERED,
}

const TechnologyIcons = preload("res://src/UI/Session/TechnologyIcons.gd")

const FONT: FontFile = preload("res://assets/fonts/EBGaramond.ttf")

const _screen: NationManagement.Screen = NationManagement.Screen.TECHNOLOGY

const BUTTON_COLOUR := Color("5c2029")
const DARK_BUTTON_COLOUR := Color("2c0f15")
const FAINT_CREAM := Color("bfa987")

# Background, text and border of a technology
const STATE_COLOURS: Array[Color] = [
	Color("2f5238"), Color("24466b"), Color("5c2029"), Color("bda983"), Color("bda983"), Color("bda983"),
]
const STATE_TEXT_COLOURS: Array[Color] = [
	OrnatePanel.CREAM, OrnatePanel.CREAM, OrnatePanel.CREAM, Color("4a3820"), Color("4a3820"), Color("4a3820"),
]
const STATE_BORDER_COLOURS: Array[Color] = [
	Color("8fae7a"), Color("9dc0e6"), OrnatePanel.GOLD, Color("8c7548"), Color("8c7548"), Color("8c7548"),
]
const STATE_TEXTS: Array[StringName] = [
	&"TECHSCREEN_STATE_RESEARCHED", &"TECHSCREEN_STATE_RESEARCHING", &"TECHSCREEN_STATE_AVAILABLE",
	&"TECHSCREEN_STATE_TOO_EARLY", &"TECHSCREEN_STATE_NEEDS_PREVIOUS", &"TECHSCREEN_STATE_UNCIVILISED",
]

# Colour codes used in the text the simulation makes, anything else goes back to the normal colour
const TEXT_COLOUR_CODES: Dictionary = {
	"Y": "#7d4c08", "G": "#1f6529", "R": "#9c1c14", "B": "#1f4a86",
}

const MARGIN: float = 8.0
const MAX_WIDTH: float = 1400.0
const MAX_HEIGHT: float = 900.0
const DEFAULT_TOP: float = 110.0
const DETAIL_WIDTH: float = 320.0
# The country's flag covers this much of the top left corner
const FLAG_WIDTH: float = 112.0
const TECHNOLOGY_MIN_SIZE := Vector2(110, 40)

var _active: bool = false
var _folder_index: int = 0
var _selected_technology: String
var _invention_tab: InventionTab = InventionTab.POSSIBLE

var _tree: Array[Dictionary]
var _info: Dictionary
# Technology identifier - { name: String, year: int, folder: int, previous: String }
var _technologies: Dictionary

var _window: OrnatePanel
var _school_label: Label
var _points_label: Label
var _current_button: Button
var _current_progress_bar: ProgressBar
var _current_label: Label
var _folder_box: HBoxContainer
var _folder_buttons: Array[Button]
var _area_box: HBoxContainer
# Technology identifier - { button: Button, name: Label, year: Label }, only for the folder which is shown
var _technology_buttons: Dictionary
var _detail_title_label: Label
var _detail_state_label: Label
var _detail_text: RichTextLabel
var _research_button: Button
var _invention_tab_buttons: Array[Button]
var _invention_text: RichTextLabel


func _ready() -> void:
	# This covers the whole game view, so only the window itself may catch clicks
	mouse_filter = Control.MOUSE_FILTER_IGNORE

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
			# The names have to be fetched again
			_tree.clear()
			_update_info()


func _on_update_active_nation_management_screen(active_screen: NationManagement.Screen) -> void:
	_active = active_screen == _screen
	_update_info()
	if _active:
		_update_layout()

# Setup


func _create_window() -> void:
	_window = OrnatePanel.new(OrnatePanel.Style.WINDOW, 14)
	_window.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	var theme_with_font := Theme.new()
	theme_with_font.default_font = _get_font(500)
	_window.theme = theme_with_font
	add_child(_window)
	# Controls grow by themselves when their contents need it, but never shrink back
	_window.minimum_size_changed.connect(_update_layout, CONNECT_DEFERRED)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 6)
	_window.add_child(rows)

	rows.add_child(_create_header())

	_folder_box = HBoxContainer.new()
	_folder_box.add_theme_constant_override(&"separation", 6)
	rows.add_child(_folder_box)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override(&"separation", 6)
	rows.add_child(columns)

	var tree_scroll := ScrollContainer.new()
	tree_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(tree_scroll)

	_area_box = HBoxContainer.new()
	_area_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_area_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_area_box.add_theme_constant_override(&"separation", 6)
	tree_scroll.add_child(_area_box)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = DETAIL_WIDTH
	side.add_theme_constant_override(&"separation", 6)
	columns.add_child(side)
	side.add_child(_create_detail_panel())
	side.add_child(_create_invention_panel())


func _create_header() -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 16)

	# Equally wide sides keep the title in the middle
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left.add_theme_constant_override(&"separation", -2)
	var left_margin := MarginContainer.new()
	left_margin.add_theme_constant_override(&"margin_left", int(FLAG_WIDTH))
	left_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_margin.add_child(left)
	header.add_child(left_margin)
	_school_label = _create_label(15, OrnatePanel.CREAM)
	_school_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_school_label.clip_text = true
	_school_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	left.add_child(_school_label)
	_points_label = _create_label(14, FAINT_CREAM)
	_points_label.clip_text = true
	_points_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	left.add_child(_points_label)

	var plaque := OrnatePanel.new(OrnatePanel.Style.PLAQUE, 6)
	plaque.custom_minimum_size = Vector2(210, 42)
	header.add_child(plaque)
	var title_label: Label = _create_label(25, OrnatePanel.GOLD_LIGHT)
	title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS
	title_label.text = "TECHSCREEN_TITLE"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.add_theme_font_override(&"font", _get_font(700))
	plaque.add_child(title_label)

	var right := HBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 8)
	var right_margin := MarginContainer.new()
	right_margin.add_theme_constant_override(&"margin_right", 34) # for the ornament in the corner
	right_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_margin.add_child(right)
	header.add_child(right_margin)

	# The current research, clicking it shows it in the tree
	_current_button = Button.new()
	_current_button.custom_minimum_size.y = 42
	_current_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_current_button.focus_mode = Control.FOCUS_NONE
	_style_button(_current_button, DARK_BUTTON_COLOUR)
	_current_button.pressed.connect(_show_current_research)
	right.add_child(_current_button)
	_current_progress_bar = ProgressBar.new()
	_current_progress_bar.show_percentage = false
	_current_progress_bar.max_value = 1.0
	_current_progress_bar.step = 0.0
	_current_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_current_progress_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	_current_progress_bar.add_theme_stylebox_override(&"background", StyleBoxEmpty.new())
	_current_progress_bar.add_theme_stylebox_override(
		&"fill", _make_box(STATE_COLOURS[State.RESEARCHING], STATE_COLOURS[State.RESEARCHING], 0, 0)
	)
	_current_button.add_child(_current_progress_bar)
	_current_label = _create_label(14, OrnatePanel.CREAM)
	_current_label.add_theme_constant_override(&"line_spacing", -4)
	_current_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_current_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_current_label.clip_text = true
	_current_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_current_button.add_child(_current_label)

	var close_button := Button.new()
	close_button.text = "X"
	close_button.custom_minimum_size = Vector2(32, 32)
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.focus_mode = Control.FOCUS_NONE
	_style_button(close_button, BUTTON_COLOUR)
	close_button.pressed.connect(Events.NationManagementScreens.close_nation_management_screen.bind(_screen))
	right.add_child(close_button)

	return header


func _create_detail_panel() -> Control:
	var panel := OrnatePanel.new(OrnatePanel.Style.PARCHMENT, 11)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.6

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 4)
	panel.add_child(rows)

	_detail_title_label = _create_label(20, OrnatePanel.INK)
	_detail_title_label.add_theme_font_override(&"font", _get_font(700))
	_detail_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Wrapped text without a width asks for one letter a line, which made the window far taller than the screen
	_detail_title_label.custom_minimum_size.x = DETAIL_WIDTH - 40
	rows.add_child(_detail_title_label)
	_detail_state_label = _create_label(14, OrnatePanel.FAINT_INK)
	_detail_state_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_state_label.custom_minimum_size.x = DETAIL_WIDTH - 40
	rows.add_child(_detail_state_label)

	_detail_text = _create_text()
	rows.add_child(_detail_text)

	_research_button = Button.new()
	_research_button.custom_minimum_size.y = 34
	_research_button.focus_mode = Control.FOCUS_NONE
	_research_button.clip_text = true
	_research_button.add_theme_font_size_override(&"font_size", 16)
	_style_button(_research_button, BUTTON_COLOUR)
	_research_button.pressed.connect(_start_selected_research)
	rows.add_child(_research_button)
	return panel


func _create_invention_panel() -> Control:
	var panel := OrnatePanel.new(OrnatePanel.Style.PARCHMENT, 11)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 4)
	panel.add_child(rows)

	var tabs := HBoxContainer.new()
	rows.add_child(tabs)
	for tab: int in InventionTab.size():
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		button.add_theme_font_size_override(&"font_size", 14)
		button.pressed.connect(_set_invention_tab.bind(tab))
		tabs.add_child(button)
		_invention_tab_buttons.push_back(button)

	_invention_text = _create_text()
	rows.add_child(_invention_text)
	return panel


static func _get_font(weight: int) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = FONT
	font.variation_opentype = { TextServerManager.get_primary_interface().name_to_tag("weight"): weight }
	return font


static func _create_label(font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", colour)
	return label


static func _create_text() -> RichTextLabel:
	var text := RichTextLabel.new()
	text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.bbcode_enabled = true
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override(&"normal_font_size", 14)
	text.add_theme_color_override(&"default_color", OrnatePanel.INK)
	return text


static func _make_box(colour: Color, border_colour: Color, margin: float, border: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.border_color = border_colour
	box.set_border_width_all(border)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(margin)
	return box


static func _style_button(button: Button, colour: Color, border_colour: Color = OrnatePanel.GOLD, border: int = 1) -> void:
	button.add_theme_stylebox_override(&"normal", _make_box(colour, border_colour, 6, border))
	button.add_theme_stylebox_override(&"hover", _make_box(colour.lightened(0.12), border_colour, 6, border))
	button.add_theme_stylebox_override(&"pressed", _make_box(colour.darkened(0.15), border_colour, 6, border))
	button.add_theme_stylebox_override(&"disabled", _make_box(DARK_BUTTON_COLOUR, OrnatePanel.GOLD_DARK, 6, border))
	for colour_name: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
		button.add_theme_color_override(colour_name, OrnatePanel.CREAM)
	button.add_theme_color_override(&"font_disabled_color", FAINT_CREAM)


# Fills the space below the top bar, where the other screens are too
func _update_layout() -> void:
	if not _window:
		return
	var top: float = DEFAULT_TOP
	var other_window: Control = get_node_or_null(^"../DiplomacyMenu/country_diplomacy/main_bg") as Control
	if other_window:
		var other_top: float = other_window.global_position.y - global_position.y
		if other_top > 40.0 and other_top < 200.0:
			top = other_top
	_window.position = Vector2(MARGIN, top)
	_window.size = Vector2(
		minf(size.x - 2 * MARGIN, MAX_WIDTH), minf(size.y - top - MARGIN, MAX_HEIGHT)
	)

# Updates


func _update_info() -> void:
	if not _active or not _window:
		hide()
		return

	_info = MenuSingleton.get_technology_menu_info()
	if _info.is_empty():
		hide()
		return
	if _tree.is_empty():
		_load_tree()

	_update_header()
	_update_folder_buttons()
	_update_technology_buttons()
	_update_details()
	_update_inventions()
	show()


func _load_tree() -> void:
	_tree = MenuSingleton.get_technology_menu_tree()
	_technologies.clear()
	for folder_index: int in _tree.size():
		for area: Dictionary in _tree[folder_index][&"areas"]:
			var previous: String = ""
			for technology: Dictionary in area[&"technologies"]:
				_technologies[technology[&"identifier"]] = {
					&"name": technology[&"name"],
					&"year": technology[&"year"],
					&"folder": folder_index,
					&"previous": previous,
				}
				previous = technology[&"name"]
	_folder_index = clampi(_folder_index, 0, maxi(_tree.size() - 1, 0))

	for button: Button in _folder_buttons:
		button.queue_free()
	_folder_buttons.clear()
	for folder_index: int in _tree.size():
		var button := Button.new()
		button.custom_minimum_size.y = 34
		button.add_theme_font_size_override(&"font_size", 17)
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		button.icon = TechnologyIcons.create_folder_icon(_tree[folder_index][&"identifier"], 22)
		button.pressed.connect(_set_folder.bind(folder_index))
		_folder_box.add_child(button)
		_folder_buttons.push_back(button)

	_create_technology_buttons()

	# Start with something useful in the details
	if not _technologies.has(_selected_technology):
		_selected_technology = ""
		if _info.has(&"current"):
			_show_current_research()


func _create_technology_buttons() -> void:
	for area_column: Node in _area_box.get_children():
		_area_box.remove_child(area_column)
		area_column.queue_free()
	_technology_buttons.clear()
	if _tree.is_empty():
		return

	for area: Dictionary in _tree[_folder_index][&"areas"]:
		var panel := OrnatePanel.new(OrnatePanel.Style.PARCHMENT, 11)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_area_box.add_child(panel)
		var column := VBoxContainer.new()
		column.add_theme_constant_override(&"separation", 0)
		panel.add_child(column)

		var title_label: Label = _create_label(16, OrnatePanel.INK)
		title_label.add_theme_font_override(&"font", _get_font(700))
		title_label.text = area[&"name"]
		title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_label.clip_text = true
		column.add_child(title_label)

		for technology: Dictionary in area[&"technologies"]:
			if column.get_child_count() > 1:
				var connection := ColorRect.new()
				connection.color = OrnatePanel.GOLD_DARK
				connection.custom_minimum_size = Vector2(2, 5)
				connection.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				connection.mouse_filter = Control.MOUSE_FILTER_IGNORE
				column.add_child(connection)
			column.add_child(_create_technology_button(technology))


func _create_technology_button(technology: Dictionary) -> Button:
	var button := Button.new()
	button.custom_minimum_size = TECHNOLOGY_MIN_SIZE
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.gui_input.connect(_on_technology_gui_input.bind(technology[&"identifier"]))

	# A button with wrapped text of its own asks for far too much height, so the text is in labels which only fill it
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override(&"separation", -3)
	rows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	button.add_child(rows)
	var name_label: Label = _create_label(15, OrnatePanel.CREAM)
	name_label.text = technology[&"name"]
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.max_lines_visible = 2
	name_label.add_theme_constant_override(&"line_spacing", -5)
	rows.add_child(name_label)
	var year_label: Label = _create_label(13, OrnatePanel.CREAM)
	year_label.text = str(technology[&"year"])
	year_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(year_label)

	_technology_buttons[technology[&"identifier"]] = { &"button": button, &"name": name_label, &"year": year_label }
	return button


func _update_header() -> void:
	_school_label.text = tr(&"TECHSCREEN_SCHOOL").format({ "school": _info.get(&"school", "-") })
	_school_label.tooltip_text = _remove_colour_codes(_info.get(&"school_effects", ""))
	_points_label.text = tr(&"TECHSCREEN_POINTS").format(
		{ "daily": "%.2f" % _info[&"daily_points"], "stored": "%.0f" % _info[&"stored_points"] }
	)

	var current: String = _info.get(&"current", "")
	_current_button.disabled = current.is_empty()
	if current.is_empty():
		_current_progress_bar.value = 0.0
		_current_label.text = tr(&"TECHSCREEN_NO_RESEARCH")
	else:
		_current_progress_bar.value = _info[&"invested"] / maxf(_info[&"cost"], 1.0)
		_current_label.text = "%s\n%s" % [
			_get_technology_name(current),
			tr(&"TECHSCREEN_PROGRESS").format({
				"invested": "%.0f" % _info[&"invested"],
				"cost": "%.0f" % _info[&"cost"],
				"date": _info[&"completion_date"],
			}),
		]


func _update_folder_buttons() -> void:
	var researched_counts: PackedInt32Array
	var total_counts: PackedInt32Array
	researched_counts.resize(_tree.size())
	total_counts.resize(_tree.size())
	for technology: String in _technologies:
		var folder_index: int = _technologies[technology][&"folder"]
		total_counts[folder_index] += 1
		if _get_state(technology) == State.RESEARCHED:
			researched_counts[folder_index] += 1

	for folder_index: int in _folder_buttons.size():
		var button: Button = _folder_buttons[folder_index]
		button.text = "%s  %d/%d" % [
			_tree[folder_index][&"name"], researched_counts[folder_index], total_counts[folder_index],
		]
		_style_tab(button, folder_index == _folder_index)


func _update_technology_buttons() -> void:
	for technology: String in _technology_buttons:
		var button: Button = _technology_buttons[technology][&"button"]
		var state: State = _get_state(technology)
		var is_selected: bool = technology == _selected_technology
		# Creating style boxes every day would be a waste
		var look: Array = [state, is_selected]
		if button.get_meta(&"look", []) != look:
			button.set_meta(&"look", look)
			_style_button(
				button, STATE_COLOURS[state], OrnatePanel.GOLD_LIGHT if is_selected else STATE_BORDER_COLOURS[state],
				3 if is_selected else 1
			)
			for label_name: StringName in [&"name", &"year"]:
				var colour: Color = STATE_TEXT_COLOURS[state]
				_technology_buttons[technology][label_name].add_theme_color_override(
					&"font_color", colour if label_name == &"name" else Color(colour, 0.8)
				)
			button.tooltip_text = _get_state_text(technology)


func _update_details() -> void:
	var is_empty: bool = _selected_technology.is_empty()
	_research_button.visible = not is_empty
	if is_empty:
		_detail_title_label.text = tr(&"TECHSCREEN_NOTHING_SELECTED")
		_detail_state_label.text = tr(&"TECHSCREEN_NOTHING_SELECTED_DETAIL")
		_set_text(_detail_text, "")
		return

	var details: Dictionary = MenuSingleton.get_technology_menu_technology_info(_selected_technology)
	if details.is_empty():
		return
	var state: State = _get_state(_selected_technology)
	_detail_title_label.text = _get_technology_name(_selected_technology)
	_detail_state_label.text = _get_state_text(_selected_technology)

	var lines: PackedStringArray
	if state != State.RESEARCHED:
		lines.push_back(_make_cost_line(details))
	lines.append_array(_make_effect_lines(details))
	var inventions: Array = details[&"inventions"]
	if not inventions.is_empty():
		lines.push_back("")
		lines.push_back(_make_heading(tr(&"TECHSCREEN_INVENTIONS")))
		for invention: Dictionary in inventions:
			lines.push_back(_make_invention_text(invention))
	_set_text(_detail_text, "\n".join(lines))

	_research_button.disabled = state != State.AVAILABLE
	var invested: float = _info.get(&"invested", 0.0)
	if state == State.AVAILABLE and invested >= 1.0:
		_research_button.text = tr(&"TECHSCREEN_SWITCH").format({ "points": "%.0f" % invested })
	else:
		_research_button.text = tr(&"TECHSCREEN_START") if state == State.AVAILABLE else tr(STATE_TEXTS[state]).format(
			_get_state_values(_selected_technology)
		)


func _make_cost_line(details: Dictionary) -> String:
	var cost_line: String = tr(&"TECHSCREEN_COST").format({ "cost": "%.0f" % details[&"cost"] })
	if absf(details[&"cost"] - details[&"base_cost"]) >= 1.0:
		cost_line += " " + tr(&"TECHSCREEN_BASE_COST").format({ "cost": "%.0f" % details[&"base_cost"] })
	if details.has(&"days"):
		cost_line += "\n" + tr(&"TECHSCREEN_DAYS").format({ "days": details[&"days"] })
	return _escape(cost_line)


# What a technology or an invention gives
func _make_effect_lines(source: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray
	if not source[&"effects"].is_empty():
		lines.push_back(_convert_colour_codes(source[&"effects"]))
	for unlock_key: StringName in [&"units", &"buildings"]:
		if not source[unlock_key].is_empty():
			lines.push_back(_escape(tr(&"TECHSCREEN_UNLOCKS").format({ "names": ", ".join(source[unlock_key]) })))
	if source.get(&"unlocks_gas_attack", false):
		lines.push_back(_escape(tr(&"TECHSCREEN_GAS_ATTACK")))
	if source.get(&"unlocks_gas_defence", false):
		lines.push_back(_escape(tr(&"TECHSCREEN_GAS_DEFENCE")))
	return lines


func _make_invention_text(invention: Dictionary) -> String:
	var status: String
	if invention[&"is_discovered"]:
		status = "[color=#1f6529]%s[/color]" % _escape(tr(&"TECHSCREEN_DISCOVERED"))
	else:
		status = "[color=%s]%s[/color]" % [
			"#7d4c08" if invention[&"is_possible"] else "#6b5638",
			_escape(tr(&"TECHSCREEN_CHANCE").format({ "chance": String.num(invention[&"chance"], 1) })),
		]
	return "%s  %s%s" % [_escape(invention[&"name"]), status, _make_indented(_make_effect_lines(invention))]


static func _make_indented(lines: PackedStringArray) -> String:
	return "[indent]%s[/indent]" % "\n".join(lines) if not lines.is_empty() else ""


static func _make_heading(text: String) -> String:
	return "[color=#7d4c08]%s[/color]" % _escape(text)


func _update_inventions() -> void:
	var possible: Array = _info[&"possible_inventions"]
	var discoveries: Array = _info[&"discoveries"]
	_invention_tab_buttons[InventionTab.POSSIBLE].text = "%s (%d)" % [tr(&"TECHSCREEN_TAB_POSSIBLE"), possible.size()]
	_invention_tab_buttons[InventionTab.DISCOVERED].text = "%s (%d)" % [
		tr(&"TECHSCREEN_TAB_DISCOVERED"), discoveries.size(),
	]
	for tab: int in InventionTab.size():
		_style_tab(_invention_tab_buttons[tab], tab == _invention_tab)

	var is_possible_tab: bool = _invention_tab == InventionTab.POSSIBLE
	var lines: PackedStringArray
	for invention: Dictionary in possible if is_possible_tab else discoveries:
		var detail: String = (
			tr(&"TECHSCREEN_CHANCE").format({ "chance": String.num(invention[&"chance"], 1) })
			if is_possible_tab else str(invention[&"date"])
		)
		var effects: String = invention[&"effects"]
		lines.push_back("%s  [color=#7d4c08]%s[/color]%s" % [
			_escape(invention[&"name"]), _escape(detail),
			"[indent]%s[/indent]" % _convert_colour_codes(effects) if not effects.is_empty() else "",
		])
	if lines.is_empty():
		lines.push_back(_escape(
			tr(&"TECHSCREEN_NO_POSSIBLE_INVENTIONS" if is_possible_tab else &"TECHSCREEN_NO_DISCOVERIES")
		))
	_set_text(_invention_text, "\n".join(lines))


static func _style_tab(button: Button, is_selected: bool) -> void:
	if button.get_meta(&"is_selected", not is_selected) != is_selected:
		button.set_meta(&"is_selected", is_selected)
		_style_button(
			button, BUTTON_COLOUR.lightened(0.1) if is_selected else DARK_BUTTON_COLOUR,
			OrnatePanel.GOLD_LIGHT if is_selected else OrnatePanel.GOLD_DARK
		)


# Setting the same text again would scroll back to the start every day
static func _set_text(label: RichTextLabel, text: String) -> void:
	if label.text != text:
		label.text = text


func _get_state(technology: String) -> State:
	return _info[&"states"].get(technology, State.NEEDS_PREVIOUS)


func _get_state_text(technology: String) -> String:
	return "%s - %s" % [
		_technologies[technology][&"year"], tr(STATE_TEXTS[_get_state(technology)]).format(_get_state_values(technology)),
	]


func _get_state_values(technology: String) -> Dictionary:
	return { "year": _technologies[technology][&"year"], "previous": _technologies[technology][&"previous"] }


func _get_technology_name(technology: String) -> String:
	return _technologies[technology][&"name"] if _technologies.has(technology) else technology


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


# Turns the colour codes in the simulation's texts, such as "§G+5%§!", into the ones RichTextLabel uses
static func _convert_colour_codes(text: String) -> String:
	var parts: PackedStringArray = text.split(GUILabel.get_colour_marker())
	var result: String = _escape(parts[0])
	for index: int in range(1, parts.size()):
		var part: String = parts[index]
		var colour: String = TEXT_COLOUR_CODES.get(part.left(1), "")
		if colour.is_empty():
			result += _escape(part.substr(1))
		else:
			result += "[color=%s]%s[/color]" % [colour, _escape(part.substr(1))]
	return result


static func _remove_colour_codes(text: String) -> String:
	var parts: PackedStringArray = text.split(GUILabel.get_colour_marker())
	var result: String = parts[0]
	for index: int in range(1, parts.size()):
		result += parts[index].substr(1)
	return result

# Actions


func _set_folder(folder_index: int) -> void:
	if folder_index == _folder_index:
		return
	_folder_index = folder_index
	_create_technology_buttons()
	_update_folder_buttons()
	_update_technology_buttons()


func _set_invention_tab(tab: InventionTab) -> void:
	_invention_tab = tab
	_update_inventions()


func _select_technology(technology: String) -> void:
	_selected_technology = technology
	_update_technology_buttons()
	_update_details()


func _show_current_research() -> void:
	var current: String = _info.get(&"current", "")
	if not _technologies.has(current):
		return
	_set_folder(_technologies[current][&"folder"])
	_select_technology(current)


func _on_technology_gui_input(event: InputEvent, technology: String) -> void:
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if not mouse_event or not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	_select_technology(technology)
	# Double click is a shortcut, but never one that throws away points
	if mouse_event.double_click and _info.get(&"invested", 0.0) < 1.0:
		_start_selected_research()


func _start_selected_research() -> void:
	if not _selected_technology.is_empty() and _get_state(_selected_technology) == State.AVAILABLE:
		PlayerSingleton.start_research(_selected_technology)
