class_name MilitaryParts
extends RefCounted

## Icons, portraits and controls for the military screen. The pictures are our own and stored as text, so they stay sharp
## at any size.

const TEXT_SIZE: int = 14
const SMALL_TEXT_SIZE: int = 13
const HEADING_SIZE: int = 17

const PORTRAIT_SIZE := Vector2(34, 40)

const _TEXTURE_SCALE: float = 4.0
const _SVG: String = (
	"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 %d %d\" fill=\"none\""
	+ " stroke=\"#2c1c10\" stroke-width=\"1.1\" stroke-linecap=\"round\" stroke-linejoin=\"round\">%s</svg>"
)

const _WHEEL: String = (
	"<circle cx=\"%s\" cy=\"%s\" r=\"5\" stroke-width=\"1.6\"/><circle cx=\"%s\" cy=\"%s\" r=\"1.2\" fill=\"#2c1c10\"/>"
)
const _WAVES: String = "<path stroke=\"#1f4a86\" d=\"M2 21c2-1.500 3.500-1.500 5 0s3.500 1.500 5 0 3.500-1.500 5 0 3.500 1.500 5 0\"/>"

# Unit types and, for all others, the categories they belong to
const _ICONS: Dictionary = {
	&"infantry": (
		"<path stroke=\"#6b3f1d\" stroke-width=\"2.600\" d=\"M5 21l5-6M19 21l-5-6\"/>"
		+ "<path stroke=\"#4d5560\" stroke-width=\"1.500\" d=\"M9 16L19 4M15 16L5 4\"/>"
		+ "<path stroke=\"#8a929c\" stroke-width=\"1\" d=\"M19 4l2-2.500M5 4L3 1.500\"/>"
	),
	&"irregular": (
		"<path stroke=\"#6b3f1d\" stroke-width=\"1.800\" d=\"M6 22L16 7\"/>"
		+ "<path stroke=\"#4d5560\" stroke-width=\"1.400\" d=\"M12.500 9c-.5-3 1-5 2.500-6.500M16 7l3-5M19 11c2-.5 3-2.500 4-5M12.500 9c2 2 4 2.500 6.500 2\"/>"
	),
	&"guard": (
		"<path fill=\"#2b2523\" d=\"M6 15C4 6 7 2 12 2s8 4 6 13c-4-2-8-2-12 0z\"/>"
		+ "<path fill=\"#e6d3ad\" d=\"M7 14.500c3-1.500 7-1.500 10 0 0 4-2 7-5 7s-5-3-5-7z\"/>"
		+ "<path stroke=\"#c9a14e\" stroke-width=\"1.500\" d=\"M7 16c1 4 3 5.500 5 5.500s4-1.500 5-5.500\"/>"
	),
	&"engineer": (
		"<path stroke=\"#6b3f1d\" stroke-width=\"1.800\" d=\"M6 20L17 6M18 20L8 8\"/>"
		+ "<path fill=\"#8a929c\" d=\"M4 10l3-6 5 1.500-4 4.500z\"/><path stroke=\"#4d5560\" stroke-width=\"2\" d=\"M12 4c4-1 8 2 9 6\"/>"
	),
	&"cavalry": (
		"<path fill=\"#8a5a2e\" d=\"M7 22c0-5 1-7 3-9l-5 2-2.500-3L9 5l1-3 2.500 2.500C18 6 20 12 19 22z\"/>"
		+ "<path stroke=\"#3a2413\" stroke-width=\"2.200\" d=\"M13 5c4 2 6 7 6 13\"/><circle cx=\"9.500\" cy=\"7.800\" r=\".7\" fill=\"#2c1c10\"/>"
	),
	&"support": (
		"<path fill=\"#8f7434\" d=\"M2 9l14-3.500 2 4.500-9 4z\"/><path stroke=\"#6b3f1d\" stroke-width=\"2\" d=\"M12 13l10 7\"/>"
		+ _WHEEL
	),
	&"special": (
		"<path fill=\"#6d7a4c\" d=\"M3 18l3-5h13l3 5-3 3H6z\"/><path fill=\"#7f8d5b\" d=\"M8 13l1-5h7l1 5z\"/>"
		+ "<path stroke-width=\"1.800\" d=\"M16 10h7\"/><path d=\"M7 18h11\"/>"
	),
	&"plane": (
		"<path fill=\"#c9a873\" d=\"M2 7h16v2.500H2zM4 14h13v2H4z\"/><path d=\"M5 9.500V14M15 9.500V14\"/>"
		+ "<path fill=\"#8a5a2e\" d=\"M7 10h8l7 1v2l-7 1H7z\"/><path stroke-width=\"1.500\" d=\"M6 8v8M21 8l1 6\"/>"
	),
	&"light_ship": (
		"<path fill=\"#6b3f1d\" d=\"M2 16h20l-3 4.500H5z\"/><path d=\"M9 16V2M15.500 16V4\"/>"
		+ "<path fill=\"#f0e4c6\" d=\"M5 4c3 1 5 1 7 0v5c-2 1-5 1-7 0zM12.500 6c2 1 4 1 6.500 0v7c-2.500 1-4.500 1-6.500 0zM5 10c3 1 5 1 7 0v4c-2 1-5 1-7 0z\"/>"
		+ _WAVES
	),
	&"big_ship": (
		"<path fill=\"#4a2a14\" d=\"M1 14h22l-3 6.500H4z\"/><path stroke=\"#e6d3ad\" stroke-width=\"1.300\" stroke-dasharray=\"1.200 1.800\" d=\"M4 17h16\"/>"
		+ "<path d=\"M6 14V3M12 14V1M18 14V3\"/>"
		+ "<path fill=\"#f0e4c6\" d=\"M3.500 5c2 .8 3.500.8 5 0v7c-1.500.8-3 .8-5 0zM9.500 3c2 .8 3.500.8 5 0v9c-1.500.8-3 .8-5 0zM15.500 5c2 .8 3.500.8 5 0v7c-1.500.8-3 .8-5 0z\"/>"
		+ _WAVES
	),
	&"steam_ship": (
		"<path fill=\"#5a636d\" d=\"M1 15h22l-3 5.500H4z\"/><path fill=\"#8a929c\" d=\"M6 11h11v4H6z\"/>"
		+ "<path fill=\"#7a2430\" d=\"M9 5h2.500v6H9zM13 6h2.500v5H13z\"/><path stroke-width=\"1.600\" d=\"M17 13h5M6 13H2\"/>"
		+ "<path stroke=\"#8b8790\" d=\"M10 3.500c2-2 4 0 6-2\"/>" + _WAVES
	),
	&"transport": (
		"<path fill=\"#6b3f1d\" d=\"M2 14h20l-3 6.500H5z\"/><path d=\"M12 14V2\"/>"
		+ "<path fill=\"#f0e4c6\" d=\"M6 4c4 1.500 8 1.500 12 0v7c-4 1.500-8 1.500-12 0z\"/>"
		+ "<path fill=\"#c9a873\" d=\"M4.500 11h3.500v3H4.500zM16 11h3.500v3H16z\"/>" + _WAVES
	),
	&"checked": (
		"<rect x=\"3\" y=\"3\" width=\"18\" height=\"18\" rx=\"2\" fill=\"#f4e8cb\" stroke=\"#6b4a1c\" stroke-width=\"2\"/>"
		+ "<path stroke=\"#7a2430\" stroke-width=\"3.200\" d=\"M7 12.500l4 4 6.500-9\"/>"
	),
	&"unchecked": (
		"<rect x=\"3\" y=\"3\" width=\"18\" height=\"18\" rx=\"2\" fill=\"#f4e8cb\" stroke=\"#6b4a1c\" stroke-width=\"2\"/>"
	),
}

# Names in the loaded game files which look different from the rest of their category
const _TYPE_ICONS: Dictionary = {
	"irregular": &"irregular",
	"guard": &"guard",
	"engineer": &"engineer",
	"artillery": &"support",
	"plane": &"plane",
	"commerce_raider": &"steam_ship",
	"ironclad": &"steam_ship",
	"monitor": &"steam_ship",
	"cruiser": &"steam_ship",
	"battleship": &"steam_ship",
	"dreadnought": &"steam_ship",
	"steam_transport": &"steam_ship",
}

# Faces like in an old engraving: paper and ink, only the uniform has a colour
const _GENERAL_COLOURS: Array[String] = ["#7a2430", "#24466b", "#2f5238", "#59514a"]
const _ADMIRAL_COLOURS: Array[String] = ["#1d2f4d", "#26344a"]
const _HAIR_COLOURS: Array[String] = ["#3a2413", "#5f4022", "#8c8479", "#2b2523", "#d8cfbd"]
const _HAIR: Array[String] = [
	"<path fill=\"%s\" d=\"M10.500 16c-1-7 2-10 6.500-10s7.500 3 6.500 10c-1-3-2-5-3-5.500-3 1-6 .5-7-.5-1 1-2 3-3 6z\"/>",
	"<path fill=\"%s\" d=\"M10 17c-1.500-2-1-4 0-5.500l1.500 1c0-1 .5-1.500 1-2l-.5 5zM24 17c1.500-2 1-4 0-5.500l-1.500 1c0-1-.5-1.500-1-2l.5 5z\"/>",
	"<path fill=\"%s\" d=\"M10.500 17C9 9 12 5.500 18 6c5 .5 6.500 5 5.500 11-.5-3-1-4.500-2-6-4 1.500-7 0-9 .5-1 1.500-1.500 3-2 5.500z\"/>",
]
const _BEARDS: Array[String] = [
	"",
	"<path fill=\"%s\" d=\"M12.500 20.500c1.500-1.800 3-1.800 4.500-.8 1.500-1 3-1 4.500.8-1.500 1-3 .8-4.500.2-1.500.6-3 .8-4.500-.2z\"/>",
	"<path fill=\"%s\" d=\"M10.500 15c0 4 .5 6.500 2.500 8l.5-3.500zM23.500 15c0 4-.5 6.500-2.500 8l-.5-3.500z\"/>",
	"<path fill=\"%s\" d=\"M10.700 16c0 7 2.500 11.500 6.300 11.500s6.300-4.500 6.300-11.500c-1 2.500-2 3.500-3.500 3.500-1-.8-4.600-.8-5.600 0-1.500 0-2.500-1-3.500-3.500z\"/>",
	"<path fill=\"%s\" d=\"M13 20.300c1.500-1.500 2.800-1.500 4-.7 1.200-.8 2.500-.8 4 .7-1 .8-2 .8-2.500.7l-.5 5h-2l-.5-5c-.5.1-1.500.1-2.500-.7z\"/>",
]
const _HATS: Array[String] = [
	"",
	"<path fill=\"#2b2523\" d=\"M5 11.500C8 9 12 3 17 3s9 6 12 8.500c-7-1.500-17-1.500-24 0z\"/><path stroke=\"#c9a14e\" d=\"M8 10.500C14 9 20 9 26 10.500\"/>",
	"<path fill=\"%s\" d=\"M10 11l.5-6h13l.5 6c-4-1.300-10-1.300-14 0z\"/><path fill=\"#2b2523\" d=\"M9.500 11.500c5-1.800 10-1.800 15 0l-2 1.500c-4-1-7-1-11 0z\"/>",
]

static var _textures: Dictionary


static func get_unit_icon(type: String, category: String) -> Texture2D:
	return get_icon(_TYPE_ICONS.get(type, StringName(category)))


static func get_icon(icon_name: StringName) -> Texture2D:
	if not _textures.has(icon_name):
		var drawing: String = _ICONS.get(icon_name, _ICONS[&"infantry"])
		if icon_name == &"support":
			drawing = drawing % [8, 16, 8, 16]
		_textures[icon_name] = _draw(drawing, Vector2i(24, 24), Vector2i(24, 24))
	return _textures[icon_name]


## The same leader always gets the same face.
static func get_portrait(leader_id: int, is_admiral: bool) -> Texture2D:
	var random := RandomNumberGenerator.new()
	random.seed = hash(leader_id * 7919 + 17)
	var colours: Array[String] = _ADMIRAL_COLOURS if is_admiral else _GENERAL_COLOURS
	var uniform: int = random.randi_range(0, colours.size() - 1)
	var hair_colour: int = random.randi_range(0, _HAIR_COLOURS.size() - 1)
	var hair: int = random.randi_range(0, _HAIR.size() - 1)
	var beard: int = random.randi_range(0, _BEARDS.size() - 1)
	# Admirals wear no shako
	var hat: int = random.randi_range(0, 1 if is_admiral else _HATS.size() - 1)
	var key: String = "%s %d %d %d %d %d" % [is_admiral, uniform, hair_colour, hair, beard, hat]
	if not _textures.has(key):
		_textures[key] = _draw(
			_draw_face(colours[uniform], _HAIR_COLOURS[hair_colour], hair, beard, hat),
			Vector2i(34, 40), Vector2i(PORTRAIT_SIZE)
		)
	return _textures[key]


static func _draw_face(uniform: String, hair_colour: String, hair: int, beard: int, hat: int) -> String:
	return (
		"<rect x=\".5\" y=\".5\" width=\"33\" height=\"39\" fill=\"#b9a57c\" stroke=\"none\"/>"
		# Shoulders, collar and epaulettes
		+ "<path fill=\"%s\" d=\"M2 40c0-7 4-10 10-11.500h10C28 30 32 33 32 40z\"/>" % uniform
		+ "<path fill=\"#e6d3ad\" d=\"M14 24v5l3 2.500 3-2.500v-5z\"/>"
		+ "<path fill=\"%s\" stroke=\"#c9a14e\" d=\"M12.500 28l4.500 4 4.500-4 1 3-5.500 4-5.500-4z\"/>" % uniform
		+ "<path stroke=\"#c9a14e\" stroke-width=\"2.600\" d=\"M4 34c1-2 3-3 5-3.500M30 34c-1-2-3-3-5-3.500\"/>"
		+ "<path stroke=\"#f3dc9a\" stroke-width=\"1.400\" stroke-dasharray=\".1 2.500\" d=\"M17 36v4\"/>"
		# The face
		+ "<path fill=\"#ecdcb8\" d=\"M11 14c0-5 2.500-7.500 6-7.500s6 2.500 6 7.500c0 6-2.500 11-6 11s-6-5-6-11z\"/>"
		+ "<path stroke-width=\".9\" d=\"M13 13.700c1-.6 2-.6 3 0M18 13.700c1-.6 2-.6 3 0M17 15v3l-1 .5\"/>"
		+ "<path stroke-width=\"1.300\" d=\"M14.500 15.400h.2M19.300 15.400h.2\"/><path stroke-width=\".9\" d=\"M15.300 21.700c1 .4 2.400.4 3.400 0\"/>"
		+ (_BEARDS[beard] % hair_colour if beard > 0 else "")
		+ _HAIR[hair] % hair_colour
		+ (_HATS[hat] % uniform if hat == 2 else _HATS[hat])
		+ "<rect x=\".7\" y=\".7\" width=\"32.600\" height=\"38.600\" stroke=\"#6b4a1c\" stroke-width=\"1.400\"/>"
	)


static func _draw(drawing: String, view_size: Vector2i, shown_size: Vector2i) -> Texture2D:
	var image := Image.new()
	var error: Error = image.load_svg_from_string(
		_SVG % [view_size.x, view_size.y, view_size.x, view_size.y, drawing], _TEXTURE_SCALE
	)
	if error != OK:
		push_warning("Failed to draw a picture for the military screen")
		return null
	# They are shown much smaller than they are drawn
	image.generate_mipmaps()
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	texture.set_size_override(shown_size)
	return texture

# Controls


static func create_label(text: String = "", colour: Color = OrnatePanel.INK, font_size: int = TEXT_SIZE) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = text
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", colour)
	return label


static func create_bold_label(text: String = "", font_size: int = TEXT_SIZE) -> Label:
	var label: Label = create_label(text, OrnatePanel.INK, font_size)
	label.add_theme_font_override(&"font", OrnatePanel.get_font(OrnatePanel.BOLD_WEIGHT))
	return label


static func create_button(text: String, action: Callable, font_size: int = TEXT_SIZE) -> Button:
	var button := Button.new()
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override(&"font_size", font_size)
	OrnatePanel.style_button(button, OrnatePanel.BUTTON_COLOUR, OrnatePanel.GOLD, 1, 3)
	for box_name: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
		var box: StyleBox = button.get_theme_stylebox(box_name)
		box.content_margin_left = 8
		box.content_margin_right = 8
	button.pressed.connect(action)
	return button


## A tab is disabled while it's open, see OrnatePanel.style_open_tab.
static func create_tab(action: Callable, font_size: int = TEXT_SIZE) -> Button:
	var button: Button = create_button("", action, font_size)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	OrnatePanel.style_open_tab(button)
	return button


static func create_check_box(text: String, action: Callable) -> CheckBox:
	var check_box := CheckBox.new()
	check_box.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	check_box.text = text
	check_box.focus_mode = Control.FOCUS_NONE
	check_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	check_box.add_theme_font_size_override(&"font_size", TEXT_SIZE)
	OrnatePanel.style_check_box(check_box)
	check_box.add_theme_icon_override(&"checked", get_icon(&"checked"))
	check_box.add_theme_icon_override(&"unchecked", get_icon(&"unchecked"))
	check_box.add_theme_constant_override(&"icon_max_width", 17)
	check_box.toggled.connect(action)
	return check_box


static func create_icon(icon_size: Vector2) -> TextureRect:
	var icon := TextureRect.new()
	icon.custom_minimum_size = icon_size
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


static func create_bar(colour: Color, bar_size: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.custom_minimum_size = bar_size
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override(
		&"background", OrnatePanel.make_box(Color(OrnatePanel.GOLD_DARK, 0.3), OrnatePanel.GOLD_DARK, 0, 1)
	)
	bar.add_theme_stylebox_override(&"fill", OrnatePanel.make_box(colour, OrnatePanel.GOLD_DARK, 0, 1))
	return bar


static func create_line() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(OrnatePanel.GOLD_DARK, 0.45)
	line.custom_minimum_size.y = 1.0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


## Adds a list which scrolls to parent and returns it.
static func add_scrolling_list(parent: Control, separation: int = 2) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override(&"margin_right", 6)
	scroll.add_child(margin)
	var list := VBoxContainer.new()
	list.add_theme_constant_override(&"separation", separation)
	margin.add_child(list)
	return list


static func clear(parent: Control) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


## Removes the last rows until there are at most count.
static func shorten(parent: Control, count: int) -> void:
	while parent.get_child_count() > count:
		var child: Node = parent.get_child(-1)
		parent.remove_child(child)
		child.queue_free()


static func convert_details(text: String) -> String:
	return OrnatePanel.convert_colour_codes(
		text.replace(MenuSingleton.get_tooltip_separator(), "\n\n").strip_edges()
	)
