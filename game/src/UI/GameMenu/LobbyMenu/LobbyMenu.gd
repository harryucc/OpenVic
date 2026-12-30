extends HBoxContainer


# REQUIREMENTS:
# * 1.4 Game Lobby Menu
# * SS-12

signal back_button_pressed
signal save_game_selected(save: SaveResource)
signal start_date_selected(index: int)

const _political_mapmode: String = "mapmode_political"
const _button_text_size: int = 16

@export var save_scene: PackedScene
@export_group("Nodes")
@export var game_select_start_date: BoxContainer
@export var game_select_save_tab: TabBar
@export var game_select_save_list: BoxContainer
@export var country_picker: CountryPicker
@export var country_summary: CountrySummary
@export var back_button: Button
@export var start_button: Button
@export var session_tag_line_edit: LineEdit
@export var session_tag_dialog: ConfirmationDialog
@export var delete_dialog: ConfirmationDialog
@export var map_view: MapView

var _id_to_tag: Array[StringName] = []
var _requested_node_to_delete: Control
var _start_date_index: int = -1
var _start_date_buttons: Array[Button]

# Whether the chosen start date is loaded, so that a country can be chosen
var _is_game_set_up: bool = false
var _is_starting_game: bool = false
# Country identifier - Dictionary from MenuSingleton.get_diplomacy_menu_country_list
var _countries: Dictionary[String, Dictionary]
var _country_names: Dictionary[String, String]
# Kept when another start date is chosen
var _chosen_country: String

# The name of the country below the mouse
var _hover_panel: OrnatePanel
var _hover_label: Label


func _ready() -> void:
	for button: Button in [back_button, start_button]:
		OrnatePanel.style_button(button)
		button.add_theme_font_size_override(&"font_size", _button_text_size)
	OrnatePanel.style_line_edit(session_tag_line_edit)
	_create_hover_panel()
	country_picker.country_picked.connect(_choose_country.bind(true))

	# The map is always there behind the menus, but shouldn't react to the mouse until it can be seen
	if is_visible_in_tree():
		_on_visibility_changed.call_deferred()
	else:
		map_view.disable_processing()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PREDELETE:
			_end_unstarted_game()


func _process(_delta: float) -> void:
	# The map doesn't notice when the mouse leaves it for one of the panels
	if _hover_panel.visible and get_viewport().gui_get_hovered_control() != null:
		_hide_hovered_country()


func _create_hover_panel() -> void:
	_hover_panel = OrnatePanel.new(OrnatePanel.Style.PARCHMENT, 7)
	OrnatePanel.apply_theme(_hover_panel)
	_hover_panel.top_level = true
	_hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_panel.hide()
	_hover_label = Label.new()
	_hover_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_hover_label.add_theme_color_override(&"font_color", OrnatePanel.INK)
	_hover_label.add_theme_font_size_override(&"font_size", _button_text_size)
	_hover_panel.add_child(_hover_label)
	add_child(_hover_panel)


func filter_for_tag(tag: StringName) -> void:
	for child: Control in game_select_save_list.get_children():
		if tag.is_empty():
			child.show()
		else:
			if tag == child.resource.session_tag:
				child.show()
			else:
				child.hide()


func _build_date_list() -> void:
	const bookmark_info_name_key: StringName = &"bookmark_name"
	const bookmark_info_date_key: StringName = &"bookmark_date"

	for bookmark_dict: Dictionary in GameSingleton.get_bookmark_info():
		var start_date := Button.new()
		start_date.text = "%s\n%s" % [
			tr(bookmark_dict.get(bookmark_info_name_key, "MISSING BOOKMARK NAME")),
			bookmark_dict.get(bookmark_info_date_key, "MISSING BOOKMARK DATE"),
		]
		start_date.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		start_date.focus_mode = Control.FOCUS_NONE
		start_date.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		start_date.add_theme_font_size_override(&"font_size", _button_text_size)
		OrnatePanel.style_button(start_date)
		OrnatePanel.style_open_tab(start_date)
		start_date.pressed.connect(_select_start_date.bind(_start_date_buttons.size()))
		_start_date_buttons.push_back(start_date)
		game_select_start_date.add_child(start_date)


# Loads the world as it was on that date, so that the map shows its countries
func _select_start_date(index: int) -> void:
	_start_date_index = index
	for button_index: int in _start_date_buttons.size():
		# The chosen one can't be clicked again, and is drawn as if it's lit
		_start_date_buttons[button_index].disabled = button_index == index
	start_date_selected.emit(index)

	_is_game_set_up = false
	start_button.disabled = true
	_hide_hovered_country()
	country_picker.clear()
	country_summary.show_message(tr("LOBBY_LOADING"))
	# Loading takes a moment during which nothing is drawn, so show the message first
	for frame: int in 2:
		await get_tree().process_frame
	if not is_visible_in_tree() or index != _start_date_index:
		return

	if GameSingleton.setup_game(index) != OK:
		push_error("Failed to setup game")
	_is_game_set_up = GameSingleton.is_bookmark_loaded()
	if not _is_game_set_up:
		country_summary.show_message(tr("LOBBY_LOADING_FAILED"))
		return

	_update_countries()


func _update_countries() -> void:
	_countries.clear()
	_country_names.clear()
	var countries: Array[Dictionary] = MenuSingleton.get_diplomacy_menu_country_list()
	for country: Dictionary in countries:
		_countries[country[&"identifier"]] = country
		_country_names[country[&"identifier"]] = country[&"name"]
	country_picker.set_countries(countries)

	if not _countries.has(_chosen_country):
		_chosen_country = PlayerSingleton.get_player_country_identifier()
	_choose_country(_chosen_country, true)


func _choose_country(identifier: String, move_map: bool) -> void:
	if not _is_game_set_up or not _countries.has(identifier):
		return
	_chosen_country = identifier
	PlayerSingleton.set_player_country_by_identifier(identifier)
	country_picker.select_country(identifier)
	country_summary.show_country(_countries[identifier], _country_names)
	start_button.disabled = false
	if move_map:
		var capital_position: Vector2 = PlayerSingleton.get_player_country_capital_position()
		# Zero if the country has no capital
		if capital_position != Vector2.ZERO:
			map_view.look_at_map_position(capital_position)


# When leaving the menu without starting
func _end_unstarted_game() -> void:
	if _is_game_set_up and not _is_starting_game:
		_is_game_set_up = false
		if GameSingleton.end_game_session() != OK:
			push_error("Failed to end game session")


func _set_political_mapmode() -> void:
	for index: int in GameSingleton.get_mapmode_count():
		if GameSingleton.get_mapmode_identifier(index) == _political_mapmode:
			GameSingleton.set_mapmode(index)
			return
	push_warning("There is no political map mode")


# Requirements
# * FS-8


func _build_save_list() -> void:
	game_select_save_tab.add_tab("All")
	for save_name: StringName in SaveManager._save_dictionary:
		var save: SaveResource = SaveManager._save_dictionary[save_name]
		var save_node := _create_save_node(save)
		game_select_save_list.add_child(save_node)
		if not _id_to_tag.has(save.session_tag):
			_id_to_tag.append(save.session_tag)
			game_select_save_tab.add_tab(save.session_tag)
	game_select_save_tab.visible = game_select_save_list.get_child_count() > 0


func _create_save_node(resource: SaveResource) -> Control:
	var save_node := save_scene.instantiate()
	save_node.resource = resource
	save_node.pressed.connect(_on_save_node_pressed.bind(save_node))
	save_node.request_to_delete.connect(_on_save_node_delete_requested.bind(save_node))
	return save_node


func _queue_clear_lists() -> void:
	var full_list := game_select_start_date.get_children()
	full_list.append_array(game_select_save_list.get_children())
	for child: Node in full_list:
		child.queue_free()
	_start_date_buttons.clear()
	game_select_save_tab.clear_tabs()
	_id_to_tag.clear()


# REQUIREMENTS:
# * SS-16
# * UIFUN-40


func _on_back_button_pressed() -> void:
	print("Returning to Main Menu.")
	SaveManager.current_session_tag = ""
	SaveManager.current_save = null
	back_button_pressed.emit()


# REQUIREMENTS:
# * SS-21


func _on_start_button_pressed() -> void:
	if not _is_game_set_up:
		return
	print("Starting new game.")
	if SaveManager.current_session_tag == "":
		# TODO: Get country tag as well
		var datetime := Time.get_datetime_dict_from_system()
		SaveManager.current_session_tag = "%s/%s/%s-%s:%s:%s" % [
			datetime["day"],
			datetime["month"],
			datetime["year"],
			datetime["hour"],
			datetime["minute"],
			datetime["second"],
		]
	if SaveManager.current_save == null and SaveManager.current_session_tag in _id_to_tag:
		session_tag_dialog.dialog_text = tr("Are you sure you want to override {session_tag} as a previous session?").format({ "session_tag": SaveManager.current_session_tag })
		session_tag_dialog.title = tr("Override {session_tag}").format({ "session_tag": SaveManager.current_session_tag })
		session_tag_dialog.popup_centered()
	else:
		_on_session_tag_dialog_confirmed()


# REQUIREMENTS:
# * SS-19


func _on_game_select_list_item_selected(index) -> void:
	print("Selected save game: ", index)
	save_game_selected.emit(index)


# If the date is double-clicked, start the game!


func _on_game_select_list_item_activated(index) -> void:
	_on_game_select_list_item_selected(index)
	_on_start_button_pressed()


func _on_session_tag_edit_text_submitted(new_text: String) -> void:
	SaveManager.current_session_tag = new_text
	_on_start_button_pressed()


func _on_session_tag_dialog_confirmed() -> void:
	# Game has to be setup (bookmark loaded) before opening the GameSession scene
	if not _is_game_set_up:
		push_error("Cannot start game, no start date loaded!")
		return

	_is_starting_game = true
	get_tree().change_scene_to_file("res://src/Systems/Session/GameSession.tscn")


func _on_save_node_delete_requested(node: Control) -> void:
	_requested_node_to_delete = node
	delete_dialog.dialog_text = tr("Are you sure you want to delete {file_name}?").format({ "file_name": _requested_node_to_delete.resource.save_name })
	delete_dialog.title = tr("Delete {file_name}").format({ "file_name": _requested_node_to_delete.resource.save_name })
	delete_dialog.popup_centered()


func _on_save_node_pressed(node: Control) -> void:
	if SaveManager.current_save != null and SaveManager.current_save == node.resource:
		SaveManager.current_session_tag = SaveManager.current_save.session_tag
		_on_start_button_pressed()
		return
	SaveManager.current_save = node.resource
	if SaveManager.current_save != null:
		session_tag_line_edit.text = SaveManager.current_save.session_tag
	else:
		session_tag_line_edit.text = ""
	start_button.disabled = not _is_game_set_up
	save_game_selected.emit(SaveManager.current_save)


func _on_game_select_save_tab_tab_changed(tab: int) -> void:
	if tab == 0:
		filter_for_tag(&"")
	else:
		filter_for_tag(_id_to_tag[tab - 1])


func _on_delete_dialog_confirmed() -> void:
	_requested_node_to_delete.resource.delete()
	_requested_node_to_delete.queue_free()


func _on_visibility_changed() -> void:
	# Also happens when the menu enters the scene, before its parts are set up
	if not is_node_ready():
		return
	if is_visible_in_tree():
		_build_date_list()
		_build_save_list()
		_set_political_mapmode()
		map_view.enable_processing()
		if not _start_date_buttons.is_empty():
			_select_start_date(0)
	elif not visible:
		_hide_hovered_country()
		map_view.disable_processing()
		_queue_clear_lists()
		country_picker.clear()
		_start_date_index = -1
		_end_unstarted_game()


func _on_map_view_province_hovered(province_number: int) -> void:
	var country: String = GameSingleton.get_province_owner_identifier(province_number) if _is_game_set_up else ""
	# The map can also move under the mouse while it's over one of the panels
	if not _countries.has(country) or get_viewport().gui_get_hovered_control() != null:
		_hide_hovered_country()
		return
	map_view.set_hovered_province_number(province_number)
	_hover_label.text = _country_names[country]
	_hover_panel.show()
	# Panels grow by themselves, but never shrink back
	_hover_panel.size = _hover_panel.get_combined_minimum_size()
	_hover_panel.position = map_view.get_mouse_position() + Vector2(18, 14)


func _hide_hovered_country() -> void:
	map_view.unset_hovered_province()
	_hover_panel.hide()


func _on_map_view_province_clicked(province_number: int) -> void:
	# Otherwise the arrow keys would still be used by the search box
	get_viewport().gui_release_focus()
	_choose_country(GameSingleton.get_province_owner_identifier(province_number), false)
