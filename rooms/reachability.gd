class_name Reachability
extends RefCounted
## Проверка достижимости по клеткам с учётом параметров прыжка игрока.
##
## Модель консервативная: двойной прыжок и рывок не учитываются.
## Стоячая клетка — клетка без твёрдой плитки, под которой есть твёрдая
## или односторонняя опора. Переходы: шаг, прыжок вверх на 1 клетку,
## прыжок через разрыв, падение вниз, вертикальный прыжок на одну
## одностороннюю платформу над головой.

## Максимальная глубина поиска падения вниз, клеток.
const FALL_SEARCH_DEPTH: int = 6
## Небольшой запас по горизонтали, чтобы не считать «на грани» достижимым.
const HORIZONTAL_SAFETY_MARGIN: float = 0.15


# ---------------------------------------------------------------------------
# Клетки и опоры
# ---------------------------------------------------------------------------

static func is_solid(room: RoomData, cell: Vector2i) -> bool:
	if not room.in_bounds(cell):
		return false
	var entry: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, cell)
	if entry == null:
		return false
	return Registry.is_solid_tile(str(entry.id))


static func is_one_way(room: RoomData, cell: Vector2i) -> bool:
	if not room.in_bounds(cell):
		return false
	var entry: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, cell)
	if entry == null:
		return false
	return Registry.is_one_way(str(entry.id))


static func is_support(room: RoomData, cell: Vector2i) -> bool:
	if not room.in_bounds(cell):
		return false
	return is_solid(room, cell) or is_one_way(room, cell)


static func can_stand(room: RoomData, cell: Vector2i) -> bool:
	## Стоячая клетка: сама клетка не твёрдая, опора ровно под ней.
	if not room.in_bounds(cell):
		return false
	if is_solid(room, cell):
		return false
	return is_support(room, cell + Vector2i(0, 1))


# ---------------------------------------------------------------------------
# Дальность прыжка
# ---------------------------------------------------------------------------

static func max_rise_cells() -> int:
	return int(floor(GameConfig.JUMP_HEIGHT_CELLS))


static func max_jump_distance_cells() -> int:
	return int(floor(GameConfig.JUMP_DIST_CELLS))


static func max_horizontal_cells(rise_cells: int) -> int:
	## Сколько клеток по горизонтали можно пролететь, поднявшись на rise_cells.
	## Для подъёма время полёта меньше, чем при прыжке на ровной площадке.
	if rise_cells <= 0:
		return max_jump_distance_cells()
	var rise_px: float = float(rise_cells) * float(GameConfig.CELL_SIZE)
	if rise_px > GameConfig.JUMP_HEIGHT_PX:
		return 0
	var discriminant: float = GameConfig.JUMP_VELOCITY * GameConfig.JUMP_VELOCITY - 2.0 * GameConfig.GRAVITY * rise_px
	if discriminant < 0.0:
		return 0
	# Время спуска до высоты rise_px: (v + sqrt(v² - 2gh)) / g.
	var flight_time: float = (GameConfig.JUMP_VELOCITY + sqrt(discriminant)) / GameConfig.GRAVITY
	var cells: float = GameConfig.MOVE_SPEED * flight_time / float(GameConfig.CELL_SIZE) - HORIZONTAL_SAFETY_MARGIN
	return int(floor(cells))


# ---------------------------------------------------------------------------
# Стартовая клетка и поиск
# ---------------------------------------------------------------------------

static func find_start_cell(room: RoomData) -> Variant:
	## player_spawn → ближайшая стоячая клетка → запасная клетка → любая стоячая.
	var marker_cell: Variant = room.get_spawn_cell()
	if marker_cell != null:
		for radius in range(0, 4):
			for dy in range(-radius, radius + 1):
				for dx in range(-radius, radius + 1):
					if maxi(absi(dx), absi(dy)) != radius:
						continue
					var candidate: Vector2i = marker_cell + Vector2i(dx, dy)
					if can_stand(room, candidate):
						return candidate
	var fallback: Vector2i = room.find_fallback_spawn_cell()
	if can_stand(room, fallback):
		return fallback
	for y in range(room.height - 2, -1, -1):
		for x in range(room.width):
			var cell: Vector2i = Vector2i(x, y)
			if can_stand(room, cell):
				return cell
	return null


static func _arc_clear(room: RoomData, from_cell: Vector2i, to_cell: Vector2i) -> bool:
	## Свободна ли вершина дуги прыжка. Консервативно: проверяем клетки
	## на высоте вершины (или на высоте старта при падении вниз).
	var dx: int = to_cell.x - from_cell.x
	var dy: int = to_cell.y - from_cell.y
	if dx == 0:
		# Вертикальный прыжок вверх возможен только на одностороннюю
		# платформу, стоящую в клетке старта (сквозь неё прыгаем снизу).
		return dy == -1 and is_one_way(room, from_cell)
	var step: int = 1 if dx > 0 else -1
	var horizontal: int = dx * step
	var rise: int = -dy
	var crest_row: int = from_cell.y - rise if rise > 0 else from_cell.y
	for offset in range(1, horizontal + 1):
		var cell: Vector2i = Vector2i(from_cell.x + step * offset, crest_row)
		if is_solid(room, cell):
			return false
	return true


static func _neighbors(room: RoomData, cell: Vector2i) -> Array:
	var result: Array = []
	var max_dx: int = max_jump_distance_cells()
	var max_rise: int = max_rise_cells()
	# Шаг в соседнюю стоячую клетку.
	for step in [-1, 1]:
		var walk_target: Vector2i = cell + Vector2i(step, 0)
		if can_stand(room, walk_target) and _arc_clear(room, cell, walk_target):
			result.append(walk_target)
	# Прыжки через разрыв и падения вниз.
	for dx in range(-max_dx, max_dx + 1):
		if dx == 0:
			continue
		var horizontal: int = absi(dx)
		for dy in range(-max_rise, FALL_SEARCH_DEPTH + 1):
			if dy == 0 and horizontal == 1:
				continue  # это обычный шаг, уже добавлен
			if dy < 0 and horizontal > max_horizontal_cells(-dy):
				continue
			var target: Vector2i = cell + Vector2i(dx, dy)
			if not can_stand(room, target):
				continue
			if not _arc_clear(room, cell, target):
				continue
			if not result.has(target):
				result.append(target)
	# Вертикальный прыжок вверх на одну одностороннюю платформу.
	var above: Vector2i = cell + Vector2i(0, -1)
	if can_stand(room, above) and _arc_clear(room, cell, above):
		if not result.has(above):
			result.append(above)
	return result


static func flood(room: RoomData, start_cell: Vector2i) -> Dictionary:
	## Множество достижимых стоячих клеток: {Vector2i: true}.
	var visited: Dictionary = {}
	if not can_stand(room, start_cell):
		return visited
	visited[start_cell] = true
	var queue: Array = [start_cell]
	var head: int = 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		for next_cell in _neighbors(room, current):
			if not visited.has(next_cell):
				visited[next_cell] = true
				queue.append(next_cell)
	return visited


static func _has_reachable_near(room: RoomData, visited: Dictionary, cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nearby: Vector2i = cell + Vector2i(dx, dy)
			if visited.has(nearby) and can_stand(room, nearby):
				return true
	return false


# ---------------------------------------------------------------------------
# Проверка комнаты
# ---------------------------------------------------------------------------

static func count_standable(room: RoomData) -> int:
	var total: int = 0
	for y in range(room.height):
		for x in range(room.width):
			if can_stand(room, Vector2i(x, y)):
				total += 1
	return total


static func validate_room(room: RoomData) -> Dictionary:
	## Возвращает {"ok", "errors", "warnings", "reachable", "reachable_count",
	## "standable_count"}. Ошибки — недостижимые коннекторы или портал выхода.
	var errors: Array = []
	var warnings: Array = []
	var standable_count: int = count_standable(room)
	var start_cell: Variant = find_start_cell(room)
	if start_cell == null:
		errors.append("Нет стоячей клетки для старта.")
		return {
			"ok": false,
			"errors": errors,
			"warnings": warnings,
			"reachable": {},
			"reachable_count": 0,
			"standable_count": standable_count,
		}
	var spawn_marker: Variant = room.get_spawn_cell()
	if spawn_marker == null:
		warnings.append("Нет маркера player_spawn: старт взят из запасной клетки.")
	elif not can_stand(room, spawn_marker):
		warnings.append("player_spawn стоит не на опоре: старт перенесён на ближайшую стоячую клетку.")
	var visited: Dictionary = flood(room, start_cell)
	for connector in room.get_connectors():
		var side: String = str(connector.get("side", ""))
		var connector_cell: Vector2i = connector.get("cell", Vector2i.ZERO)
		if not _has_reachable_near(room, visited, connector_cell):
			errors.append("Коннектор «%s» в клетке (%d, %d) недостижим от старта." % [side, connector_cell.x, connector_cell.y])
	for exit_cell in room.get_exit_cells():
		var portal_cell: Vector2i = exit_cell
		if not _has_reachable_near(room, visited, portal_cell):
			errors.append("Портал выхода в клетке (%d, %d) недостижим от старта." % [portal_cell.x, portal_cell.y])
	return {
		"ok": errors.is_empty(),
		"errors": errors,
		"warnings": warnings,
		"reachable": visited,
		"reachable_count": visited.size(),
		"standable_count": standable_count,
	}
