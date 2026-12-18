class_name RunGenerator
extends RefCounted
## Детерминированный генератор забега.
##
## Не читает файлы и не знает об UI: шаблоны комнат передаются готовыми
## объектами RoomData. Одинаковые options + шаблоны дают одинаковый забег.
##
## Этапы:
##   1. Нормализовать опции и получить seed.
##   2. Построить последовательность типов комнат (start … boss, exit).
##   3. Выбрать шаблоны, при необходимости зеркально отразить.
##   4. Сшить комнаты по коннекторам right → left.
##   5. Масштабировать врагов под сложность и добавить сущности по весам.
##   6. Проверить правило входа и достижимость каждой комнаты.

const DIFFICULTY_ORDER: Array = ["easy", "normal", "hard"]
const DIFFICULTY_TITLES: Dictionary = {
	"easy": "Лёгкая",
	"normal": "Обычная",
	"hard": "Сложная",
}
const LENGTH_MIN: int = 1
const LENGTH_MAX: int = 100
const DEFAULT_OPTIONS: Dictionary = {
	"seed": "1",
	"biome": "cave",
	"difficulty": "normal",
	"length": 7,
	"room_width": 16,
	"room_height": 10,
	"double_jump": true,
	"dash": true,
}

## Минимальное расстояние в клетках от левой двери до врага/шипов.
const ENTRY_SAFE_DISTANCE: int = 4
## Доп. слоты начинаются на столько клеток правее левой двери.
## Для врага с range = 2 это даёт ровно ENTRY_SAFE_DISTANCE.
const SLOT_PREFIX_FROM_DOOR: int = 6
## Столько клеток до правой двери остаётся свободными от доп. сущностей.
const SLOT_SUFFIX_BEFORE_DOOR: int = 3
const PATROL_RANGE_DEFAULT: int = 2

const ENEMY_HP_PER_DIFFICULTY: int = 1
const ENEMY_SPEED_PER_DIFFICULTY: float = 0.10

## Сколько дополнительных сущностей добавить в комнату (плюс случайное 0..1).
const EXTRA_COUNTS: Dictionary = {
	"easy": {"combat": 1, "trap": 1, "treasure": 1, "shop": 0, "boss": 1},
	"normal": {"combat": 2, "trap": 2, "treasure": 1, "shop": 1, "boss": 2},
	"hard": {"combat": 3, "trap": 3, "treasure": 2, "shop": 1, "boss": 3},
}

## Веса выбора доп. сущностей: WEIGHTS[сложность][тип комнаты][id детали].
const WEIGHTS: Dictionary = {
	"easy": {
		"combat": {"walker": 3, "spikes": 2, "breakable": 1, "heart": 1},
		"trap": {"spikes": 3, "breakable": 3, "heart": 2},
		"treasure": {"coin": 5, "heart": 2},
		"shop": {"shop_altar": 2, "coin": 3},
		"boss": {"walker": 3, "spikes": 2, "heart": 3},
	},
	"normal": {
		"combat": {"walker": 5, "spikes": 3, "breakable": 2, "heart": 1},
		"trap": {"spikes": 4, "breakable": 3, "heart": 1},
		"treasure": {"coin": 4, "heart": 1, "relic": 1},
		"shop": {"shop_altar": 2, "coin": 2},
		"boss": {"walker": 5, "spikes": 3, "heart": 2},
	},
	"hard": {
		"combat": {"walker": 6, "spikes": 5, "breakable": 2},
		"trap": {"spikes": 6, "breakable": 4, "heart": 1},
		"treasure": {"coin": 3, "heart": 1, "relic": 2},
		"shop": {"shop_altar": 2, "coin": 1},
		"boss": {"walker": 6, "spikes": 4, "heart": 1},
	},
}

## Детали, которым нужен свободный «пятачок» 3x3 от других не-маркеров:
## патрульному нужен размах для хода, алтарю — место для подхода.
const NEEDS_CLEARANCE: Array = ["walker", "shop_altar"]


# ---------------------------------------------------------------------------
# Публичный API
# ---------------------------------------------------------------------------

static func normalize_options(raw: Dictionary) -> Dictionary:
	## Приводит опции к допустимым значениям. Используется UI и генератором.
	var seed_text: String = str(raw.get("seed", DEFAULT_OPTIONS["seed"])).strip_edges()
	if seed_text == "":
		seed_text = str(DEFAULT_OPTIONS["seed"])
	var biome: String = str(raw.get("biome", GamePalette.DEFAULT_BIOME))
	if not GamePalette.is_valid_biome(biome):
		biome = GamePalette.DEFAULT_BIOME
	var difficulty: String = str(raw.get("difficulty", "normal"))
	if not DIFFICULTY_ORDER.has(difficulty):
		difficulty = "normal"
	var length_value: int = clampi(int(raw.get("length", int(DEFAULT_OPTIONS["length"]))), LENGTH_MIN, LENGTH_MAX)
	var room_width: int = clampi(int(raw.get("room_width", int(DEFAULT_OPTIONS["room_width"]))), GameConfig.MIN_ROOM_SIZE.x, GameConfig.MAX_ROOM_SIZE.x)
	var room_height: int = clampi(int(raw.get("room_height", int(DEFAULT_OPTIONS["room_height"]))), GameConfig.MIN_ROOM_SIZE.y, GameConfig.MAX_ROOM_SIZE.y)
	return {
		"seed": seed_text,
		"biome": biome,
		"difficulty": difficulty,
		"length": length_value,
		"room_width": room_width,
		"room_height": room_height,
		"double_jump": bool(raw.get("double_jump", true)),
		"dash": bool(raw.get("dash", true)),
	}


static func stable_seed(seed_text: String) -> int:
	## FNV-1a (32 бита), затем 31-битное положительное число.
	## Не зависит от версии Godot и от порядка запуска.
	var hash_value: int = 2166136261
	for index in range(seed_text.length()):
		hash_value = hash_value ^ seed_text.unicode_at(index)
		hash_value = (hash_value * 16777619) & 0xFFFFFFFF
	return hash_value & 0x7FFFFFFF


static func make_seed_text() -> String:
	## Новый случайный seed для кнопки «Новый seed».
	return str(randi() % 1000000)


static func generate(raw_options: Dictionary, templates_by_type: Dictionary) -> Dictionary:
	## Собирает забег. Возвращает {"ok": bool, "errors": Array, "warnings": Array,
	## "options", "seed_value", "sequence", "rooms", "links", "report"}.
	var options: Dictionary = normalize_options(raw_options)
	var seed_text: String = str(options["seed"])
	var seed_value: int = stable_seed(seed_text)
	var errors: Array = []
	var warnings: Array = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value

	var sequence: Array = _build_sequence(int(options["length"]), rng)
	var rooms: Array = []

	# 1. Выбор шаблонов и случайное зеркало (только для комнат с двумя дверями).
	for index in range(sequence.size()):
		var room_type: String = str(sequence[index])
		var pool: Array = templates_by_type.get(room_type, [])
		var valid_templates: Array = []
		for candidate in pool:
			if candidate is RoomData:
				valid_templates.append(candidate)
		if valid_templates.is_empty():
			errors.append("Нет шаблонов для типа комнаты «%s»." % GameConfig.room_type_title(room_type))
			return _failure(options, seed_value, errors, warnings)
		var template: RoomData = valid_templates[rng.randi_range(0, valid_templates.size() - 1)]
		var room: RoomData = _choose_orientation(template, rng)
		room = resize_room(room, int(options["room_width"]), int(options["room_height"]))
		room.room_type = room_type
		room.biome = str(options["biome"])
		room.id = "run_%d_%02d" % [seed_value, index]
		if room.name.strip_edges() == "":
			room.name = GameConfig.room_type_title(room_type)
		rooms.append(room)

	# 2. Обязательные стороны: старт должен иметь right, выход — left.
	if rooms.size() > 1:
		if not rooms[0].has_connector("right") and rooms[0].has_connector("left"):
			rooms[0] = mirror_room(rooms[0])
		if not rooms[rooms.size() - 1].has_connector("left") and rooms[rooms.size() - 1].has_connector("right"):
			rooms[rooms.size() - 1] = mirror_room(rooms[rooms.size() - 1])

	# 3. Сшивка: right комнаты i → left комнаты i+1.
	for index in range(rooms.size() - 1):
		var left_room: RoomData = rooms[index]
		var right_room: RoomData = rooms[index + 1]
		if not left_room.has_connector("right") or not right_room.has_connector("left"):
			errors.append("Комнаты %d («%s») и %d («%s») не стыкуются: нужен коннектор right → left." % [
				index, GameConfig.room_type_title(str(sequence[index])),
				index + 1, GameConfig.room_type_title(str(sequence[index + 1])),
			])
	if not errors.is_empty():
		return _failure(options, seed_value, errors, warnings)

	var links: Array = []
	for index in range(rooms.size() - 1):
		var from_room: RoomData = rooms[index]
		var to_room: RoomData = rooms[index + 1]
		links.append({
			"from_room": index,
			"from_side": "right",
			"from_cell": from_room.get_connector_cell("right"),
			"to_room": index + 1,
			"to_side": "left",
			"to_cell": to_room.get_connector_cell("left"),
		})

	# 4. Сложность, доп. сущности, проверки.
	var difficulty: String = str(options["difficulty"])
	var difficulty_index: int = DIFFICULTY_ORDER.find(difficulty)
	if difficulty_index < 0:
		difficulty_index = 1
	for index in range(rooms.size()):
		var room: RoomData = rooms[index]
		var room_type: String = str(sequence[index])
		_scale_existing_enemies(room, difficulty_index)
		_add_weighted_extras(room, difficulty, room_type, rng)

		var safety_errors: Array = _entry_safety_errors(room, index)
		if not safety_errors.is_empty():
			errors.append_array(safety_errors)
		var check: Dictionary = Reachability.validate_room(room)
		if not bool(check.get("ok", false)):
			for issue in check.get("errors", []):
				errors.append("Комната %d («%s»): %s" % [index + 1, GameConfig.room_type_title(room_type), str(issue)])
		for warning in check.get("warnings", []):
			warnings.append("Комната %d («%s»): %s" % [index + 1, GameConfig.room_type_title(room_type), str(warning)])

	if not errors.is_empty():
		return _failure(options, seed_value, errors, warnings)

	return {
		"ok": true,
		"errors": [],
		"warnings": warnings,
		"options": options,
		"seed_value": seed_value,
		"sequence": sequence,
		"rooms": rooms,
		"links": links,
		"report": _build_report(rooms),
	}


static func resize_room(room: RoomData, new_width: int, new_height: int) -> RoomData:
	## Приводит комнату к заданному размеру. По ширине содержимое растягивается
	## пропорционально, по высоте сдвигается к полу (низ сохраняется).
	## Боковые стены и пол достраиваются, чтобы комната оставалась замкнутой.
	var target_width: int = clampi(new_width, GameConfig.MIN_ROOM_SIZE.x, GameConfig.MAX_ROOM_SIZE.x)
	var target_height: int = clampi(new_height, GameConfig.MIN_ROOM_SIZE.y, GameConfig.MAX_ROOM_SIZE.y)
	if target_width == room.width and target_height == room.height:
		return room
	var old_width: int = room.width
	var old_height: int = room.height
	var result: RoomData = RoomData.new(target_width, target_height, room.room_type, room.biome)
	result.id = room.id
	result.name = room.name
	var dx_span: float = float(maxi(target_width - 1, 1))
	var old_span: float = float(maxi(old_width - 1, 1))
	var dy: int = target_height - old_height
	for layer_name in GameConfig.LAYERS:
		for row in room.get_ordered_entries(layer_name):
			var source_cell: Vector2i = row.cell
			var target_cell: Vector2i = source_cell + Vector2i(0, dy)
			if target_cell.y < 0 or target_cell.y >= target_height:
				continue
			target_cell.x = clampi(int(round(float(source_cell.x) * dx_span / old_span)), 0, target_width - 1)
			var entry: Dictionary = row.entry
			if not result.has_entry(layer_name, target_cell):
				result.set_entry(layer_name, target_cell, {"id": str(entry.id), "props": entry.props.duplicate(true)})
				continue
			var existing: Variant = result.get_entry(layer_name, target_cell)
			if _resize_priority(layer_name, str(entry.id)) > _resize_priority(layer_name, str(existing.id)):
				result.set_entry(layer_name, target_cell, {"id": str(entry.id), "props": entry.props.duplicate(true)})
	_repair_resize_bounds(result)
	_prune_resize_entry_objects(result)
	# Акцентные эффекты: переносим по высоте в пределах новых границ (без спама в JSON).
	for fx_cell in room.fx_markers.keys():
		var target_cell: Vector2i = Vector2i(
			clampi(int(round(float(fx_cell.x) * dx_span / old_span)), 0, target_width - 1),
			fx_cell.y + dy
		)
		if result.in_bounds(target_cell) and not result.fx_markers.has(target_cell) and result.fx_markers.size() < FxRegistry.MAX_ACCENTS_PER_ROOM:
			result.fx_markers[target_cell] = str(room.fx_markers[fx_cell])
	return result


static func _resize_priority(layer_name: String, item_id: String) -> int:
	if layer_name == GameConfig.LAYER_OBJECTS:
		if item_id == "door_left" or item_id == "door_right":
			return 7
		if item_id == "exit_portal":
			return 6
		return 5 if Registry.is_marker(item_id) else 2
	if layer_name == GameConfig.LAYER_TERRAIN:
		return 4 if Registry.is_solid_tile(item_id) else 3
	return 1


static func _repair_resize_bounds(room: RoomData) -> void:
	## Достраивает пол и боковые стены там, где после масштабирования остались пустоты.
	## Двери и другие объекты в клетке не перезаписываются.
	for x in range(room.width):
		var floor_cell: Vector2i = Vector2i(x, room.height - 1)
		if not room.has_entry(GameConfig.LAYER_TERRAIN, floor_cell):
			room.set_entry(GameConfig.LAYER_TERRAIN, floor_cell, Registry.make_entry("stone"))
	for y in range(room.height):
		for x in [0, room.width - 1]:
			var wall_cell: Vector2i = Vector2i(int(x), y)
			if room.has_entry(GameConfig.LAYER_TERRAIN, wall_cell) or room.has_entry(GameConfig.LAYER_OBJECTS, wall_cell):
				continue
			room.set_entry(GameConfig.LAYER_TERRAIN, wall_cell, Registry.make_entry("stone"))
	var spawn_raw: Variant = room.get_spawn_cell()
	var spawn_valid: bool = false
	if spawn_raw != null:
		var spawn_here: Vector2i = spawn_raw
		var support: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, spawn_here + Vector2i(0, 1))
		spawn_valid = not room.has_entry(GameConfig.LAYER_TERRAIN, spawn_here) and support != null and Registry.is_solid_tile(str(support.id))
	if not spawn_valid:
		# Точка входа потерялась или попала в стену при сжатии — ставим на свободную клетку у пола.
		if spawn_raw != null:
			room.remove_entry(GameConfig.LAYER_OBJECTS, spawn_raw)
		var spawn_row: int = room.height - 2
		if spawn_row < 0:
			spawn_row = 0
		for x in range(1, room.width):
			var spawn_cell: Vector2i = Vector2i(x, spawn_row)
			if room.has_entry(GameConfig.LAYER_TERRAIN, spawn_cell) or room.has_entry(GameConfig.LAYER_OBJECTS, spawn_cell):
				continue
			var support: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, spawn_cell + Vector2i(0, 1))
			if support == null or not Registry.is_solid_tile(str(support.id)):
				continue
			room.set_entry(GameConfig.LAYER_OBJECTS, spawn_cell, Registry.make_entry("player_spawn"))
			break


static func _prune_resize_entry_objects(room: RoomData) -> void:
	## После сжатия убирает врагов и шипы, которые оказались слишком близко ко входу.
	var left_raw: Variant = room.get_connector_cell("left")
	if left_raw == null:
		return
	var door_cell: Vector2i = left_raw
	var to_remove: Array = []
	for row in room.get_ordered_entries(GameConfig.LAYER_OBJECTS):
		var item_id: String = str(row.entry.id)
		var cell: Vector2i = row.cell
		if item_id == "walker":
			var patrol_range: int = int(row.entry.props.get("range", PATROL_RANGE_DEFAULT))
			if cell.x - patrol_range - door_cell.x < ENTRY_SAFE_DISTANCE:
				to_remove.append(cell)
		elif item_id == "spikes":
			if cell.x - door_cell.x < ENTRY_SAFE_DISTANCE:
				to_remove.append(cell)
	for cell in to_remove:
		room.remove_entry(GameConfig.LAYER_OBJECTS, cell)


static func mirror_room(room: RoomData) -> RoomData:
	## Зеркальная копия по горизонтали: клетки x → width - 1 - x,
	## door_left ↔ door_right, направление патруля меняется на противоположное.
	var result: RoomData = RoomData.new(room.width, room.height, room.room_type, room.biome)
	result.id = room.id
	result.name = room.name
	for layer_name in GameConfig.LAYERS:
		for row in room.get_ordered_entries(layer_name):
			var source_cell: Vector2i = row.cell
			var source_entry: Dictionary = row.entry
			var new_cell: Vector2i = Vector2i(room.width - 1 - source_cell.x, source_cell.y)
			var new_entry: Dictionary = {
				"id": str(source_entry.get("id", "")),
				"props": source_entry.get("props", {}).duplicate(true),
			}
			var item_id: String = str(new_entry["id"])
			if item_id == "door_left":
				new_entry["id"] = "door_right"
			elif item_id == "door_right":
				new_entry["id"] = "door_left"
			if item_id == "walker" and new_entry["props"].has("direction"):
				var direction: String = str(new_entry["props"]["direction"])
				new_entry["props"]["direction"] = "right" if direction == "left" else "left"
			result.set_entry(layer_name, new_cell, new_entry)
	return result


# ---------------------------------------------------------------------------
# Последовательность комнат
# ---------------------------------------------------------------------------

static func _build_sequence(length_value: int, rng: RandomNumberGenerator) -> Array:
	var total: int = clampi(length_value, LENGTH_MIN, LENGTH_MAX)
	# Забег из одной комнаты — сразу комната выхода.
	if total <= 1:
		return ["exit"]
	if total == 2:
		return ["start", "exit"]
	var has_boss: bool = total >= 5
	var middle_count: int = total - 2 - (1 if has_boss else 0)
	var middle: Array = []
	if middle_count >= 4:
		# Гарантируем все четыре типа, остальные слоты — по весам.
		middle = ["combat", "trap", "treasure", "shop"]
		while middle.size() < middle_count:
			middle.append(_pick_weighted(rng, {"combat": 4, "trap": 3, "treasure": 2, "shop": 1}))
	elif middle_count == 3:
		middle = ["combat", "trap"]
		middle.append(_pick_weighted(rng, {"treasure": 2, "shop": 2, "trap": 1}))
	elif middle_count == 2:
		middle = ["combat"]
		middle.append(_pick_weighted(rng, {"trap": 3, "treasure": 2, "shop": 2}))
	elif middle_count == 1:
		middle = [_pick_weighted(rng, {"combat": 4, "trap": 3, "treasure": 2, "shop": 2})]
	_shuffle(middle, rng)
	var result: Array = ["start"]
	result.append_array(middle)
	if has_boss:
		result.append("boss")
	result.append("exit")
	return result


static func _shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for index in range(items.size() - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index)
		var temporary: Variant = items[index]
		items[index] = items[swap_index]
		items[swap_index] = temporary


static func _pick_weighted(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total: float = 0.0
	for key in weights.keys():
		total += float(weights[key])
	if total <= 0.0:
		return ""
	var roll: float = rng.randf() * total
	var last_key: String = ""
	for key in weights.keys():
		last_key = str(key)
		var weight: float = float(weights[key])
		if roll < weight:
			return last_key
		roll -= weight
	return last_key


# ---------------------------------------------------------------------------
# Ориентация, сложность, доп. сущности
# ---------------------------------------------------------------------------

static func _choose_orientation(template: RoomData, rng: RandomNumberGenerator) -> RoomData:
	## Случайно зеркалим только комнаты с обоими коннекторами left и right.
	var both_doors: bool = template.has_connector("left") and template.has_connector("right")
	if both_doors and rng.randf() < 0.5:
		var mirrored: RoomData = mirror_room(template)
		# Зеркало не должно ставить врагов/шипы вплотную ко входу.
		if _entry_safety_errors(mirrored, -1).is_empty():
			return mirrored
	return template.clone()


static func _scale_existing_enemies(room: RoomData, difficulty_index: int) -> void:
	if difficulty_index <= 0:
		return
	var speed_multiplier: float = 1.0 + ENEMY_SPEED_PER_DIFFICULTY * float(difficulty_index)
	for row in room.get_ordered_entries(GameConfig.LAYER_OBJECTS):
		if str(row.entry.id) != "walker":
			continue
		var props: Dictionary = row.entry.props.duplicate(true)
		props["hp"] = int(props.get("hp", 3)) + difficulty_index * ENEMY_HP_PER_DIFFICULTY
		props["speed"] = int(round(float(props.get("speed", 70)) * speed_multiplier))
		room.set_entry(GameConfig.LAYER_OBJECTS, row.cell, {"id": "walker", "props": props})


static func _add_weighted_extras(room: RoomData, difficulty: String, room_type: String, rng: RandomNumberGenerator) -> void:
	var counts: Dictionary = EXTRA_COUNTS.get(difficulty, {})
	var base_count: int = int(counts.get(room_type, 0))
	if base_count <= 0:
		return
	var target_count: int = base_count + rng.randi_range(0, 1)
	var room_weights: Dictionary = WEIGHTS.get(difficulty, {}).get(room_type, {})
	if room_weights.is_empty():
		return

	var anchor_x: int = 0
	var left_raw: Variant = room.get_connector_cell("left")
	if left_raw != null:
		anchor_x = left_raw.x
	else:
		var spawn_raw: Variant = room.get_spawn_cell()
		if spawn_raw != null:
			anchor_x = spawn_raw.x
	var min_x: int = anchor_x + SLOT_PREFIX_FROM_DOOR
	var right_raw: Variant = room.get_connector_cell("right")
	var max_x: int
	if right_raw != null:
		max_x = right_raw.x - SLOT_SUFFIX_BEFORE_DOOR
	else:
		max_x = room.width - 3
	var floor_y: int = room.height - 2

	var placed: int = 0
	var attempts: int = 0
	var attempt_limit: int = target_count * 12
	while placed < target_count and attempts < attempt_limit:
		attempts += 1
		var item_id: String = _pick_weighted(rng, room_weights)
		if item_id == "":
			continue
		var slot: Variant = _pick_slot(room, rng, min_x, max_x, floor_y, item_id)
		if slot == null:
			continue
		var entry: Dictionary = _make_extra_entry(item_id, difficulty, rng)
		if entry.is_empty():
			continue
		if room.set_entry(GameConfig.LAYER_OBJECTS, slot, entry):
			placed += 1


static func _pick_slot(room: RoomData, rng: RandomNumberGenerator, min_x: int, max_x: int, floor_y: int, item_id: String) -> Variant:
	var candidates: Array = []
	for x in range(min_x, max_x + 1):
		var cell: Vector2i = Vector2i(x, floor_y)
		if not room.in_bounds(cell):
			continue
		var above: Vector2i = cell + Vector2i(0, -1)
		if not room.in_bounds(above):
			continue
		# Клетка и клетка над ней свободны от платформ и объектов.
		if room.has_entry(GameConfig.LAYER_TERRAIN, cell) or room.has_entry(GameConfig.LAYER_TERRAIN, above):
			continue
		if room.has_entry(GameConfig.LAYER_OBJECTS, cell) or room.has_entry(GameConfig.LAYER_OBJECTS, above):
			continue
		# Опора под клеткой — твёрдая плитка.
		var support: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, cell + Vector2i(0, 1))
		if support == null or not Registry.is_solid_tile(str(support.id)):
			continue
		# Врагам, шипам, плиткам и алтарям нужен свободный пятачок.
		if NEEDS_CLEARANCE.has(item_id) and _has_object_neighbor(room, cell):
			continue
		candidates.append(cell)
	if candidates.is_empty():
		return null
	return candidates[rng.randi_range(0, candidates.size() - 1)]


static func _has_object_neighbor(room: RoomData, cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var other: Vector2i = cell + Vector2i(dx, dy)
			var entry: Variant = room.get_entry(GameConfig.LAYER_OBJECTS, other)
			if entry != null and not Registry.is_marker(str(entry.id)):
				return true
	return false


static func _make_extra_entry(item_id: String, difficulty: String, rng: RandomNumberGenerator) -> Dictionary:
	var difficulty_index: int = DIFFICULTY_ORDER.find(difficulty)
	if difficulty_index < 0:
		difficulty_index = 1
	match item_id:
		"walker":
			return Registry.make_entry("walker", {
				"speed": 70 + difficulty_index * 8,
				"hp": 3 + difficulty_index * ENEMY_HP_PER_DIFFICULTY,
				"damage": 1,
				"direction": "right" if rng.randf() >= 0.5 else "left",
				"range": PATROL_RANGE_DEFAULT,
			})
		"spikes":
			return Registry.make_entry("spikes", {"damage": 2 if difficulty == "hard" else 1})
		"breakable":
			return Registry.make_entry("breakable", {"hp": 2 + difficulty_index})
		"coin":
			return Registry.make_entry("coin", {"value": 1})
		"heart":
			return Registry.make_entry("heart", {"heal": 1})
		"relic":
			return Registry.make_entry("relic")
		"shop_altar":
			var loot_kind: String = "relic" if rng.randf() < 0.35 else "heal"
			return Registry.make_entry("shop_altar", {
				"price": 3 + difficulty_index + rng.randi_range(0, 1),
				"loot_type": loot_kind,
			})
	return {}


# ---------------------------------------------------------------------------
# Правила входа и отчёт
# ---------------------------------------------------------------------------

static func _entry_safety_errors(room: RoomData, room_index: int = -1) -> Array:
	## Враги и шипы не стоят вплотную ко входу (левой двери).
	## Для врага учитывается размах патруля: cell.x - range - door.x >= 4.
	var errors: Array = []
	var left_raw: Variant = room.get_connector_cell("left")
	if left_raw == null:
		return errors
	var door_cell: Vector2i = left_raw
	var prefix: String = ("Комната %d: " % (room_index + 1)) if room_index >= 0 else ""
	for row in room.get_ordered_entries(GameConfig.LAYER_OBJECTS):
		var item_id: String = str(row.entry.id)
		var cell: Vector2i = row.cell
		if item_id == "walker":
			var patrol_range: int = int(row.entry.props.get("range", PATROL_RANGE_DEFAULT))
			var leftmost: int = cell.x - patrol_range - door_cell.x
			if leftmost < ENTRY_SAFE_DISTANCE:
				errors.append("%sпатрульный в клетке (%d, %d) подходит к входу на %d клеток (нужно не меньше %d)." % [
					prefix, cell.x, cell.y, leftmost, ENTRY_SAFE_DISTANCE,
				])
		elif item_id == "spikes":
			var distance: int = cell.x - door_cell.x
			if distance < ENTRY_SAFE_DISTANCE:
				errors.append("%sшипы в клетке (%d, %d) стоят в %d клетках от входа (нужно не меньше %d)." % [
					prefix, cell.x, cell.y, distance, ENTRY_SAFE_DISTANCE,
				])
	return errors


static func _build_report(rooms: Array) -> Dictionary:
	var report: Dictionary = {"enemies": 0, "hazards": 0, "pickups": 0}
	for room in rooms:
		for row in room.get_ordered_entries(GameConfig.LAYER_OBJECTS):
			var item_id: String = str(row.entry.id)
			var category: String = Registry.category_of(item_id)
			if category == "enemies":
				report["enemies"] = int(report["enemies"]) + 1
			elif item_id == "spikes" or item_id == "breakable" or item_id == "moving_platform":
				report["hazards"] = int(report["hazards"]) + 1
			elif item_id == "coin" or item_id == "heart" or item_id == "relic" or item_id == "chest":
				report["pickups"] = int(report["pickups"]) + 1
	return report


static func _failure(options: Dictionary, seed_value: int, errors: Array, warnings: Array) -> Dictionary:
	return {
		"ok": false,
		"errors": errors,
		"warnings": warnings,
		"options": options,
		"seed_value": seed_value,
		"sequence": [],
		"rooms": [],
		"links": [],
		"report": {"enemies": 0, "hazards": 0, "pickups": 0},
	}
