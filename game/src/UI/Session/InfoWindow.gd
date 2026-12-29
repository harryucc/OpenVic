class_name InfoWindow
extends PanelContainer

## Base of our own windows over the map: a title, a close button and a column which scrolls.
## Children fill the column and override _update, which is called when the game changed.

const BACKGROUND_COLOUR := Color(0.87, 0.85, 0.79)
const BORDER_COLOUR := Color(0.35, 0.3, 0.24)
const TEXT_COLOUR := Color(0.1, 0.08, 0.06)
const NOTE_COLOUR := Color(0.4, 0.36, 0.3)
const GOOD_COLOUR := Color(0.13, 0.42, 0.15)
const BAD_COLOUR := Color(0.62, 0.12, 0.1)

var _title_label: Label
var _column: VBoxContainer


func _init(window_size: Vector2 = Vector2(520, 440)) -> void:
	hide()
	custom_minimum_size = window_size
	var box := StyleBoxFlat.new()
	box.bg_color = BACKGROUND_COLOUR
	box.border_color = BORDER_COLOUR
	box.set_border_width_all(2)
	box.set_content_margin_all(10)
	add_theme_stylebox_override(&"panel", box)

	var rows := VBoxContainer.new()
	add_child(rows)
	var title_row := HBoxContainer.new()
	rows.add_child(title_row)
	_title_label = _add_label(title_row, "", TEXT_COLOUR, 18)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title_label.clip_text = true
	_add_button(title_row, "X", close)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rows.add_child(scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override(&"separation", 5)
	scroll.add_child(_column)


func _ready() -> void:
	GameSingleton.gamestate_updated.connect(_update)


func close() -> void:
	hide()


func _update() -> void:
	pass


func _clear(parent: Control = _column) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _add_text(text: String, colour: Color, font_size: int = 13) -> void:
	_add_label(_column, text, colour, font_size)


func _add_label(parent: Control, text: String, colour: Color, font_size: int) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	label.add_theme_color_override(&"font_color", colour)
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


# Without parent the button has to be added by the caller
func _add_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	_style_button(button)
	button.pressed.connect(action)
	if parent:
		parent.add_child(button)
	return button


func _style_button(button: Button) -> void:
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 13)
	if button is CheckBox:
		for colour_name: StringName in [
			&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color",
		]:
			button.add_theme_color_override(colour_name, TEXT_COLOUR)
