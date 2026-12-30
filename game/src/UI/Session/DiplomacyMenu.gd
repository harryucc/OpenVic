extends GUINode

enum Tab {
	GREAT_POWERS, WARS, WAR_JUSTIFICATIONS, CRISIS,
}

enum Part {
	TALK, ACTIONS, DEAL,
}

enum Column {
	COUNTRY, PRESTIGE, INDUSTRY, MILITARY, TOTAL, OPINION, RELATION,
}

const CountryChatPanel = preload("res://src/UI/Session/CountryChatPanel.gd")
const DiplomacyActionsPanel = preload("res://src/UI/Session/DiplomacyActionsPanel.gd")
const DiplomacyDealPanel = preload("res://src/UI/Session/DiplomacyDealPanel.gd")

const _screen: NationManagement.Screen = NationManagement.Screen.DIPLOMACY

const TAB_SPRITE: String = "GFX_prod_tab_button"
const FILTER_ALL: String = "all"
# Part of the filter button's name - how to recognise the countries it shows
const FILTER_FLAGS: Dictionary = {
	"neighbo": &"is_neighbour", "sphere": &"is_in_sphere", "enem": &"is_enemy", "allies": &"is_ally",
}
const FILTER_CONTINENTS: Dictionary = {
	"north": ["north_america"],
	"south": ["south_america"],
	"europe": ["europe"],
	"africa": ["africa"],
	"asia": ["asia"],
	"oceania": ["oceania", "australia"],
}

const COLUMN_TITLES: PackedStringArray = [
	"DIPLOMACY_MENU_COLUMN_COUNTRY", "DIPLOMACY_MENU_COLUMN_PRESTIGE", "DIPLOMACY_MENU_COLUMN_INDUSTRY", "DIPLOMACY_MENU_COLUMN_MILITARY",
	"DIPLOMACY_MENU_COLUMN_TOTAL", "DIPLOMACY_MENU_COLUMN_OPINION", "DIPLOMACY_MENU_COLUMN_RELATION",
]
const COLUMN_SORT_KEYS: Array[StringName] = [
	&"name", &"prestige_rank", &"industrial_rank", &"military_rank", &"total_rank", &"opinion_value", &"relation",
]
const COLUMN_WIDTHS: PackedInt32Array = [190, 65, 65, 65, 55, 95, 70]

const INACTIVE_MODULATE := Color(0.78, 0.78, 0.78)
const SELECTED_COLOUR := Color(0.72, 0.62, 0.45)
const MAX_FLAGS: int = 7
const MIN_CHAT_HEIGHT: float = 190.0
const PART_BUTTON_HEIGHT: float = 26.0
const PART_KEYS: PackedStringArray = ["DIPLOMACY_PART_TALK", "DIPLOMACY_PART_ACTIONS", "DIPLOMACY_PART_DEAL"]
const BOTTOM_MARGIN: float = 22.0

var _active: bool = false
var _tab: Tab = Tab.GREAT_POWERS
var _filter: String = FILTER_ALL
var _sort_column: Column = Column.TOTAL
var _sort_descending: bool = false
var _selected_country: String

var _countries: Array[Dictionary]
# Country identifier - index in _countries
var _country_indices: Dictionary
# Flag position in the flag sheet - AtlasTexture
var _flag_textures: Dictionary

var _window: Control
var _main_bg: Control
var _tab_buttons: Array[GUIIconButton]
# Filter - GUIIconButton
var _filter_buttons: Dictionary

# Selected country, these come from the Victoria 2 interface files
var _flag: Control
var _name_label: GUILabel
var _flag_rank_label: GUILabel
var _relation_label: GUILabel
var _status_label: GUILabel
var _government_label: GUILabel
var _party_label: GUILabel
var _party_icon: GUIIcon
var _tech_label: GUILabel
var _population_label: GUILabel
var _primary_culture_label: GUILabel
var _accepted_cultures_label: GUILabel
# Score labels and rank labels, in the order prestige, industry, military and total
var _score_labels: Array[GUILabel]
var _rank_labels: Array[GUILabel]
var _enemies_label: GUILabel
var _allies_label: GUILabel
var _protected_label: GUILabel
var _truce_label: GUILabel

# These are our own
var _tab_panel: PanelContainer
var _tab_grid: GridContainer
var _tab_title_label: Label
var _tab_detail_label: Label
var _country_tree: Tree
# Country identifier - TreeItem
var _country_items: Dictionary
var _is_updating_tree: bool = false
var _chat_panel: CountryChatPanel
var _actions_panel: DiplomacyActionsPanel
var _deal_panel: DiplomacyDealPanel
# Only one of the three panels is shown, these pick which
var _part: Part = Part.TALK
var _part_row: HBoxContainer
var _part_buttons: Array[Button]


func _ready() -> void:
	# The province window calls show_country through this group
	add_to_group(&"diplomacy_menu")

	GameSingleton.gamestate_updated.connect(_update_info)

	Events.NationManagementScreens.update_active_nation_management_screen.connect(_on_update_active_nation_management_screen)

	add_gui_element("country_diplomacy", "country_diplomacy")

	set_click_mask_from_nodepaths([^"./country_diplomacy/main_bg"])

	var close_button: GUIIconButton = get_gui_icon_button_from_nodepath(^"./country_diplomacy/close_button")
	if close_button:
		close_button.pressed.connect(Events.NationManagementScreens.close_nation_management_screen.bind(_screen))

	_window = get_node_or_null(^"./country_diplomacy")
	if _window:
		_main_bg = _window.get_node_or_null(^"./main_bg")
		_setup_buttons()
		_setup_country_details()
		_create_tab_panel()
		_create_country_tree()
		_create_country_parts()
		resized.connect(_update_layout)

	_update_info()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_TRANSLATION_CHANGED:
			_update_info()


func _on_update_active_nation_management_screen(active_screen: NationManagement.Screen) -> void:
	_active = active_screen == _screen
	_update_info()
	if _active:
		# Element sizes are only final once Godot has laid them out
		_update_layout.call_deferred()

# Setup


func _setup_buttons() -> void:
	for node: Node in _window.find_children("*", "GUIIconButton", true, false):
		var button: GUIIconButton = node
		var button_name: String = button.get_name()
		if button.get_gfx_texture_sprite_name() == TAB_SPRITE:
			_tab_buttons.push_back(button)
		elif button_name.begins_with("filter_"):
			var filter: String = _get_filter_from_button_name(button_name.trim_prefix("filter_"))
			if not filter.is_empty():
				_filter_buttons[filter] = button
				button.pressed.connect(_set_filter.bind(filter))
		elif button_name == "add_wargoal":
			button.disabled = true
			button.set_tooltip_string("DIPLOMACY_MENU_JUSTIFY_HINT")

	# Great powers, wars, war justifications and crisis, from left to right
	_tab_buttons.sort_custom(func(a: Control, b: Control) -> bool: return a.position.x < b.position.x)
	for index: int in mini(_tab_buttons.size(), Tab.size()):
		_tab_buttons[index].pressed.connect(_set_tab.bind(index))


func _get_filter_from_button_name(button_name: String) -> String:
	if button_name == FILTER_ALL:
		return FILTER_ALL
	for filter: String in FILTER_FLAGS.keys() + FILTER_CONTINENTS.keys():
		if button_name.contains(filter):
			return filter
	return ""


func _setup_country_details() -> void:
	_government_label = _find_label("country_gov")
	_party_label = _find_label("country_party")
	_tech_label = _find_label("country_tech")
	_population_label = _find_label("country_population")
	_primary_culture_label = _find_label("country_primary_cultures")
	_accepted_cultures_label = _find_label("country_accepted_cultures")
	_enemies_label = _find_label("country_wars_text")
	_protected_label = _find_label("country_protected_text")
	_truce_label = _find_label("country_truce_text")

	for score_name: String in ["country_prestige", "country_economic", "country_military", "country_total"]:
		var score_label: GUILabel = _find_label(score_name)
		_score_labels.push_back(score_label)
		_rank_labels.push_back(_find_nearby_label(score_label, Rect2(5, -5, 150, 10)))

	# The rest are found by where they are, or by the example text they have in the interface files
	if _enemies_label and _protected_label:
		var halfway: float = (_protected_label.position.y - _enemies_label.position.y) / 2
		_allies_label = _find_nearby_label(_enemies_label, Rect2(-8, halfway - 6, 16, 12))
	_status_label = _find_nearby_label(_government_label, Rect2(-8, -23, 16, 15))
	_name_label = _find_label_with_text("France")
	_relation_label = _find_label_with_text("-200")

	if _government_label:
		for sibling: Node in _government_label.get_parent().get_children():
			if not _flag and (sibling is GUIMaskedFlagButton or sibling is GUIMaskedFlag):
				_flag = sibling
			elif (
				sibling is GUILabel and sibling.get_text().is_valid_int()
				and sibling.position.x < _government_label.position.x and not sibling in _rank_labels
				and sibling != _relation_label
			):
				_flag_rank_label = sibling

	for label: GUILabel in [
		_name_label, _flag_rank_label, _relation_label, _status_label, _government_label, _party_label, _tech_label,
		_population_label, _primary_culture_label, _accepted_cultures_label, _enemies_label, _allies_label, _protected_label,
	] + _score_labels + _rank_labels:
		if label:
			label.set_auto_translate(false)

	for label: GUILabel in [_enemies_label, _allies_label, _protected_label]:
		if label:
			# Made for only a short title, but the flags are part of the text here
			label.set_max_size(Vector2(225, 20))


func _find_label(label_name: String) -> GUILabel:
	var label: GUILabel = _window.find_child(label_name, true, false) as GUILabel
	if not label:
		push_warning("Diplomacy menu is missing the label ", label_name)
	return label


# area is relative to the position of label
func _find_nearby_label(label: GUILabel, area: Rect2) -> GUILabel:
	if label:
		for sibling: Node in label.get_parent().get_children():
			if sibling is GUILabel and sibling != label and area.has_point(sibling.position - label.position):
				return sibling
	return null


# The coloured circle just left of the party's name
func _find_party_icon() -> GUIIcon:
	if _party_label:
		for sibling: Node in _party_label.get_parent().get_children():
			if sibling is GUIIcon:
				var offset: Vector2 = _get_rect_in_window(sibling).get_center() - _get_rect_in_window(_party_label).position
				if Rect2(-35, -8, 38, 32).has_point(offset) and sibling.size.x < 40:
					return sibling
	return null


func _find_label_with_text(text: String) -> GUILabel:
	if _government_label:
		for sibling: Node in _government_label.get_parent().get_children():
			if sibling is GUILabel and sibling.get_text() == text:
				return sibling
	return null


func _create_country_parts() -> void:
	_part_row = HBoxContainer.new()
	_part_row.add_theme_constant_override(&"separation", 4)
	_window.add_child(_part_row)
	for part: int in Part.size():
		var button := Button.new()
		button.text = PART_KEYS[part]
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override(&"font_size", 13)
		button.pressed.connect(_set_part.bind(part))
		_part_row.add_child(button)
		_part_buttons.push_back(button)

	_chat_panel = CountryChatPanel.new()
	_chat_panel.deal_edited.connect(func(deal: DiplomacyDeal) -> void: show_deal(_selected_country, deal))
	_window.add_child(_chat_panel)
	_actions_panel = DiplomacyActionsPanel.new()
	_window.add_child(_actions_panel)
	_deal_panel = DiplomacyDealPanel.new()
	_deal_panel.deal_signed.connect(func(terms: String) -> void:
		_chat_panel.add_note(_selected_country, tr(&"DEAL_SIGNED").format({ "terms": terms }))
		_set_part(Part.TALK)
	)
	_window.add_child(_deal_panel)
	_set_part(_part)


func _create_tab_panel() -> void:
	_tab_panel = PanelContainer.new()
	_tab_panel.add_theme_stylebox_override(&"panel", CountryChatPanel._make_box(CountryChatPanel.BACKGROUND_COLOUR, 8))
	_window.add_child(_tab_panel)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_tab_panel.add_child(column)

	_tab_title_label = _create_tab_label(18)
	column.add_child(_tab_title_label)
	_tab_detail_label = _create_tab_label(13)
	column.add_child(_tab_detail_label)

	_tab_grid = GridContainer.new()
	_tab_grid.columns = 2
	_tab_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_grid.add_theme_constant_override(&"h_separation", 8)
	_tab_grid.add_theme_constant_override(&"v_separation", 6)
	column.add_child(_tab_grid)


func _create_tab_label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", CountryChatPanel.TEXT_COLOUR)
	label.add_theme_font_size_override(&"font_size", font_size)
	return label


func _create_country_tree() -> void:
	_country_tree = Tree.new()
	_country_tree.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_country_tree.columns = Column.size()
	_country_tree.column_titles_visible = true
	_country_tree.hide_root = true
	_country_tree.select_mode = Tree.SELECT_ROW
	_country_tree.focus_mode = Control.FOCUS_NONE
	var background: StyleBoxFlat = CountryChatPanel._make_box(CountryChatPanel.BACKGROUND_COLOUR, 2)
	_country_tree.add_theme_stylebox_override(&"panel", background)
	for selected_style: StringName in [&"selected", &"selected_focus", &"hovered_selected", &"hovered_selected_focus"]:
		var selected_box := StyleBoxFlat.new()
		selected_box.bg_color = SELECTED_COLOUR
		_country_tree.add_theme_stylebox_override(selected_style, selected_box)
	for text_colour: StringName in [
		&"font_color", &"font_selected_color", &"font_hovered_color", &"font_hovered_selected_color",
	]:
		_country_tree.add_theme_color_override(text_colour, CountryChatPanel.TEXT_COLOUR)
	_country_tree.add_theme_font_size_override(&"font_size", 13)
	_country_tree.add_theme_font_size_override(&"title_button_font_size", 12)
	for column: int in Column.size():
		_country_tree.set_column_custom_minimum_width(column, COLUMN_WIDTHS[column])
		_country_tree.set_column_expand(column, column == Column.COUNTRY)
		_country_tree.set_column_clip_content(column, true)
	_country_tree.create_item()
	_country_tree.item_selected.connect(_on_country_item_selected)
	_country_tree.column_title_clicked.connect(_on_column_title_clicked)
	_window.add_child(_country_tree)


# Fit our own parts between the ones from the interface files
func _update_layout() -> void:
	if not _window or not _main_bg or not _active:
		return

	if not _party_icon:
		_party_icon = _find_party_icon()
		_update_country_details()

	# The picture of the window has empty space below its frame
	var background: Rect2 = _window.get_global_transform().affine_inverse() * ScreenLayout.get_opaque_rect(_main_bg)
	var viewport_bottom: float = (
		_window.get_global_transform().affine_inverse() * Vector2(0, get_viewport_rect().size.y)
	).y
	var bottom: float = minf(background.end.y, viewport_bottom) - BOTTOM_MARGIN

	# Relative to the background unless there is something better to go by
	var left: float = background.position.x + 25
	var right: float = background.position.x + 660
	var tab_top: float = background.position.y + 45
	var filter_top: float = tab_top + 285
	var filter_bottom: float = filter_top + 45
	if not _tab_buttons.is_empty():
		var tab_rect: Rect2 = _get_rect_in_window(_tab_buttons[0])
		left = tab_rect.position.x
		tab_top = tab_rect.end.y + 2
	if not _filter_buttons.is_empty():
		var filters_rect: Rect2 = _get_rect_in_window(_filter_buttons.values()[0])
		for filter_button: Control in _filter_buttons.values():
			filters_rect = filters_rect.merge(_get_rect_in_window(filter_button))
		right = filters_rect.end.x
		filter_top = filters_rect.position.y
		filter_bottom = filters_rect.end.y

	# Leave nothing of the Victoria 2 parts which ours replace, some of them are larger than the space they are in
	_hide_replaced_elements(Rect2(left - 12, tab_top - 10, right - left + 24, filter_top - tab_top + 14))
	_hide_replaced_elements(Rect2(left - 12, filter_bottom - 3, right - left + 24, bottom - filter_bottom + 30))

	_set_rect(_tab_panel, Rect2(left, tab_top, right - left, filter_top - tab_top - 4))
	_set_rect(_country_tree, Rect2(left, filter_bottom + 2, right - left, bottom - filter_bottom - 2))

	var chat_left: float = right + 20
	var chat_top: float = background.position.y + 440
	if _truce_label:
		var truce_position: Vector2 = _get_rect_in_window(_truce_label).position
		chat_left = truce_position.x - 90
		# Below the casus belli row, which comes after the truce row
		chat_top = truce_position.y + 56
	chat_top = minf(chat_top, bottom - MIN_CHAT_HEIGHT - PART_BUTTON_HEIGHT)
	_set_rect(_part_row, Rect2(chat_left, chat_top, 315, PART_BUTTON_HEIGHT))
	chat_top += PART_BUTTON_HEIGHT + 4
	for panel: Control in [_chat_panel, _actions_panel, _deal_panel]:
		_set_rect(panel, Rect2(chat_left, chat_top, 315, bottom - chat_top))


func _hide_replaced_elements(area: Rect2) -> void:
	# Not a typed array, as looking for a control of another type in one is an error
	var kept: Array = [_main_bg]
	kept.append_array(_tab_buttons)
	kept.append_array(_filter_buttons.values())
	var is_ours := func(node: Node) -> bool:
		for part: Node in [_tab_panel, _country_tree, _part_row, _chat_panel, _actions_panel, _deal_panel]:
			if node == part or part.is_ancestor_of(node):
				return true
		return false
	for node: Node in _window.find_children("*", "Control", true, false):
		var element: Control = node
		if element in kept or is_ours.call(element):
			continue
		# Windows are often larger than what is in them, so go by the parts that can be seen
		if element.get_class() != "Panel" and area.encloses(_get_rect_in_window(element)):
			element.hide()


func _get_rect_in_window(control: Control) -> Rect2:
	var to_window: Transform2D = _window.get_global_transform().affine_inverse() * control.get_global_transform()
	return to_window * Rect2(Vector2.ZERO, control.size.max(control.get_combined_minimum_size()))


func _set_rect(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size.max(Vector2.ZERO)

# Input


func _set_tab(tab: Tab) -> void:
	_tab = tab
	_update_tab()


func _set_filter(filter: String) -> void:
	_filter = filter
	_update_country_tree()


## Selects a country in the list. Call this after opening the screen.
func show_country(country: String) -> void:
	_filter = FILTER_ALL
	_selected_country = country
	_update_info()


## Lets the player change a deal with the country. Call this after opening the screen.
func show_deal(country: String, deal: DiplomacyDeal) -> void:
	_set_part(Part.DEAL)
	show_country(country)
	_deal_panel.set_deal(deal)


func _set_part(part: Part) -> void:
	_part = part
	for index: int in _part_buttons.size():
		_part_buttons[index].self_modulate = Color.WHITE if index == part else INACTIVE_MODULATE
	_chat_panel.visible = part == Part.TALK
	_actions_panel.visible = part == Part.ACTIONS
	_deal_panel.visible = part == Part.DEAL
	# Only the one that can be seen is kept up to date
	_actions_panel.update()
	_deal_panel.update()


func _select_country(country: String) -> void:
	_selected_country = country
	_update_country_details()
	_select_country_item()


func _on_country_item_selected() -> void:
	if not _is_updating_tree:
		var item: TreeItem = _country_tree.get_selected()
		if item:
			_select_country(item.get_metadata(Column.COUNTRY))


func _on_column_title_clicked(column: int, mouse_button_index: int) -> void:
	if mouse_button_index != MOUSE_BUTTON_LEFT:
		return
	if column == _sort_column:
		_sort_descending = not _sort_descending
	else:
		_sort_column = column as Column
		# The best opinion and relation are the highest, but the best rank is the lowest
		_sort_descending = column == Column.OPINION or column == Column.RELATION
	_update_country_tree()

# Updates


func _update_info() -> void:
	if not _active:
		hide()
		return

	show()
	if not _window:
		return

	_countries = MenuSingleton.get_diplomacy_menu_country_list()
	_country_indices.clear()
	var player_country: String = ""
	for index: int in _countries.size():
		_country_indices[_countries[index][&"identifier"]] = index
		if _countries[index][&"is_player"]:
			player_country = _countries[index][&"identifier"]
	if not _country_indices.has(_selected_country):
		_selected_country = player_country

	_update_tab()
	_update_country_tree()
	_update_country_details()


func _get_country(country: String) -> Dictionary:
	return _countries[_country_indices[country]] if _country_indices.has(country) else {}


func _get_country_name(country: String) -> String:
	return _get_country(country).get(&"name", country)


func _get_flag_texture(country: Dictionary) -> AtlasTexture:
	var flag_rect: Rect2 = country[&"flag_rect"]
	if not _flag_textures.has(flag_rect):
		var texture := AtlasTexture.new()
		texture.atlas = GameSingleton.get_flag_sheet_texture()
		texture.region = flag_rect
		_flag_textures[flag_rect] = texture
	return _flag_textures[flag_rect]


func _update_tab() -> void:
	for index: int in _tab_buttons.size():
		_tab_buttons[index].self_modulate = Color.WHITE if index == _tab else INACTIVE_MODULATE

	# Text and the countries which each entry opens
	var entries: Array[Dictionary]
	match _tab:
		Tab.GREAT_POWERS:
			var great_powers: Array[Dictionary] = _countries.filter(
				func(country: Dictionary) -> bool: return country[&"is_great_power"]
			)
			great_powers.sort_custom(
				func(a: Dictionary, b: Dictionary) -> bool: return a[&"total_rank"] < b[&"total_rank"]
			)
			for country: Dictionary in great_powers:
				entries.push_back({
					"country": country,
					"text": "%d. %s (%d)" % [country[&"total_rank"], country[&"name"], roundi(country[&"total_score"])],
				})
			_set_tab_message("" if entries else "DIPLOMACY_MENU_NO_COUNTRIES", "")
		Tab.WARS:
			for country: Dictionary in _countries:
				for enemy: String in country[&"enemies"]:
					# Both sides list each other, so only show one of them
					if country[&"identifier"] < enemy:
						entries.push_back({
							"country": country, "text": "%s - %s" % [country[&"name"], _get_country_name(enemy)],
						})
			if entries:
				_set_tab_message("", "")
			else:
				_set_tab_message("DIPLOMACY_MENU_NO_WARS", "DIPLOMACY_MENU_NO_WARS_DETAIL")
		Tab.WAR_JUSTIFICATIONS:
			for justification: Dictionary in DiplomacySingleton.get_justifications():
				# The list opens the other country, for the player's own ones that is the target
				var other: String = justification[&"target"] if justification[&"is_own"] else justification[&"country"]
				if _country_indices.has(other):
					entries.push_back({
						"country": _get_country(other), "text": WarWindow.describe_justification(justification),
					})
			if entries:
				_set_tab_message("", "")
			else:
				_set_tab_message("DIPLOMACY_MENU_NO_JUSTIFICATIONS", "DIPLOMACY_MENU_JUSTIFY_HINT")
		Tab.CRISIS:
			_set_tab_message("DIPLOMACY_MENU_NO_CRISIS", "DIPLOMACY_MENU_NO_CRISIS_DETAIL")

	_tab_grid.visible = not entries.is_empty()
	while _tab_grid.get_child_count() > entries.size():
		var extra_child: Node = _tab_grid.get_child(-1)
		_tab_grid.remove_child(extra_child)
		extra_child.queue_free()
	while _tab_grid.get_child_count() < entries.size():
		_tab_grid.add_child(_create_tab_entry())
	for index: int in entries.size():
		var button: Button = _tab_grid.get_child(index)
		var country: Dictionary = entries[index]["country"]
		button.text = entries[index]["text"]
		button.tooltip_text = entries[index]["text"]
		button.icon = _get_flag_texture(country)
		button.set_meta(&"country", country[&"identifier"])


func _set_tab_message(title: String, detail: String) -> void:
	_tab_title_label.text = title
	_tab_title_label.visible = not title.is_empty()
	_tab_detail_label.text = detail
	_tab_detail_label.visible = not detail.is_empty()


func _create_tab_entry() -> Button:
	var button := Button.new()
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.add_theme_constant_override(&"icon_max_width", 40)
	button.add_theme_font_size_override(&"font_size", 14)
	button.pressed.connect(func() -> void: _select_country(button.get_meta(&"country")))
	return button


func _is_country_in_filter(country: Dictionary) -> bool:
	if FILTER_FLAGS.has(_filter):
		return country.get(FILTER_FLAGS[_filter], false)
	if FILTER_CONTINENTS.has(_filter):
		return country[&"continent"] in FILTER_CONTINENTS[_filter]
	return true


func _is_country_before(a: Dictionary, b: Dictionary) -> bool:
	var key: StringName = COLUMN_SORT_KEYS[_sort_column]
	# The player's country has no opinion of or relation to itself, so keep it at the bottom
	if a.has(key) != b.has(key):
		return a.has(key)
	if a.has(key) and a[key] != b[key]:
		if _sort_column == Column.COUNTRY:
			return (a[key].naturalnocasecmp_to(b[key]) < 0) != _sort_descending
		return (a[key] < b[key]) != _sort_descending
	return a[&"identifier"] < b[&"identifier"]


func _update_country_tree() -> void:
	for filter: String in _filter_buttons:
		_filter_buttons[filter].self_modulate = Color.WHITE if filter == _filter else INACTIVE_MODULATE

	for column: int in Column.size():
		var title: String = tr(COLUMN_TITLES[column])
		if column == _sort_column:
			title += " ▼" if _sort_descending else " ▲"
		_country_tree.set_column_title(column, title)

	var countries: Array[Dictionary] = _countries.filter(_is_country_in_filter)
	countries.sort_custom(_is_country_before)

	_is_updating_tree = true

	# Existing rows are kept and moved instead of being created again, so that the list stays where it was scrolled to
	var visible_countries: Dictionary = {}
	for country: Dictionary in countries:
		visible_countries[country[&"identifier"]] = true
	for identifier: String in _country_items.keys():
		if not visible_countries.has(identifier):
			_country_items[identifier].free()
			_country_items.erase(identifier)

	var root: TreeItem = _country_tree.get_root()
	var next_item: TreeItem = root.get_first_child()
	for country: Dictionary in countries:
		var identifier: String = country[&"identifier"]
		var item: TreeItem = _country_items.get(identifier)
		if not item:
			item = _country_tree.create_item(root)
			item.set_metadata(Column.COUNTRY, identifier)
			item.set_icon_max_width(Column.COUNTRY, 24)
			for column: int in range(Column.PRESTIGE, Column.size()):
				item.set_text_alignment(column, HORIZONTAL_ALIGNMENT_CENTER)
			_country_items[identifier] = item
		if item == next_item:
			next_item = item.get_next()
		elif next_item:
			item.move_before(next_item)
		_update_country_item(item, country)

	_is_updating_tree = false
	_select_country_item()


func _update_country_item(item: TreeItem, country: Dictionary) -> void:
	item.set_icon(Column.COUNTRY, _get_flag_texture(country))
	item.set_text(Column.COUNTRY, country[&"name"])
	item.set_text(Column.PRESTIGE, str(country[&"prestige_rank"]))
	item.set_text(Column.INDUSTRY, str(country[&"industrial_rank"]))
	item.set_text(Column.MILITARY, str(country[&"military_rank"]))
	item.set_text(Column.TOTAL, str(country[&"total_rank"]))
	item.set_text(Column.OPINION, tr(country[&"opinion"]) if country.has(&"opinion") else "-")
	item.set_text(Column.RELATION, str(country[&"relation"]) if country.has(&"relation") else "-")


func _select_country_item() -> void:
	_is_updating_tree = true
	var item: TreeItem = _country_items.get(_selected_country)
	if item:
		if not item.is_selected(Column.COUNTRY):
			item.select(Column.COUNTRY)
	else:
		_country_tree.deselect_all()
	_is_updating_tree = false


func _update_country_details() -> void:
	var country: Dictionary = _get_country(_selected_country)
	var is_other: bool = not country.is_empty() and not country[&"is_player"]
	_actions_panel.set_country(_selected_country if is_other else "", country.get(&"is_enemy", false))
	if country.is_empty():
		_chat_panel.set_country({})
		_deal_panel.set_country("", "", "")
		return
	var info: Dictionary = MenuSingleton.get_diplomacy_menu_country_info(_selected_country)

	if _flag:
		_flag.set_flag_country_name(_selected_country)
	_set_label(_name_label, country[&"name"])
	_set_label(_flag_rank_label, str(country[&"total_rank"]))
	_set_label(_relation_label, str(country[&"relation"]) if country.has(&"relation") else "")
	_set_label(_status_label, tr(info[&"status"]))
	_set_label(_government_label, tr(info.get(&"government", "")))
	_set_label(_party_label, tr(info.get(&"party", "")))
	if _party_icon:
		_party_icon.set_modulate(info.get(&"party_colour", Color.WHITE))
	_set_label(_tech_label, tr(info.get(&"tech_school", "")))

	const score_keys: Array[StringName] = [&"prestige", &"industrial_power", &"military_power", &"total_score"]
	const rank_keys: Array[StringName] = [&"prestige_rank", &"industrial_rank", &"military_rank", &"total_rank"]
	for index: int in score_keys.size():
		_set_label(_score_labels[index], str(roundi(country[score_keys[index]])))
		_set_label(_rank_labels[index], str(country[rank_keys[index]]))

	_set_label(_population_label, GUINode.int_to_string_suffixed(info[&"population"]))
	_set_label(_primary_culture_label, tr(info.get(&"primary_culture", "")))
	var accepted_cultures: PackedStringArray
	for culture: String in info[&"accepted_cultures"]:
		accepted_cultures.push_back(tr(culture))
	_set_label(_accepted_cultures_label, ", ".join(accepted_cultures))

	_set_countries_label(_enemies_label, "DIPLOMACY_MENU_AT_WAR_WITH", country[&"enemies"])
	_set_countries_label(_allies_label, "DIPLOMACY_MENU_ALLIED_WITH", info[&"allies"])
	if info[&"overlords"].is_empty() and not info[&"subjects"].is_empty():
		_set_countries_label(_protected_label, "DIPLOMACY_MENU_PROTECTS", info[&"subjects"])
	else:
		_set_countries_label(_protected_label, "DIPLOMACY_MENU_PROTECTED_BY", info[&"overlords"])

	var player: Dictionary = _get_player()
	if info[&"is_ai"] and is_other and not player.is_empty():
		_chat_panel.set_country({
			"country": _selected_country,
			"country_name": country[&"name"],
			"player_name": player[&"name"],
			"player_country": player[&"identifier"],
			"relation": country.get(&"relation", 0),
			"is_ally": country.get(&"is_ally", false),
			"is_enemy": country.get(&"is_enemy", false),
			"goal": info[&"goal"],
			"personality": info[&"personality"],
		})
		_deal_panel.set_country(_selected_country, country[&"name"], player[&"identifier"])
	else:
		_chat_panel.set_country({})
		_deal_panel.set_country("", "", "")


func _get_player() -> Dictionary:
	for country: Dictionary in _countries:
		if country[&"is_player"]:
			return country
	return {}


func _set_label(label: GUILabel, text: String) -> void:
	if label:
		label.set_text(text)


func _set_countries_label(label: GUILabel, title_key: String, countries: PackedStringArray) -> void:
	if not label:
		return
	var text: String = tr(title_key) + ": "
	var names: PackedStringArray
	for index: int in countries.size():
		if index < MAX_FLAGS:
			text += GUILabel.get_flag_marker() + countries[index]
		names.push_back(_get_country_name(countries[index]))
	if countries.is_empty():
		text += tr(&"DIPLOMACY_MENU_NOBODY")
	elif countries.size() > MAX_FLAGS:
		text += " +%d" % (countries.size() - MAX_FLAGS)
	else:
		# GUILabel ignores a flag at the very end of the text
		text += " "
	label.set_text(text)
	label.set_tooltip_string("\n".join(names))
