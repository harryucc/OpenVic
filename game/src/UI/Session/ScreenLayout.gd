class_name ScreenLayout
extends RefCounted

## Where our own screens go, so that they don't cover the player's flag below the top bar, and how much of a picture
## from the interface files can really be seen.

## Used when the flag can't be found
const DEFAULT_TOP: float = 124.0
const MIN_TOP: float = 104.0
const MAX_TOP: float = 150.0
const MARGIN: float = 6.0

## Parts of the top bar which reach this far right or down belong to the bar itself, not to the flag below it
const _FLAG_AREA := Vector2(170, 160)
const _SAMPLE_COUNT: int = 24
const _OPAQUE_ALPHA: float = 0.6
const _OPAQUE_META: StringName = &"screen_layout_opaque_part"


## Returns the y, in the coordinates of screen, below which nothing of the top bar or the player's flag is drawn.
## screen is a child of the top bar which covers the whole view.
static func get_top(screen: Control) -> float:
	var bar: Control = screen.get_node_or_null(^"../topbar") as Control
	if not bar:
		return DEFAULT_TOP
	var to_screen: Transform2D = screen.get_global_transform().affine_inverse()
	var bottom: float = 0.0
	for child: Node in bar.get_children():
		var part: Control = child as Control
		if not part or not part.is_visible_in_tree() or not part.get(&"texture"):
			continue
		var rect: Rect2 = to_screen * get_opaque_rect(part)
		if rect.position.x < _FLAG_AREA.x and rect.end.y < _FLAG_AREA.y and rect.size.y > 0.0:
			bottom = maxf(bottom, rect.end.y)
	if bottom <= 0.0:
		return DEFAULT_TOP
	return clampf(bottom + MARGIN, MIN_TOP, MAX_TOP)


## Returns the part of a control which its picture really fills, in global coordinates. Pictures from the interface
## files often have empty space or a faint shadow around them. Without a picture it's the control's own rectangle.
static func get_opaque_rect(control: Control) -> Rect2:
	var rect := Rect2(Vector2.ZERO, control.size.max(control.get_combined_minimum_size()))
	var texture: Texture2D = control.get(&"texture") as Texture2D
	if texture:
		# Reading a picture back is slow, so only once for each
		var cached: Array = control.get_meta(_OPAQUE_META, [])
		if cached.size() != 2 or cached[0] != texture:
			cached = [texture, get_opaque_part(texture.get_image())]
			control.set_meta(_OPAQUE_META, cached)
		var part: Rect2 = cached[1]
		rect = Rect2(rect.position + part.position * rect.size, part.size * rect.size)
	return control.get_global_transform() * rect


## Returns the rows and columns which are mostly filled, as proportions from 0 to 1 of the whole image.
static func get_opaque_part(image: Image) -> Rect2:
	var whole := Rect2(0, 0, 1, 1)
	if not image or image.is_empty():
		return whole
	if image.is_compressed():
		image = image.duplicate()
		if image.decompress() != OK:
			return whole
	var image_size: Vector2i = image.get_size()
	var first := Vector2i(-1, -1)
	var last := Vector2i(-1, -1)
	for axis: int in 2:
		var other: int = 1 - axis
		for line: int in image_size[axis]:
			var filled: int = 0
			for sample: int in _SAMPLE_COUNT:
				var point := Vector2i.ZERO
				point[axis] = line
				point[other] = (sample * 2 + 1) * image_size[other] / (_SAMPLE_COUNT * 2)
				if image.get_pixelv(point).a >= _OPAQUE_ALPHA:
					filled += 1
			# A frame around a hole is still filled at its edges
			if filled * 4 >= _SAMPLE_COUNT:
				if first[axis] < 0:
					first[axis] = line
				last[axis] = line
	if first.x < 0 or first.y < 0:
		return whole
	return Rect2(Vector2(first) / Vector2(image_size), Vector2(last - first + Vector2i.ONE) / Vector2(image_size))
