extends GUINode

## The production screen: every state on the left, and the factories of the selected one on the right.
## All of it is our own, nothing comes from the Victoria 2 interface files.

const FactoryCard = preload("res://src/UI/Session/FactoryCard.gd")

const _screen: NationManagement.Screen = NationManagement.Screen.PRODUCTION

enum Column { STATE, FACTORIES, WORKERS, UNEMPLOYED, PROFIT }

const COLUMN_TITLES: PackedStringArray = [
	"FACTORY_COLUMN_STATE", "FACTORY_COLUMN_LEVELS", "FACTORY_COLUMN_WORKERS", "FACTORY_COLUMN_UNEMPLOYED",
	"FACTORY_COLUMN_PROFIT",
]
const COLUMN_KEYS: Array[StringName] = [&"name", &"level_count", &"employees", &"unemployed", &"profit"]
const COLUMN_WIDTHS: PackedInt32Array = [130, 60, 70, 80, 60]

const BACKGROUND_COLOUR := Color(0.87, 0.85, 0.79)
const BORDER_COLOUR := Color(0.35, 0.3, 0.24)
const TEXT_COLOUR := Color(0.1, 0.08, 0.06)
const NOTE_COLOUR := Color(0.4, 0.36, 0.3)
const SELECTED_COLOUR := Color(0.72, 0.62, 0.45)

const MARGIN: float = 8.0
const DEFAULT_TOP: float = 110.0
const MAX_SIZE := Vector2(1060, 760)
const STATE_LIST_WIDTH: float = 420.0

var _active: bool = false
var _selected_province: int = -1
var _sort_column: Column = Column.FACTORIES
var _sort_descending: bool = true
var _is_updating_tree: bool = false

var _panel: PanelContainer
var _state_tree: Tree
# The capital's province number - TreeItem
var _state_items: Dictionary
var _state_label: Label
var _build_note_label: Label
var _no_factories_label: Label
var _factory_list: VBoxContainer
var _build_title_label: Label
var _build_list: VBoxContainer
# Building type index - FactoryCard
var _cards: Dictionary
# Building type index - Button
var _build_buttons: Dictionary


func _ready() -> void:
	# Only the panel should stop clicks, the map can be used around it
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_panel()
	resized.connect(_update_layout)

	GameSingleton.gamestate_updated.connect(_update_info)
	Events.NationManagementScreens.update_active_nation_management_screen.connect(_on_update_active_nation_management_screen)
	_update_info()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_TRANSLATION_CHANGED:
			_update_info()


func _on_update_active_nation_management_screen(active_screen: NationManagement.Screen) -> void:
	_active = active_screen == _screen
	_update_info()
	if _active:
		_update_layout()


func _create_panel() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override(&"panel", _make_box(BACKGROUND_COLOUR, 2, 10))
	add_child(_panel)

	var column := VBoxContainer.new()
	_panel.add_child(column)
	var title_row := HBoxContainer.new()
	column.add_child(title_row)
	var title_label: Label = _add_label(title_row, 20, TEXT_COLOUR)
	title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT
	title_label.text = "FACTORY_SCREEN_TITLE"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close_button := Button.new()
	close_button.text = "X"
	close_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.pressed.connect(Events.NationManagementScreens.close_nation_management_screen.bind(_screen))
	title_row.add_child(close_button)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override(&"separation", 10)
	column.add_child(row)
	_create_state_tree(row)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(details)

	_state_label = _add_label(details, 17, TEXT_COLOUR)
	_no_factories_label = _add_label(details, 13, NOTE_COLOUR)
	_factory_list = VBoxContainer.new()
	details.add_child(_factory_list)
	_build_title_label = _add_label(details, 15, TEXT_COLOUR)
	_build_note_label = _add_label(details, 13, NOTE_COLOUR)
	_build_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_list = VBoxContainer.new()
	_build_list.add_theme_constant_override(&"separation", 2)
	details.add_child(_build_list)


func _create_state_tree(parent: Control) -> void:
	_state_tree = Tree.new()
	_state_tree.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_state_tree.custom_minimum_size.x = STATE_LIST_WIDTH
	_state_tree.columns = Column.size()
	_state_tree.column_titles_visible = true
	_state_tree.hide_root = true
	_state_tree.select_mode = Tree.SELECT_ROW
	_state_tree.focus_mode = Control.FOCUS_NONE
	_state_tree.add_theme_stylebox_override(&"panel", _make_box(BACKGROUND_COLOUR.lightened(0.3), 1, 2))
	for style: StringName in [&"selected", &"selected_focus", &"hovered_selected", &"hovered_selected_focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = SELECTED_COLOUR
		_state_tree.add_theme_stylebox_override(style, box)
	for colour: StringName in [
		&"font_color", &"font_selected_color", &"font_hovered_color", &"font_hovered_selected_color",
	]:
		_state_tree.add_theme_color_override(colour, TEXT_COLOUR)
	_state_tree.add_theme_font_size_override(&"font_size", 13)
	_state_tree.add_theme_font_size_override(&"title_button_font_size", 12)
	for index: int in Column.size():
		_state_tree.set_column_custom_minimum_width(index, COLUMN_WIDTHS[index])
		_state_tree.set_column_expand(index, index == Column.STATE)
		_state_tree.set_column_clip_content(index, true)
	_state_tree.create_item()
	_state_tree.item_selected.connect(_on_state_selected)
	_state_tree.column_title_clicked.connect(_on_column_title_clicked)
	parent.add_child(_state_tree)


# Below the top bar, which is the parent of this node
func _update_layout() -> void:
	var top: float = DEFAULT_TOP
	var top_bar_background: Control = get_node_or_null(^"../topbar/topbar_bg") as Control
	if top_bar_background and top_bar_background.size.y > 0.0:
		top = (get_global_transform().affine_inverse() * top_bar_background.get_global_rect().end).y
	top += MARGIN
	_panel.position = Vector2(MARGIN, top)
	_panel.size = (size - Vector2(MARGIN * 2.0, top + MARGIN)).min(MAX_SIZE).max(Vector2(400, 200))


func _update_info() -> void:
	if not _active or not _panel:
		hide()
		return
	show()
	_update_states()
	_update_details()


func _update_states() -> void:
	var states: Array[Dictionary] = MenuSingleton.get_production_menu_state_list()
	var key: StringName = COLUMN_KEYS[_sort_column]
	states.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a[key] == b[key]:
			return a[&"name"] < b[&"name"]
		return a[key] > b[key] if _sort_descending else a[key] < b[key]
	)

	_is_updating_tree = true
	for index: int in Column.size():
		_state_tree.set_column_title(index, tr(COLUMN_TITLES[index]))
	var is_known: Dictionary
	for index: int in states.size():
		var state: Dictionary = states[index]
		var province_number: int = state[&"province_number"]
		is_known[province_number] = true
		var item: TreeItem = _state_items.get(province_number)
		if not item:
			item = _state_tree.create_item()
			item.set_metadata(Column.STATE, province_number)
			_state_items[province_number] = item
		var existing: TreeItem = _state_tree.get_root().get_child(index)
		if existing != item:
			item.move_before(existing)
		item.set_text(Column.STATE, state[&"name"])
		var is_empty: bool = state[&"factory_count"] == 0
		item.set_text(Column.FACTORIES, "-" if is_empty else "%d%s" % [
			state[&"level_count"], " +" if state[&"is_building"] else "",
		])
		item.set_text(Column.WORKERS, "-" if is_empty else GUINode.int_to_string_commas(state[&"employees"]))
		item.set_text(Column.UNEMPLOYED, GUINode.int_to_string_commas(state[&"unemployed"]))
		item.set_text(Column.PROFIT, "-" if is_empty else "%+.1f" % state[&"profit"])
	for province_number: int in _state_items.keys():
		if not is_known.has(province_number):
			_state_items[province_number].free()
			_state_items.erase(province_number)

	if not is_known.has(_selected_province):
		_selected_province = states[0][&"province_number"] if states else -1
	if _state_items.has(_selected_province):
		_state_items[_selected_province].select(Column.STATE)
	_is_updating_tree = false


func _update_details() -> void:
	var state: Dictionary = {}
	if _selected_province >= 0:
		state = MenuSingleton.get_production_menu_state_info(_selected_province)
	_state_label.text = state.get(&"name", "")

	var factories: Array = state.get(&"factories", [])
	_no_factories_label.text = tr(&"FACTORY_NONE")
	_no_factories_label.visible = factories.is_empty()
	# Cards and buttons are kept while the game runs, as replacing one while it's being clicked would lose the click
	_remove_missing(_cards, factories)
	for factory: Dictionary in factories:
		var type: int = factory[&"type"]
		if not _cards.has(type):
			_cards[type] = FactoryCard.new()
			_factory_list.add_child(_cards[type])
		_cards[type].set_factory(_selected_province, factory)

	var reason: String = state.get(&"cannot_build_reason", "")
	var buildable: Array = state.get(&"buildable", [])
	_build_title_label.text = tr(&"FACTORY_BUILD_TITLE")
	if reason:
		_build_note_label.text = tr(reason)
	elif buildable.is_empty():
		_build_note_label.text = tr(&"FACTORY_NOTHING_TO_BUILD")
	else:
		_build_note_label.text = tr(&"FACTORY_BUILD_NOTE")
	_remove_missing(_build_buttons, buildable)
	for option: Dictionary in buildable:
		_update_build_button(option)


func _remove_missing(controls: Dictionary, wanted: Array) -> void:
	var is_wanted: Dictionary
	for entry: Dictionary in wanted:
		is_wanted[entry[&"type"]] = true
	for type: int in controls.keys():
		if not is_wanted.has(type):
			controls[type].queue_free()
			controls.erase(type)


func _update_build_button(option: Dictionary) -> void:
	var type: int = option[&"type"]
	if not _build_buttons.has(type):
		var new_button := Button.new()
		new_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		new_button.focus_mode = Control.FOCUS_NONE
		new_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		new_button.clip_text = true
		new_button.add_theme_font_size_override(&"font_size", 13)
		new_button.pressed.connect(func() -> void: PlayerSingleton.build_factory(_selected_province, type))
		_build_list.add_child(new_button)
		_build_buttons[type] = new_button

	var button: Button = _build_buttons[type]
	button.text = tr(&"FACTORY_BUILD_OPTION").format({
		"name": option[&"name"],
		"good": option[&"good"],
		"cost": roundi(option[&"total_cost"]),
		"margin": "%+d%%" % roundi(option[&"profit_margin"] * 100.0),
	})
	button.disabled = not option[&"can_afford"]
	var needs: PackedStringArray
	for good: Dictionary in option[&"needed_goods"]:
		needs.push_back("%s: %.2f" % [good[&"name"], good[&"quantity"]])
	button.tooltip_text = "%s\n\n%s\n%s\n%s" % [
		FactoryCard.describe_costs(option),
		tr(&"FACTORY_DAILY_NEEDS"),
		"\n".join(needs) if needs else "-",
		tr(&"FACTORY_WORKERS_PER_LEVEL").format({ "count": GUINode.int_to_string_commas(option[&"max_employees"]) }),
	]


func _on_state_selected() -> void:
	if _is_updating_tree:
		return
	var item: TreeItem = _state_tree.get_selected()
	if item:
		_selected_province = item.get_metadata(Column.STATE)
		_update_details()


func _on_column_title_clicked(column: int, mouse_button_index: int) -> void:
	if mouse_button_index != MOUSE_BUTTON_LEFT:
		return
	if column == _sort_column:
		_sort_descending = not _sort_descending
	else:
		_sort_column = column as Column
		_sort_descending = column != Column.STATE
	_update_states()


func _add_label(parent: Control, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_color_override(&"font_color", colour)
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


static func _make_box(colour: Color, border_width: int, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.border_color = BORDER_COLOUR
	box.set_border_width_all(border_width)
	box.set_content_margin_all(margin)
	return box
