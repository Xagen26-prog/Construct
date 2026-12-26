class_name GroundBlend
extends RefCounted
## Покрытие карты мира: плавные переходы между текстурами тайлами «dual-grid».
##
## Каждая закрашенная клетка хранит одну текстуру (и, если красили поверх, нижние слои
## в props.under). Для каждой текстуры рисуются тайлы 96x96, смещённые на пол-клетки:
## тайл выбирается по 4 соседним клеткам (16 вариантов формы, как набор Wang из 16 тайлов).
## Формы — скруглённые органичные края; текстуры верхних слоёв ложатся поверх нижних.
## Тайлы создаются лениво из ЛЮБОЙ загруженной бесшовной картинки и кэшируются.

const TILE: int = 96
const NOISE_AMP: float = 0.14
const NOISE_WAVES: Array = [[1, 2, 0.3], [2, 1, 1.7], [3, 2, 2.9], [2, 3, 4.1], [4, 1, 5.3]]

static var _masks: Dictionary = {}      # "индекс|мягкость" -> PackedByteArray (TILE*TILE)
static var _prepared: Dictionary = {}   # ключ покрытия -> {"data": PackedByteArray, "size": int}
static var _tiles: Dictionary = {}      # "ключ|индекс|мягкость|sx|sy" -> ImageTexture
static var _under_cache: Dictionary = {}
static var _plan: Array = []
static var _plan_room_id: int = 0
static var _plan_signature: int = 0


static func clear_caches() -> void:
	_blob_index.clear()
	_masks.clear()
	_prepared.clear()
	_tiles.clear()
	_plan.clear()
	_plan_room_id = 0
	_plan_signature = 0


# ---------------------------------------------------------------------------
# Стек слоёв клетки (props.under — JSON предыдущего покрытия)
# ---------------------------------------------------------------------------

static func stack_of(props: Dictionary) -> Array:
	## Слои клетки снизу вверх; у каждого словаря поле under убрано.
	var under_text: String = str(props.get("under", ""))
	var result: Array = []
	if under_text != "":
		if _under_cache.has(under_text):
			result = (_under_cache[under_text] as Array).duplicate()
		else:
			var parsed: Variant = JSON.parse_string(under_text)
			if parsed is Dictionary:
				result = stack_of(parsed as Dictionary)
			_under_cache[under_text] = result.duplicate()
	var top: Dictionary = props.duplicate()
	top.erase("under")
	result.append(top)
	return result


static func encode_under(layers: Array) -> String:
	## Кодирует список слоёв (снизу вверх) в строку для props.under следующего слоя.
	var text: String = ""
	for item in layers:
		var layer_props: Dictionary = (item as Dictionary).duplicate()
		layer_props["under"] = text
		text = JSON.stringify(layer_props)
	return text


static func layer_of(props: Dictionary) -> int:
	return clampi(int(props.get("layer", 1)), 1, 9)


static func key_of(props: Dictionary) -> String:
	## «Одно и то же покрытие»: текстура, цвет, прозрачность, поворот, отражения, блок, слой.
	return "%s|%s|%s|%s|%s|%s|%s|%d|%s" % [
		str(props.get("texture", "")), str(props.get("tint", "#ffffff")),
		str(snappedf(float(props.get("opacity", 1.0)), 0.01)),
		str(posmod(int(props.get("rot", 0)), 4)), str(bool(props.get("flip_x", false))),
		str(bool(props.get("flip_y", false))), str(block_of(props)), layer_of(props), str(props.get("autotile", ""))]


static func block_of(props: Dictionary) -> int:
	var cell_size: float = float(GameConfig.CELL_SIZE)
	return clampi(int(round(float(props.get("tile_size", cell_size)) / cell_size)), 1, 16)


# ---------------------------------------------------------------------------
# Формы переходов
# ---------------------------------------------------------------------------

static func _noise_at(x: int, y: int) -> float:
	## Периодический шум: на левом/правом и верхнем/нижнем краях тайла одинаков,
	## поэтому соседние тайлы стыкуются без швов.
	var u: float = (float(x) + 0.5) / float(TILE)
	var v: float = (float(y) + 0.5) / float(TILE)
	var total: float = 0.0
	for wave in NOISE_WAVES:
		total += sin(TAU * (float(wave[0]) * u + float(wave[1]) * v) + float(wave[2]))
	return total / float(NOISE_WAVES.size()) * NOISE_AMP


static func mask_for(index: int, soft_level: int) -> PackedByteArray:
	## Прозрачность тайла: 0 — клетки нет, 255 — есть. index = TL*1 + TR*2 + BR*4 + BL*8.
	var cache_key: String = "%d|%d" % [index, soft_level]
	if _masks.has(cache_key):
		return _masks[cache_key]
	var data: PackedByteArray = PackedByteArray()
	data.resize(TILE * TILE)
	var tl: float = float(index & 1)
	var tr: float = float((index >> 1) & 1)
	var br: float = float((index >> 2) & 1)
	var bl: float = float((index >> 3) & 1)
	var half_width: float = 0.03 + 0.045 * float(clampi(soft_level, 0, 4))
	var wobble: bool = index != 0 and index != 15
	for y in range(TILE):
		var v: float = (float(y) + 0.5) / float(TILE)
		for x in range(TILE):
			var u: float = (float(x) + 0.5) / float(TILE)
			var field: float = tl * (1.0 - u) * (1.0 - v) + tr * u * (1.0 - v) + br * u * v + bl * (1.0 - u) * v
			if wobble:
				field += _noise_at(x, y)
			var t: float = clampf((field - 0.5 + half_width) / (2.0 * half_width), 0.0, 1.0)
			data[y * TILE + x] = int(t * t * (3.0 - 2.0 * t) * 255.0)
	_masks[cache_key] = data
	return data


# ---------------------------------------------------------------------------
# Подготовка текстуры и тайлы
# ---------------------------------------------------------------------------

static func _prepare(key: String, props: Dictionary) -> Dictionary:
	if _prepared.has(key):
		return _prepared[key]
	var block: int = block_of(props)
	var size: int = TILE * block
	var tint_text: String = str(props.get("tint", "#ffffff"))
	var tint: Color = Color(tint_text) if Color.html_is_valid(tint_text) else Color.WHITE
	var opacity: float = clampf(float(props.get("opacity", 1.0)), 0.0, 1.0)
	var image: Image = null
	var texture_path: String = str(props.get("texture", ""))
	if texture_path != "":
		var texture: Texture2D = BackgroundController._load_texture(texture_path)
		if texture != null:
			image = texture.get_image()
	if image == null or image.is_empty():
		image = Image.create(size, size, false, Image.FORMAT_RGBA8)
		var fill: Color = tint if texture_path == "" else Color(0.35, 0.35, 0.35, 1.0)
		image.fill(fill)
		tint = Color.WHITE
	else:
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		if image.get_width() != size or image.get_height() != size:
			image.resize(size, size, Image.INTERPOLATE_LANCZOS)
		for _step in range(posmod(int(props.get("rot", 0)), 4)):
			image.rotate_90(CLOCKWISE)
		if bool(props.get("flip_x", false)):
			image.flip_x()
		if bool(props.get("flip_y", false)):
			image.flip_y()
	var data: PackedByteArray = image.get_data()
	if not tint.is_equal_approx(Color.WHITE) or opacity < 0.999:
		var mul_r: float = tint.r
		var mul_g: float = tint.g
		var mul_b: float = tint.b
		var mul_a: float = opacity
		for offset in range(0, data.size(), 4):
			data[offset] = int(float(data[offset]) * mul_r)
			data[offset + 1] = int(float(data[offset + 1]) * mul_g)
			data[offset + 2] = int(float(data[offset + 2]) * mul_b)
			data[offset + 3] = int(float(data[offset + 3]) * mul_a)
	var result: Dictionary = {"data": data, "size": size}
	_prepared[key] = result
	return result


static func _tile_texture(key: String, prepared: Dictionary, index: int, soft_level: int, start_x: int, start_y: int) -> ImageTexture:
	var cache_key: String = "%s|%d|%d|%d|%d" % [key, index, soft_level, start_x, start_y]
	if _tiles.has(cache_key):
		return _tiles[cache_key]
	var source: PackedByteArray = prepared.data
	var size: int = int(prepared.size)
	var mask: PackedByteArray = PackedByteArray() if index == 15 else mask_for(index, soft_level)
	var out: PackedByteArray = PackedByteArray()
	out.resize(TILE * TILE * 4)
	for y in range(TILE):
		var src_row: int = ((start_y + y) % size) * size
		for x in range(TILE):
			var src: int = (src_row + (start_x + x) % size) * 4
			var dst: int = (y * TILE + x) * 4
			out[dst] = source[src]
			out[dst + 1] = source[src + 1]
			out[dst + 2] = source[src + 2]
			if index == 15:
				out[dst + 3] = source[src + 3]
			else:
				out[dst + 3] = (int(source[src + 3]) * int(mask[y * TILE + x])) / 255
	var texture: ImageTexture = ImageTexture.create_from_image(Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGBA8, out))
	_tiles[cache_key] = texture
	return texture


# ---------------------------------------------------------------------------
# План отрисовки
# ---------------------------------------------------------------------------

static func _plan_for(room: RoomData) -> Array:
	var back: Dictionary = room.layers.get(GameConfig.LAYER_BACK, {})
	var signature: int = hash([back.hash(), room.width, room.height])
	var room_id: int = room.get_instance_id()
	if room_id == _plan_room_id and signature == _plan_signature:
		return _plan
	_plan = _build_plan(room, back)
	_plan_room_id = room_id
	_plan_signature = signature
	return _plan


static func _build_plan(room: RoomData, back: Dictionary) -> Array:
	var sets: Dictionary = {}
	for cell in back.keys():
		var entry: Dictionary = back[cell]
		if str(entry.get("id", "")) != "map_ground":
			continue
		for layer_props in stack_of(entry.get("props", {})):
			# Клетки кисти тайлов рисует TileBrush, не GroundBlend.
			if str(layer_props.get("tile_atlas", "")) != "":
				continue
			var key: String = key_of(layer_props)
			if not sets.has(key):
				sets[key] = {"props": layer_props, "cells": {}}
			(sets[key].cells as Dictionary)[cell] = true
	var keys: Array = sets.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		var la: int = layer_of(sets[a].props)
		var lb: int = layer_of(sets[b].props)
		return la < lb if la != lb else a < b)
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var room_rect: Rect2 = Rect2(0.0, 0.0, float(room.width) * cell_size, float(room.height) * cell_size)
	var plan: Array = []
	for key in keys:
		var props: Dictionary = sets[key].props
		var cells: Dictionary = sets[key].cells
		if str(props.get("autotile", "")) != "":
			_plan_autotile(plan, props, cells, room, room_rect)
			continue
		var soft_level: int = clampi(int(round(float(props.get("soft", 1.0)) * 4.0)), 0, 4)
		var prepared: Dictionary = _prepare(key, props)
		var size: int = int(prepared.size)
		var vertices: Dictionary = {}
		for cell in cells.keys():
			var c: Vector2i = cell
			for dx in range(2):
				for dy in range(2):
					vertices[Vector2i(c.x + dx, c.y + dy)] = true
		for vertex in vertices.keys():
			var v: Vector2i = vertex
			var index: int = 0
			if _has_cell(cells, v.x - 1, v.y - 1, room):
				index |= 1
			if _has_cell(cells, v.x, v.y - 1, room):
				index |= 2
			if _has_cell(cells, v.x, v.y, room):
				index |= 4
			if _has_cell(cells, v.x - 1, v.y, room):
				index |= 8
			if index == 0:
				continue
			var dest: Rect2 = Rect2((float(v.x) - 0.5) * cell_size, (float(v.y) - 0.5) * cell_size, cell_size, cell_size).intersection(room_rect)
			if dest.size.x <= 0.0 or dest.size.y <= 0.0:
				continue
			var start_x: int = posmod((2 * v.x - 1) * (TILE / 2), size)
			var start_y: int = posmod((2 * v.y - 1) * (TILE / 2), size)
			var texture: ImageTexture = _tile_texture(key, prepared, index, soft_level, start_x, start_y)
			var source_pos: Vector2 = (dest.position - Vector2((float(v.x) - 0.5) * cell_size, (float(v.y) - 0.5) * cell_size)) * (float(TILE) / cell_size)
			plan.append([texture, dest, Rect2(source_pos, dest.size * (float(TILE) / cell_size)), Color.WHITE])
	return plan


static func _has_cell(cells: Dictionary, x: int, y: int, room: RoomData) -> bool:
	## За краем комнаты считаем продолжение ближайшей клетки: края карты залиты без скруглений.
	return cells.has(Vector2i(clampi(x, 0, room.width - 1), clampi(y, 0, room.height - 1)))


static func draw(canvas: CanvasItem, room: RoomData) -> void:
	if room == null or room.view_mode != "map":
		return
	for op in _plan_for(room):
		canvas.draw_texture_rect_region(op[0], op[1], op[2], op[3])


# ---------------------------------------------------------------------------
# Автотайл (47 вариантов): набор 4 столбца x 3 строки, квадраты по четвертинкам
# ---------------------------------------------------------------------------
# Набор: (0,0) угол ЛВ  (1,0) верх  (2,0) угол ПВ  (3,0) внутренний угол
#        (0,1) лево     (1,1) центр (2,1) право
#        (0,2) угол ЛН  (1,2) низ   (2,2) угол ПН
# Клетка рисуется 4 четвертинками; каждая выбирается по 3 соседям (2 стороны + диагональ),
# отсюда все 47 вариантов «blob»-автотайла.

const _OUTER: Array = [Vector2i(0, 0), Vector2i(2, 0), Vector2i(0, 2), Vector2i(2, 2)]  # TL TR BL BR
const _EDGE_V: Array = [Vector2i(1, 0), Vector2i(1, 0), Vector2i(1, 2), Vector2i(1, 2)]  # нет соседа по вертикали, есть по горизонтали
const _EDGE_H: Array = [Vector2i(0, 1), Vector2i(2, 1), Vector2i(0, 1), Vector2i(2, 1)]  # нет соседа по горизонтали, есть по вертикали
const _INNER: Vector2i = Vector2i(3, 0)
const _CENTER: Vector2i = Vector2i(1, 1)


static var _blob_index: Dictionary = {}


static func blob_index() -> Dictionary:
	## Маска соседей (N=1 NE=2 E=4 SE=8 S=16 SW=32 W=64 NW=128; угол учитывается, только если
	## есть обе стороны рядом) -> номер тайла 0..46 в порядке возрастания маски. Раскладка 8 в ряд.
	if _blob_index.is_empty():
		var masks: Array = []
		for raw in range(256):
			var m: int = raw
			if (m & 2) != 0 and ((m & 1) == 0 or (m & 4) == 0):
				m &= ~2
			if (m & 8) != 0 and ((m & 4) == 0 or (m & 16) == 0):
				m &= ~8
			if (m & 32) != 0 and ((m & 16) == 0 or (m & 64) == 0):
				m &= ~32
			if (m & 128) != 0 and ((m & 64) == 0 or (m & 1) == 0):
				m &= ~128
			if not masks.has(m):
				masks.append(m)
		masks.sort()
		for i in range(masks.size()):
			_blob_index[int(masks[i])] = i
	return _blob_index


static func _plan_blob47(plan: Array, texture: Texture2D, props: Dictionary, cells: Dictionary, room: RoomData, room_rect: Rect2) -> void:
	var tile: float = float(texture.get_width()) / 8.0
	if tile < 2.0 or float(texture.get_height()) < tile * 6.0 - 1.0:
		return
	var index_of: Dictionary = blob_index()
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var tint_text: String = str(props.get("tint", "#ffffff"))
	var modulate: Color = Color(tint_text) if Color.html_is_valid(tint_text) else Color.WHITE
	modulate.a = clampf(float(props.get("opacity", 1.0)), 0.0, 1.0)
	var dirs: Array = [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]
	for cell in cells.keys():
		var c: Vector2i = cell
		var mask: int = 0
		for bit in range(8):
			var d: Vector2i = dirs[bit]
			if _has_cell(cells, c.x + d.x, c.y + d.y, room):
				mask |= 1 << bit
		if (mask & 2) != 0 and ((mask & 1) == 0 or (mask & 4) == 0):
			mask &= ~2
		if (mask & 8) != 0 and ((mask & 4) == 0 or (mask & 16) == 0):
			mask &= ~8
		if (mask & 32) != 0 and ((mask & 16) == 0 or (mask & 64) == 0):
			mask &= ~32
		if (mask & 128) != 0 and ((mask & 64) == 0 or (mask & 1) == 0):
			mask &= ~128
		var index: int = int(index_of.get(mask, 0))
		var dest: Rect2 = Rect2(Vector2(c) * cell_size, Vector2(cell_size, cell_size)).intersection(room_rect)
		if dest.size.x <= 0.0 or dest.size.y <= 0.0:
			continue
		var src_origin: Vector2 = Vector2(float(index % 8), float(index / 8)) * tile
		plan.append([texture, dest, Rect2(src_origin, Vector2(tile, tile)), modulate])


static func _plan_autotile(plan: Array, props: Dictionary, cells: Dictionary, room: RoomData, room_rect: Rect2) -> void:
	var set_path: String = str(props.get("autotile", ""))
	var texture: Texture2D = BackgroundController._load_texture(set_path)
	if texture == null:
		return
	if "/tileset47/" in set_path:
		_plan_blob47(plan, texture, props, cells, room, room_rect)
		return
	var tile: float = float(texture.get_width()) / 4.0
	if tile < 2.0 or float(texture.get_height()) < tile * 3.0 - 1.0:
		return
	var half: float = tile * 0.5
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var quarter: float = cell_size * 0.5
	var tint_text: String = str(props.get("tint", "#ffffff"))
	var modulate: Color = Color(tint_text) if Color.html_is_valid(tint_text) else Color.WHITE
	modulate.a = clampf(float(props.get("opacity", 1.0)), 0.0, 1.0)
	var offsets: Array = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
	for cell in cells.keys():
		var c: Vector2i = cell
		var has: Dictionary = {}
		var all_present: bool = true
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var present: bool = _has_cell(cells, c.x + dx, c.y + dy, room)
				has[Vector2i(dx, dy)] = present
				all_present = all_present and present
		var origin: Vector2 = Vector2(float(c.x) * cell_size, float(c.y) * cell_size)
		if all_present:
			plan.append([texture, Rect2(origin, Vector2(cell_size, cell_size)), Rect2(Vector2(_CENTER) * tile, Vector2(tile, tile)), modulate])
			continue
		for q in range(4):
			var off: Vector2i = offsets[q]
			var v_present: bool = bool(has[Vector2i(0, off.y)])
			var h_present: bool = bool(has[Vector2i(off.x, 0)])
			var d_present: bool = bool(has[off])
			var tile_pos: Vector2i
			if not v_present and not h_present:
				tile_pos = _OUTER[q]
			elif not v_present:
				tile_pos = _EDGE_V[q]
			elif not h_present:
				tile_pos = _EDGE_H[q]
			elif not d_present:
				tile_pos = _INNER
			else:
				tile_pos = _CENTER
			var sub: Vector2 = Vector2(half if off.x > 0 else 0.0, half if off.y > 0 else 0.0)
			var dest: Rect2 = Rect2(origin + Vector2(quarter if off.x > 0 else 0.0, quarter if off.y > 0 else 0.0), Vector2(quarter, quarter)).intersection(room_rect)
			if dest.size.x <= 0.0 or dest.size.y <= 0.0:
				continue
			plan.append([texture, dest, Rect2(Vector2(tile_pos) * tile + sub, Vector2(half, half)), modulate])
