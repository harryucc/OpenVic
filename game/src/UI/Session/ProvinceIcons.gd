extends RefCounted

## Our own icons for the province window, stored as text so that they stay sharp at any size.

const _SVG: String = (
	"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"24\" viewBox=\"0 0 24 24\" fill=\"none\""
	+ " stroke=\"#2c1c10\" stroke-width=\"1.1\" stroke-linecap=\"round\" stroke-linejoin=\"round\">%s</svg>"
)
# The width and height of the drawings
const _GRID: float = 24.0

# A sack which is filled with something, and a bale
const _SACK: String = (
	"<path fill=\"#c9a873\" d=\"M5 10c-2 5-2 9 0 11 3 1.500 11 1.500 14 0 2-2 2-6 0-11z\"/>"
	+ "<path fill=\"%s\" d=\"M5 10c0-4 3-6 7-6s7 2 7 6c-3 1.800-11 1.800-14 0z\"/>"
)
const _BARS: String = (
	"<path fill=\"%s\" d=\"M8 10l1.500-5h5L16 10zM2 19l1.500-6h7L12 19zM12 19l1.500-6h7L22 19z\"/>"
)
const _LOGS: String = (
	"<path fill=\"%s\" d=\"M4 9l12-5 4 4-12 6zM3 18l13-6 5 4-13 6z\"/>"
	+ "<circle fill=\"%s\" cx=\"6\" cy=\"11.500\" r=\"3\"/><circle fill=\"%s\" cx=\"5.500\" cy=\"18.800\" r=\"3\"/>"
)
const _LEAVES: String = (
	"<path fill=\"%s\" d=\"M12 21C3 18 3 9 5 4c6 2 8 8 7 17zM12 21c-1-8 2-12 8-13 1 6-1 12-8 13z\"/>"
	+ "<path d=\"M12 21C10 15 8 10 6.500 7M12 21c1.500-4 3.500-7 6-10\"/>"
)

# Good or name - drawing
const _DRAWINGS: Dictionary = {
	# Goods which are farmed or mined
	&"grain": (
		"<path stroke=\"#8a5a14\" d=\"M12 22V9M7.500 22C8 17 7 13 5 10M16.500 22c-.5-5 .5-9 2.500-12\"/>"
		+ "<g fill=\"#e6b53c\"><path d=\"M12 2c2 2 2 5 0 7-2-2-2-5 0-7zM12 9c1-2 3-3 4-2.500 0 2-2 4-4 4.500"
		+ "zM12 9c-1-2-3-3-4-2.500 0 2 2 4 4 4.500z\"/><path d=\"M4 3.500c2.200 1.500 2.700 4 1.500 6.500C3.200 8.500"
		+ " 2.800 6 4 3.500zM20 3.500c-2.200 1.500-2.700 4-1.500 6.500 2.300-1.500 2.700-4 1.500-6.500z\"/></g>"
	),
	&"cattle": (
		"<path fill=\"#8d5a35\" d=\"M3 9c0-1.500 1-2.500 3-2.500h9l2-2.500 1 2 3 .5c.8 1.500 1 3 .5 4.500L18 11.500V20h-2v-5"
		+ "H8v5H6v-6c-1.500-1-2-3-2-5l-1 5\"/><path fill=\"#f1e4c8\" d=\"M8 7h4c.5 2-1 4-2.500 4S7.500 9 8 7z\"/>"
	),
	&"fish": (
		"<path fill=\"#7fa3b5\" d=\"M2 12c4-6 11-6 15-1l5-4c-1 3-1 7 0 10l-5-4c-4 5-11 5-15-1z\"/>"
		+ "<circle fill=\"#2c1c10\" cx=\"6.500\" cy=\"11\" r=\".8\"/><path d=\"M10 8.500c1.500 2 1.500 5 0 7\"/>"
	),
	&"fruit": (
		"<path fill=\"#b8322a\" d=\"M12 8c-3-2.500-8-.5-8 5 0 4 3 8 5.500 8 1 0 1.500-.5 2.500-.5s1.500.5 2.500.5"
		+ "c2.500 0 5.500-4 5.500-8 0-5.500-5-7.500-8-5z\"/><path d=\"M12 8c0-2 .5-4 2-5\"/>"
		+ "<path fill=\"#5b8a3a\" d=\"M13 6c1-3 4-3.500 6-3-.5 2.500-3 4-6 3z\"/>"
	),
	&"wool": (
		"<path d=\"M8 17v4M15 17v4\"/><path fill=\"#f3ecd9\" d=\"M6 17c-3 0-4-3-2-5-1-3 2-5 4-4 1-2.500 5-2.500 6 0"
		+ " 3-1 5 2 4 4 1 3-1 5-4 5z\"/><path fill=\"#5a4a3e\" d=\"M16 8c2-1.500 5-1 6 1 0 2-1.500 3.500-3.500 3.500S16 10 16 8z\"/>"
	),
	&"cotton": (
		"<path stroke=\"#6b4a1c\" d=\"M12 22v-7M12 19c-2 0-4-1-5-3\"/><path fill=\"#fbf7ec\" d=\"M12 15c-3 2-7 0-6-4"
		+ "-2-3 1-6 4-5 1-3 5-3 5 0 3-.5 5 2 3.500 5 1 4-3.500 6-6.500 4z\"/><path fill=\"#8a6a35\" d=\"M8 14.500l4 2.500 4-2.500-4-3z\"/>"
	),
	&"dye": (
		"<path fill=\"#d8c08c\" d=\"M4 10h16l-2 10H6z\"/><ellipse fill=\"#4a3b8f\" cx=\"12\" cy=\"10\" rx=\"8\" ry=\"3\"/>"
		+ "<path fill=\"#a8324f\" d=\"M12 1.500c2 3 3 4 3 5.500a3 3 0 0 1-6 0c0-1.500 1-2.500 3-5.500z\"/>"
	),
	&"silk": (
		"<path fill=\"#c98ab0\" d=\"M4 5c5-3 11 3 16 0v5c-5 3-11-3-16 0z\"/>"
		+ "<path fill=\"#e2b3cf\" d=\"M4 10c5-3 11 3 16 0v9c-5 3-11-3-16 0zM9 9.500v9M15 11v9\"/>"
	),
	&"tea": _LEAVES % "#5f8f3e",
	&"tobacco": _LEAVES % "#9a6b2c",
	&"coffee": (
		"<g fill=\"#5e3820\"><ellipse cx=\"8\" cy=\"9\" rx=\"4.500\" ry=\"6\" transform=\"rotate(-25 8 9)\"/>"
		+ "<ellipse cx=\"16\" cy=\"15\" rx=\"4.500\" ry=\"6\" transform=\"rotate(25 16 15)\"/></g>"
		+ "<path stroke=\"#c9a873\" d=\"M6 4.500c3 3 0 6 3.500 9.500M18 10c-3 3 0 6-4 10\"/>"
	),
	&"opium": (
		"<path stroke=\"#5b7a3a\" stroke-width=\"1.800\" d=\"M12 22v-9\"/><path fill=\"#c23a3a\" d=\"M12 13c-6 2-9-3-7-8 2 0 3 1 4 2"
		+ " 1-3 5-3 6 0 1-1 2-2 4-2 2 5-1 10-7 8z\"/><circle fill=\"#2f2a3a\" cx=\"12\" cy=\"9.500\" r=\"2\"/>"
	),
	&"timber": _LOGS % ["#9a6a3a", "#dfbe88", "#dfbe88"],
	&"tropical_wood": _LOGS % ["#7a2f1f", "#c9744f", "#c9744f"],
	&"coal": (
		"<path fill=\"#2b2a2c\" d=\"M3 18l2-7 5-2 3-5 6 3 2 7-2 5-9 2z\"/>"
		+ "<path stroke=\"#8b8790\" d=\"M10 9l2 5-4 4M12 14l7-2M13 5l1 4\"/>"
	),
	&"iron": _BARS % "#8c959c",
	&"sulphur": _SACK % "#e8d23a",
	&"precious_metal": _BARS % "#efc443",
	&"rubber": (
		"<ellipse fill=\"#3a3634\" cx=\"12\" cy=\"14\" rx=\"9\" ry=\"6.500\"/><ellipse fill=\"#6a625c\" cx=\"12\" cy=\"11\" rx=\"9\""
		+ " ry=\"6.500\"/><ellipse fill=\"#dccba3\" cx=\"12\" cy=\"11\" rx=\"4\" ry=\"2.500\"/>"
	),
	&"oil": (
		"<path fill=\"#5a4636\" d=\"M5 5h14v15H5z\"/><path fill=\"#7a604a\" d=\"M5 5c0-3 14-3 14 0s-14 3-14 0z\"/>"
		+ "<path d=\"M5 10.500h14M5 15.500h14\"/><path fill=\"#17141a\" d=\"M12 9c1.500 2.500 2.500 3.500 2.500 5a2.500 2.500 0 0 1-5 0"
		+ "c0-1.500 1-2.500 2.500-5z\"/>"
	),
	# Any other good
	&"crate": (
		"<path fill=\"#b98a4e\" d=\"M3 6h18v14H3z\"/><path fill=\"#d3a868\" d=\"M3 6h18v3H3zM3 17h18v3H3z\"/><path d=\"M5 17L19 9\"/>"
	),

	# Everything else
	&"money": (
		"<circle fill=\"#e6b53c\" cx=\"12\" cy=\"12\" r=\"9\"/><circle cx=\"12\" cy=\"12\" r=\"6.800\" stroke-width=\".7\"/>"
		+ "<path stroke-width=\"1.500\" d=\"M15 8.500c-1-1.800-4.500-1.500-4.500 1.500 0 2.500.5 4-1.500 6h6.500M8.500 12.500h5\"/>"
	),
	&"people": (
		"<g fill=\"#5a6f8f\"><circle cx=\"7\" cy=\"8\" r=\"2.800\"/><path d=\"M2.500 20c0-5 1.500-8 4.500-8s4.500 3 4.500 8z\"/>"
		+ "<circle cx=\"17\" cy=\"8\" r=\"2.800\"/><path d=\"M12.500 20c0-5 1.500-8 4.500-8s4.500 3 4.500 8z\"/></g>"
		+ "<g fill=\"#8a3a44\"><circle cx=\"12\" cy=\"6.500\" r=\"3.200\"/><path d=\"M6.500 21c0-6 2-10 5.500-10s5.500 4 5.500 10z\"/></g>"
	),
	&"workers": (
		"<path fill=\"#8c959c\" d=\"M4 4c4-2.500 8-2 11 1l-2 2c-2.500-2-5.500-2.500-9-3z\"/>"
		+ "<path fill=\"#9a6a3a\" d=\"M11 5l2 1.500L7 21l-2-1z\"/><path fill=\"#6a7379\" d=\"M14 11c1-2 5-2 6 0 1 3 0 5-2 6v4h-2v-4c-2-1-3-3-2-6z\"/>"
	),
	&"growth": (
		"<path fill=\"#c9a873\" d=\"M3 13h15c0 4-2 6-4 6H7c-2 0-4-2-4-6z\"/><path fill=\"#f3ecd9\" d=\"M8 13c0-6 4-9 10-8.500L16 13z\"/>"
		+ "<circle cx=\"7\" cy=\"20.500\" r=\"1.600\" fill=\"#6b4a1c\"/><circle cx=\"14\" cy=\"20.500\" r=\"1.600\" fill=\"#6b4a1c\"/><path d=\"M3 13L1.500 9\"/>"
	),
	&"migration": (
		"<path fill=\"#8d5a35\" d=\"M3 9h13v11H3z\"/><path d=\"M7 9V6h5v3M3 13h13\"/>"
		+ "<path fill=\"#5b8a3a\" d=\"M16 6h3V3l4 5-4 5v-3h-3z\"/>"
	),
	&"administration": (
		"<path fill=\"#f1e4c8\" d=\"M4 3h13v18H4z\"/><path stroke-width=\".8\" d=\"M6.500 7h8M6.500 10h8M6.500 13h5\"/>"
		+ "<path fill=\"#5a6f8f\" d=\"M21 2c-5 2-8 7-9 14l1.500.5C15 12 20 9 21 2z\"/><circle fill=\"#8a2430\" cx=\"8\" cy=\"17.500\" r=\"2\"/>"
	),
	&"landowner": (
		"<path fill=\"#8f7f86\" d=\"M6 13L7.500 3h9L18 13z\"/><path fill=\"#e6cfa0\" d=\"M6.400 10.500h11.200L18 13H6z\"/>"
		+ "<path fill=\"#8f7f86\" d=\"M2 13c6-1.500 14-1.500 20 0-1 3-19 3-20 0z\"/>"
	),
	&"focus": (
		"<circle fill=\"#e9dcb8\" cx=\"12\" cy=\"12\" r=\"9\"/><circle cx=\"12\" cy=\"12\" r=\"5\"/><path d=\"M12 1v5M12 18v5M1 12h5M18 12h5\"/>"
		+ "<circle fill=\"#8a2430\" cx=\"12\" cy=\"12\" r=\"1.800\"/>"
	),
	&"crime": (
		"<path fill=\"#3a3634\" d=\"M3 10c5-3 13-3 18 0 0 4-2 6-4.500 6-2 0-3-2-4.500-2s-2.500 2-4.500 2C5 16 3 14 3 10z\"/>"
		+ "<path fill=\"#dccba3\" d=\"M6 11c1.500-1 3-.5 4 1-1.500 1-3 .5-4-1zM18 11c-1.500-1-3-.5-4 1 1.500 1 3 .5 4-1z\"/>"
	),
	&"police": "<path fill=\"#5e3820\" d=\"M17 2l4 3.500L9 18l-4-3.500z\"/><path fill=\"#c9a14e\" d=\"M5 14.500L9 18l-3.500 4-4-3.500z\"/>",
	&"militancy": (
		"<path stroke-width=\"1.800\" d=\"M5 22V3\"/><path fill=\"#b8322a\" d=\"M5 3c5-2 8 3 15 0v10c-7 3-10-2-15 0z\"/>"
	),
	&"literacy": (
		"<path fill=\"#f1e4c8\" d=\"M12 6.500C9.500 4.700 6 4.200 2.500 4.700v13.600c3.500-.5 7 0 9.500 1.800 2.500-1.800 6-2.300 9.500-1.800"
		+ "V4.700C18 4.200 14.500 4.700 12 6.500zM12 6.500v13.600\"/><path stroke-width=\".8\" d=\"M5 8.500l4.500.7M5 12l4.500.7M19 8.500l-4.500.7M19 12l-4.500.7\"/>"
	),
	&"prestige": (
		"<path fill=\"#e6b53c\" d=\"M12 2l3 6.500 7 .8-5.200 4.800L18.200 21 12 17.500 5.800 21l1.400-6.900L2 9.300l7-.8z\"/>"
	),
	&"industry": (
		"<path fill=\"#9a4f38\" d=\"M2.500 21v-9l5.500 3.500V12l5.500 3.500V4H17l1 11 3.500.5V21z\"/><path stroke-width=\"1.500\" d=\"M6.500 18.300H8M11 18.300h1.500M15.500 18.300H17\"/>"
	),
	&"military": (
		"<path stroke=\"#6a7379\" stroke-width=\"2.200\" d=\"M4 3c1 6 5 11 12 15M20 3c-1 6-5 11-12 15\"/>"
		+ "<path stroke=\"#a87a2a\" stroke-width=\"2\" d=\"M13.600 20l3.800-4.500M10.400 20l-3.800-4.500M16 18l3 3M8 18l-3 3\"/>"
	),
	&"navy": (
		"<g stroke=\"#3d5570\" stroke-width=\"2\"><circle cx=\"12\" cy=\"4.500\" r=\"2\"/><path d=\"M12 6.500V21M8 10h8\"/>"
		+ "<path d=\"M4 13.500c.4 4.500 3.600 7.500 8 7.500s7.600-3 8-7.500\"/></g>"
	),
	&"relation": (
		"<path fill=\"#d8c9a0\" d=\"M2 9l5-3 5 3 5-3 5 3-2 7-5 4-3-2-3 2-5-4z\"/><path d=\"M12 9l-4 4c1.500 1.500 3 1 4-.5l5 5M10 16l3 2.500\"/>"
	),
	&"supply": (
		"<path fill=\"#e9dcb8\" d=\"M6 11h14v7H3v-4z\"/><path fill=\"#c9b58a\" d=\"M4 13c0-6 2-8 8-8s8 2 8 8z\"/><path d=\"M9 5.500V13M15 5.500V13\"/>"
		+ "<g fill=\"#6b4a1c\"><circle cx=\"7.500\" cy=\"19\" r=\"2.500\"/><circle cx=\"16.500\" cy=\"19\" r=\"2.500\"/></g>"
	),
	&"rally_army": (
		"<path stroke-width=\"1.600\" d=\"M7 22V3\"/><path fill=\"#5a6f8f\" d=\"M7 3l12 4-12 5z\"/><ellipse cx=\"8\" cy=\"21\" rx=\"5\" ry=\"1.500\"/>"
	),
	&"rally_navy": (
		"<path stroke=\"#3d5570\" stroke-width=\"1.600\" d=\"M2 18c2-2 4-2 5 0s4 2 5 0 4-2 5 0 3 2 5 0\"/><path fill=\"#b8322a\" d=\"M8 15l2-9h4l2 9z\"/><path d=\"M12 6V2\"/>"
	),

	# Buildings
	&"fort": (
		"<path fill=\"#a39a8a\" d=\"M3 21V9h2V6h3v3h2V6h4v3h2V6h3v3h2v12z\"/><path fill=\"#3a2c22\" d=\"M9.500 21v-4c0-3.500 5-3.500 5 0v4z\"/>"
		+ "<path stroke-width=\".7\" d=\"M3 13h18M6 13v4M18 13v4M3 17h6M15 17h6\"/>"
	),
	&"naval_base": (
		"<path fill=\"#4f7f9c\" d=\"M1 18c3-2 5 1 8 0s5-1 8 0 4 0 6 0v4H1z\"/><path fill=\"#f1e4c8\" d=\"M12 3c4 3 5 7 4 11h-4zM11 5c-4 3-5 6-5 9h5z\"/>"
		+ "<path fill=\"#6b4a1c\" d=\"M4 15h17l-3 4H7z\"/><path d=\"M11.500 1.500V15\"/>"
	),
	&"railroad": (
		"<path fill=\"#2f3a34\" d=\"M4 8h9v8H4zM13 11h6v5h-6zM15.500 6h2.500v5h-2.500z\"/><path fill=\"#8a2430\" d=\"M3 6h7v2H3zM3 16h18l1.500 2H3z\"/>"
		+ "<g fill=\"#a39a8a\"><circle cx=\"7\" cy=\"18.500\" r=\"2.600\"/><circle cx=\"13\" cy=\"19\" r=\"2\"/><circle cx=\"18\" cy=\"19\" r=\"2\"/></g>"
		+ "<path stroke=\"#8b8790\" d=\"M17 4c1-2 3-1 4-2\"/>"
	),
	&"building": "<path fill=\"#c9a873\" d=\"M4 21V10l8-6 8 6v11z\"/><path fill=\"#3a2c22\" d=\"M10 21v-6h4v6z\"/>",
}

# [name, side] - Texture2D
static var _textures: Dictionary


## [param side] is in screen pixels. Unknown names give the icon with the fallback's name.
static func get_icon(icon_name: StringName, side: int, fallback: StringName = &"crate") -> Texture2D:
	if not _DRAWINGS.has(icon_name):
		icon_name = fallback
	var key: Array = [icon_name, side]
	if not _textures.has(key):
		var image := Image.new()
		var error: Error = image.load_svg_from_string(_SVG % _DRAWINGS[icon_name], side / _GRID)
		if error != OK:
			push_warning("Failed to draw the province icon ", icon_name)
			return null
		_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]
