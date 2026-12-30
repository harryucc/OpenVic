class_name OrnatePanel
extends PanelContainer

## Our own panels in the style of the 1830s: burgundy cloth in a gold frame, and parchment sheets. Everything is drawn
## here, without any image files, so it stays sharp at every size. Also has buttons and fonts to match.

enum Style {
	WINDOW, PARCHMENT, PLAQUE,
}

const GOLD := Color("c9a14e")
const GOLD_LIGHT := Color("f3dc9a")
const GOLD_DARK := Color("6b4a1c")
const OUTLINE := Color("170708")
const CLOTH_TOP := Color("5a1f28")
const CLOTH_BOTTOM := Color("35121a")
const PARCHMENT_COLOUR := Color("dccba3")
const PARCHMENT_EDGE_COLOUR := Color("a98f5f")
const INK := Color("2c1c10")
const FAINT_INK := Color("6b5638")
const CREAM := Color("f4e8cb")
const FAINT_CREAM := Color("bfa987")
const BUTTON_COLOUR := Color("5c2029")
const DARK_BUTTON_COLOUR := Color("2c0f15")

const FONT: FontFile = preload("res://assets/fonts/EBGaramond.ttf")
const NORMAL_WEIGHT: int = 500
const BOLD_WEIGHT: int = 700

# Colour codes used in the text the simulation makes, anything else goes back to the normal colour
const TEXT_COLOUR_CODES: Dictionary = {
	"Y": "#7d4c08", "G": "#1f6529", "R": "#9c1c14", "B": "#1f4a86",
}

const _TEXTURE_SCALE: float = 3.0
const _CORNER_SIZE: float = 46.0
const _SMALL_CORNER_SIZE: float = 16.0
const _PATTERN_SIZE := Vector2(40, 56)
const _PARCHMENT_EDGE: float = 14.0

const _SVG: String = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 %d %d\">%s</svg>"
# Acanthus scrolls for the top left corner, the other corners are mirrored
const _CORNER_PATHS: String = (
	"<path d=\"M5 5C20 5 32 8 41 5C37 13 29 14 22 12C27 17 26 23 20 23C16 23 15 18 18 17"
	+ "C13 17 13 24 17 27C12 26 11 24 12 22C14 29 13 37 5 41C8 32 5 20 5 5Z\"/>"
	+ "<path d=\"M23 23C28 24 31 28 30 33C28 30 25 29 23 30C24 27 24 25 23 23Z\"/>"
	+ "<circle cx=\"9.5\" cy=\"9.5\" r=\"2.6\"/>"
)
const _SMALL_CORNER_PATHS: String = (
	"<path d=\"M1 1H14C11 2 9 3 8 5C10 6 9 9 7 9C6 9 5 8 5 7C3 9 2 11 1 14Z\"/>"
)
# A repeating bud with leaves, like woven cloth
const _PATTERN_PATHS: String = (
	"<path d=\"M20 6C26 13 27 19 20 27C13 19 14 13 20 6Z\"/>"
	+ "<path d=\"M19 29C12 28 7 23 7 15C12 18 17 22 19 29ZM21 29C28 28 33 23 33 15C28 18 23 22 21 29Z\"/>"
	+ "<path d=\"M20 31C23 36 23 40 20 45C17 40 17 36 20 31Z\"/>"
	+ "<path d=\"M0 34C6 41 7 47 0 55ZM40 34C34 41 33 47 40 55Z\"/>"
	+ "<path d=\"M0 57C0 50 6 46 12 46C11 52 7 56 0 57ZM40 57C40 50 34 46 28 46C29 52 33 56 40 57Z\"/>"
)

const _CHECK_SIZE := Vector2(16, 16)
const _CHECK_PATHS: String = (
	"<circle cx=\"8\" cy=\"8\" r=\"6.5\" fill=\"#f4e8cb\" stroke=\"#6b4a1c\" stroke-width=\"1.5\"/>"
)
const _CHECKED_PATHS: String = _CHECK_PATHS + "<circle cx=\"8\" cy=\"8\" r=\"3.5\" fill=\"#7a2430\"/>"

static var _textures: Dictionary
static var _fonts: Dictionary

var _style: Style


func _init(style: Style = Style.PARCHMENT, margin: float = 10.0) -> void:
	_style = style
	var margins := StyleBoxEmpty.new()
	margins.set_content_margin_all(margin)
	add_theme_stylebox_override(&"panel", margins)
	# Only for the cloth, otherwise ornaments get a faint line from their opposite edge
	texture_repeat = (
		CanvasItem.TEXTURE_REPEAT_ENABLED if style == Style.WINDOW else CanvasItem.TEXTURE_REPEAT_DISABLED
	)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(queue_redraw)


func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	match _style:
		Style.WINDOW:
			_draw_cloth(area)
			_draw_frame(area)
			# Only at the top, the contents reach into the lower corners
			_draw_corners(area.grow(-3), _get_texture(&"corner", Vector2(46, 46), _CORNER_PATHS, GOLD), _CORNER_SIZE, 2)
		Style.PARCHMENT:
			_draw_parchment(area)
			_draw_corners(
				area.grow(-3), _get_texture(&"small_corner", Vector2(16, 16), _SMALL_CORNER_PATHS, GOLD_DARK),
				_SMALL_CORNER_SIZE
			)
		Style.PLAQUE:
			_draw_gradient(area, CLOTH_TOP.lightened(0.1), CLOTH_BOTTOM)
			_draw_frame(area)


func _draw_cloth(area: Rect2) -> void:
	_draw_gradient(area, CLOTH_TOP, CLOTH_BOTTOM)
	var pattern: Texture2D = _get_texture(&"pattern", _PATTERN_SIZE, _PATTERN_PATHS, Color.WHITE)
	if pattern:
		# Tiled by hand, as the texture is larger than it's drawn
		draw_texture_rect_region(
			pattern, area, Rect2(Vector2.ZERO, area.size * _TEXTURE_SCALE), Color(0.0, 0.0, 0.0, 0.16)
		)


func _draw_gradient(area: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(
		[area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)],
		[top, top, bottom, bottom]
	)


# A gold moulding with light from above, and a thin line inside it
func _draw_frame(area: Rect2) -> void:
	_draw_border(area, OUTLINE, OUTLINE, 1.0)
	_draw_border(area.grow(-1), GOLD_LIGHT, GOLD, 1.0)
	_draw_border(area.grow(-2), GOLD, GOLD_DARK, 1.0)
	_draw_border(area.grow(-3), GOLD_DARK, GOLD_LIGHT.darkened(0.2), 1.0)
	_draw_border(area.grow(-4), OUTLINE, OUTLINE, 1.0)
	_draw_border(area.grow(-6), GOLD_DARK, GOLD_DARK, 1.0)


func _draw_parchment(area: Rect2) -> void:
	draw_rect(area, PARCHMENT_COLOUR)
	# Darker towards the edges, like old paper
	var inner: Rect2 = area.grow(-minf(_PARCHMENT_EDGE, minf(area.size.x, area.size.y) / 2))
	var outer_points: PackedVector2Array = _get_corner_points(area)
	var inner_points: PackedVector2Array = _get_corner_points(inner)
	var edge := Color(PARCHMENT_EDGE_COLOUR, 0.55)
	var clear := Color(PARCHMENT_EDGE_COLOUR, 0.0)
	for index: int in 4:
		var next: int = (index + 1) % 4
		draw_polygon(
			[outer_points[index], outer_points[next], inner_points[next], inner_points[index]], [edge, edge, clear, clear]
		)
	_draw_border(area, OUTLINE, OUTLINE, 1.0)
	_draw_border(area.grow(-1), GOLD, GOLD_DARK, 1.0)


func _draw_border(area: Rect2, top_left: Color, bottom_right: Color, width: float) -> void:
	draw_rect(Rect2(area.position, Vector2(area.size.x, width)), top_left)
	draw_rect(Rect2(area.position, Vector2(width, area.size.y)), top_left)
	draw_rect(Rect2(area.position.x, area.end.y - width, area.size.x, width), bottom_right)
	draw_rect(Rect2(area.end.x - width, area.position.y, width, area.size.y), bottom_right)


func _draw_corners(area: Rect2, texture: Texture2D, corner_size: float, count: int = 4) -> void:
	if not texture:
		return
	var flips: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	var points: PackedVector2Array = _get_corner_points(area)
	for index: int in count:
		draw_set_transform(points[index], 0.0, flips[index])
		draw_texture_rect(texture, Rect2(Vector2.ZERO, Vector2.ONE * corner_size), false)
	draw_set_transform(Vector2.ZERO)


static func _get_corner_points(area: Rect2) -> PackedVector2Array:
	return [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]


# Null if it can't be drawn
static func _get_texture(texture_name: StringName, texture_size: Vector2, paths: String, colour: Color) -> Texture2D:
	if not _textures.has(texture_name):
		var content: String = "<g fill=\"#%s\">%s</g>" % [colour.to_html(false), paths]
		var image := Image.new()
		var error: Error = image.load_svg_from_string(
			_SVG % [texture_size.x, texture_size.y, texture_size.x, texture_size.y, content], _TEXTURE_SCALE
		)
		if error != OK:
			push_warning("Failed to draw the ornament ", texture_name)
		else:
			# They are shown smaller than they are drawn, which gives them jagged edges without this
			image.generate_mipmaps()
		_textures[texture_name] = ImageTexture.create_from_image(image) if error == OK else null
	return _textures[texture_name]


## The interface is stretched to the window, which makes everything too tall on a 16:10 screen. A control with this
## scale is as wide as it should be for its height again, so circles are round and small text and icons stay sharp.
static func get_even_scale(control: Control) -> Vector2:
	var stretch: Vector2 = control.get_viewport().get_final_transform().get_scale()
	return Vector2(stretch.y / stretch.x, 1.0) if stretch.x > 0.0 else Vector2.ONE


static func get_font(weight: int) -> Font:
	if not _fonts.has(weight):
		var font := FontVariation.new()
		font.base_font = FONT
		font.variation_opentype = { TextServerManager.get_primary_interface().name_to_tag("weight"): weight }
		_fonts[weight] = font
	return _fonts[weight]


## Gives everything inside the control the old-style font and scroll bars to match.
static func apply_theme(control: Control) -> void:
	var ornate_theme := Theme.new()
	ornate_theme.default_font = get_font(NORMAL_WEIGHT)
	ornate_theme.set_stylebox(&"scroll", &"VScrollBar", make_box(Color(GOLD_DARK, 0.3), Color(GOLD_DARK, 0.6), 4, 1))
	ornate_theme.set_stylebox(&"grabber", &"VScrollBar", make_box(BUTTON_COLOUR, GOLD, 4, 1))
	for grabber_name: StringName in [&"grabber_highlight", &"grabber_pressed"]:
		ornate_theme.set_stylebox(grabber_name, &"VScrollBar", make_box(BUTTON_COLOUR.lightened(0.12), GOLD, 4, 1))
	control.theme = ornate_theme


static func make_box(colour: Color, border_colour: Color, margin: float, border: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.border_color = border_colour
	box.set_border_width_all(border)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(margin)
	return box


static func style_button(
	button: Button, colour: Color = BUTTON_COLOUR, border_colour: Color = GOLD, border: int = 1, margin: float = 6.0
) -> void:
	button.add_theme_stylebox_override(&"normal", make_box(colour, border_colour, margin, border))
	button.add_theme_stylebox_override(&"hover", make_box(colour.lightened(0.12), border_colour, margin, border))
	button.add_theme_stylebox_override(&"pressed", make_box(colour.darkened(0.15), border_colour, margin, border))
	button.add_theme_stylebox_override(&"disabled", make_box(DARK_BUTTON_COLOUR, GOLD_DARK, margin, border))
	for colour_name: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
		button.add_theme_color_override(colour_name, CREAM)
	button.add_theme_color_override(&"font_disabled_color", FAINT_CREAM)


## For a tab which is open, and disabled so that it can't be clicked again.
static func style_open_tab(button: Button) -> void:
	var box: StyleBoxFlat = button.get_theme_stylebox(&"disabled").duplicate()
	box.bg_color = BUTTON_COLOUR.lightened(0.15)
	box.border_color = GOLD_LIGHT
	button.add_theme_stylebox_override(&"disabled", box)
	button.add_theme_color_override(&"font_disabled_color", CREAM)


static func style_line_edit(line_edit: LineEdit) -> void:
	line_edit.add_theme_stylebox_override(&"normal", make_box(PARCHMENT_COLOUR, GOLD_DARK, 5, 1))
	line_edit.add_theme_stylebox_override(&"focus", make_box(Color.TRANSPARENT, GOLD_LIGHT, 5, 1))
	for colour_name: StringName in [&"font_color", &"caret_color", &"clear_button_color"]:
		line_edit.add_theme_color_override(colour_name, INK)
	line_edit.add_theme_color_override(&"font_placeholder_color", FAINT_INK)


## For rows on parchment of which one can be picked.
static func style_check_box(check_box: CheckBox) -> void:
	for box_name: StringName in [&"normal", &"pressed"]:
		check_box.add_theme_stylebox_override(box_name, make_box(Color.TRANSPARENT, Color.TRANSPARENT, 2, 0))
	for box_name: StringName in [&"hover", &"hover_pressed"]:
		check_box.add_theme_stylebox_override(box_name, make_box(Color(GOLD_DARK, 0.18), Color.TRANSPARENT, 2, 0))
	for colour_name: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color",
	]:
		check_box.add_theme_color_override(colour_name, INK)
	check_box.add_theme_icon_override(&"radio_unchecked", _get_icon(&"unchecked", _CHECK_SIZE, _CHECK_PATHS))
	check_box.add_theme_icon_override(&"radio_checked", _get_icon(&"checked", _CHECK_SIZE, _CHECKED_PATHS))


static func _get_icon(icon_name: StringName, icon_size: Vector2, paths: String) -> Texture2D:
	var icon: ImageTexture = _get_texture(icon_name, icon_size, paths, INK) as ImageTexture
	if icon:
		icon.set_size_override(Vector2i(icon_size))
	return icon


## Keeps brackets in a text from being read as BBCode.
static func escape(text: String) -> String:
	return text.replace("[", "[lb]")


## Turns the colour codes in the simulation's texts, such as "§G+5%§!", into the ones RichTextLabel uses
static func convert_colour_codes(text: String) -> String:
	var parts: PackedStringArray = text.split(GUILabel.get_colour_marker())
	var result: String = escape(parts[0])
	for index: int in range(1, parts.size()):
		var part: String = parts[index]
		var colour: String = TEXT_COLOUR_CODES.get(part.left(1), "")
		if colour.is_empty():
			result += escape(part.substr(1))
		else:
			result += "[color=%s]%s[/color]" % [colour, escape(part.substr(1))]
	return result
