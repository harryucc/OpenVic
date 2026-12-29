class_name CountryNames
extends Node3D

# Writes the name of each country across its land, following its shape.

const _font: FontFile = preload("res://assets/fonts/EBGaramond.ttf")
const _shader: Shader = preload("res://src/Systems/Session/Map/CountryNames.gdshader")

# Glyph measurements are requested at this size, and then scaled to the size of each name
const _font_size: int = 64
# Height of capital letters relative to the font size, used to centre names on their curve
const _capital_height: float = 0.65
# How much of the curve a name may take up
const _curve_used: float = 0.88
# The largest space between letters relative to their height, so that short names stay readable
const _max_letter_space: float = 1.6
# Just above the map
const _height_above_map: float = 0.0005

@export var _map_view: MapView

var _mesh: ArrayMesh = ArrayMesh.new()
var _text_server: TextServer = TextServerManager.get_primary_interface()


func _ready() -> void:
	# The map repeats at its left and right edges, and so do the names
	for repeat: int in 3:
		var instance := MeshInstance3D.new()
		instance.mesh = _mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)


func generate_country_names() -> void:
	_mesh.clear_surfaces()
	for repeat: int in 3:
		(get_child(repeat) as MeshInstance3D).position.x = (repeat - 1) * _map_view._map_mesh_dims.x

	# Glyphs may be spread over several textures, each of which needs its own surface
	var surfaces: Dictionary[int, SurfaceTool] = {}
	for name_dict: Dictionary in GameSingleton.get_country_names():
		_add_name(surfaces, name_dict.name.to_upper(), name_dict.curve, name_dict.height)

	var font_rid: RID = _font.get_rids()[0]
	for texture_index: int in surfaces:
		var material := ShaderMaterial.new()
		material.shader = _shader
		material.render_priority = 1
		material.set_shader_parameter(&"glyph_tex", ImageTexture.create_from_image(
			_text_server.font_get_texture_image(font_rid, Vector2i(_font_size, 0), texture_index)
		))
		material.set_shader_parameter(&"distance_range", float(_font.msdf_pixel_range))
		surfaces[texture_index].set_material(material)
		surfaces[texture_index].commit(_mesh)


# The curve is in normalised map coordinates, and the height is a fraction of the map's height
func _add_name(
	surfaces: Dictionary[int, SurfaceTool], text: String, map_curve: PackedVector2Array, height: float
) -> void:
	var curve := Curve2D.new()
	for point: Vector2 in map_curve:
		var world_point: Vector3 = _map_view._map_to_world_coords(point)
		curve.add_point(Vector2(world_point.x, world_point.z))
	var curve_length: float = curve.get_baked_length()
	# The map is as high as its mesh's scale
	var letter_height: float = height * _map_view._map_mesh_dims.y

	var font_rid: RID = _font.get_rids()[0]
	var glyphs := PackedInt64Array()
	var advances := PackedFloat32Array()
	var text_width: float = 0.0
	for character_index: int in text.length():
		var glyph: int = _text_server.font_get_glyph_index(font_rid, _font_size, text.unicode_at(character_index), 0)
		var advance: float = _text_server.font_get_glyph_advance(font_rid, _font_size, glyph).x
		glyphs.push_back(glyph)
		advances.push_back(advance)
		text_width += advance
	if text_width <= 0.0:
		return

	var glyph_scale: float = letter_height / (_capital_height * _font_size)
	glyph_scale = minf(glyph_scale, curve_length * _curve_used / text_width)
	letter_height = glyph_scale * _capital_height * _font_size
	var letter_space: float = 0.0
	if text.length() > 1:
		letter_space = (curve_length * _curve_used - text_width * glyph_scale) / (text.length() - 1)
		letter_space = minf(letter_space, _max_letter_space * letter_height)

	var position_on_curve: float = \
		(curve_length - text_width * glyph_scale - letter_space * (text.length() - 1)) / 2.0
	for index: int in glyphs.size():
		var width: float = advances[index] * glyph_scale
		_add_glyph(surfaces, glyphs[index], curve, position_on_curve + width / 2.0, width, glyph_scale)
		position_on_curve += width + letter_space


func _add_glyph(
	surfaces: Dictionary[int, SurfaceTool], glyph: int, curve: Curve2D, curve_offset: float, width: float,
	glyph_scale: float
) -> void:
	var font_rid: RID = _font.get_rids()[0]
	var size_key := Vector2i(_font_size, 0)
	var glyph_size: Vector2 = _text_server.font_get_glyph_size(font_rid, size_key, glyph)
	var texture_index: int = _text_server.font_get_glyph_texture_idx(font_rid, size_key, glyph)
	if texture_index < 0 or glyph_size.x <= 0.0 or glyph_size.y <= 0.0:
		# For example a space
		return
	var glyph_offset: Vector2 = _text_server.font_get_glyph_offset(font_rid, size_key, glyph)
	var uv_rect: Rect2 = _text_server.font_get_glyph_uv_rect(font_rid, size_key, glyph)
	var texture_size: Vector2 = _text_server.font_get_glyph_texture_size(font_rid, size_key, glyph)

	var centre: Vector2 = curve.sample_baked(curve_offset)
	var step: float = maxf(width, curve.get_baked_length() * 0.02)
	var along: Vector2 = (
		curve.sample_baked(curve_offset + step) - curve.sample_baked(curve_offset - step)
	).normalized()
	var down := Vector2(-along.y, along.x)
	var baseline_start: Vector2 = \
		centre - along * width / 2.0 + down * _capital_height * _font_size * glyph_scale / 2.0

	if not surfaces.has(texture_index):
		surfaces[texture_index] = SurfaceTool.new()
		surfaces[texture_index].begin(Mesh.PRIMITIVE_TRIANGLES)
	var surface: SurfaceTool = surfaces[texture_index]
	for corner: Vector2 in [
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)
	]:
		var from_baseline: Vector2 = (glyph_offset + corner * glyph_size) * glyph_scale
		var point: Vector2 = baseline_start + along * from_baseline.x + down * from_baseline.y
		surface.set_uv((uv_rect.position + corner * uv_rect.size) / texture_size)
		surface.add_vertex(Vector3(point.x, _height_above_map, point.y))
