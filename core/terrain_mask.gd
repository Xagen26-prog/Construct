class_name TerrainMask
extends RefCounted
## Край рельефа: карта занятости клеток -> текстура + шейдер, который
## скругляет внешние углы платформ и жидкостей. Сами клетки не меняются:
## рельеф рисуется кистью, а край становится плавным автоматически.
## Шейдер работает в локальных пикселях слоя TerrainLayer.

const MATERIAL_TAG: String = "terrain_edge_round"
const CORNER_RADIUS: float = 15.0
const SHADER_CODE: String = """shader_type canvas_item;
uniform sampler2D occ_tex : filter_nearest, repeat_disable;
uniform vec2 cells = vec2(1.0);
uniform float cell_size = 48.0;
uniform float corner_radius = 15.0;
varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

float occ(vec2 c) {
	if (c.x < 0.0 || c.y < 0.0 || c.x >= cells.x || c.y >= cells.y) {
		return 0.0;
	}
	return texture(occ_tex, (c + vec2(0.5)) / cells).a;
}

float corner_cut(vec2 p, vec2 center, vec2 dir) {
	vec2 q = (p - center) * -dir;
	if (q.x <= 0.0 || q.y <= 0.0) {
		return 1.0;
	}
	float dist = length(q);
	return 1.0 - smoothstep(corner_radius - 1.2, corner_radius + 0.2, dist);
}

void fragment() {
	vec2 cell = floor(local_pos / cell_size);
	vec2 p = local_pos - cell * cell_size;
	float r = corner_radius;
	float s = cell_size;
	bool n = occ(cell + vec2(0.0, -1.0)) < 0.5;
	bool e = occ(cell + vec2(1.0, 0.0)) < 0.5;
	bool so = occ(cell + vec2(0.0, 1.0)) < 0.5;
	bool w = occ(cell + vec2(-1.0, 0.0)) < 0.5;
	float a = 1.0;
	if (n && w) {
		a = min(a, corner_cut(p, vec2(r, r), vec2(1.0, 1.0)));
	}
	if (n && e) {
		a = min(a, corner_cut(p, vec2(s - r, r), vec2(-1.0, 1.0)));
	}
	if (so && w) {
		a = min(a, corner_cut(p, vec2(r, s - r), vec2(1.0, -1.0)));
	}
	if (so && e) {
		a = min(a, corner_cut(p, vec2(s - r, s - r), vec2(-1.0, -1.0)));
	}
	COLOR.a *= a;
	if (COLOR.a < 0.01) {
		discard;
	}
}
"""

static var _shader: Shader = null
static var _tex_signature: String = ""
static var _tex: ImageTexture = null
static var _floor_sig: String = ""
static var _floor_tex: ImageTexture = null


static func _get_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	return _shader


static func signature(room: RoomData) -> String:
	## Подпись карты занятости: размер комнаты и список занятых клеток платформ.
	if room == null:
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for row in room.get_ordered_entries(GameConfig.LAYER_TERRAIN):
		parts.append("%d,%d" % [row.cell.x, row.cell.y])
	if parts.is_empty():
		return ""
	return "%dx%d|%s" % [room.width, room.height, ";".join(parts)]


static func get_texture(room: RoomData) -> ImageTexture:
	## Текстура занятости (1 тексель = 1 клетка). null, если платформ нет.
	var sig: String = signature(room)
	if sig == "":
		return null
	if sig == _tex_signature and _tex != null:
		return _tex
	_tex_signature = sig
	_tex = _build_texture(room)
	return _tex


static func _build_texture(room: RoomData) -> ImageTexture:
	var image: Image = Image.create(maxi(room.width, 1), maxi(room.height, 1), false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var white: Color = Color(1.0, 1.0, 1.0, 1.0)
	for row in room.get_ordered_entries(GameConfig.LAYER_TERRAIN):
		var cell: Vector2i = row.cell
		if cell.x >= 0 and cell.y >= 0 and cell.x < room.width and cell.y < room.height:
			image.set_pixel(cell.x, cell.y, white)
	return ImageTexture.create_from_image(image)


static func floor_signature(floor: FloorLayer) -> String:
	if floor == null:
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for cell in floor.solid_cells():
		parts.append("%d,%d" % [cell.x, cell.y])
	if parts.is_empty():
		return ""
	return "floor|%d|%d|%d|%s" % [floor.tile_size, floor.grid_width, floor.grid_height, ";".join(parts)]


static func get_floor_texture(floor: FloorLayer) -> ImageTexture:
	## Карта занятости пола (1 тексель = 1 клетка пола). null, если пола нет.
	var sig: String = floor_signature(floor)
	if sig == "":
		return null
	if sig == _floor_sig and _floor_tex != null:
		return _floor_tex
	_floor_sig = sig
	var image: Image = Image.create(maxi(floor.grid_width, 1), maxi(floor.grid_height, 1), false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var white: Color = Color(1.0, 1.0, 1.0, 1.0)
	for cell in floor.solid_cells():
		image.set_pixel(cell.x, cell.y, white)
	_floor_tex = ImageTexture.create_from_image(image)
	return _floor_tex


static func apply_floor_material(canvas: CanvasItem, floor: FloorLayer) -> void:
	## Скругляет внешние углы клеток пола. Без пола снимает шейдер.
	if canvas == null:
		return
	var texture: ImageTexture = get_floor_texture(floor)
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
	material.set_shader_parameter("occ_tex", texture)
	material.set_shader_parameter("cells", Vector2(float(floor.grid_width), float(floor.grid_height)))
	material.set_shader_parameter("cell_size", float(floor.tile_size))
	material.set_shader_parameter("corner_radius", minf(13.0, float(floor.tile_size) * 0.28))


static func apply_material(canvas: CanvasItem, room: RoomData) -> void:
	## Навешивает шейдер скругления края на слой платформ. Без платформ снимает шейдер.
	if canvas == null:
		return
	var texture: ImageTexture = get_texture(room)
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
	material.set_shader_parameter("occ_tex", texture)
	material.set_shader_parameter("cells", Vector2(float(room.width), float(room.height)))
	material.set_shader_parameter("cell_size", float(GameConfig.CELL_SIZE))
	material.set_shader_parameter("corner_radius", CORNER_RADIUS)
