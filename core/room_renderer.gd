class_name RoomRenderer
extends RefCounted

const DEBUG_POLYGON_FILL: bool = false
## Статическая отрисовка комнаты: фон, сетка редактора, платформы и
## односторонние платформы. Вызывается из _draw() по queue_redraw(),
## поэтому в кадре ничего не перерисовывается без изменения данных.
## Автотайл твёрдых плиток — 4-битная маска соседей (N/E/S/W) внутри группы.

const MASK_N: int = 1
const MASK_E: int = 2
const MASK_S: int = 4
const MASK_W: int = 8

const TILE_ATLAS_PATH: String = "res://assets/terrain_tiles.png"
const TILE_ATLAS_COLUMNS: int = 3
const TILE_ATLAS_ROWS: int = 3
## Ячейки атласа 3×3: ряд 0 — земля, гора, вода; ряд 1 — кислота, лава, лёд;
## ряд 2 — снег, грязь, трава.
const ATLAS_CELLS: Dictionary = {
	"dirt": Vector2i(0, 0), "stone": Vector2i(1, 0), "water": Vector2i(2, 0),
	"acid": Vector2i(0, 1), "lava": Vector2i(1, 1), "ice": Vector2i(2, 1),
	"snow": Vector2i(0, 2), "mud": Vector2i(1, 2), "grass": Vector2i(2, 2),
}

static var _tile_atlas: Texture2D = null
static var _tile_atlas_checked: bool = false
static var _terrain_texture_cache: Dictionary = {}


static func _get_tile_atlas() -> Texture2D:
	if not _tile_atlas_checked:
		_tile_atlas_checked = true
		if ResourceLoader.exists(TILE_ATLAS_PATH):
			var loaded: Resource = load(TILE_ATLAS_PATH)
			if loaded is Texture2D:
				_tile_atlas = loaded
	return _tile_atlas


static func draw_item_texture(canvas: CanvasItem, item_id: String, dest: Rect2, alpha: float = 1.0) -> bool:
	## Рисует плитку из атласа, если для детали есть спрайт. Возвращает true при успехе.
	if not ATLAS_CELLS.has(item_id):
		return false
	var atlas: Texture2D = _get_tile_atlas()
	if atlas == null:
		return false
	var region_size: Vector2 = Vector2(float(atlas.get_width()) / float(TILE_ATLAS_COLUMNS), float(atlas.get_height()) / float(TILE_ATLAS_ROWS))
	var atlas_cell: Vector2i = ATLAS_CELLS[item_id]
	var region: Rect2 = Rect2(Vector2(atlas_cell) * region_size, region_size)
	canvas.draw_texture_rect_region(atlas, dest, region, Color(1.0, 1.0, 1.0, alpha))
	return true


static func world_size(room: RoomData) -> Vector2:
	return Vector2(float(room.width * GameConfig.CELL_SIZE), float(room.height * GameConfig.CELL_SIZE))


static func background_colors() -> Dictionary:
	return GamePalette.room_colors()


static func autotile_mask(room: RoomData, cell: Vector2i, group: String = "") -> int:
	## Битовая маска соседей той же группы автотайла: 1=N, 2=E, 4=S, 8=W.
	if group == "":
		var own: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, cell)
		if own == null:
			return 0
		group = Registry.autotile_group(str(own.id))
	if group == "":
		return 0
	var mask: int = 0
	var neighbour: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, cell + Vector2i(0, -1))
	if neighbour != null and Registry.autotile_group(str(neighbour.id)) == group:
		mask |= MASK_N
	neighbour = room.get_entry(GameConfig.LAYER_TERRAIN, cell + Vector2i(1, 0))
	if neighbour != null and Registry.autotile_group(str(neighbour.id)) == group:
		mask |= MASK_E
	neighbour = room.get_entry(GameConfig.LAYER_TERRAIN, cell + Vector2i(0, 1))
	if neighbour != null and Registry.autotile_group(str(neighbour.id)) == group:
		mask |= MASK_S
	neighbour = room.get_entry(GameConfig.LAYER_TERRAIN, cell + Vector2i(-1, 0))
	if neighbour != null and Registry.autotile_group(str(neighbour.id)) == group:
		mask |= MASK_W
	return mask


static func draw_background(canvas: CanvasItem, room: RoomData, parallax: Vector2 = Vector2.ZERO, view_transform: Transform2D = Transform2D.IDENTITY, time: float = 0.0) -> void:
	## База → слои параллакса → пропы. Вся логика в BackgroundController.
	BackgroundController.draw(canvas, room, BackgroundController.config_for_room(room), parallax, view_transform, time)
	draw_map_ground(canvas, room, view_transform)


static func draw_map_ground(canvas: CanvasItem, room: RoomData, view_transform: Transform2D = Transform2D.IDENTITY) -> void:
	## Покрытие карты мира: каждая закрашенная клетка рисуется своим куском картинки.
	## Без повтора текстуры на GPU: он включается на весь объект сразу и ломает остальное.
	if room == null or room.view_mode != "map":
		return
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var half: Vector2 = Vector2(cell_size, cell_size) * 0.5
	var ground: Dictionary = {}
	for row in room.get_ordered_entries(GameConfig.LAYER_BACK):
		if str(row.entry.get("id", "")) == "map_ground":
			ground[row.cell] = row.entry.get("props", {})
	for ground_cell in ground.keys():
		var props: Dictionary = ground[ground_cell]
		var cell: Vector2i = ground_cell
		var tint_text: String = str(props.get("tint", "#ffffff"))
		var tint: Color = Color(tint_text) if Color.html_is_valid(tint_text) else Color.WHITE
		tint.a = clampf(float(props.get("opacity", 1.0)), 0.0, 1.0)
		var origin: Vector2 = Vector2(float(cell.x), float(cell.y)) * cell_size
		var texture_path: String = str(props.get("texture", ""))
		var texture: Texture2D = null
		if texture_path != "":
			texture = BackgroundController._load_texture(texture_path)
		if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
			var fill: Color = tint if texture_path == "" else Color(tint.r * 0.4, tint.g * 0.4, tint.b * 0.4, tint.a)
			canvas.draw_rect(Rect2(origin, Vector2(cell_size, cell_size)), fill)
			continue
		var block: int = maxi(int(round(float(props.get("tile_size", cell_size)) / cell_size)), 1)
		var rot: int = posmod(int(props.get("rot", 0)), 4)
		var flip_x: bool = bool(props.get("flip_x", false))
		var flip_y: bool = bool(props.get("flip_y", false))
		# Положение клетки внутри блока block×block и соответствующая клетка картинки.
		var centre: float = float(block - 1) * 0.5
		var local: Vector2 = Vector2(float(posmod(cell.x, block)) - centre, float(posmod(cell.y, block)) - centre)
		if flip_x:
			local.x = -local.x
		if flip_y:
			local.y = -local.y
		for _step in range(rot):
			local = Vector2(local.y, -local.x)
		var source_cell: Vector2 = local + Vector2(centre, centre)
		var piece: Vector2 = Vector2(float(texture.get_width()), float(texture.get_height())) / float(block)
		var source: Rect2 = Rect2(Vector2(roundf(source_cell.x), roundf(source_cell.y)) * piece, piece)
		if rot == 0 and not flip_x and not flip_y:
			canvas.draw_texture_rect_region(texture, Rect2(origin, Vector2(cell_size, cell_size)), source, tint)
			continue
		var linear: Transform2D = Transform2D(Vector2(-1.0 if flip_x else 1.0, 0.0), Vector2(0.0, -1.0 if flip_y else 1.0), Vector2.ZERO) \
			* Transform2D(float(rot) * PI * 0.5, Vector2.ZERO)
		var placed: Transform2D = Transform2D(linear.x, linear.y, origin + half)
		canvas.draw_set_transform_matrix(view_transform * placed)
		canvas.draw_texture_rect_region(texture, Rect2(-half, Vector2(cell_size, cell_size)), source, tint)
		canvas.draw_set_transform_matrix(view_transform)
	_draw_ground_blends(canvas, ground, cell_size)


const _NEIGHBOURS: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func _ground_key(props: Dictionary) -> String:
	## Что делает покрытие «одним и тем же» (мягкость границы в ключ не входит).
	return "%s|%s|%s|%s|%s|%s|%s" % [str(props.get("texture", "")), str(props.get("tint", "#ffffff")),
		str(props.get("tile_size", GameConfig.CELL_SIZE)), str(props.get("opacity", 1.0)),
		str(props.get("rot", 0)), str(props.get("flip_x", false)), str(props.get("flip_y", false))]


static func _draw_ground_blends(canvas: CanvasItem, ground: Dictionary, cell_size: float) -> void:
	## Плавные переходы: на стыке разных покрытий соседнее покрытие заходит в клетку
	## полосой с градиентом прозрачности (от 50% на границе до 0 вглубь).
	for ground_cell in ground.keys():
		var cell: Vector2i = ground_cell
		var own_props: Dictionary = ground[cell]
		var own_key: String = _ground_key(own_props)
		for direction in _NEIGHBOURS:
			var neighbour_cell: Vector2i = cell + direction
			if not ground.has(neighbour_cell):
				continue
			var other_props: Dictionary = ground[neighbour_cell]
			if _ground_key(other_props) == own_key:
				continue
			var depth: float = clampf(float(other_props.get("soft", 1.0)), 0.0, 1.0)
			if depth <= 0.01:
				continue
			_draw_blend_strip(canvas, cell, direction, depth, other_props, cell_size)


static func _draw_blend_strip(canvas: CanvasItem, cell: Vector2i, direction: Vector2i, depth: float, props: Dictionary, cell_size: float) -> void:
	# Полоса внутри клетки у стороны direction; координаты внутри клетки 0..1.
	var p0: Vector2
	var p1: Vector2
	var p2: Vector2
	var p3: Vector2
	if direction.x == 1:
		p0 = Vector2(1.0 - depth, 0.0); p1 = Vector2(1.0, 0.0); p2 = Vector2(1.0, 1.0); p3 = Vector2(1.0 - depth, 1.0)
	elif direction.x == -1:
		p0 = Vector2(0.0, 0.0); p1 = Vector2(depth, 0.0); p2 = Vector2(depth, 1.0); p3 = Vector2(0.0, 1.0)
	elif direction.y == 1:
		p0 = Vector2(0.0, 1.0 - depth); p1 = Vector2(1.0, 1.0 - depth); p2 = Vector2(1.0, 1.0); p3 = Vector2(0.0, 1.0)
	else:
		p0 = Vector2(0.0, 0.0); p1 = Vector2(1.0, 0.0); p2 = Vector2(1.0, depth); p3 = Vector2(0.0, depth)
	var local: Array = [p0, p1, p2, p3]
	# Прозрачность: 0.5 на самой границе, 0 на дальнем краю полосы.
	var tint_text: String = str(props.get("tint", "#ffffff"))
	var tint: Color = Color(tint_text) if Color.html_is_valid(tint_text) else Color.WHITE
	var base_alpha: float = clampf(float(props.get("opacity", 1.0)), 0.0, 1.0) * 0.5
	var points: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	for point in local:
		points.append((Vector2(float(cell.x), float(cell.y)) + point) * cell_size)
		var near_edge: float = 0.0
		if direction.x == 1:
			near_edge = (point.x - (1.0 - depth)) / depth
		elif direction.x == -1:
			near_edge = 1.0 - point.x / depth
		elif direction.y == 1:
			near_edge = (point.y - (1.0 - depth)) / depth
		else:
			near_edge = 1.0 - point.y / depth
		colors.append(Color(tint.r, tint.g, tint.b, base_alpha * clampf(near_edge, 0.0, 1.0)))
	var texture_path: String = str(props.get("texture", ""))
	var texture: Texture2D = null
	if texture_path != "":
		texture = BackgroundController._load_texture(texture_path)
	if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
		if texture_path != "":
			for index in range(colors.size()):
				colors[index] = Color(colors[index].r * 0.4, colors[index].g * 0.4, colors[index].b * 0.4, colors[index].a)
		canvas.draw_polygon(points, colors)
		return
	var corners: PackedVector2Array = _ground_cell_uvs(texture, props, cell)
	var uvs: PackedVector2Array = PackedVector2Array()
	for point in local:
		var top: Vector2 = corners[0].lerp(corners[1], point.x)
		var bottom: Vector2 = corners[3].lerp(corners[2], point.x)
		uvs.append(top.lerp(bottom, point.y))
	canvas.draw_polygon(points, colors, uvs, texture)


static func _ground_cell_uvs(texture: Texture2D, props: Dictionary, cell: Vector2i) -> PackedVector2Array:
	## UV четырёх углов клетки (левый-верх, правый-верх, правый-низ, левый-низ) для данного
	## покрытия с учётом блока, поворота и отражений (та же логика, что при покраске).
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var block: int = maxi(int(round(float(props.get("tile_size", cell_size)) / cell_size)), 1)
	var rot: int = posmod(int(props.get("rot", 0)), 4)
	var flip_x: bool = bool(props.get("flip_x", false))
	var flip_y: bool = bool(props.get("flip_y", false))
	var centre: float = float(block - 1) * 0.5
	var local: Vector2 = Vector2(float(posmod(cell.x, block)) - centre, float(posmod(cell.y, block)) - centre)
	if flip_x:
		local.x = -local.x
	if flip_y:
		local.y = -local.y
	for _step in range(rot):
		local = Vector2(local.y, -local.x)
	var source_cell: Vector2 = Vector2(roundf(local.x + centre), roundf(local.y + centre))
	var tex_size: Vector2 = Vector2(float(texture.get_width()), float(texture.get_height()))
	var piece: Vector2 = tex_size / float(block)
	var tex_center: Vector2 = (source_cell + Vector2(0.5, 0.5)) * piece
	var result: PackedVector2Array = PackedVector2Array()
	for offset in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		var t: Vector2 = offset
		if flip_x:
			t.x = -t.x
		if flip_y:
			t.y = -t.y
		for _step in range(rot):
			t = Vector2(t.y, -t.x)
		result.append((tex_center + t * piece) / tex_size)
	return result


static func draw_grid(canvas: CanvasItem, room: RoomData, zoom: float = 1.0) -> void:
	var cell: float = float(GameConfig.CELL_SIZE)
	var size: Vector2 = world_size(room)
	var thin: Color = Color(0.65, 0.78, 0.96, 0.10)
	var strong: Color = Color(0.65, 0.78, 0.96, 0.20)
	var width: float = maxf(1.0 / maxf(zoom, 0.05), 0.6)
	for x in range(room.width + 1):
		var px: float = float(x) * cell
		canvas.draw_line(Vector2(px, 0.0), Vector2(px, size.y), strong if x % 4 == 0 else thin, width)
	for y in range(room.height + 1):
		var py: float = float(y) * cell
		canvas.draw_line(Vector2(0.0, py), Vector2(size.x, py), strong if y % 4 == 0 else thin, width)
	canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(0.65, 0.78, 0.96, 0.35), false, maxf(2.0 / maxf(zoom, 0.05), 1.0))


static func _terrain_texture(path: String) -> Texture2D:
	var clean: String = path.strip_edges()
	if clean == "":
		return null
	if _terrain_texture_cache.has(clean):
		return _terrain_texture_cache[clean]
	var tex: Texture2D = SpriteLoader.load_texture(clean)
	if tex == null:
		tex = SpriteLoader.fallback_checker()
	_terrain_texture_cache[clean] = tex
	return tex


static func draw_terrain_polygons(canvas: CanvasItem, room: RoomData) -> void:
	if room == null or room.terrain_polygons.is_empty():
		return
	for poly in room.terrain_polygons:
		if not (poly is Dictionary):
			continue
		var pts: PackedVector2Array = PackedVector2Array()
		for pt in poly.get("points", []):
			pts.append(Vector2(float(pt[0]), float(pt[1])))
		if pts.size() < 3:
			continue
		# Нормализуем обход в CCW, чтобы верхние грани имели normal.y < 0.
		var _area: float = 0.0
		for _i in range(pts.size()):
			var _a: Vector2 = pts[_i]
			var _b: Vector2 = pts[(_i + 1) % pts.size()]
			_area += _a.x * _b.y - _b.x * _a.y
		if _area < 0.0:
			var _rev: PackedVector2Array = PackedVector2Array()
			for _i in range(pts.size() - 1, -1, -1):
				_rev.append(pts[_i])
			pts = _rev
		var fill_color: Color = Color(0.55, 0.4, 0.25, 0.9)
		var tint_str: String = str(poly.get("fill_tint", "#ffffff"))
		var tint: Color = Color(tint_str) if tint_str.begins_with("#") else Color.WHITE
		fill_color = fill_color * tint
		var fill_tex_path: String = str(poly.get("fill_texture_path", ""))
		var fill_tex: Texture2D = _terrain_texture(fill_tex_path)
		if fill_tex != null:
			var fill_scale: float = float(poly.get("fill_scale", 1.0))
			var tex_size: Vector2 = fill_tex.get_size()
			var uvs: PackedVector2Array = PackedVector2Array()
			for p in pts:
				uvs.append(Vector2(p.x / maxf(tex_size.x * fill_scale, 1.0), p.y / maxf(tex_size.y * fill_scale, 1.0)))
			canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			canvas.draw_colored_polygon(pts, tint, uvs, fill_tex)
			canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		else:
			canvas.draw_colored_polygon(pts, fill_color)
		# Кромка.
		var threshold: float = float(poly.get("edge_normal_threshold", -0.35))
		var edge_color: Color = Color(0.12, 0.08, 0.05, 1.0)
		var edge_thickness: float = float(poly.get("edge_thickness", 4.0))
		var edge_tex_path: String = str(poly.get("edge_texture_path", ""))
		var edge_tex: Texture2D = null
		if edge_tex_path.strip_edges() != "":
			edge_tex = _terrain_texture(edge_tex_path)
		for i in range(pts.size()):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % pts.size()]
			var edge: Vector2 = b - a
			var normal: Vector2 = Vector2(edge.y, -edge.x).normalized()
			if normal.y < threshold:
				canvas.draw_line(a, b, edge_color, edge_thickness)
				if edge_tex != null:
					var center: Vector2 = (a + b) * 0.5
					var length: float = edge.length()
					var angle: float = edge.angle()
					canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
					canvas.draw_set_transform(center, angle, Vector2.ONE)
					var rect: Rect2 = Rect2(Vector2(-length * 0.5, -edge_thickness * 0.5), Vector2(length, edge_thickness))
					canvas.draw_texture_rect(edge_tex, rect, true, Color.WHITE)
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
					canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		# Гарантированный сброс трансформации и repeat после полигона.
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED

static func draw_floor(canvas: CanvasItem, floor: FloorLayer) -> void:
	## Пол в стиле Mario Maker с автотайлингом кромок и односторонними настилами.
	FloorRenderer.draw(canvas, floor)


static func draw_terrain(canvas: CanvasItem, room: RoomData) -> void:
	var colors: Dictionary = background_colors()
	for row in room.get_ordered_entries(GameConfig.LAYER_TERRAIN):
		var cell: Vector2i = row.cell
		var item_id: String = str(row.entry.id)
		if Registry.is_liquid(item_id):
			_draw_liquid(canvas, room, cell, item_id)
		elif Registry.is_solid_tile(item_id):
			_draw_solid(canvas, room, cell, item_id, colors)
		elif Registry.is_one_way(item_id):
			_draw_one_way(canvas, room, cell, item_id)


static func _draw_liquid(canvas: CanvasItem, room: RoomData, cell: Vector2i, item_id: String) -> void:
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var base: Color = Registry.color_of(item_id)
	var effect: String = Registry.effect_of(item_id)
	var origin: Vector2 = Vector2(float(cell.x) * cell_size, float(cell.y) * cell_size)
	var textured: bool = draw_item_texture(canvas, item_id, Rect2(origin, Vector2(cell_size, cell_size)))
	if not textured:
		canvas.draw_rect(Rect2(origin, Vector2(cell_size, cell_size)), base)
		_match_liquid_pattern(canvas, origin, cell_size, base, effect, cell)
	# Поверхность: только если сверху нет той же жидкости.
	var above: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, cell + Vector2i(0, -1))
	if above == null or str(above.id) != item_id:
		canvas.draw_rect(Rect2(origin, Vector2(cell_size, 5.0)), base.lightened(0.40))
		canvas.draw_line(origin + Vector2(0.0, 5.0), origin + Vector2(cell_size, 5.0), base.lightened(0.62), 1.5)


static func _match_liquid_pattern(canvas: CanvasItem, origin: Vector2, cell_size: float, base: Color, effect: String, cell: Vector2i) -> void:
	match effect:
		"water":
			canvas.draw_rect(Rect2(origin, Vector2(cell_size, cell_size * 0.42)), Color(0.75, 0.9, 1.0, 0.10))
			for index in range(3):
				var bx: float = origin.x + 7.0 + float((cell.x * 11 + cell.y * 5 + index * 13) % 28)
				var by: float = origin.y + 10.0 + float((cell.x * 7 + cell.y * 9 + index * 11) % 30)
				canvas.draw_arc(Vector2(bx, by), 4.0, PI, TAU, 8, Color(0.85, 0.95, 1.0, 0.40), 1.5)
		"lava":
			var glow: Color = Color("#fde047")
			var crust: Color = Color("#7f1d1d")
			var ox: float = float((cell.x * 5 + cell.y * 3) % 9)
			var oy: float = float((cell.x * 3 + cell.y * 7) % 9)
			canvas.draw_line(origin + Vector2(2.0 + ox, 12.0), origin + Vector2(18.0, 20.0 + oy), glow, 2.2, true)
			canvas.draw_line(origin + Vector2(18.0, 20.0 + oy), origin + Vector2(30.0, 15.0), glow, 2.2, true)
			canvas.draw_line(origin + Vector2(30.0, 15.0), origin + Vector2(44.0, 30.0), glow, 2.0, true)
			canvas.draw_circle(origin + Vector2(11.0 + ox, 34.0), 4.0, Color(crust.r, crust.g, crust.b, 0.65))
			canvas.draw_circle(origin + Vector2(36.0, 10.0 + oy * 0.5), 3.0, Color(crust.r, crust.g, crust.b, 0.55))
		"acid":
			var bubble: Color = Color("#d9f99d")
			for index in range(3):
				var bx: float = origin.x + 9.0 + float((cell.x * 13 + cell.y * 7 + index * 17) % 28)
				var by: float = origin.y + 9.0 + float((cell.x * 5 + cell.y * 11 + index * 9) % 30)
				var radius: float = 3.0 + float((cell.x + cell.y + index) % 3)
				canvas.draw_circle(Vector2(bx, by), radius, Color(bubble.r, bubble.g, bubble.b, 0.35))
				canvas.draw_arc(Vector2(bx, by), radius, 0.0, TAU, 12, Color(bubble.r, bubble.g, bubble.b, 0.85), 1.2)


static func _draw_solid(canvas: CanvasItem, room: RoomData, cell: Vector2i, item_id: String, colors: Dictionary) -> void:
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var group: String = Registry.autotile_group(item_id)
	var mask: int = autotile_mask(room, cell, group)
	var base: Color = Registry.color_of(item_id).lerp(colors["floor"], 0.22)
	var variation: int = ((cell.x * 7 + cell.y * 13) % 3) - 1
	base = base.lightened(0.025 * float(variation))
	var light: Color = base.lightened(0.26)
	var dark: Color = base.darkened(0.34)
	var origin: Vector2 = Vector2(float(cell.x) * cell_size, float(cell.y) * cell_size)
	var rect: Rect2 = Rect2(origin, Vector2(cell_size, cell_size))
	if draw_item_texture(canvas, item_id, rect):
		_draw_textured_edges(canvas, origin, cell_size, mask)
		return
	canvas.draw_rect(rect, base)

	# Узор внутри плитки зависит от группы автотайла.
	var seam: Color = Color(0.0, 0.0, 0.0, 0.16)
	match group:
		"metal":
			var rivet: Color = Color(0.08, 0.12, 0.18, 0.36)
			canvas.draw_circle(origin + Vector2(9.0, 9.0), 2.2, rivet)
			canvas.draw_circle(origin + Vector2(cell_size - 9.0, 9.0), 2.2, rivet)
			canvas.draw_circle(origin + Vector2(9.0, cell_size - 9.0), 2.2, rivet)
			canvas.draw_circle(origin + Vector2(cell_size - 9.0, cell_size - 9.0), 2.2, rivet)
			canvas.draw_line(origin + Vector2(cell_size * 0.5, 6.0), origin + Vector2(cell_size * 0.5, cell_size - 6.0), Color(1.0, 1.0, 1.0, 0.10), 2.0)
		"dirt":
			var speck: Color = Color(0.15, 0.08, 0.03, 0.22)
			canvas.draw_circle(origin + Vector2(13.0 + float(cell.x % 5), 16.0 + float(cell.y % 7)), 2.4, speck)
			canvas.draw_circle(origin + Vector2(32.0, 29.0), 1.9, speck)
			canvas.draw_circle(origin + Vector2(21.0, 38.0), 1.6, speck)
		_:
			canvas.draw_line(origin + Vector2(15.0, 18.0), origin + Vector2(22.0, 26.0), Color(1.0, 1.0, 1.0, 0.16), 2.0)
			canvas.draw_line(origin + Vector2(22.0, 26.0), origin + Vector2(20.0, 34.0), Color(1.0, 1.0, 1.0, 0.12), 2.0)
			canvas.draw_line(origin + Vector2(33.0, 12.0), origin + Vector2(37.0, 20.0), Color(0.0, 0.0, 0.0, 0.15), 2.0)

	# Кромки по битовой маске: открытые стороны получают свет/тень.
	if mask & MASK_N == 0:
		canvas.draw_rect(Rect2(origin, Vector2(cell_size, 4.0)), light)
	else:
		canvas.draw_line(origin, origin + Vector2(cell_size, 0.0), seam, 1.5)
	if mask & MASK_W == 0:
		canvas.draw_rect(Rect2(origin, Vector2(4.0, cell_size)), light.darkened(0.10))
	else:
		canvas.draw_line(origin, origin + Vector2(0.0, cell_size), seam, 1.5)
	if mask & MASK_E == 0:
		canvas.draw_rect(Rect2(origin + Vector2(cell_size - 4.0, 0.0), Vector2(4.0, cell_size)), dark)
	else:
		canvas.draw_line(origin + Vector2(cell_size, 0.0), origin + Vector2(cell_size, cell_size), seam, 1.5)
	if mask & MASK_S == 0:
		canvas.draw_rect(Rect2(origin + Vector2(0.0, cell_size - 4.0), Vector2(cell_size, 4.0)), dark.darkened(0.18))
	else:
		canvas.draw_line(origin + Vector2(0.0, cell_size), origin + Vector2(cell_size, cell_size), seam, 1.5)


static func _draw_textured_edges(canvas: CanvasItem, origin: Vector2, cell_size: float, mask: int) -> void:
	## Свет и тень на открытых сторонах текстурированной плитки.
	if mask & MASK_N == 0:
		canvas.draw_rect(Rect2(origin, Vector2(cell_size, 5.0)), Color(1.0, 1.0, 1.0, 0.22))
	if mask & MASK_W == 0:
		canvas.draw_rect(Rect2(origin, Vector2(5.0, cell_size)), Color(1.0, 1.0, 1.0, 0.14))
	if mask & MASK_E == 0:
		canvas.draw_rect(Rect2(origin + Vector2(cell_size - 5.0, 0.0), Vector2(5.0, cell_size)), Color(0.0, 0.0, 0.0, 0.26))
	if mask & MASK_S == 0:
		canvas.draw_rect(Rect2(origin + Vector2(0.0, cell_size - 5.0), Vector2(cell_size, 5.0)), Color(0.0, 0.0, 0.0, 0.34))


static func _draw_one_way(canvas: CanvasItem, room: RoomData, cell: Vector2i, item_id: String) -> void:
	## Тонкая платформа в верхней части клетки. Коллизия в RoomRuntime
	## создаётся на тех же 12 px (верх = cell.y * CELL + 8).
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var base: Color = Registry.color_of(item_id)
	var origin: Vector2 = Vector2(float(cell.x) * cell_size, float(cell.y) * cell_size)
	var plank: Rect2 = Rect2(origin + Vector2(0.0, 8.0), Vector2(cell_size, 12.0))
	# Тень под платформой.
	canvas.draw_rect(Rect2(origin + Vector2(2.0, 20.0), Vector2(cell_size - 4.0, 3.0)), Color(0.0, 0.0, 0.0, 0.20))
	canvas.draw_rect(plank, base)
	canvas.draw_rect(Rect2(origin + Vector2(0.0, 8.0), Vector2(cell_size, 3.0)), base.lightened(0.30))
	canvas.draw_rect(Rect2(origin + Vector2(0.0, 17.0), Vector2(cell_size, 3.0)), base.darkened(0.34))
	if item_id == "grate":
		var gap: Color = base.darkened(0.55)
		for offset in [7.0, 15.0, 23.0, 31.0, 39.0]:
			canvas.draw_rect(Rect2(origin + Vector2(offset, 9.0), Vector2(3.0, 10.0)), gap)
		canvas.draw_rect(Rect2(origin + Vector2(0.0, 12.0), Vector2(cell_size, 2.0)), base.lightened(0.12))
	else:
		# Доска: стык посередине и торцевые скобы.
		canvas.draw_line(origin + Vector2(cell_size * 0.5, 8.0), origin + Vector2(cell_size * 0.5, 20.0), base.darkened(0.42), 2.0)
		canvas.draw_circle(origin + Vector2(6.0, 14.0), 1.7, base.darkened(0.45))
		canvas.draw_circle(origin + Vector2(cell_size - 6.0, 14.0), 1.7, base.darkened(0.45))
	# Открытые торцы (сосед той же категории не рисует торец).
	if not _is_one_way_neighbour(room, cell + Vector2i(-1, 0)):
		canvas.draw_rect(Rect2(origin + Vector2(0.0, 20.0), Vector2(5.0, 9.0)), base.darkened(0.25))
		canvas.draw_polyline(PackedVector2Array([origin + Vector2(2.0, 24.0), origin + Vector2(7.0, 29.0)]), base.darkened(0.4), 2.0)
	if not _is_one_way_neighbour(room, cell + Vector2i(1, 0)):
		canvas.draw_rect(Rect2(origin + Vector2(cell_size - 5.0, 20.0), Vector2(5.0, 9.0)), base.darkened(0.25))
		canvas.draw_polyline(PackedVector2Array([origin + Vector2(cell_size - 2.0, 24.0), origin + Vector2(cell_size - 7.0, 29.0)]), base.darkened(0.4), 2.0)


static func _is_one_way_neighbour(room: RoomData, cell: Vector2i) -> bool:
	var entry: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, cell)
	if entry == null:
		return false
	return Registry.is_one_way(str(entry.id))
