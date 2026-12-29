extends RefCounted

## Our own icons for the technology screen, stored as text so that they stay sharp at any size.

const COLOUR: String = "#e3b862"

const _TEMPLATE: String = (
	"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"24\" viewBox=\"0 0 24 24\" fill=\"none\""
	+ " stroke=\"%s\" stroke-width=\"1.7\" stroke-linecap=\"round\" stroke-linejoin=\"round\">%s</svg>"
)

# Start of the folder's identifier - drawing
const _DRAWINGS: Dictionary = {
	# Two crossed sabres
	"army": (
		"<path d=\"M4 3c1 6 5 11 12 15M20 3c-1 6-5 11-12 15\"/>"
		+ "<path d=\"M13.6 19.4l3.6-4.2M10.4 19.4l-3.6-4.2M16 18l3 3M8 18l-3 3\"/>"
	),
	# Anchor
	"navy": (
		"<circle cx=\"12\" cy=\"4.8\" r=\"2\"/><path d=\"M12 6.8V21M8 10.2h8\"/>"
		+ "<path d=\"M4 13.5c.4 4.5 3.6 7.5 8 7.5s7.6-3 8-7.5M2.5 15.5l1.5-2.5 2.3 1.9M21.5"
		+ " 15.5l-1.5-2.5-2.3 1.9\"/>"
	),
	# Scales
	"commerce": (
		"<path d=\"M12 3v17M7.5 20.5h9M5 6.5l7-1.5 7 1.5\"/>"
		+ "<path d=\"M5 6.5l-3 7h6zM19 6.5l-3 7h6z\"/><path d=\"M2 13.5a3 2.6 0 0 0 6 0M16 13.5a3"
		+ " 2.6 0 0 0 6 0\"/>"
	),
	# Open book
	"culture": (
		"<path d=\"M12 6.5C9.5 4.7 6 4.2 2.5 4.7v13.6c3.5-.5 7 0 9.5 1.8 2.5-1.8 6-2.3"
		+ " 9.5-1.8V4.700C18 4.2 14.5 4.7 12 6.500z\"/>"
		+ "<path d=\"M12 6.5v13.6M5.5 8.5c1.3 0 2.6.2 3.7.7M5.5 12c1.3 0 2.6.2 3.7.7M18.5"
		+ " 8.5c-1.3 0-2.6.2-3.7.7M18.5 12c-1.3 0-2.6.2-3.7.7\"/>"
	),
	# Factory
	"industry": (
		"<path d=\"M2.5 20.5v-9l5.5 3.5v-3.5l5.5 3.5V4h3.5l1 11 3.5.5v5z\"/>"
		+ "<path d=\"M6.5 17.8h1.5M11 17.8h1.5M15.5 17.8H17M15 1.8c1-.8 2 .6 3.2-.2\"/>"
	),
}


## Returns null for folders without an icon, which only mods have.
static func create_folder_icon(folder_identifier: String, size: int) -> Texture2D:
	for prefix: String in _DRAWINGS:
		if folder_identifier.begins_with(prefix):
			var image := Image.new()
			if image.load_svg_from_string(_TEMPLATE % [COLOUR, _DRAWINGS[prefix]], size / 24.0) != OK:
				push_warning("Failed to draw the technology icon ", prefix)
				return null
			return ImageTexture.create_from_image(image)
	return null
