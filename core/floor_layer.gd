class_name FloorLayer
extends RefCounted
## Слой пола в стиле Mario Maker: сетка твёрдых клеток, базовый пол,
## вырезанные ямы и односторонние настилы. Хранится отдельно от слоя terrain
## и пишется в JSON комнаты корневым полем "floor_layer".
## Клетка пола — квадрат tile_size пикселей в координатах комнаты.

const DEFAULT_TILE_SIZE: int = 48
const MIN_TILE_SIZE: int = 16
const MAX_TILE_SIZE: int = 96
const PIECE_MIN_SIZE: float = 0.08
const PIECE_MAX_SIZE: float = 4.0
const ONE_WAY_STYLES: Array = ["wood", "metal"]
const ONE_WAY_STYLE_TITLES: Dictionary = {"wood": "Дерево", "metal": "Металл"}
const THEME_ORDER: Array = ["earth", "dungeon", "castle"]
const THEME_TITLES: Dictionary = {"earth": "Земля", "dungeon": "Подземелье", "castle": "Замок"}

var tile_size: int = DEFAULT_TILE_SIZE
var theme_id: String = "earth"
## Стиль пола отдельно от темы: "" — как у темы, иначе id темы пола
## (встроенная earth/dungeon/castle или сохранённая пользователем).
var floor_id: String = ""
var base_floor_y: int = 0
var enabled_base_floor: bool = false
var grid_width: int = 1
var grid_height: int = 1
## Явно нарисованные твёрдые клетки: Vector2i -> true.
var cells: Dictionary = {}
## Отдельный пол клетки: Vector2i -> id темы пола. Пусто — общий пол комнаты.
var cell_floors: Dictionary = {}
## Вырезанные клетки базового пола (ямы и пропасти): Vector2i -> true.
var holes: Dictionary = {}
## Вырезанные клетки без кромки на месте выреза: Vector2i -> true.
## Пол в этих клетках отсутствует, но соседние клетки пола не рисуют
## кромку/обрыв на стороне, примыкающей к этой клетке.
var edgeless_holes: Dictionary = {}
## Односторонние настилы: [{"x": int, "y": int, "length_cells": int, "style": String}].
var one_way_platforms: Array = []
## Свободные плиты пола: [{"x", "y", "w", "h", "angle", "floor_id"}].
## x, y — левый верхний угол без поворота в клетках сетки пола (float),
## w, h — размер в клетках, angle — поворот вокруг центра в градусах.
var pieces: Array = []

var _initialized: bool = false
## Кэш: клетка -> массив индексов плит, пересекающихся с ней.
var _piece_cell_map: Dictionary = {}
var _piece_index_dirty: bool = true


static func theme_titles() -> Dictionary:
	return THEME_TITLES


static func theme_order() -> Array:
	return THEME_ORDER


static func is_valid_theme(id: String) -> bool:
	return THEME_ORDER.has(id)


static func theme_colors(id: String) -> Dictionary:
	## Цвета темы: меняются только цвета и узоры, геометрия пола остаётся той же.
	match id:
		"dungeon":
			return {
				"fill": Color("#4b5568"), "fill_alt": Color("#434d5f"), "speck": Color("#2c3444"),
				"top": Color("#7f8ea3"), "top_light": Color("#a8b7c9"), "side": Color("#333c4d"),
				"side_dark": Color("#232a37"), "outline": Color("#11151c"), "accent": Color("#8fd3ff"),
			}
		"castle":
			return {
				"fill": Color("#8a6a4a"), "fill_alt": Color("#7c5e41"), "speck": Color("#5b422c"),
				"top": Color("#d0aa74"), "top_light": Color("#efd5a6"), "side": Color("#5d4630"),
				"side_dark": Color("#3c2c1e"), "outline": Color("#1c140c"), "accent": Color("#fbbf24"),
			}
		_:
			return {
				"fill": Color("#7a5230"), "fill_alt": Color("#6d4829"), "speck": Color("#52341c"),
				"top": Color("#67a53c"), "top_light": Color("#a3d86e"), "side": Color("#5a3a20"),
				"side_dark": Color("#3d2715"), "outline": Color("#1d120a"), "accent": Color("#fde047"),
			}


func configure(pixel_width: int, pixel_height: int) -> void:
	## Пересчитывает размер сетки под комнату в пикселях и убирает лишние клетки.
	tile_size = clampi(tile_size, MIN_TILE_SIZE, MAX_TILE_SIZE)
	grid_width = maxi(1, int(ceil(float(pixel_width) / float(tile_size))))
	grid_height = maxi(1, int(ceil(float(pixel_height) / float(tile_size))))
	if not _initialized:
		_initialized = true
		if base_floor_y <= 0:
			base_floor_y = grid_height - 1
	base_floor_y = clampi(base_floor_y, 0, grid_height - 1)
	_prune_out_of_bounds()
	_piece_index_dirty = true


func _prune_out_of_bounds() -> void:
	for cell in cells.keys():
		if not in_grid(cell):
			cells.erase(cell)
	for cell in holes.keys():
		if not in_grid(cell):
			holes.erase(cell)
	for cell in edgeless_holes.keys():
		if not in_grid(cell):
			edgeless_holes.erase(cell)
	for cell in cell_floors.keys():
		if not in_grid(cell) or not is_known_floor_id(str(cell_floors[cell])):
			cell_floors.erase(cell)
	var kept_pieces: Array = []
	for raw_piece in pieces:
		if raw_piece is Dictionary:
			var clean_piece: Dictionary = _sanitize_piece(raw_piece)
			if not clean_piece.is_empty():
				kept_pieces.append(clean_piece)
	pieces = kept_pieces
	_piece_index_dirty = true
	var kept: Array = []
	for raw in one_way_platforms:
		if not (raw is Dictionary):
			continue
		var platform: Dictionary = raw
		var x: int = clampi(int(platform.get("x", 0)), 0, grid_width - 1)
		var y: int = clampi(int(platform.get("y", 0)), 0, grid_height - 1)
		var length: int = clampi(int(platform.get("length_cells", 1)), 1, grid_width - x)
		var style: String = str(platform.get("style", "wood"))
		if not ONE_WAY_STYLES.has(style):
			style = "wood"
		kept.append({"x": x, "y": y, "length_cells": length, "style": style})
	one_way_platforms = kept


func in_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_width and cell.y < grid_height


func pixel_size() -> Vector2:
	return Vector2(float(grid_width * tile_size), float(grid_height * tile_size))


func pixel_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(pos.x / float(tile_size))), int(floor(pos.y / float(tile_size))))


func cell_origin(cell: Vector2i) -> Vector2:
	return Vector2(float(cell.x * tile_size), float(cell.y * tile_size))


func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(cell_origin(cell), Vector2(float(tile_size), float(tile_size)))


func _is_base_row(y: int) -> bool:
	return enabled_base_floor and y >= base_floor_y


func is_base_solid(cell: Vector2i) -> bool:
	return _is_base_row(cell.y) and not holes.has(cell)


func is_solid(cell: Vector2i) -> bool:
	if not in_grid(cell):
		return false
	if cells.has(cell):
		return true
	return is_base_solid(cell)


func set_solid(cell: Vector2i, solid: bool) -> bool:
	## Ставит или убирает твёрдую клетку. Возвращает true, если состояние изменилось.
	if not in_grid(cell):
		return false
	if solid == is_solid(cell):
		return false
	if solid:
		if _is_base_row(cell.y):
			holes.erase(cell)
			cells.erase(cell)
		else:
			cells[cell] = true
	else:
		cells.erase(cell)
		cell_floors.erase(cell)
		if _is_base_row(cell.y):
			holes[cell] = true
	return true


func get_cell_floor(cell: Vector2i) -> String:
	## Отдельный пол клетки ("" — используется общий пол комнаты).
	return str(cell_floors.get(cell, ""))


func set_cell_floor(cell: Vector2i, floor_look_id: String) -> bool:
	## Красит клетку отдельным полом, не меняя общий пол и тему комнаты.
	if not in_grid(cell) or not is_solid(cell):
		return false
	var clean: String = floor_look_id.strip_edges()
	if clean != "" and not is_known_floor_id(clean):
		return false
	if clean == "":
		if not cell_floors.has(cell):
			return false
		cell_floors.erase(cell)
		return true
	if str(cell_floors.get(cell, "")) == clean:
		return false
	cell_floors[cell] = clean
	return true


func toggle_solid(cell: Vector2i) -> bool:
	return set_solid(cell, not is_solid(cell))


func solid_cells() -> Array:
	## Все твёрдые клетки в порядке (y, x).
	var result: Array = []
	for y in range(grid_height):
		for x in range(grid_width):
			var cell: Vector2i = Vector2i(x, y)
			if is_solid(cell):
				result.append(cell)
	return result


func set_theme(new_theme_id: String) -> bool:
	if not is_valid_theme(new_theme_id) or new_theme_id == theme_id:
		return false
	theme_id = new_theme_id
	return true


static func is_known_floor_id(id: String) -> bool:
	## Встроенная тема или сохранённая пользователем тема пола.
	if is_valid_theme(id):
		return true
	if id == "":
		return false
	return FileAccess.file_exists("user://floor_themes/%s.json" % id)


func set_floor_id(new_floor_id: String) -> bool:
	## Выбор пола отдельно от темы. Пустой id — брать пол из темы.
	var clean: String = new_floor_id.strip_edges()
	if clean == floor_id:
		return false
	if clean != "" and not is_known_floor_id(clean):
		return false
	floor_id = clean
	return true


func set_base_floor_y(y: int) -> bool:
	var clamped: int = clampi(y, 0, grid_height - 1)
	if clamped == base_floor_y:
		return false
	base_floor_y = clamped
	return true


func set_base_floor_enabled(enabled: bool) -> bool:
	if enabled == enabled_base_floor:
		return false
	enabled_base_floor = enabled
	return true


func reset_flat() -> bool:
	## Сбрасывает нарисованные клетки, ямы и плиты, оставляя ровный базовый пол.
	var changed: bool = not cells.is_empty() or not holes.is_empty() or not cell_floors.is_empty() or not pieces.is_empty() or not enabled_base_floor
	cells.clear()
	holes.clear()
	edgeless_holes.clear()
	cell_floors.clear()
	pieces.clear()
	enabled_base_floor = true
	return changed


func is_empty_state() -> bool:
	return cells.is_empty() and cell_floors.is_empty() and one_way_platforms.is_empty() and pieces.is_empty() and edgeless_holes.is_empty() and not (enabled_base_floor and not holes.is_empty())


# --- Свободные плиты пола: размер, угол, положение ---

func _sanitize_piece(raw: Dictionary) -> Dictionary:
	for key in ["x", "y", "w", "h"]:
		var value: Variant = raw.get(key, null)
		if not (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT):
			return {}
	var angle_raw: Variant = raw.get("angle", 0.0)
	var angle: float = 0.0
	if typeof(angle_raw) == TYPE_INT or typeof(angle_raw) == TYPE_FLOAT:
		angle = float(angle_raw)
	var max_w: float = maxf(float(grid_width), PIECE_MIN_SIZE)
	var max_h: float = maxf(float(grid_height), PIECE_MIN_SIZE)
	var w: float = clampf(float(raw.get("w", 1.0)), PIECE_MIN_SIZE, minf(PIECE_MAX_SIZE, max_w))
	var h: float = clampf(float(raw.get("h", 1.0)), PIECE_MIN_SIZE, minf(PIECE_MAX_SIZE, max_h))
	var x: float = clampf(float(raw.get("x", 0.0)), 0.0, maxf(0.0, float(grid_width) - w))
	var y: float = clampf(float(raw.get("y", 0.0)), 0.0, maxf(0.0, float(grid_height) - h))
	angle = wrapf(angle, -180.0, 180.0)
	var look_id: String = str(raw.get("floor_id", "")).strip_edges()
	if look_id != "" and not is_known_floor_id(look_id):
		look_id = ""
	return {"x": x, "y": y, "w": w, "h": h, "angle": angle, "floor_id": look_id}


func piece_center(index: int) -> Vector2:
	if index < 0 or index >= pieces.size():
		return Vector2.ZERO
	var piece: Dictionary = pieces[index]
	return Vector2(float(piece.get("x", 0.0)) + float(piece.get("w", 1.0)) * 0.5, float(piece.get("y", 0.0)) + float(piece.get("h", 1.0)) * 0.5)


func point_in_any_piece(point: Vector2) -> bool:
	## Точка в клетках сетки пола (float) попадает хотя бы в одну плиту.
	var cell: Vector2i = Vector2i(floor(point.x), floor(point.y))
	_ensure_piece_index()
	if not _piece_cell_map.has(cell):
		return false
	for idx in _piece_cell_map[cell]:
		if idx >= 0 and idx < pieces.size() and pieces[idx] is Dictionary:
			if point_in_piece(pieces[idx], point):
				return true
	return false


func cell_intersects_piece(cell: Vector2i, piece: Dictionary) -> bool:
	## Плита пересекается с клеткой (по углам и центру).
	var s: float = float(tile_size)
	var origin: Vector2 = Vector2(float(cell.x) * s, float(cell.y) * s)
	# Быстрый отсев по расстоянию между центрами.
	var w: float = float(piece.get("w", 1.0))
	var h: float = float(piece.get("h", 1.0))
	var pcx: float = (float(piece.get("x", 0.0)) + w * 0.5) * s
	var pcy: float = (float(piece.get("y", 0.0)) + h * 0.5) * s
	var cell_cx: float = (float(cell.x) + 0.5) * s
	var cell_cy: float = (float(cell.y) + 0.5) * s
	var maxr: float = sqrt(w * w + h * h) * s * 0.5 + s * 0.72
	var ddx: float = pcx - cell_cx
	var ddy: float = pcy - cell_cy
	if ddx * ddx + ddy * ddy > maxr * maxr:
		return false
	# Центр клетки внутри плиты.
	if point_in_piece(piece, (origin + Vector2(s * 0.5, s * 0.5)) / s):
		return true
	# Углы клетки внутри плиты.
	var cell_corners: Array = [origin, origin + Vector2(s, 0.0), origin + Vector2(0.0, s), origin + Vector2(s, s)]
	for cc in cell_corners:
		if point_in_piece(piece, cc / s):
			return true
	# Углы плиты внутри клетки.
	var pw: float = w * s
	var ph: float = h * s
	var cx: float = pcx
	var cy: float = pcy
	var angle: float = deg_to_rad(float(piece.get("angle", 0.0)))
	var half_corners: Array = [Vector2(-pw * 0.5, -ph * 0.5), Vector2(pw * 0.5, -ph * 0.5), Vector2(pw * 0.5, ph * 0.5), Vector2(-pw * 0.5, ph * 0.5)]
	for hc in half_corners:
		var wc: Vector2 = Vector2(cx, cy) + (hc as Vector2).rotated(angle)
		var pc: Vector2 = wc / s
		if pc.x >= float(cell.x) and pc.x < float(cell.x) + 1.0 and pc.y >= float(cell.y) and pc.y < float(cell.y) + 1.0:
			return true
	return false


func is_floor_present_cell(cell: Vector2i) -> bool:
	## Клетка содержит пол: твёрдая клетка ИЛИ пересекается с плитой.
	if in_grid(cell) and is_solid(cell):
		return true
	_ensure_piece_index()
	if not _piece_cell_map.has(cell):
		return false
	var arr: Array = _piece_cell_map[cell]
	return arr.size() > 0


func is_floor_present_at(world_pos: Vector2) -> bool:
	## В точке комнаты (пиксели) есть пол: твёрдая клетка ИЛИ плита.
	var cell: Vector2i = pixel_to_cell(world_pos)
	if in_grid(cell) and is_solid(cell):
		return true
	_ensure_piece_index()
	if not _piece_cell_map.has(cell):
		return false
	var point: Vector2 = world_pos / float(tile_size)
	for idx in _piece_cell_map[cell]:
		if idx >= 0 and idx < pieces.size() and pieces[idx] is Dictionary:
			if point_in_piece(pieces[idx], point):
				return true
	return false


func point_in_piece(piece: Dictionary, point: Vector2) -> bool:
	var w: float = float(piece.get("w", 1.0))
	var h: float = float(piece.get("h", 1.0))
	var center: Vector2 = Vector2(float(piece.get("x", 0.0)) + w * 0.5, float(piece.get("y", 0.0)) + h * 0.5)
	# Быстрый отсев по описанной окружности.
	var dx: float = point.x - center.x
	var dy: float = point.y - center.y
	var r: float = sqrt(w * w + h * h) * 0.5 + 0.02
	if dx * dx + dy * dy > r * r:
		return false
	var local: Vector2 = (point - center).rotated(-deg_to_rad(float(piece.get("angle", 0.0))))
	return absf(local.x) <= w * 0.5 and absf(local.y) <= h * 0.5


func piece_at(point: Vector2) -> int:
	## Верхняя плита под точкой (в клетках сетки пола), -1 — нет.
	var cell: Vector2i = Vector2i(floor(point.x), floor(point.y))
	_ensure_piece_index()
	if _piece_cell_map.has(cell):
		var arr: Array = _piece_cell_map[cell]
		for i in range(arr.size() - 1, -1, -1):
			var idx: int = int(arr[i])
			if idx >= 0 and idx < pieces.size() and pieces[idx] is Dictionary and point_in_piece(pieces[idx], point):
				return idx
	# Запасной полный поиск, если карта не покрыла (например, точка вне сетки).
	for index in range(pieces.size() - 1, -1, -1):
		if pieces[index] is Dictionary and point_in_piece(pieces[index], point):
			return index
	return -1


func _ensure_piece_index() -> void:
	if not _piece_index_dirty:
		return
	_piece_cell_map.clear()
	for idx in range(pieces.size()):
		var raw_piece: Variant = pieces[idx]
		if not (raw_piece is Dictionary):
			continue
		var piece: Dictionary = raw_piece
		var w: float = float(piece.get("w", 1.0))
		var h: float = float(piece.get("h", 1.0))
		var cx: float = (float(piece.get("x", 0.0)) + w * 0.5) * float(tile_size)
		var cy: float = (float(piece.get("y", 0.0)) + h * 0.5) * float(tile_size)
		var radius_cells: float = sqrt(w * w + h * h) * 0.5 + 0.8
		var min_cx: int = int(floor((cx / float(tile_size)) - radius_cells))
		var max_cx: int = int(ceil((cx / float(tile_size)) + radius_cells))
		var min_cy: int = int(floor((cy / float(tile_size)) - radius_cells))
		var max_cy: int = int(ceil((cy / float(tile_size)) + radius_cells))
		for cy_i in range(min_cy, max_cy + 1):
			for cx_i in range(min_cx, max_cx + 1):
				var cell: Vector2i = Vector2i(cx_i, cy_i)
				if not in_grid(cell):
					continue
				if not cell_intersects_piece(cell, piece):
					continue
				if not _piece_cell_map.has(cell):
					_piece_cell_map[cell] = []
				(_piece_cell_map[cell] as Array).append(idx)
	_piece_index_dirty = false


func add_piece(center: Vector2, size: Vector2, angle: float, look_id: String = "") -> int:
	var piece: Dictionary = _sanitize_piece({
		"x": center.x - size.x * 0.5,
		"y": center.y - size.y * 0.5,
		"w": size.x,
		"h": size.y,
		"angle": angle,
		"floor_id": look_id,
	})
	if piece.is_empty():
		return -1
	pieces.append(piece)
	_piece_index_dirty = true
	return pieces.size() - 1


func remove_piece(index: int) -> bool:
	if index < 0 or index >= pieces.size():
		return false
	pieces.remove_at(index)
	_piece_index_dirty = true
	return true


func move_piece(index: int, center: Vector2) -> bool:
	if index < 0 or index >= pieces.size():
		return false
	var piece: Dictionary = pieces[index]
	var w: float = float(piece.get("w", 1.0))
	var h: float = float(piece.get("h", 1.0))
	var new_x: float = clampf(center.x - w * 0.5, 0.0, maxf(0.0, float(grid_width) - w))
	var new_y: float = clampf(center.y - h * 0.5, 0.0, maxf(0.0, float(grid_height) - h))
	if is_equal_approx(new_x, float(piece.get("x", 0.0))) and is_equal_approx(new_y, float(piece.get("y", 0.0))):
		return false
	piece["x"] = new_x
	piece["y"] = new_y
	_piece_index_dirty = true
	return true


func set_piece_size(index: int, size: Vector2) -> bool:
	if index < 0 or index >= pieces.size():
		return false
	var piece: Dictionary = pieces[index]
	var center: Vector2 = piece_center(index)
	var clean: Dictionary = _sanitize_piece({
		"x": center.x - size.x * 0.5, "y": center.y - size.y * 0.5,
		"w": size.x, "h": size.y,
		"angle": float(piece.get("angle", 0.0)), "floor_id": str(piece.get("floor_id", "")),
	})
	if clean.is_empty() or clean == piece:
		return false
	pieces[index] = clean
	_piece_index_dirty = true
	return true


func set_piece_angle(index: int, angle: float) -> bool:
	if index < 0 or index >= pieces.size():
		return false
	var piece: Dictionary = pieces[index]
	var clean_angle: float = wrapf(angle, -180.0, 180.0)
	if is_equal_approx(clean_angle, float(piece.get("angle", 0.0))):
		return false
	piece["angle"] = clean_angle
	_piece_index_dirty = true
	return true


func _platform_at(cell: Vector2i) -> int:
	for index in range(one_way_platforms.size()):
		var platform: Dictionary = one_way_platforms[index]
		var py: int = int(platform.get("y", 0))
		var px: int = int(platform.get("x", 0))
		var length: int = int(platform.get("length_cells", 1))
		if py == cell.y and cell.x >= px and cell.x < px + length:
			return index
	return -1


func has_one_way(cell: Vector2i) -> bool:
	return _platform_at(cell) >= 0


func add_one_way_cell(cell: Vector2i, style: String = "wood") -> bool:
	## Ставит клетку настила; соседние клетки того же стиля сливаются в один мост.
	if not in_grid(cell):
		return false
	if not ONE_WAY_STYLES.has(style):
		style = "wood"
	var index: int = _platform_at(cell)
	if index >= 0:
		var existing: Dictionary = one_way_platforms[index]
		if str(existing.get("style", "")) == style:
			return false
		existing["style"] = style
		_merge_one_way_row(cell.y)
		return true
	one_way_platforms.append({"x": cell.x, "y": cell.y, "length_cells": 1, "style": style})
	_merge_one_way_row(cell.y)
	return true


func remove_one_way_cell(cell: Vector2i) -> bool:
	## Убирает клетку настила, разделяя мост на части при необходимости.
	var index: int = _platform_at(cell)
	if index < 0:
		return false
	var platform: Dictionary = one_way_platforms[index]
	var px: int = int(platform.get("x", 0))
	var py: int = int(platform.get("y", 0))
	var length: int = int(platform.get("length_cells", 1))
	var style: String = str(platform.get("style", "wood"))
	var left_len: int = cell.x - px
	var right_len: int = px + length - cell.x - 1
	one_way_platforms.remove_at(index)
	if left_len > 0:
		one_way_platforms.append({"x": px, "y": py, "length_cells": left_len, "style": style})
	if right_len > 0:
		one_way_platforms.append({"x": cell.x + 1, "y": py, "length_cells": right_len, "style": style})
	_merge_one_way_row(py)
	return true


func _merge_one_way_row(row_y: int) -> void:
	var row_items: Array = []
	var others: Array = []
	for raw in one_way_platforms:
		if not (raw is Dictionary):
			continue
		if int(raw.get("y", 0)) == row_y:
			row_items.append(raw)
		else:
			others.append(raw)
	row_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("x", 0)) < int(b.get("x", 0)))
	var merged: Array = []
	for item in row_items:
		if not merged.is_empty():
			var last: Dictionary = merged[merged.size() - 1]
			var last_end: int = int(last.get("x", 0)) + int(last.get("length_cells", 1))
			if str(last.get("style", "")) == str(item.get("style", "")) and int(item.get("x", 0)) <= last_end:
				last["length_cells"] = maxi(last_end, int(item.get("x", 0)) + int(item.get("length_cells", 1))) - int(last.get("x", 0))
				continue
		merged.append(item.duplicate(true))
	others.append_array(merged)
	one_way_platforms = others


func to_dict() -> Dictionary:
	## Компактный JSON: списки занятых клеток и ям, параметры и настилы.
	var cells_out: Array = []
	var sorted_cells: Array = cells.keys()
	sorted_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	for cell in sorted_cells:
		cells_out.append([cell.x, cell.y])
	var holes_out: Array = []
	var sorted_holes: Array = holes.keys()
	sorted_holes.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	for cell in sorted_holes:
		holes_out.append([cell.x, cell.y])
	var edgeless_out: Array = []
	var sorted_edgeless: Array = edgeless_holes.keys()
	sorted_edgeless.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	for cell in sorted_edgeless:
		edgeless_out.append([cell.x, cell.y])
	var cell_floors_out: Array = []
	var sorted_cell_floors: Array = cell_floors.keys()
	sorted_cell_floors.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	for cell in sorted_cell_floors:
		cell_floors_out.append([cell.x, cell.y, str(cell_floors[cell])])
	var pieces_out: Array = []
	for raw_piece in pieces:
		if not (raw_piece is Dictionary):
			continue
		var piece: Dictionary = raw_piece
		pieces_out.append({
			"x": float(snappedf(float(piece.get("x", 0.0)), 0.001)),
			"y": float(snappedf(float(piece.get("y", 0.0)), 0.001)),
			"w": float(snappedf(float(piece.get("w", 1.0)), 0.001)),
			"h": float(snappedf(float(piece.get("h", 1.0)), 0.001)),
			"angle": float(snappedf(float(piece.get("angle", 0.0)), 0.1)),
			"floor_id": str(piece.get("floor_id", "")),
		})
	var platforms_out: Array = []
	for platform in one_way_platforms:
		platforms_out.append({
			"x": int(platform.get("x", 0)),
			"y": int(platform.get("y", 0)),
			"length_cells": int(platform.get("length_cells", 1)),
			"style": str(platform.get("style", "wood")),
		})
	return {
		"tile_size": tile_size,
		"theme_id": theme_id,
		"floor_id": floor_id,
		"base_floor_y": base_floor_y,
		"enabled_base_floor": enabled_base_floor,
		"cells": cells_out,
		"holes": holes_out,
		"edgeless_holes": edgeless_out,
		"cell_floors": cell_floors_out,
		"one_way_platforms": platforms_out,
		"pieces": pieces_out,
	}


static func parse_dict(raw: Variant, pixel_width: int, pixel_height: int) -> Dictionary:
	## Разбор JSON-поля floor_layer. Возвращает {"floor": FloorLayer, "warnings": Array}.
	var warnings: Array = []
	var floor: FloorLayer = FloorLayer.new()
	if not (raw is Dictionary):
		floor.configure(pixel_width, pixel_height)
		warnings.append("floor_layer должен быть объектом — взят пустой слой.")
		return {"floor": floor, "warnings": warnings}
	var data: Dictionary = raw
	var raw_tile: Variant = data.get("tile_size", DEFAULT_TILE_SIZE)
	if typeof(raw_tile) == TYPE_INT or typeof(raw_tile) == TYPE_FLOAT:
		floor.tile_size = int(round(float(raw_tile)))
	if floor.tile_size < MIN_TILE_SIZE or floor.tile_size > MAX_TILE_SIZE:
		warnings.append("floor_layer.tile_size вне диапазона — взят %d." % DEFAULT_TILE_SIZE)
		floor.tile_size = DEFAULT_TILE_SIZE
	var raw_theme: String = str(data.get("theme_id", "earth"))
	if not is_valid_theme(raw_theme):
		warnings.append("floor_layer.theme_id «%s» неизвестен — взята тема earth." % raw_theme)
		raw_theme = "earth"
	floor.theme_id = raw_theme
	var raw_floor_id: String = str(data.get("floor_id", "")).strip_edges()
	if raw_floor_id != "" and not is_known_floor_id(raw_floor_id):
		warnings.append("floor_layer.floor_id «%s» неизвестен — используется тема." % raw_floor_id)
		raw_floor_id = ""
	floor.floor_id = raw_floor_id
	floor.enabled_base_floor = bool(data.get("enabled_base_floor", false))
	floor._initialized = true
	floor.configure(pixel_width, pixel_height)
	var raw_base: Variant = data.get("base_floor_y", floor.grid_height - 1)
	if typeof(raw_base) == TYPE_INT or typeof(raw_base) == TYPE_FLOAT:
		floor.base_floor_y = clampi(int(round(float(raw_base))), 0, floor.grid_height - 1)
	floor._read_cell_list(data.get("cells", []), floor.cells, warnings, "cells", floor)
	floor._read_cell_list(data.get("holes", []), floor.holes, warnings, "holes", floor)
	floor._read_cell_list(data.get("edgeless_holes", []), floor.edgeless_holes, warnings, "edgeless_holes", floor)
	for cell in floor.holes.keys():
		if floor.cells.has(cell):
			floor.holes.erase(cell)
	var raw_cell_floors: Variant = data.get("cell_floors", [])
	if raw_cell_floors is Array:
		for entry in raw_cell_floors:
			if not (entry is Array) or (entry as Array).size() < 3:
				warnings.append("floor_layer.cell_floors: запись не [gx, gy, floor_id] — пропущена.")
				continue
			var cf_x: Variant = entry[0]
			var cf_y: Variant = entry[1]
			if not (typeof(cf_x) == TYPE_INT or typeof(cf_x) == TYPE_FLOAT) or not (typeof(cf_y) == TYPE_INT or typeof(cf_y) == TYPE_FLOAT):
				warnings.append("floor_layer.cell_floors: неверные координаты — запись пропущена.")
				continue
			var cf_cell: Vector2i = Vector2i(int(round(float(cf_x))), int(round(float(cf_y))))
			if not floor.in_grid(cf_cell) or not floor.is_solid(cf_cell):
				warnings.append("floor_layer.cell_floors: клетка (%d, %d) вне пола — пропущена." % [cf_cell.x, cf_cell.y])
				continue
			var cf_id: String = str(entry[2]).strip_edges()
			if cf_id == "" or not is_known_floor_id(cf_id):
				warnings.append("floor_layer.cell_floors: неизвестный пол «%s» — клетка использует общий пол." % cf_id)
				continue
			floor.cell_floors[cf_cell] = cf_id
	elif raw_cell_floors != null:
		warnings.append("floor_layer.cell_floors должен быть массивом — пропущен.")
	var raw_platforms: Variant = data.get("one_way_platforms", [])
	if raw_platforms is Array:
		for raw_platform in raw_platforms:
			if not (raw_platform is Dictionary):
				warnings.append("floor_layer.one_way_platforms: запись не объект — пропущена.")
				continue
			var platform: Dictionary = raw_platform
			var x_raw: Variant = platform.get("x", null)
			var y_raw: Variant = platform.get("y", null)
			if not (typeof(x_raw) == TYPE_INT or typeof(x_raw) == TYPE_FLOAT) or not (typeof(y_raw) == TYPE_INT or typeof(y_raw) == TYPE_FLOAT):
				warnings.append("floor_layer.one_way_platforms: неверные координаты — запись пропущена.")
				continue
			var x: int = int(round(float(x_raw)))
			var y: int = int(round(float(y_raw)))
			if x < 0 or y < 0 or x >= floor.grid_width or y >= floor.grid_height:
				warnings.append("floor_layer.one_way_platforms: клетка (%d, %d) вне комнаты — пропущена." % [x, y])
				continue
			var length: int = clampi(int(platform.get("length_cells", 1)), 1, floor.grid_width - x)
			var style: String = str(platform.get("style", "wood"))
			if not ONE_WAY_STYLES.has(style):
				style = "wood"
			floor.one_way_platforms.append({"x": x, "y": y, "length_cells": length, "style": style})
	elif raw_platforms != null:
		warnings.append("floor_layer.one_way_platforms должен быть массивом — пропущен.")
	var raw_pieces: Variant = data.get("pieces", [])
	if raw_pieces is Array:
		for raw_piece in raw_pieces:
			if not (raw_piece is Dictionary):
				warnings.append("floor_layer.pieces: запись не объект — пропущена.")
				continue
			var piece: Dictionary = floor._sanitize_piece(raw_piece)
			if piece.is_empty():
				warnings.append("floor_layer.pieces: неверные поля плиты — запись пропущена.")
				continue
			floor.pieces.append(piece)
	elif raw_pieces != null:
		warnings.append("floor_layer.pieces должен быть массивом — пропущен.")
	floor._piece_index_dirty = true
	return {"floor": floor, "warnings": warnings}


func _read_cell_list(raw: Variant, target: Dictionary, warnings: Array, field_name: String, floor: FloorLayer) -> void:
	if not (raw is Array):
		if raw != null:
			warnings.append("floor_layer.%s должен быть массивом — пропущен." % field_name)
		return
	for entry in raw:
		if not (entry is Array) or (entry as Array).size() < 2:
			warnings.append("floor_layer.%s: запись не [gx, gy] — пропущена." % field_name)
			continue
		var raw_x: Variant = entry[0]
		var raw_y: Variant = entry[1]
		if not (typeof(raw_x) == TYPE_INT or typeof(raw_x) == TYPE_FLOAT) or not (typeof(raw_y) == TYPE_INT or typeof(raw_y) == TYPE_FLOAT):
			warnings.append("floor_layer.%s: неверные координаты — запись пропущена." % field_name)
			continue
		var cell: Vector2i = Vector2i(int(round(float(raw_x))), int(round(float(raw_y))))
		if not floor.in_grid(cell):
			warnings.append("floor_layer.%s: клетка (%d, %d) вне комнаты — пропущена." % [field_name, cell.x, cell.y])
			continue
		target[cell] = true


func clone() -> FloorLayer:
	var copy: FloorLayer = FloorLayer.new()
	copy.tile_size = tile_size
	copy.theme_id = theme_id
	copy.floor_id = floor_id
	copy.base_floor_y = base_floor_y
	copy.enabled_base_floor = enabled_base_floor
	copy.grid_width = grid_width
	copy.grid_height = grid_height
	copy._initialized = _initialized
	for cell in cells.keys():
		copy.cells[cell] = true
	for cell in holes.keys():
		copy.holes[cell] = true
	for cell in edgeless_holes.keys():
		copy.edgeless_holes[cell] = true
	for cell in cell_floors.keys():
		copy.cell_floors[cell] = str(cell_floors[cell])
	for platform in one_way_platforms:
		copy.one_way_platforms.append((platform as Dictionary).duplicate(true))
	for raw_piece in pieces:
		if raw_piece is Dictionary:
			copy.pieces.append((raw_piece as Dictionary).duplicate(true))
	return copy
