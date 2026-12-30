class_name OrnatePopup
extends OrnatePanel

## A sheet of parchment with details, which comes up beside a window while the mouse is over something in it.
## Add it to a control which covers the screen, then call watch for everything that has details.

const TITLE_COLOUR: String = "#7a1f2b"
const WIDTH: float = 290.0
const GAP: float = 6.0
# Of the controls which are watched
const _TEXT_META: StringName = &"ornate_popup_text"

# What it is about, null if it's hidden
var _target: Control
var _window: Control
var _text: RichTextLabel


## [param window] is what the popup is placed next to.
func _init(window: Control) -> void:
	super(Style.PARCHMENT, 11)
	_window = window
	hide()
	z_index = 20
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	apply_theme(self)

	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Without a width the text asks for one letter a line
	_text.custom_minimum_size.x = WIDTH - 22
	_text.add_theme_font_override(&"normal_font", get_font(NORMAL_WEIGHT))
	_text.add_theme_font_override(&"bold_font", get_font(BOLD_WEIGHT))
	_text.add_theme_font_size_override(&"normal_font_size", 14)
	_text.add_theme_font_size_override(&"bold_font_size", 16)
	_text.add_theme_color_override(&"default_color", INK)
	add_child(_text)
	minimum_size_changed.connect(_fit)
	resized.connect(_place)


## Shows the popup while the mouse is over the control. The text comes from set_text.
func watch(control: Control) -> void:
	control.mouse_entered.connect(_open.bind(control))
	control.mouse_exited.connect(_close.bind(control))
	control.hidden.connect(_close.bind(control))


## [param title] is plain text and [param details] is BBCode, see OrnatePanel.escape. Without both there is no popup.
func set_text(control: Control, title: String, details: String = "") -> void:
	var text: String = ""
	if title:
		text = "[b][color=%s]%s[/color][/b]" % [TITLE_COLOUR, escape(title)]
	if details:
		text += ("\n" if text else "") + details
	control.set_meta(_TEXT_META, text)
	if control == _target:
		_open(control)


## For controls which are about to be freed.
func forget(control: Control) -> void:
	_close(control)


func close() -> void:
	_target = null
	hide()


func _open(control: Control) -> void:
	# Also without a text, as it can get one while the mouse stays there
	_target = control
	var text: String = control.get_meta(_TEXT_META, "")
	if text.is_empty():
		hide()
		return
	if _text.text != text:
		_text.text = text
	show()
	_fit()


func _close(control: Control) -> void:
	if control == _target:
		close()


# Panels grow by themselves, but never shrink back
func _fit() -> void:
	scale = get_even_scale(self)
	size = get_combined_minimum_size()
	_place()


func _place() -> void:
	if not _target:
		return
	var screen: Vector2 = get_parent_area_size()
	var width: float = size.x * scale.x
	var x: float = _window.global_position.x + _window.size.x * _window.scale.x + GAP
	if x + width + GAP > screen.x:
		# On the other side if there is no space, or at least within the screen
		x = _window.global_position.x - width - GAP
		if x < GAP:
			x = screen.x - width - GAP
	global_position = Vector2(
		x,
		clampf(_target.global_position.y - 12.0, GAP, maxf(screen.y - size.y - GAP, GAP))
	)
