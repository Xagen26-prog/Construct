class_name TerrainMask
extends RefCounted
## Маска формы края: полигоны комнаты -> текстура + шейдер обрезки платформ.
## Пиксели платформ вне формы отбрасываются шейдером, сама форма хранится
## в RoomData.edge_shapes (пиксели комнаты). Текстура кэшируется по подписи.

const MATERIAL_TAG: String = "terrain_edge_mask"
const MAX_TEXELS: int = 256
const MIN_TEXEL_SIZE: float = 8.0
const SHADER_CODE: String = """shader_type canvas_item;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform vec2 world_size = vec2(1.0);
varying vec2 mask_uv;
void vertex() {
	mask_uv = VERTEX / world_size;
}
void fragment() {
	float mask_alpha = texture(mask_tex, mask_uv).a;
	COLOR.a *= mask_alpha;
	if (COLOR.a <= 0.002) {
		discard;
	}
}
"""

static var _shader: Shader = null
static var _tex_signature: String = ""
static var _tex: ImageTexture = null


static func _get_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	return _shader


static func _pack_points(points: PackedVector2Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for point in points:
		parts.append("%d;%d" % [int(round(point.x * 10.0)), int(round(point.y * 10.0))])
	return ",".join(parts)


static func _collect_polygons(room: RoomData, preview: PackedVector2Array) -> Array:
	var polygons: Array = []
	if room != null:
		for shape in room.edge_shapes:
			if shape is PackedVector2Array and (shape as PackedVector2Array).size() >= 3:
				polygons.append(shape)
	if preview.size() >= 3:
		polygons.append(preview)
	return polygons


static func signature(room: RoomData, preview: PackedVector2Array = PackedVector2Array()) -> String:
	## Пустая строка — формы нет, обрезка не нужна.
	var polygons: Array = _collect_polygons(room, preview)
	if polygons.is_empty():
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for poly in polygons:
		parts.append(_pack_points(poly))
	return "|".join(parts)


static func get_texture(room: RoomData, preview: PackedVector2Array = PackedVector2Array()) -> ImageTexture:
	## Текстура маски для комнаты (и черновика формы). null, если формы нет.
	var sig: String = signature(room, preview)
	if sig == "":
		return null
	if sig == _tex_signature and _tex != null:
		return _tex
	_tex_signature = sig
	_tex = _build_texture(room, preview)
	return _tex


static func _build_texture(room: RoomData, preview: PackedVector2Array) -> ImageTexture:
	var world: Vector2 = Vector2(float(room.width * GameConfig.CELL_SIZE), float(room.height * GameConfig.CELL_SIZE))
	var texel: float = maxf(MIN_TEXEL_SIZE, maxf(world.x, world.y) / float(MAX_TEXELS))
	var tex_w: int = maxi(1, int(ceil(world.x / texel)))
	var tex_h: int = maxi(1, int(ceil(world.y / texel)))
	var polygons: Array = _collect_polygons(room, preview)
	var bounds: Array = []
	for poly in polygons:
		var min_p: Vector2 = poly[0]
		var max_p: Vector2 = poly[0]
		for point in poly:
			min_p = Vector2(minf(min_p.x, point.x), minf(min_p.y, point.y))
			max_p = Vector2(maxf(max_p.x, point.x), maxf(max_p.y, point.y))
		bounds.append(Rect2(min_p, max_p - min_p))
	var image: Image = Image.create(tex_w, tex_h, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var white: Color = Color(1.0, 1.0, 1.0, 1.0)
	for y in range(tex_h):
		var py: float = (float(y) + 0.5) * texel
		for x in range(tex_w):
			var px: float = (float(x) + 0.5) * texel
			var point: Vector2 = Vector2(px, py)
			for index in range(polygons.size()):
				var rect: Rect2 = bounds[index]
				if px < rect.position.x or py < rect.position.y or px > rect.end.x or py > rect.end.y:
					continue
				if Geometry2D.is_point_in_polygon(point, polygons[index]):
					image.set_pixel(x, y, white)
					break
	return ImageTexture.create_from_image(image)


static func apply_material(canvas: CanvasItem, room: RoomData, preview: PackedVector2Array = PackedVector2Array()) -> void:
	## Навешивает шейдер обрезки на слой платформ. Без формы снимает шейдер.
	if canvas == null:
		return
	var texture: ImageTexture = get_texture(room, preview)
	if texture == null:
		if canvas.material is ShaderMaterial and canvas.material.resource_name == MATERIAL_TAG:
			canvas.material = null
		return
	var material: ShaderMaterial = null
	if canvas.material is ShaderMaterial and canvas.material.resource_name == MATERIAL_TAG:
		material = canvas.material
	else:
		material = ShaderMaterial.new()
		material.shader = _get_shader()
		material.resource_name = MATERIAL_TAG
		canvas.material = material
	material.set_shader_parameter("mask_tex", texture)
	material.set_shader_parameter("world_size", Vector2(float(room.width * GameConfig.CELL_SIZE), float(room.height * GameConfig.CELL_SIZE)))
