class_name InfoWindow
extends OrnatePanel

## Base of our own windows over the map: a title, a close button and a column which scrolls.
## Children fill the column and override _update, which is called when the game changed.

const TEXT_COLOUR := INK
const NOTE_COLOUR := FAINT_INK
const GOOD_COLOUR := Color("1f6529")
const BAD_COLOUR := Color("9c1c14")

const TEXT_SIZE: int = 15
const HEADING_SIZE: int = 18
const _TITLE_SIZE: int = 21

var _title_label: Label
var _column: VBoxContainer


func _init(window_size: Vector2 = Vector2(520, 440)) -> void:
	super(Style.WINDOW, 14)
	hide()
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = window_size
	apply_theme(self)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 8)
	add_child(rows)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override(&"separation", 8)
	rows.add_child(title_row)
	# Room for the ornaments in the corners
	title_row.add_child(_make_space(74))
	var plaque := OrnatePanel.new(Style.PLAQUE, 7)
	plaque.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(plaque)
	_title_label = _add_label(plaque, "", GOLD_LIGHT, _TITLE_SIZE)
	_title_label.add_theme_font_override(&"font", get_font(BOLD_WEIGHT))
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title_label.clip_text = true
	var close_button: Button = _add_button(title_row, "X", close)
	close_button.custom_minimum_size = Vector2(32, 32)
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(_make_space(34))

	var sheet := OrnatePanel.new(Style.PARCHMENT, 13)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(sheet)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override(&"separation", 4)
	var column_margin := MarginContainer.new()
	column_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column_margin.add_theme_constant_override(&"margin_right", 8)
	column_margin.add_child(_column)
	scroll.add_child(column_margin)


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


func _add_text(text: String, colour: Color, font_size: int = TEXT_SIZE) -> void:
	_add_label(_column, text, colour, font_size)


# The title of a part of the window, with a line above it
func _add_heading(text: String, parent: Control = _column) -> Label:
	var line := ColorRect.new()
	line.color = Color(GOLD_DARK, 0.6)
	line.custom_minimum_size.y = 1.0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	return _add_label(parent, text, TEXT_COLOUR, HEADING_SIZE)


func _add_label(parent: Control, text: String, colour: Color, font_size: int) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	label.add_theme_color_override(&"font_color", colour)
	label.add_theme_font_size_override(&"font_size", font_size)
	if font_size >= HEADING_SIZE:
		label.add_theme_font_override(&"font", get_font(BOLD_WEIGHT))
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
	button.add_theme_font_size_override(&"font_size", TEXT_SIZE)
	if button is CheckBox:
		style_check_box(button)
	else:
		style_button(button, BUTTON_COLOUR, GOLD, 1, 3)
		for box_name: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
			var box: StyleBox = button.get_theme_stylebox(box_name)
			box.content_margin_left = 10
			box.content_margin_right = 10


static func _make_space(width: float) -> Control:
	var space := Control.new()
	space.custom_minimum_size.x = width
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return space
