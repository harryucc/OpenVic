class_name ProvinceIcon
extends Control

## One of the icons from ProvinceIcons, drawn for exactly the screen pixels it covers, as shrinking a bigger picture
## makes small icons blurry.

const ProvinceIcons = preload("res://src/UI/Session/ProvinceIcons.gd")

var icon_name: StringName:
	set(value):
		if icon_name != value:
			icon_name = value
			queue_redraw()


func _init(new_icon_name: StringName, side: float) -> void:
	icon_name = new_icon_name
	custom_minimum_size = Vector2.ONE * side
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_notify_transform(true)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_TREE:
			get_viewport().size_changed.connect(queue_redraw)
		NOTIFICATION_EXIT_TREE:
			get_viewport().size_changed.disconnect(queue_redraw)
		NOTIFICATION_TRANSFORM_CHANGED, NOTIFICATION_RESIZED:
			queue_redraw()


func _draw() -> void:
	var to_screen: Transform2D = get_viewport().get_final_transform() * get_global_transform_with_canvas()
	var pixels_per_unit: Vector2 = to_screen.get_scale()
	var area: Vector2 = size * pixels_per_unit
	var side: int = roundi(minf(area.x, area.y))
	if side <= 0:
		return
	var texture: Texture2D = ProvinceIcons.get_icon(icon_name, side)
	if not texture:
		return
	# In the middle, but starting on a whole pixel
	var start: Vector2 = (to_screen.origin + (area - Vector2.ONE * side) / 2).round() - to_screen.origin
	draw_texture_rect(texture, Rect2(start / pixels_per_unit, Vector2.ONE * side / pixels_per_unit), false)
