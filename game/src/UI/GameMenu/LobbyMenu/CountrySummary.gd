class_name CountrySummary
extends VBoxContainer

## What the player should know about a country before choosing it.

const _TEXT_SIZE: int = 15
const _NAME_SIZE: int = 22
const _FLAG_SIZE := Vector2(124, 80)
# So that a country with many subjects doesn't push everything else away
const _MAX_NAMES: int = 6

var _flag: TextureRect
var _name_label: Label
var _status_label: Label
var _sheet: OrnatePanel
var _rows: GridContainer


func _init() -> void:
	add_theme_constant_override(&"separation", 6)

	_flag = TextureRect.new()
	_flag.custom_minimum_size = _FLAG_SIZE
	_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_flag)
	_name_label = _add_label(self, "", OrnatePanel.GOLD_LIGHT, _NAME_SIZE)
	_name_label.add_theme_font_override(&"font", OrnatePanel.get_font(OrnatePanel.BOLD_WEIGHT))
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label = _add_label(self, "", OrnatePanel.CREAM, _TEXT_SIZE)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_sheet = OrnatePanel.new(OrnatePanel.Style.PARCHMENT, 10)
	_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_sheet)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet.add_child(scroll)
	_rows = GridContainer.new()
	_rows.columns = 2
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override(&"h_separation", 8)
	_rows.add_theme_constant_override(&"v_separation", 5)
	scroll.add_child(_rows)
	show_message("")


## Shows only a text, for when there is no country.
func show_message(text: String) -> void:
	_flag.texture = null
	_name_label.text = text
	_status_label.text = ""
	_sheet.modulate.a = 0.0


## [param country] is from MenuSingleton.get_diplomacy_menu_country_list, [param country_names] has the names of all
## countries by their identifiers.
func show_country(country: Dictionary, country_names: Dictionary[String, String]) -> void:
	var info: Dictionary = MenuSingleton.get_diplomacy_menu_country_info(country[&"identifier"])
	_flag.texture = CountryPicker.make_flag_texture(country)
	_name_label.text = country[&"name"]
	_status_label.text = tr(info[&"status"])
	_sheet.modulate.a = 1.0

	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_add_row("LOBBY_RANK", _get_rank_text(country[&"total_rank"]))
	_add_row("LOBBY_PRESTIGE", _get_rank_text(country[&"prestige_rank"]))
	_add_row("LOBBY_INDUSTRY", _get_rank_text(country[&"industrial_rank"]))
	_add_row("LOBBY_MILITARY", _get_rank_text(country[&"military_rank"]))
	_add_row("LOBBY_POPULATION", GUINode.int_to_string_suffixed(info[&"population"]))
	_add_row("LOBBY_GOVERNMENT", tr(info.get(&"government", "")))
	_add_row("LOBBY_PARTY", tr(info.get(&"party", "")))
	_add_row("LOBBY_CULTURE", tr(info.get(&"primary_culture", "")))
	_add_row("LOBBY_AT_WAR_WITH", _get_names(country[&"enemies"], country_names))
	_add_row("LOBBY_ALLIES", _get_names(info[&"allies"], country_names))
	_add_row("LOBBY_OVERLORD", _get_names(info[&"overlords"], country_names))
	_add_row("LOBBY_SUBJECTS", _get_names(info[&"subjects"], country_names))


func _get_rank_text(rank: int) -> String:
	return tr("LOBBY_RANK_VALUE").format({ "rank": rank })


func _get_names(identifiers: PackedStringArray, country_names: Dictionary[String, String]) -> String:
	var names: PackedStringArray
	for identifier: String in identifiers.slice(0, _MAX_NAMES):
		names.push_back(country_names.get(identifier, identifier))
	var text: String = ", ".join(names)
	if identifiers.size() > _MAX_NAMES:
		text += tr("LOBBY_MORE_NAMES").format({ "count": identifiers.size() - _MAX_NAMES })
	return text


# Leaves out what the country doesn't have
func _add_row(title: String, value: String) -> void:
	if value.is_empty():
		return
	var title_label: Label = _add_label(_rows, tr(title), OrnatePanel.FAINT_INK, _TEXT_SIZE)
	title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	title_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var value_label: Label = _add_label(_rows, value, OrnatePanel.INK, _TEXT_SIZE)
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _add_label(parent: Control, text: String, colour: Color, font_size: int) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	label.add_theme_color_override(&"font_color", colour)
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label
