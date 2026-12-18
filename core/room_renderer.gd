class_name RoomRenderer
extends RefCounted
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


static func draw_background(canvas: CanvasItem, room: RoomData, parallax: Vector2 = Vector2.ZERO) -> void:
	var size: Vector2 = world_size(room)
	var layers: Dictionary = Backgrounds.get_layers(room.background)
	if not layers.is_empty():
		_draw_layered_background(canvas, room, layers, parallax)
		return
	# Запечённый фон растягивается на всю комнату; небольшой запас по краям
	# позволяет сдвигать его для параллакса без появления пустых полос.
	var bg_texture: Texture2D = Backgrounds.get_texture(room.background)
	if bg_texture != null:
		var pad: float = 0.06
		var over_size: Vector2 = size * (1.0 + pad * 2.0)
		var shift: Vector2 = Vector2(clampf(parallax.x, -1.0, 1.0), clampf(parallax.y, -1.0, 1.0)) * size * pad
		var dest: Rect2 = Rect2(-size * pad + shift, over_size)
		canvas.draw_texture_rect(bg_texture, dest, false)
		return
	var colors: Dictionary = background_colors()
	var cell: float = float(GameConfig.CELL_SIZE)
	canvas.draw_rect(Rect2(Vector2.ZERO, size), colors["bg"])
	# Дальний план: горизонтальные полосы через ряд, создают глубину без текстур.
	var band: Color = colors["band"]
	for row in range(0, room.height, 2):
		canvas.draw_rect(Rect2(0.0, float(row) * cell, size.x, cell), Color(band.r, band.g, band.b, 0.55))
	# Верхняя дымка.
	var fog: Color = colors["fog"]
	canvas.draw_rect(Rect2(0.0, 0.0, size.x, cell * 2.0), Color(fog.r, fog.g, fog.b, 0.35))
	canvas.draw_rect(Rect2(0.0, cell * 2.0, size.x, cell * 1.5), Color(fog.r, fog.g, fog.b, 0.16))
	# Дальние колонны-силуэты (только как фон, не влияют на коллизии).
	for index in range(1, room.width, 4):
		var x: float = float(index) * cell + cell * 0.5
		var column_width: float = cell * 0.8
		var top: float = cell * 1.2
		var bottom: float = size.y - cell
		canvas.draw_rect(Rect2(x - column_width * 0.5, top, column_width, bottom - top), Color(band.r, band.g, band.b, 0.65))
		canvas.draw_rect(Rect2(x - column_width * 0.5, top, column_width * 0.28, maxf(bottom - top, 0.0)), Color(fog.r, fog.g, fog.b, 0.45))


static func _draw_layered_background(canvas: CanvasItem, room: RoomData, layers: Dictionary, parallax: Vector2) -> void:
	## База растягивается на комнату, дальний слой тайлится по горизонтали
	## со сдвигом от параллакса, пропы штампуются детерминированно по комнате.
	var size: Vector2 = world_size(room)
	var base: Texture2D = layers.get("base")
	if base != null:
		canvas.draw_texture_rect(base, Rect2(Vector2.ZERO, size), false)
	var far: Texture2D = layers.get("far")
	if far != null and far.get_height() > 0:
		var tile_h: float = size.y * 0.62
		var tile_w: float = tile_h * float(far.get_width()) / float(far.get_height())
		var shift: float = clampf(parallax.x, -1.0, 1.0) * size.x * 0.035
		var x: float = -fposmod(shift, tile_w)
		while x < size.x:
			canvas.draw_texture_rect(far, Rect2(x, size.y - tile_h, tile_w, tile_h), false)
			x += tile_w
	var props: Texture2D = layers.get("props")
	if props != null and props.get_height() > 0 and props.get_width() >= 6:
		var cols: int = 6
		var cell_w: float = float(props.get_width()) / float(cols)
		var cell_h: float = float(props.get_height())
		var prop_size: float = clampf(size.y * 0.26, 64.0, 210.0)
		var count: int = clampi(4 + room.width / 8, 4, 8)
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = int(room.id.hash()) ^ (room.width * 73856093) ^ (room.height * 19349663)
		var prop_shift: float = -clampf(parallax.x, -1.0, 1.0) * size.x * 0.02
		for index in range(count):
			var cell: int = rng.randi_range(0, cols - 1)
			var t: float = (float(index) + rng.randf_range(0.15, 0.85)) / float(count)
			var px: float = lerpf(size.x * 0.02, size.x * 0.98 - prop_size, t) + prop_shift + rng.randf_range(-18.0, 18.0)
			px = clampf(px, -prop_size * 0.2, maxf(size.x - prop_size * 0.8, -prop_size * 0.2))
			var py: float = lerpf(size.y * 0.58, size.y * 0.92 - prop_size * 0.35, rng.randf())
			var src: Rect2 = Rect2(float(cell) * cell_w, 0.0, cell_w, cell_h)
			canvas.draw_texture_rect_region(props, Rect2(px, py, prop_size, prop_size), src, Color(1.0, 1.0, 1.0, 0.78))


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
