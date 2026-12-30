class_name CountryPicker
extends VBoxContainer

## A list of countries with a search box. Great powers come first, the others are in alphabetical order.

signal country_picked(identifier: String)

const _TEXT_SIZE: int = 15
const _ICON_SIZE := Vector2i(30, 19)

var _search_edit: LineEdit
var _list: ItemList
# These have the keys of MenuSingleton.get_diplomacy_menu_country_list
var _countries: Array[Dictionary]
var _selected_country: String


func _init() -> void:
	add_theme_constant_override(&"separation", 6)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "LOBBY_SEARCH"
	_search_edit.clear_button_enabled = true
	_search_edit.add_theme_font_size_override(&"font_size", _TEXT_SIZE)
	OrnatePanel.style_line_edit(_search_edit)
	_search_edit.text_changed.connect(func(_text: String) -> void: _update_list())
	_search_edit.text_submitted.connect(_on_search_submitted)
	add_child(_search_edit)

	var sheet := OrnatePanel.new(OrnatePanel.Style.PARCHMENT, 5)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(sheet)
	_list = ItemList.new()
	_list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_list.focus_mode = Control.FOCUS_NONE
	_list.fixed_icon_size = _ICON_SIZE
	_list.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_list.add_theme_font_size_override(&"font_size", _TEXT_SIZE)
	_style_list()
	_list.item_selected.connect(_on_item_selected)
	sheet.add_child(_list)


func set_countries(countries: Array[Dictionary]) -> void:
	_countries = countries.duplicate()
	_countries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a[&"is_great_power"] != b[&"is_great_power"]:
			return a[&"is_great_power"]
		if a[&"is_great_power"]:
			return a[&"total_rank"] < b[&"total_rank"]
		return a[&"name"].naturalnocasecmp_to(b[&"name"]) < 0
	)
	_update_list()


func clear() -> void:
	_search_edit.clear()
	set_countries([])


func select_country(identifier: String) -> void:
	_selected_country = identifier
	_list.deselect_all()
	for index: int in _list.item_count:
		if _list.get_item_metadata(index) == identifier:
			_list.select(index)
			_list.ensure_current_is_visible()
			return


static func make_flag_texture(country: Dictionary) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = GameSingleton.get_flag_sheet_texture()
	texture.region = country[&"flag_rect"]
	return texture


func _style_list() -> void:
	var empty := StyleBoxEmpty.new()
	for box_name: StringName in [&"panel", &"focus", &"cursor", &"cursor_unfocused"]:
		_list.add_theme_stylebox_override(box_name, empty)
	_list.add_theme_stylebox_override(
		&"hovered", OrnatePanel.make_box(Color(OrnatePanel.GOLD_DARK, 0.18), Color.TRANSPARENT, 2, 0)
	)
	for box_name: StringName in [
		&"selected", &"selected_focus", &"hovered_selected", &"hovered_selected_focus",
	]:
		_list.add_theme_stylebox_override(
			box_name, OrnatePanel.make_box(OrnatePanel.BUTTON_COLOUR, OrnatePanel.GOLD, 2, 1)
		)
	for colour_name: StringName in [&"font_color", &"font_hovered_color"]:
		_list.add_theme_color_override(colour_name, OrnatePanel.INK)
	for colour_name: StringName in [&"font_selected_color", &"font_hovered_selected_color"]:
		_list.add_theme_color_override(colour_name, OrnatePanel.CREAM)
	_list.add_theme_color_override(&"guide_color", Color.TRANSPARENT)


func _update_list() -> void:
	_list.clear()
	var search: String = _search_edit.text.strip_edges().to_lower()
	var last_heading: String = ""
	for country: Dictionary in _countries:
		if search and not (country[&"name"].to_lower().contains(search) or country[&"identifier"].to_lower() == search):
			continue
		var heading: String = "LOBBY_GREAT_POWERS" if country[&"is_great_power"] else "LOBBY_OTHER_COUNTRIES"
		if heading != last_heading:
			last_heading = heading
			_add_heading(tr(heading))
		var index: int = _list.add_item(country[&"name"], make_flag_texture(country))
		_list.set_item_metadata(index, country[&"identifier"])
		_list.set_item_tooltip_enabled(index, false)
	if _list.item_count == 0 and search:
		_add_heading(tr("LOBBY_NO_COUNTRIES_FOUND"))
	select_country(_selected_country)


func _add_heading(text: String) -> void:
	var index: int = _list.add_item(text, null, false)
	_list.set_item_custom_fg_color(index, OrnatePanel.FAINT_INK)
	_list.set_item_metadata(index, "")
	_list.set_item_tooltip_enabled(index, false)


func _on_item_selected(index: int) -> void:
	country_picked.emit(_list.get_item_metadata(index))


# Picks the first country in the list
func _on_search_submitted(_text: String) -> void:
	for index: int in _list.item_count:
		if _list.is_item_selectable(index):
			_on_item_selected(index)
			return
