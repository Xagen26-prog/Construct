class_name RoomData
extends RefCounted
## Модель комнаты. Только данные и операции над ними.
## Не читает и не пишет файлы; JSON-преобразование будет в SaveSystem (этап 2).
##
## Слои: "back" (декор), "terrain" (платформы), "objects" (сущности, маркеры, лут).
## Клетка слоя: Vector2i -> {"id": String, "props": Dictionary}.
## Коннекторы и spawn не хранятся отдельно — они выводятся из маркеров.

const SCHEMA_VERSION: int = 1
const LAYER_TOP_ORDER: Array = ["objects", "terrain", "back"]

var id: String = ""
var name: String = "Комната"
var room_type: String = "combat"
var background: String = ""
## Лёгкий конфиг фона: тема, база, параллакс, пропы (см. BackgroundController).
## Пустой словарь — «Без фона» или старая комната без конфига.
var background_config: Dictionary = {}
var width: int = GameConfig.DEFAULT_ROOM_SIZE.x
var height: int = GameConfig.DEFAULT_ROOM_SIZE.y
var layers: Dictionary = {}
## Акцентные эффекты-эмиттеры: Vector2i -> fx_id из FxRegistry (не больше лимита).
## В JSON пишутся только если есть, старые комнаты без поля грузятся как обычно.
var fx_markers: Dictionary = {}
## Формы края: массив замкнутых полигонов (PackedVector2Array, пиксели комнаты).
## Платформы внутри формы видны и твёрдые; снаружи — обрезаны шейдером и без коллизии.
## Пустой массив — форма не задана, платформы работают как раньше.
var edge_shapes: Array = []


func _init(p_width: int = 0, p_height: int = 0, p_room_type: String = "combat") -> void:
	width = p_width if p_width > 0 else GameConfig.DEFAULT_ROOM_SIZE.x
	height = p_height if p_height > 0 else GameConfig.DEFAULT_ROOM_SIZE.y
	room_type = p_room_type if GameConfig.is_valid_room_type(p_room_type) else "combat"
	for layer_name in GameConfig.LAYERS:
		layers[layer_name] = {}


# ---------------------------------------------------------------------------
# Клетки и слои
# ---------------------------------------------------------------------------

func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func get_entry(layer: String, cell: Vector2i) -> Variant:
	## {"id": String, "props": Dictionary} или null.
	if not layers.has(layer):
		return null
	var layer_map: Dictionary = layers[layer]
	return layer_map.get(cell, null)


func has_entry(layer: String, cell: Vector2i) -> bool:
	return get_entry(layer, cell) != null


func set_entry(layer: String, cell: Vector2i, entry: Variant) -> bool:
	## Кладёт нормализованную запись. entry == null удаляет деталь.
	## Неверный слой, клетка вне комнаты, неизвестная деталь или чужой слой — false.
	if not GameConfig.is_valid_layer(layer) or not in_bounds(cell):
		return false
	if entry == null:
		return remove_entry(layer, cell)
	if not (entry is Dictionary):
		return false
	var item_id: String = str(entry.get("id", ""))
	if not Registry.has_item(item_id):
		return false
	if Registry.layer_for(item_id) != layer:
		return false
	var clean: Dictionary = Registry.sanitize_props(item_id, entry.get("props", {})).get("props", {})
	layers[layer][cell] = {"id": item_id, "props": clean}
	return true


func remove_entry(layer: String, cell: Vector2i) -> bool:
	if not layers.has(layer):
		return false
	var layer_map: Dictionary = layers[layer]
	if not layer_map.has(cell):
		return false
	layer_map.erase(cell)
	return true


func get_top_entry(cell: Vector2i) -> Dictionary:
	## Верхняя видимая деталь клетки: objects → terrain → back.
	## Возвращает {"layer": String, "entry": Dictionary} или {}.
	for layer_name in LAYER_TOP_ORDER:
		var entry: Variant = get_entry(layer_name, cell)
		if entry != null:
			return {"layer": layer_name, "entry": entry}
	return {}


func get_ordered_entries(layer: String) -> Array:
	## [{"cell": Vector2i, "entry": Dictionary}, ...] сверху вниз, слева направо.
	## Детерминированный порядок нужен генератору, рендереру и JSON.
	var result: Array = []
	if not layers.has(layer):
		return result
	var layer_map: Dictionary = layers[layer]
	for y in range(height):
		for x in range(width):
			var cell: Vector2i = Vector2i(x, y)
			var entry: Variant = layer_map.get(cell, null)
			if entry != null:
				result.append({"cell": cell, "entry": entry})
	return result


func count_entries(layer: String = "") -> int:
	if layer == "":
		var total: int = 0
		for layer_name in GameConfig.LAYERS:
			total += layers.get(layer_name, {}).size()
		return total
	return layers.get(layer, {}).size()


func clear_layer(layer: String) -> void:
	if layers.has(layer):
		layers[layer] = {}


# ---------------------------------------------------------------------------
# Маркеры, коннекторы, spawn
# ---------------------------------------------------------------------------

func find_marker(item_id: String) -> Variant:
	## Клетка первого маркера с данным id или null.
	if not Registry.is_marker(item_id):
		return null
	for row in get_ordered_entries(GameConfig.LAYER_OBJECTS):
		if str(row.entry.id) == item_id:
			return row.cell
	return null


func get_spawn_cell() -> Variant:
	## Клетка player_spawn или null.
	return find_marker("player_spawn")


func get_connectors() -> Array:
	## Выведенные коннекторы: [{"side": String, "cell": Vector2i}, ...].
	var result: Array = []
	for row in get_ordered_entries(GameConfig.LAYER_OBJECTS):
		var item_id: String = str(row.entry.id)
		var side: String = Registry.marker_side(item_id)
		if side != "":
			result.append({"side": side, "cell": row.cell})
	return result


func get_connector_cell(side: String) -> Variant:
	## Клетка коннектора с данной стороны или null.
	for connector in get_connectors():
		if str(connector.side) == side:
			return connector.cell
	return null


func has_connector(side: String) -> bool:
	return get_connector_cell(side) != null


func get_exit_cells() -> Array:
	## Клетки порталов выхода (exit_portal).
	var result: Array = []
	for row in get_ordered_entries(GameConfig.LAYER_OBJECTS):
		if str(row.entry.id) == "exit_portal":
			result.append(row.cell)
	return result


func find_fallback_spawn_cell() -> Vector2i:
	## Запасная точка спавна, если маркера player_spawn нет:
	## нижняя свободная клетка с твёрдой опорой под ней.
	var marker_cell: Variant = get_spawn_cell()
	if marker_cell != null:
		return marker_cell
	for y in range(height - 2, 0, -1):
		for x in range(1, width - 1):
			var cell: Vector2i = Vector2i(x, y)
			var here: Variant = get_entry(GameConfig.LAYER_TERRAIN, cell)
			if here != null and Registry.is_solid_tile(str(here.id)):
				continue
			var below: Variant = get_entry(GameConfig.LAYER_TERRAIN, cell + Vector2i(0, 1))
			if below == null or not Registry.is_solid_tile(str(below.id)):
				continue
			var occupied: Variant = get_entry(GameConfig.LAYER_OBJECTS, cell)
			if occupied != null and not Registry.is_marker(str(occupied.id)):
				continue
			return cell
	return Vector2i(clampi(2, 0, maxi(width - 1, 0)), maxi(height - 2, 0))


# ---------------------------------------------------------------------------
# Метаданные
# ---------------------------------------------------------------------------

func get_meta_value(field: String) -> Variant:
	match field:
		"id":
			return id
		"name":
			return name
		"room_type":
			return room_type
		"background":
			return background
		"background_config":
			return background_config.duplicate(true)
	return null


func set_meta_value(field: String, value: Variant) -> bool:
	## Редактируемые метаданные: id, name, room_type.
	match field:
		"id":
			id = str(value)
			return true
		"name":
			name = str(value)
			return true
		"room_type":
			if not GameConfig.is_valid_room_type(str(value)):
				return false
			room_type = str(value)
			return true
		"background":
			# Встроенных тем больше нет: любое значение — «Без фона».
			if str(value) != "":
				return false
			background = ""
			background_config = {}
			return true
		"background_config":
			if not (value is Dictionary):
				return false
			background_config = value.duplicate(true)
			background = ""
			return true
	return false


# ---------------------------------------------------------------------------
# Копия
# ---------------------------------------------------------------------------

func clone() -> RoomData:
	## Глубокая копия без обращения к файлам. Свойства уже нормализованы.
	var copy: RoomData = RoomData.new(width, height, room_type)
	copy.id = id
	copy.name = name
	copy.background = background
	copy.background_config = background_config.duplicate(true)
	for shape in edge_shapes:
		if shape is PackedVector2Array:
			copy.edge_shapes.append((shape as PackedVector2Array).duplicate())
	for cell in fx_markers.keys():
		copy.fx_markers[cell] = str(fx_markers[cell])
	for layer_name in GameConfig.LAYERS:
		var source: Dictionary = layers.get(layer_name, {})
		var target: Dictionary = copy.layers[layer_name]
		for cell in source.keys():
			var entry: Dictionary = source[cell]
			target[cell] = {"id": str(entry.id), "props": entry.props.duplicate(true)}
	return copy


# ---------------------------------------------------------------------------
# JSON-представление
# ---------------------------------------------------------------------------

func to_dict() -> Dictionary:
	## Словарь для JSON. Коннекторы и spawn выводятся из маркеров.
	## Клетки отсортированы (y, x), поэтому одинаковые данные дают одинаковый JSON.
	var connectors_out: Array = []
	for connector in get_connectors():
		var connector_cell: Vector2i = connector.cell
		connectors_out.append({"side": str(connector.side), "x": connector_cell.x, "y": connector_cell.y})
	var spawn_out: Variant = null
	var spawn_cell: Variant = get_spawn_cell()
	if spawn_cell != null:
		var s: Vector2i = spawn_cell
		spawn_out = {"x": s.x, "y": s.y}
	var layers_out: Dictionary = {}
	for layer_name in GameConfig.LAYERS:
		var layer_out: Dictionary = {}
		for row in get_ordered_entries(layer_name):
			var cell: Vector2i = row.cell
			var entry: Dictionary = row.entry
			layer_out["%d,%d" % [cell.x, cell.y]] = {
				"id": str(entry.get("id", "")),
				"props": entry.get("props", {}).duplicate(true),
			}
		layers_out[layer_name] = layer_out
	var meta_out: Dictionary = {
		"id": id,
		"name": name,
		"room_type": room_type,
		"size": [width, height],
		"connectors": connectors_out,
		"spawn": spawn_out,
	}
	if not background_config.is_empty():
		meta_out["background"] = background_config.duplicate(true)
	elif background != "":
		meta_out["background"] = background
	if not fx_markers.is_empty():
		var fx_out: Array = []
		var sorted_cells: Array = fx_markers.keys()
		sorted_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
		for cell in sorted_cells:
			fx_out.append({"x": cell.x, "y": cell.y, "fx_id": str(fx_markers[cell])})
		meta_out["fx_markers"] = fx_out
	var root_out: Dictionary = {
		"version": SCHEMA_VERSION,
		"meta": meta_out,
		"layers": layers_out,
	}
	if not edge_shapes.is_empty():
		var shapes_out: Array = []
		for shape in edge_shapes:
			if shape is PackedVector2Array:
				shapes_out.append(shape_to_array(shape))
		root_out["edge_shapes"] = shapes_out
	return root_out


static func from_dict(data: Variant, source: String = "") -> Dictionary:
	## Безопасная загрузка из словаря JSON.
	## Возвращает {"ok", "room", "errors", "warnings", "source"}.
	## Фатальные ошибки (версия, meta, size, layers) → ok=false, room=null.
	## Ошибки отдельных клеток → клетка пропускается, ok=true, текст в errors.
	var errors: Array = []
	var warnings: Array = []
	if not (data is Dictionary):
		errors.append("Корень JSON должен быть объектом.")
		return _from_dict_failure(errors, warnings, source)
	var root: Dictionary = data

	var version: Variant = root.get("version", null)
	if version == null or not (typeof(version) == TYPE_INT or typeof(version) == TYPE_FLOAT) or int(version) != SCHEMA_VERSION:
		errors.append("Неподдерживаемая версия формата: «%s» (нужна %d)." % [str(version), SCHEMA_VERSION])
		return _from_dict_failure(errors, warnings, source)

	var meta_raw: Variant = root.get("meta", null)
	if not (meta_raw is Dictionary):
		errors.append("Нет объекта meta.")
		return _from_dict_failure(errors, warnings, source)
	var meta: Dictionary = meta_raw

	var size_raw: Variant = meta.get("size", null)
	if not (size_raw is Array) or size_raw.size() != 2:
		errors.append("meta.size должен быть массивом [ширина, высота].")
		return _from_dict_failure(errors, warnings, source)
	var w: int = int(size_raw[0])
	var h: int = int(size_raw[1])
	if w < GameConfig.MIN_ROOM_SIZE.x or h < GameConfig.MIN_ROOM_SIZE.y or w > GameConfig.MAX_ROOM_SIZE.x or h > GameConfig.MAX_ROOM_SIZE.y:
		errors.append("Размер комнаты %dx%d вне диапазона %dx%d..%dx%d." % [w, h, GameConfig.MIN_ROOM_SIZE.x, GameConfig.MIN_ROOM_SIZE.y, GameConfig.MAX_ROOM_SIZE.x, GameConfig.MAX_ROOM_SIZE.y])
		return _from_dict_failure(errors, warnings, source)

	var room_type: String = str(meta.get("room_type", "combat"))
	if not GameConfig.is_valid_room_type(room_type):
		errors.append("Неизвестный тип комнаты «%s» — взят combat." % room_type)
		room_type = "combat"
	# Поле meta.biome из старых комнат безопасно игнорируется.
	var room: RoomData = RoomData.new(w, h, room_type)
	var raw_background: Variant = meta.get("background", "")
	if raw_background is Dictionary:
		# Новый формат: лёгкий конфиг фона (база + параллакс + пропы).
		var raw_text: String = JSON.stringify(raw_background)
		if raw_text != "{}":
			var clean_bg: Dictionary = BackgroundController.normalize_config(raw_background, warnings)
			if clean_bg.is_empty() and not (raw_background as Dictionary).is_empty():
				warnings.append("Фон: пустой или некорректный конфиг — используется простой фон.")
			room.background_config = clean_bg
			room.background = ""
	else:
		# Старый формат: строка с id встроенной темы. Тем больше нет — фон пустой.
		room.background = ""
	room.id = str(meta.get("id", ""))
	room.name = str(meta.get("name", "Комната"))

	# Акцентные эффекты: опциональное поле meta.fx_markers. Старые JSON без него
	# загружаются без предупреждений, неизвестный fx_id безопасно пропускается.
	if meta.has("fx_markers"):
		var fx_raw: Variant = meta.get("fx_markers", null)
		if fx_raw is Array:
			for raw_marker in fx_raw:
				if not (raw_marker is Dictionary):
					warnings.append("meta.fx_markers: запись не является объектом — пропущена.")
					continue
				var raw_x: Variant = raw_marker.get("x", null)
				var raw_y: Variant = raw_marker.get("y", null)
				if not (typeof(raw_x) == TYPE_INT or typeof(raw_x) == TYPE_FLOAT) or not (typeof(raw_y) == TYPE_INT or typeof(raw_y) == TYPE_FLOAT):
					warnings.append("meta.fx_markers: неверные координаты — запись пропущена.")
					continue
				var fx_cell: Vector2i = Vector2i(int(round(float(raw_x))), int(round(float(raw_y))))
				if not room.in_bounds(fx_cell):
					warnings.append("meta.fx_markers: клетка (%d, %d) вне комнаты — пропущена." % [fx_cell.x, fx_cell.y])
					continue
				var fx_id: String = str(raw_marker.get("fx_id", ""))
				if not FxRegistry.is_valid_accent(fx_id):
					warnings.append("meta.fx_markers: неизвестный акцентный эффект «%s» в клетке (%d, %d) — пропущен." % [fx_id, fx_cell.x, fx_cell.y])
					FxRegistry.warn_unknown(fx_id, "RoomData.from_dict")
					continue
				if room.fx_markers.size() >= FxRegistry.MAX_ACCENTS_PER_ROOM:
					warnings.append("meta.fx_markers: превышен лимит %d эффектов — лишние пропущены." % FxRegistry.MAX_ACCENTS_PER_ROOM)
					break
				room.fx_markers[fx_cell] = fx_id
		else:
			warnings.append("meta.fx_markers должен быть массивом — пропущен.")

	var layers_raw: Variant = root.get("layers", null)
	if not (layers_raw is Dictionary):
		errors.append("Нет объекта layers.")
		return _from_dict_failure(errors, warnings, source)

	for layer_name in GameConfig.LAYERS:
		if not layers_raw.has(layer_name):
			warnings.append("Слой «%s» отсутствует — считается пустым." % layer_name)
			continue
		var cells_raw: Variant = layers_raw[layer_name]
		if not (cells_raw is Dictionary):
			errors.append("Слой «%s» должен быть объектом клеток." % layer_name)
			continue
		for raw_key in cells_raw.keys():
			var key_text: String = str(raw_key)
			var parts: PackedStringArray = key_text.split(",")
			if parts.size() != 2 or not parts[0].strip_edges().is_valid_int() or not parts[1].strip_edges().is_valid_int():
				errors.append("Слой %s: ключ клетки «%s» не в формате x,y — пропущен." % [layer_name, key_text])
				continue
			var cell: Vector2i = Vector2i(int(parts[0]), int(parts[1]))
			if not room.in_bounds(cell):
				errors.append("Слой %s: клетка (%d, %d) вне комнаты %dx%d — пропущена." % [layer_name, cell.x, cell.y, w, h])
				continue
			var raw_entry: Variant = cells_raw[raw_key]
			if not (raw_entry is Dictionary):
				errors.append("Слой %s, клетка (%d, %d): запись не является объектом — пропущена." % [layer_name, cell.x, cell.y])
				continue
			var item_id: String = str(raw_entry.get("id", ""))
			if not Registry.has_item(item_id):
				errors.append("Слой %s, клетка (%d, %d): неизвестная деталь «%s» — пропущена." % [layer_name, cell.x, cell.y, item_id])
				continue
			if Registry.layer_for(item_id) != layer_name:
				errors.append("Слой %s, клетка (%d, %d): деталь «%s» должна лежать в слое «%s» — пропущена." % [layer_name, cell.x, cell.y, item_id, Registry.layer_for(item_id)])
				continue
			var clean: Dictionary = Registry.sanitize_props(item_id, raw_entry.get("props", {}))
			for clean_warning in clean.get("warnings", []):
				warnings.append("Слой %s, клетка (%d, %d): %s" % [layer_name, cell.x, cell.y, str(clean_warning)])
			room.layers[layer_name][cell] = {"id": item_id, "props": clean.get("props", {})}

	# Один экземпляр каждого маркера: оставляем первый по порядку (y, x).
	var seen_markers: Dictionary = {}
	var duplicate_cells: Array = []
	for row in room.get_ordered_entries(GameConfig.LAYER_OBJECTS):
		var marker_id: String = str(row.entry.id)
		if not Registry.is_single(marker_id):
			continue
		if seen_markers.has(marker_id):
			duplicate_cells.append({"cell": row.cell, "id": marker_id})
		else:
			seen_markers[marker_id] = true
	for duplicate in duplicate_cells:
		room.remove_entry(GameConfig.LAYER_OBJECTS, duplicate.cell)
		errors.append("Слой objects: повторный маркер «%s» в клетке (%d, %d) удалён." % [str(duplicate.id), duplicate.cell.x, duplicate.cell.y])

	# Формы края: опциональное поле, старые комнаты без него грузятся как обычно.
	if root.has("edge_shapes"):
		var raw_shapes: Variant = root.get("edge_shapes", null)
		if raw_shapes is Array:
			for raw_poly in raw_shapes:
				var parsed: PackedVector2Array = _parse_edge_shape(raw_poly)
				if parsed.size() >= 3 and is_valid_edge_shape(parsed):
					room.edge_shapes.append(parsed)
				else:
					warnings.append("edge_shapes: некорректная форма пропущена.")
		else:
			warnings.append("edge_shapes должен быть массивом — пропущен.")

	_check_meta_consistency(room, meta, warnings)

	return {
		"ok": true,
		"room": room,
		"errors": errors,
		"warnings": warnings,
		"source": source,
	}


static func _from_dict_failure(errors: Array, warnings: Array, source: String) -> Dictionary:
	return {"ok": false, "room": null, "errors": errors, "warnings": warnings, "source": source}


# ---------------------------------------------------------------------------
# Форма края
# ---------------------------------------------------------------------------

static func is_valid_edge_shape(poly: PackedVector2Array) -> bool:
	## Замкнутый несамопересекающийся полигон с ненулевой площадью.
	if poly.size() < 3:
		return false
	var area: float = 0.0
	var n: int = poly.size()
	for i in range(n):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		if not is_finite(a.x) or not is_finite(a.y):
			return false
		area += a.x * b.y - b.x * a.y
	if absf(area * 0.5) < 16.0:
		return false
	return not Geometry2D.triangulate_polygon(poly).is_empty()


static func smooth_edge_shape(points: PackedVector2Array, passes: int = 2) -> PackedVector2Array:
	## Замкнутое сглаживание Chaikin: убирает углы и «пилу» у свободного контура.
	## Сначала убираем слишком близкие точки (включая повтор первой в конце).
	var result: PackedVector2Array = PackedVector2Array()
	for point in points:
		if result.is_empty() or result[result.size() - 1].distance_to(point) >= 2.0:
			result.append(point)
	while result.size() >= 2 and result[0].distance_to(result[result.size() - 1]) < 2.0:
		result.remove_at(result.size() - 1)
	if result.size() < 3:
		return result
	var n: int = result.size()
	for _pass in range(clampi(passes, 0, 3)):
		var next: PackedVector2Array = PackedVector2Array()
		var count: int = result.size()
		for i in range(count):
			var a: Vector2 = result[i]
			var b: Vector2 = result[(i + 1) % count]
			next.append(a.lerp(b, 0.25))
			next.append(a.lerp(b, 0.75))
		result = next
	return result


static func shape_to_array(shape: PackedVector2Array) -> Array:
	var out: Array = []
	for point in shape:
		out.append([snappedf(point.x, 0.1), snappedf(point.y, 0.1)])
	return out


static func _parse_edge_shape(raw_poly: Variant) -> PackedVector2Array:
	var poly: PackedVector2Array = PackedVector2Array()
	if not (raw_poly is Array):
		return poly
	for raw_point in raw_poly:
		if not (raw_point is Array) or (raw_point as Array).size() < 2:
			return PackedVector2Array()
		var px: Variant = raw_point[0]
		var py: Variant = raw_point[1]
		if typeof(px) != TYPE_INT and typeof(px) != TYPE_FLOAT:
			return PackedVector2Array()
		if typeof(py) != TYPE_INT and typeof(py) != TYPE_FLOAT:
			return PackedVector2Array()
		poly.append(Vector2(float(px), float(py)))
	return poly


func has_edge_shape() -> bool:
	return not edge_shapes.is_empty()


func edge_shape_contains(point: Vector2) -> bool:
	## Точка внутри хотя бы одной формы края.
	for shape in edge_shapes:
		if shape is PackedVector2Array and (shape as PackedVector2Array).size() >= 3:
			if Geometry2D.is_point_in_polygon(point, shape):
				return true
	return false


func edge_shape_covers_cell(cell: Vector2i) -> bool:
	## true, если форма не задана или покрывает не меньше половины клетки.
	if edge_shapes.is_empty():
		return true
	const SAMPLES: int = 4
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var inside: int = 0
	for j in range(SAMPLES):
		var py: float = (float(cell.y) + (float(j) + 0.5) / float(SAMPLES)) * cell_size
		for i in range(SAMPLES):
			var px: float = (float(cell.x) + (float(i) + 0.5) / float(SAMPLES)) * cell_size
			if edge_shape_contains(Vector2(px, py)):
				inside += 1
	return inside * 2 >= SAMPLES * SAMPLES


static func _coord_text(value: Variant) -> String:
	## JSON хранит все числа как float (8.0), поэтому целые координаты
	## приводим к «8», иначе meta.connectors всегда «не совпадает» с маркерами.
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		var number: float = float(value)
		if is_equal_approx(number, round(number)):
			return str(int(round(number)))
		return str(number)
	return str(value)


static func _check_meta_consistency(room: RoomData, meta: Dictionary, warnings: Array) -> void:
	## meta.connectors и meta.spawn дублируют маркеры. Источник истины — маркеры;
	## расхождение не ломает загрузку, но попадает в отчёт.
	if meta.has("connectors"):
		var meta_connectors: Array = []
		var raw_connectors: Variant = meta.get("connectors", [])
		if raw_connectors is Array:
			for raw in raw_connectors:
				if raw is Dictionary:
					meta_connectors.append("%s:%s:%s" % [str(raw.get("side", "")), _coord_text(raw.get("x", "")), _coord_text(raw.get("y", ""))])
		meta_connectors.sort()
		var marker_connectors: Array = []
		for connector in room.get_connectors():
			var cell: Vector2i = connector.cell
			marker_connectors.append("%s:%d:%d" % [str(connector.side), cell.x, cell.y])
		marker_connectors.sort()
		if meta_connectors != marker_connectors:
			warnings.append("meta.connectors не совпадает с дверями-маркерами — использованы маркеры.")
	if meta.has("spawn"):
		var meta_spawn: Variant = meta.get("spawn", null)
		var meta_text: String = "null"
		if meta_spawn is Dictionary:
			meta_text = "%s:%s" % [_coord_text(meta_spawn.get("x", "")), _coord_text(meta_spawn.get("y", ""))]
		var spawn_cell: Variant = room.get_spawn_cell()
		var marker_text: String = "null"
		if spawn_cell != null:
			marker_text = "%d:%d" % [spawn_cell.x, spawn_cell.y]
		if meta_text != marker_text:
			warnings.append("meta.spawn не совпадает с маркером player_spawn — использован маркер.")
