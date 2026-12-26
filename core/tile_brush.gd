class_name TileBrush
extends RefCounted
## Кисть тайлов из произвольного PNG/WebP-атласа.
## Художник рисует лист целиком, поэтому клетки карты хранят адрес атласа и
## индекс тайла в нём. Размер клетки атласа лежит в JSON рядом с картинкой.

const ASSET_KIND: String = "atlas"
const DEFAULT_TILE_SIZE: int = 48
const MIN_TILE_SIZE: int = 8
const MAX_TILE_SIZE: int = 256
## Разметка автотайла (как peering bits в Godot): биты 0..3 — стороны (верх, право, низ, лево),
## биты 4..7 — углы (лево-верх, право-верх, право-низ, лево-низ).
const TERRAIN_BIT_SIDES: int = 15
const TERRAIN_BIT_CORNERS: int = 240
const TERRAIN_MATCH_BOTH: int = 0  ## стороны и углы
const TERRAIN_MATCH_SIDES: int = 1  ## только стороны
const TERRAIN_MATCH_CORNERS: int = 2  ## только углы

static var _atlas_cache: Dictionary = {}  # путь -> {"texture": Texture2D, "tile_w": int, "tile_h": int}
static var _terrain_cache: Dictionary = {}  # путь -> {имя территории: {Vector2i: биты}}


static func clear_caches() -> void:
	_atlas_cache.clear()
	_terrain_cache.clear()


static func size_json_path(image_path: String) -> String:
	## JSON с размером клетки лежит рядом с атласом и называется так же.
	return image_path.get_basename() + ".json"


static func _int_in_range(value: Variant, fallback: int) -> int:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return clampi(int(round(float(value))), MIN_TILE_SIZE, MAX_TILE_SIZE)
	return fallback


static func _read_sidecar(image_path: String) -> Dictionary:
	## Содержимое JSON рядом с атласом (размер клетки и веса тайлов).
	if image_path == "":
		return {}
	var json_path: String = size_json_path(image_path)
	if not FileAccess.file_exists(json_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	return parsed if parsed is Dictionary else {}


static func _write_sidecar(image_path: String, data: Dictionary) -> bool:
	if image_path == "":
		return false
	var file: FileAccess = FileAccess.open(size_json_path(image_path), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	_atlas_cache.erase(image_path)
	_terrain_cache.erase(image_path)
	return true


static func tile_size_of(image_path: String) -> Vector2i:
	## Размер клетки из JSON; если файла нет или он битый — 48x48.
	var data: Dictionary = _read_sidecar(image_path)
	return Vector2i(
		_int_in_range(data.get("tile_w", DEFAULT_TILE_SIZE), DEFAULT_TILE_SIZE),
		_int_in_range(data.get("tile_h", DEFAULT_TILE_SIZE), DEFAULT_TILE_SIZE)
	)


static func save_tile_size(image_path: String, size: Vector2i) -> bool:
	## Сохраняет {"tile_w":..,"tile_h":..} рядом с атласом, не теряя веса тайлов.
	if image_path == "":
		return false
	var data: Dictionary = _read_sidecar(image_path)
	data["tile_w"] = clampi(size.x, MIN_TILE_SIZE, MAX_TILE_SIZE)
	data["tile_h"] = clampi(size.y, MIN_TILE_SIZE, MAX_TILE_SIZE)
	return _write_sidecar(image_path, data)


static func _terrains_of(image_path: String) -> Dictionary:
	## Все территории атласа из JSON: {имя: {Vector2i(col,row): int биты}}. Кэшируется.
	if image_path == "":
		return {}
	if _terrain_cache.has(image_path):
		return _terrain_cache[image_path]
	var result: Dictionary = {}
	var raw: Variant = _read_sidecar(image_path).get("terrains", {})
	if raw is Dictionary:
		for name_key in (raw as Dictionary).keys():
			var terrain_name: String = str(name_key)
			var tiles_raw: Variant = (raw as Dictionary)[name_key]
			if terrain_name == "" or not (tiles_raw is Dictionary):
				continue
			var tiles: Dictionary = {}
			for tile_key in (tiles_raw as Dictionary).keys():
				var parts: PackedStringArray = str(tile_key).split(",")
				if parts.size() != 2:
					continue
				var col: int = int(parts[0].strip_edges())
				var row: int = int(parts[1].strip_edges())
				if col >= 0 and row >= 0:
					tiles[Vector2i(col, row)] = clampi(int(round(float((tiles_raw as Dictionary)[tile_key]))), 0, 255)
			result[terrain_name] = tiles
	_terrain_cache[image_path] = result
	return result


static func terrain_names_of(image_path: String) -> Array:
	## Имена территорий (разметка стрелками) из JSON рядом с атласом.
	var names: Array = _terrains_of(image_path).keys()
	names.sort()
	return names


static func terrain_tiles_of(image_path: String, terrain_name: String) -> Dictionary:
	## Тайлы территории: {Vector2i(col,row): биты соседей}. Пусто — территории нет.
	if terrain_name == "":
		return {}
	var all: Dictionary = _terrains_of(image_path)
	if not all.has(terrain_name):
		return {}
	return (all[terrain_name] as Dictionary).duplicate()


static func save_terrain_tiles(image_path: String, terrain_name: String, tiles: Dictionary) -> bool:
	## Сохраняет тайлы одной территории в JSON рядом с атласом, не теряя остальные данные.
	## Пустой словарь оставляет территорию без тайлов (её можно наполнить позже).
	if image_path == "" or terrain_name == "":
		return false
	var data: Dictionary = _read_sidecar(image_path)
	var all: Dictionary = {}
	var raw: Variant = data.get("terrains", {})
	if raw is Dictionary:
		for name_key in (raw as Dictionary).keys():
			var old_tiles: Variant = (raw as Dictionary)[name_key]
			if old_tiles is Dictionary:
				all[str(name_key)] = (old_tiles as Dictionary).duplicate(true)
	var clean: Dictionary = {}
	for key in tiles.keys():
		if not (key is Vector2i):
			continue
		var cell: Vector2i = key
		if cell.x >= 0 and cell.y >= 0:
			clean["%d,%d" % [cell.x, cell.y]] = clampi(int(round(float(tiles[key]))), 0, 255)
	all[terrain_name] = clean
	data["terrains"] = all
	return _write_sidecar(image_path, data)


static func tile_weights_of(image_path: String) -> Dictionary:
	## Веса тайлов из JSON: {Vector2i(col, row): float}. Нет веса — 1.
	var result: Dictionary = {}
	var raw: Variant = _read_sidecar(image_path).get("weights", {})
	if not (raw is Dictionary):
		return result
	for key in (raw as Dictionary).keys():
		var parts: PackedStringArray = str(key).split(",")
		if parts.size() != 2:
			continue
		var col: int = int(parts[0].strip_edges())
		var row: int = int(parts[1].strip_edges())
		var weight: float = clampf(float((raw as Dictionary)[key]), 0.0, 100.0)
		if col >= 0 and row >= 0 and weight > 0.0:
			result[Vector2i(col, row)] = weight
	return result


static func save_tile_weights(image_path: String, weights: Dictionary) -> bool:
	## Сохраняет веса тайлов в тот же JSON рядом с атласом.
	var clean: Dictionary = {}
	for key in weights.keys():
		if not (key is Vector2i):
			continue
		var cell: Vector2i = key
		var weight: float = clampf(float(weights[key]), 0.0, 100.0)
		if cell.x >= 0 and cell.y >= 0 and weight > 0.0:
			clean["%d,%d" % [cell.x, cell.y]] = weight
	var data: Dictionary = _read_sidecar(image_path)
	data["weights"] = clean
	return _write_sidecar(image_path, data)


static func atlas_info(image_path: String) -> Dictionary:
	## {"texture": Texture2D или null, "tile_w": int, "tile_h": int}. Текстура кэшируется.
	if _atlas_cache.has(image_path):
		return _atlas_cache[image_path]
	var size: Vector2i = tile_size_of(image_path)
	var info: Dictionary = {"texture": BackgroundController._load_texture(image_path), "tile_w": size.x, "tile_h": size.y}
	_atlas_cache[image_path] = info
	return info


static func _tile_pos(raw: Variant) -> Vector2i:
	## props.tile = [col, row]; после JSON числа могут прийти как float.
	if raw is Array and (raw as Array).size() >= 2:
		var arr: Array = raw
		if (typeof(arr[0]) == TYPE_INT or typeof(arr[0]) == TYPE_FLOAT) and (typeof(arr[1]) == TYPE_INT or typeof(arr[1]) == TYPE_FLOAT):
			return Vector2i(int(round(float(arr[0]))), int(round(float(arr[1]))))
	return Vector2i(-1, -1)


static func _terrain_base(raw: String) -> Vector2i:
	## База автотайла из props.terrain = "col,row"; (-1,-1) — не автотайл.
	var parts: PackedStringArray = raw.split(",")
	if parts.size() != 2:
		return Vector2i(-1, -1)
	return Vector2i(int(parts[0].strip_edges()), int(parts[1].strip_edges()))


static func _terrain_prio(raw: Variant) -> int:
	## Приоритет территории клетки: 1..9. Больше — старше.
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return clampi(int(round(float(raw))), 1, 9)
	return 1


static func _terrain_matches(n_props: Dictionary, atlas_path: String, terrain: String, prio: int, marked: bool = false) -> bool:
	## Сосед относится к той же территории: тот же автотайл или территория с большим приоритетом
	## (старшая территория «съедает» край младшей, как приоритет террейнов в Godot).
	if str(n_props.get("tile_atlas", "")) != atlas_path:
		return false
	if bool(n_props.get("terrain_marked", false)) != marked:
		return false
	var n_terrain: String = str(n_props.get("terrain", ""))
	if n_terrain == "":
		return false
	if n_terrain == terrain:
		return true
	return _terrain_prio(n_props.get("terrain_prio", 1)) > prio


static func _neighbor_is_own(back: Dictionary, at: Vector2i, atlas_path: String, terrain: String, prio: int, marked: bool) -> bool:
	## Своя ли клетка at для территории: тот же автотайл или старшая территория.
	var neighbor: Variant = back.get(at)
	if not (neighbor is Dictionary):
		return false
	if str((neighbor as Dictionary).get("id", "")) != "map_ground":
		return false
	return _terrain_matches((neighbor as Dictionary).get("props", {}), atlas_path, terrain, prio, marked)


static func peering_pattern(back: Dictionary, cell: Vector2i, atlas_path: String, terrain: String, prio: int = 1) -> int:
	## Картина соседей клетки для разметки (8 бит): 0..3 — стороны (верх, право, низ, лево),
	## 4..7 — углы (лево-верх, право-верх, право-низ, лево-низ).
	var pattern: int = 0
	var sides: Array = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for i in range(4):
		if _neighbor_is_own(back, cell + (sides[i] as Vector2i), atlas_path, terrain, prio, true):
			pattern |= 1 << i
	var corners: Array = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
	for k in range(4):
		if _neighbor_is_own(back, cell + (corners[k] as Vector2i), atlas_path, terrain, prio, true):
			pattern |= 1 << (4 + k)
	return pattern


static func _bit_count(value: int) -> int:
	var count: int = 0
	var rest: int = value
	while rest != 0:
		count += rest & 1
		rest >>= 1
	return count


static func peering_tile_pos(pattern: int, tiles: Dictionary, match_mode: int = TERRAIN_MATCH_BOTH) -> Vector2i:
	## Тайл территории по картине соседей: tiles = {Vector2i: биты}.
	## Ищет тайл, у которого отмеченные биты совпадают с картиной (в режиме — только его биты).
	## Точное совпадение важнее; если его нет — тайл с наименьшим числом несовпадений,
	## при равенстве — первый по порядку в атласе. (-1,-1) — тайлов нет.
	if tiles.is_empty():
		return Vector2i(-1, -1)
	var compare_bits: int = 255
	if match_mode == TERRAIN_MATCH_SIDES:
		compare_bits = TERRAIN_BIT_SIDES
	elif match_mode == TERRAIN_MATCH_CORNERS:
		compare_bits = TERRAIN_BIT_CORNERS
	var positions: Array = tiles.keys()
	positions.sort()
	var best: Vector2i = Vector2i(-1, -1)
	var best_score: int = 99
	for pos in positions:
		var diff: int = (int(tiles[pos]) ^ pattern) & compare_bits
		var score: int = _bit_count(diff)
		if score < best_score:
			best = pos
			best_score = score
			if score == 0:
				break
	return best


static func terrain_tile_pos(back: Dictionary, cell: Vector2i, atlas_path: String, terrain: String, base: Vector2i, corners: bool = false, prio: int = 1) -> Vector2i:
	## Тайл автотайла по соседям (как Terrains в Godot):
	## бит 0 — верх, 1 — право, 2 — низ, 3 — лево. Блок 4×4 от base: col = mask % 4, row = mask / 4.
	## corners — внутренние углы: 4 тайла в строке base.y + 4 под блоком,
	## порядок: лево-верх, право-верх, право-низ, лево-низ.
	var sides: Array = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var matched: Array = [false, false, false, false]
	var mask: int = 0
	for i in range(4):
		var neighbor: Variant = back.get(cell + (sides[i] as Vector2i))
		if neighbor is Dictionary and str((neighbor as Dictionary).get("id", "")) == "map_ground":
			var n_props: Dictionary = (neighbor as Dictionary).get("props", {})
			if _terrain_matches(n_props, atlas_path, terrain, prio):
				matched[i] = true
				mask |= 1 << i
	if corners:
		# Внутренний угол: обе стороны на месте, а диагональ — чужая или пустая.
		var corner_sides: Array = [[3, 0], [0, 1], [1, 2], [2, 3]]
		var corner_dirs: Array = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
		for k in range(4):
			var pair: Array = corner_sides[k]
			if not (bool(matched[int(pair[0])]) and bool(matched[int(pair[1])])):
				continue
			var diagonal: Variant = back.get(cell + (corner_dirs[k] as Vector2i))
			var diag_ok: bool = false
			if diagonal is Dictionary and str((diagonal as Dictionary).get("id", "")) == "map_ground":
				diag_ok = _terrain_matches((diagonal as Dictionary).get("props", {}), atlas_path, terrain, prio)
			if not diag_ok:
				return Vector2i(base.x + k, base.y + 4)
	return Vector2i(base.x + (mask % 4), base.y + int(mask / 4))


static func tile_draw_transform(dest: Rect2, cell_size: float, rot: int, transpose: bool) -> Transform2D:
	## Матрица тайла в клетке: сначала транспонирование, потом поворот на rot×90° по часовой.
	## Возвращает Transform2D, который переводит пиксели тайла (0..cell_size) в клетку dest.
	var a: Vector2 = Vector2(1.0, 0.0)  # куда идёт локальная ось X
	var b: Vector2 = Vector2(0.0, 1.0)  # куда идёт локальная ось Y
	if transpose:
		a = Vector2(0.0, 1.0)
		b = Vector2(1.0, 0.0)
	for i in range(posmod(rot, 4)):
		# Поворот по часовой в экранных координатах: (x, y) -> (-y, x).
		a = Vector2(-a.y, a.x)
		b = Vector2(-b.y, b.x)
	var min_x: float = minf(0.0, minf(minf(a.x, b.x), a.x + b.x))
	var min_y: float = minf(0.0, minf(minf(a.y, b.y), a.y + b.y))
	return Transform2D(a, b, dest.position - Vector2(min_x, min_y) * cell_size)


static func draw_plan(room: RoomData) -> Array:
	## План отрисовки: [текстура, цель, источник, модуляция, матрица тайла].
	## Вызовы группируются по атласу, чтобы текстура переключалась реже.
	if room == null or room.view_mode != "map":
		return []
	var back: Dictionary = room.layers.get(GameConfig.LAYER_BACK, {})
	var grouped: Dictionary = {}
	for cell in back.keys():
		var entry: Variant = back[cell]
		if not (entry is Dictionary):
			continue
		if str((entry as Dictionary).get("id", "")) != "map_ground":
			continue
		var props: Dictionary = (entry as Dictionary).get("props", {})
		var atlas_path: String = str(props.get("tile_atlas", ""))
		if atlas_path == "":
			continue
		var tile_pos: Vector2i = _tile_pos(props.get("tile", null))
		if tile_pos.x < 0 or tile_pos.y < 0:
			continue
		var terrain_text: String = str(props.get("terrain", ""))
		if terrain_text != "":
			# Автотайл: тайл выбирается по соседям той же территории.
			var terrain_prio: int = _terrain_prio(props.get("terrain_prio", 1))
			if bool(props.get("terrain_marked", false)):
				# Разметка стрелками: тайл территории с подходящими битами соседей.
				var tiles: Dictionary = terrain_tiles_of(atlas_path, terrain_text)
				if not tiles.is_empty():
					var pattern: int = peering_pattern(back, cell, atlas_path, terrain_text, terrain_prio)
					var marked_pos: Vector2i = peering_tile_pos(pattern, tiles, int(round(float(props.get("terrain_match", 0)))))
					if marked_pos.x >= 0:
						tile_pos = marked_pos
			else:
				var base: Vector2i = _terrain_base(terrain_text)
				if base.x >= 0 and base.y >= 0:
					tile_pos = terrain_tile_pos(back, cell, atlas_path, terrain_text, base, bool(props.get("terrain_corners", false)), terrain_prio)
		var info: Dictionary = atlas_info(atlas_path)
		var texture: Texture2D = info.texture
		if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
			continue
		var tile_w: int = int(info.tile_w)
		var tile_h: int = int(info.tile_h)
		if tile_pos.x * tile_w + tile_w > texture.get_width() or tile_pos.y * tile_h + tile_h > texture.get_height():
			continue
		var cell_size: float = float(GameConfig.CELL_SIZE)
		var c: Vector2i = cell
		var dest: Rect2 = Rect2(Vector2(c) * cell_size, Vector2(cell_size, cell_size))
		var src: Rect2 = Rect2(float(tile_pos.x * tile_w), float(tile_pos.y * tile_h), float(tile_w), float(tile_h))
		if bool(props.get("flip_h", false)):
			# Отрицательная ширина региона зеркалит тайл по горизонтали.
			src.position.x += float(tile_w)
			src.size.x = -float(tile_w)
		if bool(props.get("flip_v", false)):
			# Отрицательная высота региона зеркалит тайл по вертикали.
			src.position.y += float(tile_h)
			src.size.y = -float(tile_h)
		var tile_rot: int = posmod(int(round(float(props.get("rot", 0)))), 4)
		var tile_transpose: bool = bool(props.get("transpose", false))
		# Обычный тайл без поворота и транспонирования рисуется напрямую, без смены матрицы.
		var tile_xf: Transform2D = tile_draw_transform(dest, cell_size, tile_rot, tile_transpose) if (tile_rot != 0 or tile_transpose) else Transform2D.IDENTITY
		var tint_text: String = str(props.get("tint", "#ffffff"))
		var modulate: Color = Color(tint_text) if Color.html_is_valid(tint_text) else Color.WHITE
		modulate.a = clampf(float(props.get("opacity", 1.0)), 0.0, 1.0)
		if not grouped.has(atlas_path):
			grouped[atlas_path] = []
		(grouped[atlas_path] as Array).append([texture, dest, src, modulate, tile_xf])
	var paths: Array = grouped.keys()
	paths.sort()
	var plan: Array = []
	for atlas_path in paths:
		for op in grouped[atlas_path]:
			plan.append(op)
	return plan


static func draw(canvas: CanvasItem, room: RoomData, view_transform: Transform2D = Transform2D.IDENTITY) -> void:
	## view_transform — общий масштаб/сдвиг холста: повёрнутые тайлы рисуются матрицей
	## view_transform * матрица тайла, поэтому зум и панорама редактора сохраняются.
	if canvas == null or room == null or room.view_mode != "map":
		return
	var restore_needed: bool = false
	for op in draw_plan(room):
		var tile_xf: Transform2D = op[4] if op.size() > 4 else Transform2D.IDENTITY
		if tile_xf == Transform2D.IDENTITY:
			if restore_needed:
				canvas.draw_set_transform_matrix(view_transform)
				restore_needed = false
			canvas.draw_texture_rect_region(op[0], op[1], op[2], op[3])
		else:
			canvas.draw_set_transform_matrix(view_transform * tile_xf)
			canvas.draw_texture_rect_region(op[0], Rect2(Vector2.ZERO, (op[1] as Rect2).size), op[2], op[3])
			restore_needed = true
	if restore_needed:
		canvas.draw_set_transform_matrix(view_transform)
