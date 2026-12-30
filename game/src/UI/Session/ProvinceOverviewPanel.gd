extends GUINode

## The window about the selected province. Your own provinces show everything that can be built there, those of other
## countries show less about the economy and lead to the diplomacy screen. Whatever is in it explains itself in a popup.
## Everything is drawn by us, only names and numbers come from the loaded game files.

# Matches colony_status_t
enum ColonyStatus {
	STATE, PROTECTORATE, COLONY,
}

# Matches BuildingInstance::ExpansionState
enum ExpansionState {
	CANNOT_EXPAND, CAN_EXPAND, PREPARING, EXPANDING,
}

const ProvinceIcons = preload("res://src/UI/Session/ProvinceIcons.gd")
const ProvinceLandscape = preload("res://src/UI/Session/ProvinceLandscape.gd")

const CONTENT_WIDTH: float = 360.0
const MARGIN: float = 6.0
const FOREIGN_LANDSCAPE_HEIGHT: float = 104.0
const OWN_LANDSCAPE_HEIGHT: float = 62.0
const ICON_SIZE: float = 20.0
const FLAG_SIZE := Vector2(24, 15)
const MAX_FLAGS: int = 6
# Matches State::MAX_FACTORY_COUNT
const MAX_FACTORY_COUNT: int = 8

const GOOD_COLOUR := Color("1f6529")
const BAD_COLOUR := Color("9c1c14")

# Score and rank of a country, and the texts and icon for it
const SCORES: Array[Array] = [
	[&"prestige", &"prestige_rank", &"PROVWIN_PRESTIGE", &"prestige"],
	[&"industrial_power", &"industrial_rank", &"PROVWIN_INDUSTRY", &"industry"],
	[&"military_power", &"military_rank", &"PROVWIN_MILITARY", &"military"],
	[&"total_score", &"total_rank", &"PROVWIN_TOTAL", &""],
]
# Who the owner is tied to
const RELATIONS: Array[Array] = [
	[&"sphere", &"PROVWIN_SPHERE"], [&"overlords", &"PROVWIN_SATELLITE"], [&"allies", &"PROVWIN_ALLIES"],
	[&"enemies", &"PROVWIN_ENEMIES"],
]


# An icon with a number
class Figure:
	extends HBoxContainer

	var icon := TextureRect.new()
	var label := Label.new()

	func _init(icon_name: StringName, colour: Color, font_size: int = 14) -> void:
		add_theme_constant_override(&"separation", 3)
		mouse_filter = Control.MOUSE_FILTER_PASS
		icon.custom_minimum_size = Vector2.ONE * ICON_SIZE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override(&"font_size", font_size)
		label.add_theme_color_override(&"font_color", colour)
		add_child(label)
		set_icon(icon_name)

	func set_icon(icon_name: StringName) -> void:
		icon.texture = ProvinceIcons.get_icon(icon_name)


# One building with its level and what can be done with it
class BuildingRow:
	extends HBoxContainer

	var figure: Figure
	var level_label := Label.new()
	var expand_button := Button.new()
	var progress_bar := ProgressBar.new()
	var progress_label := Label.new()


# The country's flag in a thin frame
class Flag:
	extends Control

	var texture: Texture2D:
		set(value):
			if texture != value:
				texture = value
				queue_redraw()

	func _init(flag_size: Vector2) -> void:
		custom_minimum_size = flag_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		resized.connect(queue_redraw)

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		draw_rect(area, OrnatePanel.OUTLINE)
		if size.y > 24.0:
			draw_rect(area.grow(-1), OrnatePanel.GOLD_LIGHT)
			draw_rect(area.grow(-2), OrnatePanel.GOLD_DARK)
			area = area.grow(-2)
		if texture:
			draw_texture_rect(texture, area.grow(-1), false)


var _province_number: int = 0
var _is_own: bool = false
var _owner_identifier: String
# Flag position in the flag sheet - AtlasTexture
var _flag_textures: Dictionary

var _window: OrnatePanel
var _popup: OrnatePopup

# Header
var _province_name_label: Label
var _state_name_label: Label
var _focus_figure: Figure
var _administration_figure: Figure
var _landowner_figure: Figure
var _landscape: ProvinceLandscape
var _thermometer: Control
var _life_rating: int = 0
var _controller_flag: Flag
var _status_chip: Label
var _occupation_chip: Label

# Statistics
var _economy_row: Control
var _good_figure: Figure
var _income_figure: Figure
var _workers_figure: Figure
var _population_figure: Figure
var _foreign_good_figure: Figure
var _growth_figure: Figure
var _migration_figure: Figure
# Workforce, ideology and culture
var _pie_charts: Array[OrnatePieChart]
var _population_button: Button
var _crime_row: Control
var _crime_figure: Figure
var _crime_fighting_figure: Figure
var _militancy_figure: Figure
var _literacy_figure: Figure
var _supply_figure: Figure
var _cores_label: Label
var _core_flags: HBoxContainer
var _foreign_buildings: HBoxContainer
var _foreign_building_figures: Array[Figure]
var _foreign_factories_figure: Figure

# Your own province
var _building_panel: Control
var _building_rows: Array[BuildingRow]
var _factory_button: Button
var _factory_label: Label
var _military_panel: Control
var _army_figure: Figure
var _navy_figure: Figure
var _army_button: Button
var _navy_button: Button

# Its owner
var _country_panel: Control
var _country_flag: Flag
var _relation_figure: Figure
var _country_name_label: Label
var _status_label: Label
var _government_label: Label
var _party_label: Label
# In the order of SCORES: the row, its score and its rank
var _score_rows: Array[Control]
var _score_labels: Array[Label]
var _rank_labels: Array[Label]
# In the order of RELATIONS
var _relation_grid: GridContainer
var _relation_rows: Array[HBoxContainer]
var _relation_flags: Array[HBoxContainer]
var _diplomacy_row: Control


func _ready() -> void:
	# This covers the whole game view, so only the window itself may catch clicks
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_create_window()

	PlayerSingleton.province_selected.connect(_on_province_selected)
	GameSingleton.gamestate_updated.connect(_update_info)
	resized.connect(_update_layout)

	_update_info()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_TRANSLATION_CHANGED:
			if _window:
				_update_info()

# Setup


func _create_window() -> void:
	_window = OrnatePanel.new(OrnatePanel.Style.WINDOW, 10)
	_window.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	OrnatePanel.apply_theme(_window)
	add_child(_window)
	_popup = OrnatePopup.new(_window)
	add_child(_popup)
	# Controls grow by themselves when their contents need it, but never shrink back
	_window.minimum_size_changed.connect(_update_layout, CONNECT_DEFERRED)

	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = CONTENT_WIDTH
	rows.add_theme_constant_override(&"separation", 4)
	_window.add_child(rows)
	rows.add_child(_create_header())
	rows.add_child(_create_landscape())
	rows.add_child(_create_statistics_panel())
	_building_panel = _create_building_panel()
	rows.add_child(_building_panel)
	_military_panel = _create_military_panel()
	rows.add_child(_military_panel)
	_country_panel = _create_country_panel()
	rows.add_child(_country_panel)


func _create_header() -> Control:
	# Leaves the corners to the ornaments
	var margins := MarginContainer.new()
	margins.add_theme_constant_override(&"margin_left", 34)
	margins.add_theme_constant_override(&"margin_right", 34)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", -2)
	margins.add_child(rows)

	var title_row := HBoxContainer.new()
	rows.add_child(title_row)
	_province_name_label = _create_label(21, OrnatePanel.GOLD_LIGHT, true)
	_expand_and_clip(_province_name_label)
	title_row.add_child(_province_name_label)
	var close_button := Button.new()
	close_button.text = "X"
	close_button.custom_minimum_size = Vector2(24, 24)
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.focus_mode = Control.FOCUS_NONE
	OrnatePanel.style_button(close_button, OrnatePanel.BUTTON_COLOUR, OrnatePanel.GOLD, 1, 2)
	close_button.pressed.connect(_close)
	title_row.add_child(close_button)

	var state_row := HBoxContainer.new()
	state_row.add_theme_constant_override(&"separation", 8)
	rows.add_child(state_row)
	_state_name_label = _create_label(15, OrnatePanel.CREAM)
	_state_name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_expand_and_clip(_state_name_label)
	state_row.add_child(_state_name_label)
	_popup.watch(_state_name_label)
	_focus_figure = _add_figure(state_row, &"focus", OrnatePanel.CREAM)
	_focus_figure.label.hide()
	_focus_figure.modulate = Color(1.0, 1.0, 1.0, 0.45)
	_administration_figure = _add_figure(state_row, &"administration", OrnatePanel.CREAM)
	_landowner_figure = _add_figure(state_row, &"landowner", OrnatePanel.CREAM)
	return margins


func _create_landscape() -> Control:
	_landscape = ProvinceLandscape.new()
	_landscape.mouse_filter = Control.MOUSE_FILTER_PASS
	_popup.watch(_landscape)

	_thermometer = Control.new()
	_thermometer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_thermometer.offset_left = 9
	_thermometer.offset_right = 85
	_thermometer.offset_top = -23
	_thermometer.offset_bottom = -9
	_thermometer.draw.connect(_draw_thermometer)
	_landscape.add_child(_thermometer)
	_popup.watch(_thermometer)

	_controller_flag = Flag.new(Vector2(40, 26))
	_controller_flag.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_controller_flag.offset_left = -49
	_controller_flag.offset_right = -9
	_controller_flag.offset_top = -35
	_controller_flag.offset_bottom = -9
	_landscape.add_child(_controller_flag)
	_popup.watch(_controller_flag)

	var chips := HBoxContainer.new()
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips.position = Vector2(9, 9)
	_landscape.add_child(chips)
	_status_chip = _create_chip(chips, OrnatePanel.DARK_BUTTON_COLOUR)
	_occupation_chip = _create_chip(chips, OrnatePanel.BUTTON_COLOUR)
	return _landscape


func _create_statistics_panel() -> Control:
	var panel := _create_parchment(8)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 3)
	panel.add_child(rows)

	_economy_row = _create_figure_row(rows)
	_good_figure = _add_figure(_economy_row, &"crate", OrnatePanel.INK, true)
	_income_figure = _add_figure(_economy_row, &"money", OrnatePanel.INK, true)
	_workers_figure = _add_figure(_economy_row, &"workers", OrnatePanel.INK, true)

	var people_row := HBoxContainer.new()
	people_row.add_theme_constant_override(&"separation", 6)
	rows.add_child(people_row)
	var people := VBoxContainer.new()
	people.custom_minimum_size.x = 88
	people.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	people.add_theme_constant_override(&"separation", 2)
	people_row.add_child(people)
	_population_figure = _add_figure(people, &"people", OrnatePanel.INK)
	_foreign_good_figure = _add_figure(people, &"crate", OrnatePanel.INK)
	_growth_figure = _add_figure(people, &"growth", OrnatePanel.INK)
	_migration_figure = _add_figure(people, &"migration", OrnatePanel.INK)
	for title: StringName in [&"PROVWIN_WORKFORCE", &"PROVWIN_IDEOLOGY", &"PROVWIN_CULTURE"]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override(&"separation", -1)
		people_row.add_child(column)
		var title_label: Label = _create_label(13, OrnatePanel.INK, true)
		title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS
		title_label.text = title
		title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(title_label)
		var pie_chart := OrnatePieChart.new(56)
		pie_chart.hovered_slice_changed.connect(_update_pie_chart_popup.bind(pie_chart, title))
		column.add_child(pie_chart)
		_popup.watch(pie_chart)
		_pie_charts.push_back(pie_chart)
	_population_button = Button.new()
	_population_button.icon = ProvinceIcons.get_icon(&"people")
	_population_button.expand_icon = true
	_population_button.custom_minimum_size = Vector2(26, 38)
	_population_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_population_button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_setup_button(_population_button, _open_population, 1)
	people_row.add_child(_population_button)

	_crime_row = _create_figure_row(rows)
	_crime_figure = _add_figure(_crime_row, &"crime", OrnatePanel.INK, true)
	_expand_and_clip(_crime_figure.label)
	_crime_fighting_figure = _add_figure(_crime_row, &"police", OrnatePanel.INK)
	_militancy_figure = _add_figure(_crime_row, &"militancy", OrnatePanel.INK)
	_literacy_figure = _add_figure(_crime_row, &"literacy", OrnatePanel.INK)

	var land_row: HBoxContainer = _create_figure_row(rows)
	_supply_figure = _add_figure(land_row, &"supply", OrnatePanel.INK)
	var cores := HBoxContainer.new()
	cores.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cores.mouse_filter = Control.MOUSE_FILTER_PASS
	land_row.add_child(cores)
	_popup.watch(cores)
	_cores_label = _create_label(14, OrnatePanel.INK, true)
	cores.add_child(_cores_label)
	_core_flags = _create_flag_box(cores)

	_foreign_buildings = _create_figure_row(rows)
	for index: int in MenuSingleton.get_province_building_count():
		_foreign_building_figures.push_back(_add_figure(
			_foreign_buildings, _get_building_icon_name(MenuSingleton.get_province_building_identifier(index)),
			OrnatePanel.INK, true
		))
	_foreign_factories_figure = _add_figure(_foreign_buildings, &"industry", OrnatePanel.INK, true)
	return panel


func _create_building_panel() -> Control:
	var panel := _create_parchment(7)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 6)
	panel.add_child(columns)

	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override(&"separation", 2)
	columns.add_child(rows)
	for index: int in MenuSingleton.get_province_building_count():
		var row: BuildingRow = _create_building_row(index)
		rows.add_child(row)
		_building_rows.push_back(row)

	_factory_button = Button.new()
	_factory_button.custom_minimum_size = Vector2(64, 0)
	_setup_button(_factory_button, _open_production, 3)
	columns.add_child(_factory_button)
	var factory_column := VBoxContainer.new()
	factory_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	factory_column.alignment = BoxContainer.ALIGNMENT_CENTER
	factory_column.add_theme_constant_override(&"separation", 0)
	factory_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_factory_button.add_child(factory_column)
	var factory_icon: TextureRect = Figure.new(&"industry", OrnatePanel.CREAM).icon.duplicate()
	factory_icon.custom_minimum_size = Vector2.ONE * 38
	factory_column.add_child(factory_icon)
	_factory_label = _create_label(13, OrnatePanel.CREAM)
	_factory_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	factory_column.add_child(_factory_label)
	return panel


func _create_building_row(index: int) -> BuildingRow:
	var identifier: String = MenuSingleton.get_province_building_identifier(index)
	var row := BuildingRow.new()
	row.add_theme_constant_override(&"separation", 4)
	row.figure = _add_figure(row, _get_building_icon_name(identifier), OrnatePanel.INK, true)
	row.figure.icon.custom_minimum_size = Vector2.ONE * 25
	row.figure.add_theme_constant_override(&"separation", 9)
	row.figure.label.add_theme_font_size_override(&"font_size", 15)
	_expand_and_clip(row.figure.label)
	# The level is on the icon, like a number on a chess piece
	row.level_label = _create_label(13, OrnatePanel.CREAM, true)
	row.level_label.add_theme_color_override(&"font_outline_color", OrnatePanel.OUTLINE)
	row.level_label.add_theme_constant_override(&"outline_size", 5)
	row.level_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.level_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	row.level_label.offset_right = 3
	row.level_label.offset_bottom = 5
	row.figure.icon.add_child(row.level_label)

	row.expand_button.custom_minimum_size = Vector2(108, 23)
	row.expand_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_setup_button(row.expand_button, func() -> void: PlayerSingleton.expand_selected_province_building(index), 2)
	row.add_child(row.expand_button)

	row.progress_bar.custom_minimum_size = Vector2(108, 23)
	row.progress_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.progress_bar.max_value = 1.0
	row.progress_bar.step = 0.0
	row.progress_bar.show_percentage = false
	row.progress_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	row.progress_bar.add_theme_stylebox_override(
		&"background", OrnatePanel.make_box(OrnatePanel.DARK_BUTTON_COLOUR, OrnatePanel.GOLD_DARK, 0, 1)
	)
	row.progress_bar.add_theme_stylebox_override(&"fill", OrnatePanel.make_box(Color("2f5238"), Color("8fae7a"), 0, 1))
	row.add_child(row.progress_bar)
	_popup.watch(row.progress_bar)
	row.progress_label = _create_label(13, OrnatePanel.CREAM)
	row.progress_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.progress_bar.add_child(row.progress_label)
	return row


func _create_military_panel() -> Control:
	var panel := _create_parchment(6)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	panel.add_child(row)
	_add_rally_figures(row)
	_army_figure = _add_figure(row, &"military", OrnatePanel.INK)
	_army_button = _create_wide_button(&"PROVWIN_BUILD_ARMY", _open_recruitment.bind(false))
	row.add_child(_army_button)
	_navy_figure = _add_figure(row, &"navy", OrnatePanel.INK)
	_navy_figure.label.hide()
	_navy_button = _create_wide_button(&"PROVWIN_BUILD_NAVY", _open_recruitment.bind(true))
	row.add_child(_navy_button)
	return panel


func _create_country_panel() -> Control:
	var panel := _create_parchment(8)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 3)
	panel.add_child(rows)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 8)
	rows.add_child(columns)

	var flag_column := VBoxContainer.new()
	flag_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	columns.add_child(flag_column)
	_country_flag = Flag.new(Vector2(66, 42))
	_country_flag.mouse_filter = Control.MOUSE_FILTER_PASS
	flag_column.add_child(_country_flag)
	_popup.watch(_country_flag)
	_relation_figure = _add_figure(flag_column, &"relation", OrnatePanel.INK)
	_relation_figure.alignment = BoxContainer.ALIGNMENT_CENTER

	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override(&"separation", -3)
	columns.add_child(names)
	_country_name_label = _add_name(names, 17, true)
	_status_label = _add_name(names, 13)
	_government_label = _add_name(names, 13)
	_party_label = _add_name(names, 13)

	var scores := VBoxContainer.new()
	scores.add_theme_constant_override(&"separation", -3)
	columns.add_child(scores)
	for score: Array in SCORES:
		var score_row := HBoxContainer.new()
		score_row.mouse_filter = Control.MOUSE_FILTER_PASS
		score_row.add_theme_constant_override(&"separation", 2)
		scores.add_child(score_row)
		_popup.watch(score_row)
		_score_rows.push_back(score_row)
		var is_total: bool = score[3] == &""
		var icon: TextureRect = Figure.new(&"crate" if is_total else score[3], OrnatePanel.INK).icon.duplicate()
		icon.custom_minimum_size.y = 18
		if is_total:
			icon.texture = null
		score_row.add_child(icon)
		for labels: Array[Label] in [_score_labels, _rank_labels]:
			var label: Label = _create_label(14, OrnatePanel.INK, is_total)
			label.custom_minimum_size.x = 38 if labels == _score_labels and labels.size() == _rank_labels.size() else 28
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			score_row.add_child(label)
			labels.push_back(label)

	_relation_grid = GridContainer.new()
	_relation_grid.add_theme_constant_override(&"h_separation", 8)
	_relation_grid.add_theme_constant_override(&"v_separation", 1)
	rows.add_child(_relation_grid)
	for relation: Array in RELATIONS:
		var relation_row := HBoxContainer.new()
		relation_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		relation_row.mouse_filter = Control.MOUSE_FILTER_PASS
		_relation_grid.add_child(relation_row)
		_popup.watch(relation_row)
		_relation_rows.push_back(relation_row)
		var title_label: Label = _create_label(13, OrnatePanel.INK, true)
		title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS
		title_label.text = relation[1]
		relation_row.add_child(title_label)
		_relation_flags.push_back(_create_flag_box(relation_row))

	_diplomacy_row = HBoxContainer.new()
	rows.add_child(_diplomacy_row)
	_add_rally_figures(_diplomacy_row)
	var diplomacy_button: Button = _create_wide_button(&"PROVWIN_DIPLOMACY", _open_diplomacy)
	_diplomacy_row.add_child(diplomacy_button)
	_popup.set_text(diplomacy_button, tr(&"PROVWIN_DIPLOMACY"), tr(&"PROVWIN_DIPLOMACY_DETAIL"))
	return panel


static func _get_building_icon_name(identifier: String) -> StringName:
	return StringName(identifier) if identifier in ["fort", "naval_base", "railroad"] else &"building"


# With room for the ornaments in the corners
static func _create_parchment(vertical_margin: float) -> OrnatePanel:
	var panel := OrnatePanel.new(OrnatePanel.Style.PARCHMENT, vertical_margin)
	var margins: StyleBox = panel.get_theme_stylebox(&"panel")
	margins.content_margin_left = 13
	margins.content_margin_right = 13
	return panel


static func _create_label(font_size: int, colour: Color, is_bold: bool = false) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", colour)
	if is_bold:
		label.add_theme_font_override(&"font", OrnatePanel.get_font(OrnatePanel.BOLD_WEIGHT))
	return label


static func _expand_and_clip(label: Label) -> void:
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


static func _create_figure_row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	parent.add_child(row)
	return row


static func _create_flag_box(parent: Control) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override(&"separation", 3)
	parent.add_child(box)
	return box


func _add_figure(parent: Control, icon_name: StringName, colour: Color, is_wide: bool = false) -> Figure:
	var figure := Figure.new(icon_name, colour)
	if is_wide:
		figure.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(figure)
	_popup.watch(figure)
	return figure


# Not in the simulation yet, so they are shown as switched off
func _add_rally_figures(parent: Control) -> void:
	for icon_name: StringName in [&"rally_army", &"rally_navy"]:
		var figure: Figure = _add_figure(parent, icon_name, OrnatePanel.INK)
		figure.label.hide()
		figure.modulate = Color(1.0, 1.0, 1.0, 0.45)
		_popup.set_text(
			figure, tr(&"PROVWIN_RALLY_ARMY" if icon_name == &"rally_army" else &"PROVWIN_RALLY_NAVY"),
			tr(&"PROVWIN_RALLY_DETAIL")
		)


func _add_name(parent: Control, font_size: int, is_bold: bool = false) -> Label:
	var label: Label = _create_label(font_size, OrnatePanel.INK, is_bold)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	_expand_and_clip(label)
	parent.add_child(label)
	_popup.watch(label)
	return label


func _create_chip(parent: Control, colour: Color) -> Label:
	var chip: Label = _create_label(13, OrnatePanel.CREAM)
	chip.mouse_filter = Control.MOUSE_FILTER_PASS
	chip.add_theme_stylebox_override(&"normal", OrnatePanel.make_box(Color(colour, 0.85), OrnatePanel.GOLD, 3, 1))
	parent.add_child(chip)
	_popup.watch(chip)
	return chip


func _setup_button(button: Button, action: Callable, margin: float) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 14)
	OrnatePanel.style_button(button, OrnatePanel.BUTTON_COLOUR, OrnatePanel.GOLD, 1, margin)
	button.pressed.connect(action)
	_popup.watch(button)


func _create_wide_button(text: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS
	button.text = text
	button.clip_text = true
	button.custom_minimum_size.y = 26
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_setup_button(button, action, 2)
	return button


# In the bottom left corner, and never taller than its contents
func _update_layout() -> void:
	_window.size = _window.get_combined_minimum_size()
	_window.position = Vector2(MARGIN, size.y - _window.size.y - MARGIN)

# Updates


func _update_info() -> void:
	var info: Dictionary
	if _province_number > 0:
		info = MenuSingleton.get_province_info_from_number(_province_number)
	if info.is_empty():
		_popup.close()
		hide()
		return
	info.merge(MenuSingleton.get_province_window_info(_province_number), true)

	_is_own = info.get(&"is_own", false)
	var owner_country: Dictionary = info.get(&"owner", {})
	_owner_identifier = owner_country.get(&"identifier", "")

	for control: Control in [
		_economy_row, _growth_figure, _migration_figure, _population_button, _crime_row, _building_panel, _military_panel,
	]:
		control.visible = _is_own
	for control: Control in [_foreign_good_figure, _foreign_buildings, _diplomacy_row]:
		control.visible = not _is_own
	_country_panel.visible = not owner_country.is_empty()
	_landscape.custom_minimum_size.y = OWN_LANDSCAPE_HEIGHT if _is_own else FOREIGN_LANDSCAPE_HEIGHT

	_update_header(info)
	_update_landscape(info, owner_country)
	_update_statistics(info)
	_update_buildings(info)
	_update_military(info)
	if not owner_country.is_empty():
		_update_country(owner_country, info)
	show()
	_update_layout.call_deferred()


func _update_header(info: Dictionary) -> void:
	_province_name_label.text = tr(GUINode.format_province_name(info.get(&"province", "")))
	_state_name_label.text = info.get(&"state", "")
	var state_population: int = info.get(&"state_population", 0)
	_set_popup(_state_name_label, &"PROVWIN_STATE", { "state": info.get(&"state", "-") }, [
		_format(&"PROVWIN_STATE_POPULATION", { "count": GUINode.int_to_string_commas(state_population) }),
	])
	_set_popup(_focus_figure, &"PROVWIN_FOCUS", {}, [_format(&"PROVWIN_FOCUS_DETAIL")])

	_administration_figure.visible = info.has(&"administrative_efficiency")
	var administration: String = _to_percentage(info.get(&"administrative_efficiency", 0.0), 1)
	var administrators: int = info.get(&"administrators", 0)
	_administration_figure.label.text = administration
	_set_popup(_administration_figure, &"PROVWIN_ADMINISTRATION", { "percent": administration }, [
		_format(&"PROVWIN_ADMINISTRATION_DETAIL"),
		_format(&"PROVWIN_ADMINISTRATORS", {
			"count": GUINode.int_to_string_commas(administrators),
			"percent": _to_percentage(_get_share(administrators, state_population), 2),
		}),
	])

	_landowner_figure.visible = info.has(&"rgo_owner_type")
	var landowners: int = info.get(&"rgo_owner_count", 0)
	var landowner_share: String = _to_percentage(_get_share(landowners, state_population), 1)
	_landowner_figure.label.text = landowner_share
	_set_popup(_landowner_figure, &"PROVWIN_LANDOWNERS", {
		"type": info.get(&"rgo_owner_type", ""), "percent": landowner_share,
	}, [
		_format(&"PROVWIN_LANDOWNERS_DETAIL"),
		_format(&"PROVWIN_LANDOWNERS_COUNT", { "count": GUINode.int_to_string_commas(landowners) }),
	])


func _update_landscape(info: Dictionary, owner_country: Dictionary) -> void:
	_landscape.set_landscape(info.get(&"terrain_type", ""), _province_number)
	_set_long_popup(_landscape, info.get(&"terrain_type_tooltip", ""))

	var life_rating: int = info.get(&"life_rating", 0)
	if life_rating != _life_rating:
		_life_rating = life_rating
		_thermometer.queue_redraw()
	_set_popup(_thermometer, &"PROVWIN_LIFE_RATING", { "value": life_rating }, [_format(&"PROVWIN_LIFE_RATING_DETAIL")])

	# Only there while the province is occupied
	var occupier: Dictionary = info.get(&"controller", {}) if info.get(&"controller") is Dictionary else {}
	var siege: float = info.get(&"siege_progress", 0.0)
	var siege_lines: Array[String]
	if siege > 0.0:
		siege_lines.push_back(_format(&"PROVWIN_SIEGE", { "percent": _to_percentage(siege) }))

	var controller: Dictionary = occupier if occupier else owner_country
	_controller_flag.visible = not controller.is_empty()
	_occupation_chip.visible = not occupier.is_empty()
	if occupier:
		var names: Dictionary = { "country": occupier[&"name"], "owner": owner_country.get(&"name", "-") }
		_occupation_chip.text = tr(&"PROVWIN_OCCUPIED").format(names)
		var lines: Array[String] = [_format(&"PROVWIN_OCCUPIED_DETAIL", names)]
		lines.append_array(siege_lines)
		_set_popup(_occupation_chip, &"PROVWIN_OCCUPIED", names, lines)
		_set_popup(_controller_flag, &"PROVWIN_OCCUPIED", names, lines)
	elif controller:
		_set_popup(_controller_flag, &"PROVWIN_OWNER", { "country": controller[&"name"] }, siege_lines)
	if controller:
		_controller_flag.texture = _get_flag_texture(controller)

	var colony_status: ColonyStatus = info.get(&"colony_status", ColonyStatus.STATE)
	var status: StringName = &""
	var status_lines: Array[String]
	if owner_country.is_empty():
		status = &"PROVWIN_UNCLAIMED"
		status_lines = [_format(&"PROVWIN_UNCLAIMED_DETAIL")]
	elif colony_status != ColonyStatus.STATE:
		status = &"PROVWIN_COLONY" if colony_status == ColonyStatus.COLONY else &"PROVWIN_PROTECTORATE"
		status_lines = [_format(&"PROVWIN_COLONY_DETAIL")]
	if info.get(&"slave_status", false):
		if status.is_empty():
			status = &"PROVWIN_SLAVERY"
		else:
			status_lines.push_back(_format(&"PROVWIN_SLAVERY"))
	_status_chip.visible = not status.is_empty()
	_status_chip.text = tr(status)
	_set_popup(_status_chip, status, {}, status_lines)


func _update_statistics(info: Dictionary) -> void:
	var good: String = info.get(&"good", "")
	var good_popup: String = info.get(&"rgo_production_tooltip", "")
	var good_icon: StringName = StringName(good)
	_good_figure.set_icon(good_icon)
	_good_figure.label.text = "%.2f" % info.get(&"rgo_output_quantity_yesterday", 0.0)
	_income_figure.label.text = "£%.2f" % info.get(&"rgo_revenue_yesterday", 0.0)
	_workers_figure.label.text = "%s (%d%%)" % [
		GUINode.int_to_string_suffixed(info.get(&"rgo_total_employees", 0)), info.get(&"rgo_employment_percentage", 0),
	]
	var good_title: String = tr(&"PROVWIN_PRODUCES").format({ "good": tr(good) }) if good else tr(&"PROVWIN_NO_GOOD")
	_popup.set_text(_good_figure, good_title, _to_details(good_popup))
	_popup.set_text(
		_income_figure,
		tr(&"PROVWIN_INCOME").format({ "amount": "%.2f" % info.get(&"rgo_revenue_yesterday", 0.0) }), _to_details(good_popup)
	)
	_popup.set_text(
		_workers_figure, tr(&"PROVWIN_WORKERS").format({
			"count": GUINode.int_to_string_commas(info.get(&"rgo_total_employees", 0)),
		}), _to_details(info.get(&"rgo_employment_tooltip", ""))
	)
	_foreign_good_figure.set_icon(good_icon)
	_foreign_good_figure.label.text = tr(good) if good else "-"
	_popup.set_text(_foreign_good_figure, good_title)

	var population: int = info.get(&"total_population", 0)
	_population_figure.label.text = GUINode.int_to_string_suffixed(population)
	var population_lines: Array[String] = [
		_format(&"PROVWIN_LITERACY", { "percent": _to_percentage(info.get(&"literacy", 0.0), 1) }),
		_format(&"PROVWIN_MILITANCY", { "value": "%.2f" % info.get(&"militancy", 0.0) }),
		_format(&"PROVWIN_CONSCIOUSNESS", { "value": "%.2f" % info.get(&"consciousness", 0.0) }),
	]
	if _is_own:
		population_lines.push_back(_format(&"PROVWIN_POPULATION_DETAIL"))
	_set_popup(
		_population_figure, &"PROVWIN_POPULATION", { "count": GUINode.int_to_string_commas(population) }, population_lines
	)
	_set_change(_growth_figure, info.get(&"growth", 0), &"PROVWIN_GROWTH", &"PROVWIN_GROWTH_DETAIL")
	_set_change(_migration_figure, info.get(&"migration", 0), &"PROVWIN_MIGRATION", &"PROVWIN_MIGRATION_DETAIL")
	_set_popup(_population_button, &"PROVWIN_OPEN_POPULATION", {}, [_format(&"PROVWIN_OPEN_POPULATION_DETAIL")])

	const pie_chart_keys: Array[StringName] = [&"pop_types", &"pop_ideologies", &"pop_cultures"]
	const pie_chart_titles: Array[StringName] = [&"PROVWIN_WORKFORCE", &"PROVWIN_IDEOLOGY", &"PROVWIN_CULTURE"]
	for index: int in _pie_charts.size():
		_pie_charts[index].slices = info.get(pie_chart_keys[index], [])
		_update_pie_chart_popup(_pie_charts[index], pie_chart_titles[index])

	var crime: String = info.get(&"crime_name", "")
	_crime_figure.label.text = tr(crime) if crime else tr(&"PROVWIN_NO_CRIME")
	_set_popup(
		_crime_figure, &"PROVWIN_CRIME" if crime else &"PROVWIN_NO_CRIME", { "crime": tr(crime) if crime else "" },
		[] if crime else [_format(&"PROVWIN_CRIME_DETAIL")]
	)
	var crime_fighting: String = _to_percentage(info.get(&"crime_fighting", 0.0))
	_crime_fighting_figure.label.text = crime_fighting
	_set_popup(_crime_fighting_figure, &"PROVWIN_CRIME_FIGHTING", { "percent": crime_fighting }, [
		_format(&"PROVWIN_CRIME_FIGHTING_DETAIL"), _format(&"PROVWIN_CRIME_DETAIL"),
	])
	var militancy: float = info.get(&"militancy", 0.0)
	_militancy_figure.label.text = "%.1f" % militancy
	_militancy_figure.label.add_theme_color_override(&"font_color", BAD_COLOUR if militancy >= 5.0 else OrnatePanel.INK)
	_set_popup(_militancy_figure, &"PROVWIN_MILITANCY", { "value": "%.2f" % militancy }, [
		_format(&"PROVWIN_MILITANCY_DETAIL"),
		_format(&"PROVWIN_CONSCIOUSNESS", { "value": "%.2f" % info.get(&"consciousness", 0.0) }),
	])
	_literacy_figure.label.text = _to_percentage(info.get(&"literacy", 0.0))
	_set_popup(_literacy_figure, &"PROVWIN_LITERACY", { "percent": _to_percentage(info.get(&"literacy", 0.0), 1) }, [
		_format(&"PROVWIN_LITERACY_DETAIL"),
	])

	var supply_limit: String = "%.1f" % info[&"supply_limit"] if info.has(&"supply_limit") else "-"
	_supply_figure.label.text = "%s: %s" % [tr(&"PROVWIN_SUPPLY_LIMIT"), supply_limit]
	_set_popup(_supply_figure, &"PROVWIN_SUPPLY_LIMIT_VALUE", { "value": supply_limit }, [
		_format(&"PROVWIN_SUPPLY_LIMIT_DETAIL"), _format(&"PROVWIN_SUPPLY_LIMIT_NOTE"),
	])

	# The other info has these as plain identifiers, but this one is merged over it
	var cores: Array = info.get(&"cores", [])
	_cores_label.text = tr(&"PROVWIN_CORES") + ":"
	_set_flags(_core_flags, cores)
	var core_lines: Array[String] = [_format(&"PROVWIN_CORES_DETAIL" if cores else &"PROVWIN_NO_CORES")]
	core_lines.append_array(_get_country_lines(cores))
	_set_popup(_core_flags.get_parent(), &"PROVWIN_CORES", {}, core_lines)


func _update_pie_chart_popup(pie_chart: OrnatePieChart, title: StringName) -> void:
	var total: float = pie_chart.get_total_weight()
	var order: Array = range(pie_chart.slices.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return pie_chart.slices[a][&"weight"] > pie_chart.slices[b][&"weight"]
	)
	var lines: Array[String]
	for index: int in order:
		var slice: Dictionary = pie_chart.slices[index]
		var line: String = "[color=#%s]■[/color] %s  %s" % [
			slice[&"colour"].to_html(false), _to_percentage(slice[&"weight"] / total, 1),
			OrnatePanel.escape(tr(slice[&"identifier"])),
		]
		lines.push_back("[u]%s[/u]" % line if index == pie_chart.hovered_slice else line)
	if lines.is_empty():
		lines.push_back(_format(&"PROVWIN_NOBODY"))
	_set_popup(pie_chart, title, {}, lines)


func _update_buildings(info: Dictionary) -> void:
	var buildings: Array = info.get(&"buildings", [])
	for index: int in _building_rows.size():
		var row: BuildingRow = _building_rows[index]
		var building: Dictionary = buildings[index] if index < buildings.size() else {}
		var building_name: String = tr(MenuSingleton.get_province_building_identifier(index))
		var level: int = building.get(&"level", 0)
		var state: ExpansionState = building.get(&"expansion_state", ExpansionState.CANNOT_EXPAND)
		var is_in_progress: bool = state == ExpansionState.PREPARING or state == ExpansionState.EXPANDING
		var details: String = _format(&"PROVWIN_LEVEL", { "level": level }) if level > 0 else _format(&"PROVWIN_NOT_BUILT")

		row.figure.label.text = building_name
		row.level_label.text = str(level)
		row.expand_button.text = tr(&"PROVWIN_EXPAND")
		row.expand_button.visible = not is_in_progress
		row.expand_button.disabled = not building.get(&"can_expand", false)
		row.progress_bar.visible = is_in_progress
		row.progress_bar.value = building.get(&"expansion_progress", 0.0)
		row.progress_label.text = tr(&"PROVWIN_GATHERING" if state == ExpansionState.PREPARING else &"PROVWIN_BUILDING")
		if state == ExpansionState.EXPANDING:
			row.progress_label.text += " " + _to_percentage(building[&"expansion_progress"])

		# Starts with the name of the building
		var building_lines: PackedStringArray = String(building.get(&"tooltip", "")).split("\n")
		if building_lines.size() > 1:
			details += "\n\n" + _to_details("\n".join(building_lines.slice(1)))
		for control: Control in [row.figure, row.expand_button, row.progress_bar]:
			_popup.set_text(control, building_name, details)

		var figure: Figure = _foreign_building_figures[index]
		figure.label.text = str(level)
		_popup.set_text(
			figure, building_name,
			_format(&"PROVWIN_LEVEL", { "level": level }) if level > 0 else _format(&"PROVWIN_NOT_BUILT")
		)

	var factories: Array = info.get(&"factories", [])
	var factory_lines: Array[String]
	for factory: Dictionary in factories:
		factory_lines.push_back(_format(&"PROVWIN_FACTORY" if factory[&"is_built"] else &"PROVWIN_FACTORY_UNFINISHED", {
			"name": factory[&"name"], "level": factory[&"level"],
			"employees": GUINode.int_to_string_commas(factory[&"employees"]),
			"max": GUINode.int_to_string_commas(factory[&"max_employees"]),
		}))
	if factories.is_empty():
		factory_lines.push_back(_format(&"PROVWIN_NO_FACTORIES"))
	var factory_values: Dictionary = { "count": factories.size(), "max": MAX_FACTORY_COUNT }
	_factory_label.text = "%d / %d" % [factories.size(), MAX_FACTORY_COUNT]
	_foreign_factories_figure.label.text = str(factories.size())
	_set_popup(_foreign_factories_figure, &"PROVWIN_FACTORIES_TITLE", factory_values, factory_lines)
	factory_lines.push_back(_format(&"PROVWIN_OPEN_PRODUCTION"))
	_set_popup(_factory_button, &"PROVWIN_FACTORIES_TITLE", factory_values, factory_lines)


func _update_military(info: Dictionary) -> void:
	var values: Dictionary = { "count": info.get(&"regiment_count", 0), "max": info.get(&"max_regiment_count", 0) }
	_army_figure.label.text = "%d/%d" % [values["count"], values["max"]]
	_set_popup(_army_figure, &"PROVWIN_ARMY", values, [
		_format(&"PROVWIN_ARMY_DETAIL"), _format(&"PROVWIN_UNITS_PRESENT", { "count": info.get(&"units_present", 0) }),
	])
	_set_popup(_army_button, &"PROVWIN_BUILD_ARMY", {}, [_format(&"PROVWIN_BUILD_ARMY_DETAIL")])

	var has_port: bool = info.get(&"has_port", false)
	_navy_button.disabled = not has_port
	_navy_figure.modulate.a = 1.0 if has_port else 0.45
	_set_popup(_navy_figure, &"PROVWIN_PORT" if has_port else &"PROVWIN_NO_PORT", {}, [
		_format(&"PROVWIN_PORT_DETAIL" if has_port else &"PROVWIN_NO_PORT_DETAIL"),
	])
	_set_popup(_navy_button, &"PROVWIN_BUILD_NAVY", {}, [
		_format(&"PROVWIN_BUILD_NAVY_DETAIL" if has_port else &"PROVWIN_NO_PORT_DETAIL"),
	])


func _update_country(country: Dictionary, info: Dictionary) -> void:
	var country_info: Dictionary = info.get(&"owner_info", {})
	var rank_line: String = _format(&"PROVWIN_RANK", { "rank": country[&"total_rank"] })
	_country_flag.texture = _get_flag_texture(country)
	_country_name_label.text = country[&"name"]
	for control: Control in [_country_flag, _country_name_label]:
		_popup.set_text(control, country[&"name"], rank_line)
	for entry: Array in [
		[_status_label, &"status", &"PROVWIN_STATUS"], [_government_label, &"government", &"PROVWIN_GOVERNMENT"],
		[_party_label, &"party", &"PROVWIN_PARTY"],
	]:
		var identifier: String = country_info.get(entry[1], "")
		var text: String = tr(identifier) if identifier else "-"
		entry[0].text = text
		_popup.set_text(entry[0], text, _format(entry[2]))

	_relation_figure.visible = country.has(&"relation")
	if country.has(&"relation"):
		var relation: int = country[&"relation"]
		_relation_figure.label.text = "%+d" % relation if relation else "0"
		_relation_figure.label.add_theme_color_override(
			&"font_color", GOOD_COLOUR if relation > 0 else BAD_COLOUR if relation < 0 else OrnatePanel.INK
		)
		_set_popup(_relation_figure, &"PROVWIN_RELATION", { "value": _relation_figure.label.text }, [
			_format(&"PROVWIN_RELATION_DETAIL"), _format(&"PROVWIN_OPINION", { "opinion": tr(country[&"opinion"]) }),
		])

	for index: int in SCORES.size():
		var score: String = str(roundi(country[SCORES[index][0]]))
		var rank: int = country[SCORES[index][1]]
		_score_labels[index].text = score
		_rank_labels[index].text = str(rank)
		_set_popup(_score_rows[index], SCORES[index][2], {}, [
			_format(&"PROVWIN_SCORE_VALUES", { "score": score, "rank": rank }), _format(StringName(SCORES[index][2] + "_DETAIL")),
		])

	# Two columns when there is much else to show
	_relation_grid.columns = 2 if _is_own else 1
	var relations: Dictionary = info.get(&"relations", {})
	for index: int in RELATIONS.size():
		var countries: Array = relations.get(RELATIONS[index][0], [])
		if RELATIONS[index][0] == &"sphere" and info.has(&"sphere_owner"):
			countries = [info[&"sphere_owner"]]
		_set_flags(_relation_flags[index], countries)
		var lines: Array[String] = [_format(StringName(RELATIONS[index][1] + "_DETAIL"))]
		lines.append_array(_get_country_lines(countries) if countries else [_format(&"PROVWIN_NONE")] as Array[String])
		_set_popup(_relation_rows[index], RELATIONS[index][1], {}, lines)


func _set_change(figure: Figure, change: int, title: StringName, detail: StringName) -> void:
	figure.label.text = "%+d" % change if change else "0"
	figure.label.add_theme_color_override(
		&"font_color", GOOD_COLOUR if change > 0 else BAD_COLOUR if change < 0 else OrnatePanel.INK
	)
	_set_popup(figure, title, { "amount": figure.label.text }, [_format(detail)])


func _set_flags(box: HBoxContainer, countries: Array) -> void:
	var max_flags: int = MAX_FLAGS if box == _core_flags or not _is_own else 3
	var count: int = mini(countries.size(), max_flags)
	while box.get_child_count() < count:
		var flag := Flag.new(FLAG_SIZE)
		flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(flag)
	for index: int in box.get_child_count():
		var flag: Flag = box.get_child(index)
		flag.visible = index < count
		if index < count:
			flag.texture = _get_flag_texture(countries[index])


func _get_country_lines(countries: Array) -> Array[String]:
	var lines: Array[String]
	for country: Dictionary in countries:
		lines.push_back("• " + OrnatePanel.escape(country[&"name"]))
	return lines


func _get_flag_texture(country: Dictionary) -> AtlasTexture:
	var flag_rect: Rect2 = country[&"flag_rect"]
	if not _flag_textures.has(flag_rect):
		var texture := AtlasTexture.new()
		texture.atlas = GameSingleton.get_flag_sheet_texture()
		texture.region = flag_rect
		_flag_textures[flag_rect] = texture
	return _flag_textures[flag_rect]


func _set_popup(control: Control, title: StringName, values: Dictionary, lines: Array) -> void:
	_popup.set_text(control, tr(title).format(values), "\n".join(lines))


# For texts made by the simulation, whose first line is the title
func _set_long_popup(control: Control, text: String) -> void:
	var lines: PackedStringArray = text.split("\n")
	_popup.set_text(control, _remove_colour_codes(lines[0]), _to_details("\n".join(lines.slice(1))))


func _format(key: StringName, values: Dictionary = {}) -> String:
	return OrnatePanel.escape(tr(key).format(values))


static func _remove_colour_codes(text: String) -> String:
	var parts: PackedStringArray = text.split(GUILabel.get_colour_marker())
	for index: int in range(1, parts.size()):
		parts[index] = parts[index].substr(1)
	return "".join(parts)


# Turns a text made by the simulation into BBCode
static func _to_details(text: String) -> String:
	# The line of dashes between parts becomes an empty line
	var separator: String = MenuSingleton.get_tooltip_separator().strip_edges()
	return OrnatePanel.convert_colour_codes(
		text.replace(GUILabel.get_currency_marker(), "£").replace(separator, "").strip_edges()
	)


static func _get_share(part: int, whole: int) -> float:
	return float(part) / whole if whole > 0 else 0.0


static func _to_percentage(share: float, decimal_places: int = 0) -> String:
	return String.num(share * 100.0, decimal_places) + "%"


func _draw_thermometer() -> void:
	var area := Rect2(Vector2.ZERO, _thermometer.size)
	var middle: float = area.size.y / 2
	var tube := Rect2(middle, middle - 3.5, area.size.x - middle, 7)
	_thermometer.draw_rect(tube.grow(1.5), OrnatePanel.OUTLINE)
	_thermometer.draw_rect(tube.grow(0.5), OrnatePanel.GOLD_LIGHT)
	_thermometer.draw_rect(tube, Color("efe6cf"))
	# Values go up to about 40, everything above it is just as good
	var filled := Rect2(tube.position, Vector2(tube.size.x * clampf(_life_rating / 40.0, 0.0, 1.0), tube.size.y))
	_thermometer.draw_rect(filled, Color("b8322a"))
	_thermometer.draw_rect(Rect2(filled.position + Vector2(0, 1), Vector2(filled.size.x, 1.5)), Color(1.0, 1.0, 1.0, 0.35))
	for mark: int in range(1, 8):
		var x: float = tube.position.x + tube.size.x * mark / 8.0
		_thermometer.draw_line(Vector2(x, tube.end.y - 3), Vector2(x, tube.end.y), OrnatePanel.INK, 1.0)
	_thermometer.draw_circle(Vector2(middle, middle), middle + 0.5, OrnatePanel.OUTLINE, true, -1.0, true)
	_thermometer.draw_circle(Vector2(middle, middle), middle - 0.5, OrnatePanel.GOLD_LIGHT, true, -1.0, true)
	_thermometer.draw_circle(Vector2(middle, middle), middle - 1.5, Color("b8322a"), true, -1.0, true)
	_thermometer.draw_circle(Vector2(middle - 1.5, middle - 1.5), 1.5, Color(1.0, 1.0, 1.0, 0.5), true, -1.0, true)

# Actions


func _on_province_selected(province_number: int) -> void:
	_province_number = province_number
	_popup.close()
	_update_info()


func _close() -> void:
	PlayerSingleton.unset_selected_province()


func _open_population() -> void:
	MenuSingleton.population_menu_select_province(_province_number)
	_close()
	Events.NationManagementScreens.open_nation_management_screen(NationManagement.Screen.POPULATION)


func _open_production() -> void:
	_close()
	Events.NationManagementScreens.open_nation_management_screen(NationManagement.Screen.PRODUCTION)


func _open_recruitment(is_navy: bool) -> void:
	get_tree().call_group(&"recruitment_window", &"open", is_navy)


func _open_diplomacy() -> void:
	var country: String = _owner_identifier
	_close()
	Events.NationManagementScreens.open_nation_management_screen(NationManagement.Screen.DIPLOMACY)
	get_tree().call_group(&"diplomacy_menu", &"show_country", country)
