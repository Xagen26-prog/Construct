class_name RoomRuntime
extends Node2D
## Runtime-комната: строит статические коллизии, сущности из реестра,
## зоны дверей и выдаёт лут. Локальные координаты — пиксели комнаты.
## Родитель (RunScreen) задаёт position/scale этого узла под размер экрана.
##
## ctx (RunScreen) должен иметь методы:
##   try_transition(side: String), on_pickup(...), on_enemy_killed(...) и др.

const ONE_WAY_TOP_OFFSET: float = 8.0
const ONE_WAY_THICKNESS: float = 12.0
const MAX_WEAPON_PICKUPS: int = 8
const MAX_GEAR_PICKUPS: int = 8

const LOOT_OFFSETS: Array = [
	Vector2(0.0, -30.0), Vector2(-32.0, -12.0), Vector2(32.0, -12.0),
	Vector2(-12.0, -54.0), Vector2(12.0, -54.0), Vector2(-50.0, -30.0),
	Vector2(50.0, -30.0), Vector2(-28.0, -62.0), Vector2(28.0, -62.0),
	Vector2(0.0, -78.0),
]

var _room: RoomData = null
var _ctx: Node = null
var _transitions_enabled: bool = true
var _fallback_loot_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func get_room() -> RoomData:
	return _room


func build(room: RoomData, ctx: Node, enable_transitions: bool = true) -> void:
	clear()
	_room = room
	_ctx = ctx
	_transitions_enabled = enable_transitions
	if _room == null:
		return
	_build_static(_room)
	_build_floor(_room)
	_build_ground_tile_collisions(_room)
	_build_terrain_polygons(_room)
	_fallback_loot_rng.seed = 1357911
	_build_entities(_room)
	if _transitions_enabled:
		_build_connector_areas(_room)
	_build_side_walls(_room)


func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_room = null


# ---------------------------------------------------------------------------
# Статические коллизии: горизонтальные сегменты (кэш статики)
# ---------------------------------------------------------------------------

func _build_static(room: RoomData) -> void:
	var body: StaticBody2D = StaticBody2D.new()
	body.name = "Static"
	body.collision_layer = GameConfig.PhysicsLayer.WORLD
	body.collision_mask = 0
	add_child(body)

	var cell_size: float = float(GameConfig.CELL_SIZE)
	# Разреженный обход: только занятые клетки terrain, сгруппированные по строкам.
	var rows: Dictionary = {}
	var terrain_map: Dictionary = room.layers.get(GameConfig.LAYER_TERRAIN, {})
	for cell in terrain_map.keys():
		var c: Vector2i = cell
		if not rows.has(c.y):
			rows[c.y] = []
		rows[c.y].append(c.x)
	for y in rows.keys():
		var xs: Array = rows[y]
		xs.sort()
		# Твёрдые плитки: серии подряд идущих клеток → один прямоугольник.
		var i: int = 0
		while i < xs.size():
			var x: int = int(xs[i])
			var entry: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, Vector2i(x, int(y)))
			if entry == null or not Registry.is_solid_tile(str(entry.id)):
				i += 1
				continue
			var start_x: int = x
			var end_i: int = i
			while end_i + 1 < xs.size() and int(xs[end_i + 1]) == int(xs[end_i]) + 1:
				var next_entry: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, Vector2i(int(xs[end_i + 1]), int(y)))
				if next_entry == null or not Registry.is_solid_tile(str(next_entry.id)):
					break
				end_i += 1
			var end_x: int = int(xs[end_i])
			_add_rect_shape(body, Vector2((float(start_x) + float(end_x - start_x) * 0.5 + 0.5) * cell_size, (float(y) + 0.5) * cell_size), Vector2(float(end_x - start_x + 1) * cell_size, cell_size), false)
			i = end_i + 1
		# Односторонние платформы.
		i = 0
		while i < xs.size():
			var x: int = int(xs[i])
			var entry: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, Vector2i(x, int(y)))
			if entry == null or not Registry.is_one_way(str(entry.id)):
				i += 1
				continue
			var start_x: int = x
			var end_i: int = i
			while end_i + 1 < xs.size() and int(xs[end_i + 1]) == int(xs[end_i]) + 1:
				var next_entry: Variant = room.get_entry(GameConfig.LAYER_TERRAIN, Vector2i(int(xs[end_i + 1]), int(y)))
				if next_entry == null or not Registry.is_one_way(str(next_entry.id)):
					break
				end_i += 1
			var end_x: int = int(xs[end_i])
			var count: int = end_x - start_x + 1
			var center: Vector2 = Vector2((float(start_x) + float(count) * 0.5) * cell_size, float(y) * cell_size + ONE_WAY_TOP_OFFSET + ONE_WAY_THICKNESS * 0.5)
			_add_rect_shape(body, center, Vector2(float(count) * cell_size, ONE_WAY_THICKNESS), true)
			i = end_i + 1


func _build_floor(room: RoomData) -> void:
	## Пол: жадное слияние соседних клеток в прямоугольники (greedy meshing),
	## чтобы персонаж не спотыкался на стыках. Настилы — отдельный StaticBody2D.
	var floor: FloorLayer = room.floor_layer
	if floor == null:
		return
	var tile: float = float(floor.tile_size)
	var visited: Dictionary = {}
	var solid_body: StaticBody2D = null
	for y in range(floor.grid_height):
		for x in range(floor.grid_width):
			var start: Vector2i = Vector2i(x, y)
			if visited.has(start) or not floor.is_solid(start):
				continue
			if solid_body == null:
				solid_body = StaticBody2D.new()
				solid_body.name = "FloorStatic"
				solid_body.collision_layer = GameConfig.PhysicsLayer.WORLD
				solid_body.collision_mask = 0
				add_child(solid_body)
			# Ширина: подряд идущие твёрдые клетки вправо.
			var width_cells: int = 1
			while x + width_cells < floor.grid_width and floor.is_solid(Vector2i(x + width_cells, y)) and not visited.has(Vector2i(x + width_cells, y)):
				width_cells += 1
			# Высота: пока вся полоса такой же ширины твёрдая и свободна.
			var height_cells: int = 1
			var can_expand: bool = true
			while can_expand and y + height_cells < floor.grid_height:
				for dx in range(width_cells):
					var probe: Vector2i = Vector2i(x + dx, y + height_cells)
					if not floor.is_solid(probe) or visited.has(probe):
						can_expand = false
						break
				if can_expand:
					height_cells += 1
			for dy in range(height_cells):
				for dx in range(width_cells):
					visited[Vector2i(x + dx, y + dy)] = true
			var center: Vector2 = Vector2((float(x) + float(width_cells) * 0.5) * tile, (float(y) + float(height_cells) * 0.5) * tile)
			_add_rect_shape(solid_body, center, Vector2(float(width_cells) * tile, float(height_cells) * tile), false)
	if not floor.one_way_platforms.is_empty():
		var one_way_body: StaticBody2D = StaticBody2D.new()
		one_way_body.name = "FloorOneWay"
		one_way_body.collision_layer = GameConfig.PhysicsLayer.WORLD
		one_way_body.collision_mask = 0
		add_child(one_way_body)
		for raw in floor.one_way_platforms:
			if not (raw is Dictionary):
				continue
			var px: int = int(raw.get("x", 0))
			var py: int = int(raw.get("y", 0))
			var length: int = maxi(1, int(raw.get("length_cells", 1)))
			var center: Vector2 = Vector2((float(px) + float(length) * 0.5) * tile, float(py) * tile + ONE_WAY_THICKNESS * 0.5)
			_add_rect_shape(one_way_body, center, Vector2(float(length) * tile, ONE_WAY_THICKNESS), true)
	if not floor.pieces.is_empty():
		var pieces_body: StaticBody2D = StaticBody2D.new()
		pieces_body.name = "FloorPieces"
		pieces_body.collision_layer = GameConfig.PhysicsLayer.WORLD
		pieces_body.collision_mask = 0
		add_child(pieces_body)
		for raw_piece in floor.pieces:
			if not (raw_piece is Dictionary):
				continue
			var piece: Dictionary = raw_piece
			var w: float = maxf(float(piece.get("w", 1.0)), 0.05) * tile
			var h: float = maxf(float(piece.get("h", 1.0)), 0.05) * tile
			var center: Vector2 = Vector2((float(piece.get("x", 0.0)) + float(piece.get("w", 1.0)) * 0.5) * tile, (float(piece.get("y", 0.0)) + float(piece.get("h", 1.0)) * 0.5) * tile)
			_add_rect_shape(pieces_body, center, Vector2(w, h), false, deg_to_rad(float(piece.get("angle", 0.0))))


func _build_ground_tile_collisions(room: RoomData) -> void:
	## Физ. слой кисти тайлов: клетки покрытия с props.tile_solid становятся твёрдыми.
	## Подряд идущие клетки строки сливаются в один прямоугольник.
	var back: Dictionary = room.layers.get(GameConfig.LAYER_BACK, {})
	var rows: Dictionary = {}
	for cell in back.keys():
		var entry: Variant = back[cell]
		if not (entry is Dictionary) or str((entry as Dictionary).get("id", "")) != "map_ground":
			continue
		var props: Dictionary = (entry as Dictionary).get("props", {})
		if not bool(props.get("tile_solid", false)):
			continue
		var c: Vector2i = cell
		if not rows.has(c.y):
			rows[c.y] = []
		(rows[c.y] as Array).append(c.x)
	if rows.is_empty():
		return
	var body: StaticBody2D = StaticBody2D.new()
	body.name = "GroundTiles"
	body.collision_layer = GameConfig.PhysicsLayer.WORLD
	body.collision_mask = 0
	add_child(body)
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var ys: Array = rows.keys()
	ys.sort()
	for y in ys:
		var xs: Array = rows[y]
		xs.sort()
		var i: int = 0
		while i < xs.size():
			var start_x: int = int(xs[i])
			var end_i: int = i
			while end_i + 1 < xs.size() and int(xs[end_i + 1]) == int(xs[end_i]) + 1:
				end_i += 1
			var count: int = int(xs[end_i]) - start_x + 1
			var center: Vector2 = Vector2((float(start_x) + float(count) * 0.5) * cell_size, (float(y) + 0.5) * cell_size)
			_add_rect_shape(body, center, Vector2(float(count) * cell_size, cell_size), false)
			i = end_i + 1


func _add_rect_shape(body: StaticBody2D, center: Vector2, size: Vector2, one_way: bool, angle: float = 0.0) -> void:
	var shape_node: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = size
	shape_node.shape = rectangle
	shape_node.position = center
	shape_node.rotation = angle
	if one_way:
		shape_node.one_way_collision = true
		shape_node.one_way_collision_margin = 4.0
	body.add_child(shape_node)


# ---------------------------------------------------------------------------
# Сущности из реестра
# ---------------------------------------------------------------------------

func _build_terrain_polygons(room: RoomData) -> void:
	if room == null or room.terrain_polygons.is_empty():
		return
	for poly in room.terrain_polygons:
		if not (poly is Dictionary):
			continue
		if not bool(poly.get("collision_enabled", true)):
			continue
		var pts: PackedVector2Array = PackedVector2Array()
		for pt in poly.get("points", []):
			pts.append(Vector2(float(pt[0]), float(pt[1])))
		if pts.size() < 3:
			continue
		var body: StaticBody2D = StaticBody2D.new()
		body.name = "TerrainPoly"
		body.collision_layer = GameConfig.PhysicsLayer.WORLD
		body.collision_mask = 0
		add_child(body)
		var shape_node: CollisionPolygon2D = CollisionPolygon2D.new()
		shape_node.polygon = pts
		if bool(poly.get("is_one_way", false)):
			shape_node.one_way_collision = true
			shape_node.one_way_collision_margin = 4.0
		body.add_child(shape_node)


func _build_entities(room: RoomData) -> void:
	for layer_name in [GameConfig.LAYER_BACK, GameConfig.LAYER_OBJECTS]:
		for row in room.get_ordered_entries(layer_name):
			var cell: Vector2i = row.cell
			var entry: Dictionary = row.entry
			var item_id: String = str(entry.get("id", ""))
			if item_id == "map_ground":
				continue  # покрытие карты — только рисунок фона (RoomRenderer.draw_map_ground)
			if Registry.is_marker(item_id):
				continue  # маркеры использует RunScreen / зоны дверей, не сцены
			var props: Dictionary = entry.get("props", {})
			if item_id == "walker":
				props = _walker_runtime_props(entry)
			elif item_id == "creature":
				props = _creature_runtime_props(entry)
			var node: Node = _instantiate_item(item_id, props, GameConfig.cell_to_center(cell))
			if node != null:
				if item_id == "creature" and node is Creature:
					var hitbox_h: float = (node as Creature)._get_size().y
					var cell_center: Vector2 = GameConfig.cell_to_center(cell)
					(node as Node2D).position.y = cell_center.y + float(GameConfig.CELL_SIZE) / 2.0 - hitbox_h / 2.0
				add_child(node)
				if node.has_method("bind_context"):
					node.bind_context(_ctx)


func _creature_runtime_props(entry: Dictionary) -> Dictionary:
	var props: Dictionary = entry.get("props", {})
	var creature_id: String = str(props.get("creature_id", "walker"))
	if creature_id == "":
		creature_id = "walker"
	return {
		"creature_id": creature_id,
		"facing": str(props.get("facing", "auto")),
		"hp_mult": clampf(float(props.get("hp_mult", 1.0)), 0.1, 10.0),
		"damage_mult": clampf(float(props.get("damage_mult", 1.0)), 0.1, 10.0),
		"patrol_cells_override": int(props.get("patrol_cells_override", -1)),
		"activate": str(props.get("activate", "always")),
		"must_kill": bool(props.get("must_kill", false)),
		"elite": str(props.get("elite", "none")),
	}


func _walker_runtime_props(entry: Dictionary) -> Dictionary:
	## Разворачивает пресет и оверрайды экземпляра в свойства EnemyWalker.
	var resolved: Dictionary = EnemyPresets.resolve_entry(entry)
	var physics: Dictionary = resolved.get("physics", {})
	var combat: Dictionary = resolved.get("combat", {})
	var visual: Dictionary = resolved.get("visual", {})
	var instance: Dictionary = resolved.get("instance", {})
	var preset_loot: Dictionary = resolved.get("loot", {})
	var entry_props: Dictionary = entry.get("props", {})
	var drop_chance_value: float = float(preset_loot.get("drop_chance", 0.0))
	var drop_kind_value: String = str(preset_loot.get("drop_kind", "none"))
	var weapon_pool_value: Variant = preset_loot.get("weapon_pool", WeaponDefs.default_weapon_pool())
	var gear_pool_value: Variant = preset_loot.get("gear_pool", GearDefs.default_pool())
	# Значения экземпляра в инспекторе важнее секции loot пресета, если они заданы.
	var entry_chance: float = float(entry_props.get("drop_chance", 0.0))
	var entry_kind: String = str(entry_props.get("drop_kind", "none"))
	if entry_chance > 0.0 or entry_kind != "none":
		drop_chance_value = entry_chance
		drop_kind_value = entry_kind
		weapon_pool_value = entry_props.get("weapon_pool", WeaponDefs.default_weapon_pool())
		gear_pool_value = entry_props.get("gear_pool", gear_pool_value)
	return {
		"speed": int(round(clampf(float(physics.get("move_speed", 70.0)), 30.0, 220.0))),
		"hp": int(clampf(float(combat.get("max_hp", 3)), 1.0, 10.0)),
		"damage": int(clampf(float(combat.get("damage", 1)), 1.0, 4.0)),
		"direction": str(instance.get("facing", "left")),
		"range": 2,
		"sprite_path": str(resolved.get("sprite_path", "")),
		"scale_multiplier": float(visual.get("scale_multiplier", 1.0)),
		"palette_override": str(visual.get("palette_override", "")),
		"drop_chance": clampf(drop_chance_value, 0.0, 1.0),
		"drop_kind": drop_kind_value,
		"weapon_pool": WeaponDefs.normalize_pool(weapon_pool_value),
		"gear_pool": GearDefs.normalize_pool(gear_pool_value),
	}


func _instantiate_item(item_id: String, props: Dictionary, world_pos: Vector2) -> Node:
	var scene_path: String = Registry.scene_path(item_id)
	if scene_path == "" or not ResourceLoader.exists(scene_path):
		push_warning("RoomRuntime: сцена детали «%s» не найдена: %s" % [item_id, scene_path])
		return null
	var packed: Resource = load(scene_path)
	if not (packed is PackedScene):
		push_warning("RoomRuntime: ресурс «%s» не является сценой." % scene_path)
		return null
	var node: Node = (packed as PackedScene).instantiate()
	if node == null:
		return null
	if not (node is Node2D):
		push_warning("RoomRuntime: корень сцены «%s» должен быть Node2D." % scene_path)
		node.free()
		return null
	var node_2d: Node2D = node
	node_2d.position = world_pos
	if node.has_method("set_item_id"):
		node.set_item_id(item_id)
	if node.has_method("apply_props"):
		node.apply_props(props)
	return node


# ---------------------------------------------------------------------------
# Двери и границы
# ---------------------------------------------------------------------------

func _build_connector_areas(room: RoomData) -> void:
	var cell_size: float = float(GameConfig.CELL_SIZE)
	for connector in room.get_connectors():
		var side: String = str(connector.get("side", ""))
		var cell: Vector2i = connector.get("cell", Vector2i.ZERO)
		if not GameConfig.is_valid_connector_side(side):
			continue
		var area: Area2D = Area2D.new()
		area.name = "Door_%s_%d_%d" % [side, cell.x, cell.y]
		area.collision_layer = GameConfig.PhysicsLayer.ROOM_AREA
		area.collision_mask = GameConfig.PhysicsLayer.PLAYER
		area.monitoring = true
		area.monitorable = false
		var shape_node: CollisionShape2D = CollisionShape2D.new()
		var rectangle: RectangleShape2D = RectangleShape2D.new()
		if side == "left" or side == "right":
			# Проём высотой 2 клетки: клетка маркера и клетка над ней.
			rectangle.size = Vector2(cell_size, cell_size * 2.0)
			shape_node.position = Vector2((float(cell.x) + 0.5) * cell_size, float(cell.y) * cell_size)
		else:
			rectangle.size = Vector2(cell_size * 2.0, cell_size)
			shape_node.position = Vector2(float(cell.x) * cell_size, (float(cell.y) + 0.5) * cell_size)
		shape_node.shape = rectangle
		area.add_child(shape_node)
		add_child(area)
		area.body_entered.connect(_on_door_body_entered.bind(side))


func _on_door_body_entered(body: Node, side: String) -> void:
	if not _transitions_enabled or not (body is Player):
		return
	if _ctx != null and _ctx.has_method("try_transition"):
		_ctx.try_transition(side)


func _build_side_walls(room: RoomData) -> void:
	## Невидимые границы: игрок не выходит за комнату. Вид сбоку — левая, правая стены
	## и потолок (низ открыт для ям); карта сверху — все четыре стороны.
	var side_body: StaticBody2D = StaticBody2D.new()
	side_body.name = "SideWalls"
	side_body.collision_layer = GameConfig.PhysicsLayer.WORLD
	side_body.collision_mask = 0
	add_child(side_body)
	var cell: float = float(GameConfig.CELL_SIZE)
	var world_w: float = float(room.width) * cell
	var world_h: float = float(room.height) * cell
	var thick: float = 24.0
	var is_map: bool = room.view_mode == "map"
	var extra: float = 600.0
	_add_rect_shape(side_body, Vector2(-thick * 0.5, world_h * 0.5), Vector2(thick, world_h + extra * 2.0), false)
	_add_rect_shape(side_body, Vector2(world_w + thick * 0.5, world_h * 0.5), Vector2(thick, world_h + extra * 2.0), false)
	_add_rect_shape(side_body, Vector2(world_w * 0.5, -thick * 0.5), Vector2(world_w + thick * 2.0, thick), false)
	if is_map:
		_add_rect_shape(side_body, Vector2(world_w * 0.5, world_h + thick * 0.5), Vector2(world_w + thick * 2.0, thick), false)


# ---------------------------------------------------------------------------
# Лут из сундуков
# ---------------------------------------------------------------------------

func spawn_pickup_at(kind: String, pickup_pos: Vector2, overrides: Dictionary = {}) -> Node:
	if kind != "coin" and kind != "heart" and kind != "relic":
		return null
	var entry: Dictionary = Registry.make_entry(kind, overrides)
	if entry.is_empty():
		return null
	var node: Node = _instantiate_item(kind, entry.get("props", {}), pickup_pos)
	if node == null:
		return null
	add_child(node)
	if node.has_method("bind_context"):
		node.bind_context(_ctx)
	return node


func count_gear_pickups() -> int:
	var count: int = 0
	for child in get_children():
		if child is GearPickup and not child.is_queued_for_deletion() and not bool(child.get("_taken")):
			count += 1
	return count


func count_weapon_pickups() -> int:
	return count_gear_pickups()


func spawn_gear_pickup(item: Dictionary, pickup_pos: Vector2, pickup_delay: float = 0.0, physics_drop: bool = false) -> Node:
	## Кладёт предмет экипировки на пол. Не более 8 предметов в комнате.
	if item.is_empty():
		return null
	if count_gear_pickups() >= MAX_GEAR_PICKUPS:
		return null
	var fastening_pos: Vector2 = pickup_pos
	if _room != null:
		var size: Vector2 = RoomRenderer.world_size(_room)
		fastening_pos.x = clampf(fastening_pos.x, 26.0, size.x - 26.0)
		fastening_pos.y = clampf(fastening_pos.y, 30.0, size.y - 26.0)
	var props: Dictionary = GearDefs.item_to_props(item)
	var entry: Dictionary = Registry.make_entry("gear_pickup", props)
	if entry.is_empty():
		return null
	var node: Node = _instantiate_item("gear_pickup", entry.get("props", {}), fastening_pos)
	if node == null:
		return null
	add_child(node)
	if node.has_method("bind_context"):
		node.bind_context(_ctx)
	if node is GearPickup:
		var gear_node: GearPickup = node
		gear_node.set_gear_item(item)
		gear_node.configure_drop(pickup_delay, physics_drop)
	return node


func spawn_weapon_pickup(weapon_data: Dictionary, pickup_pos: Vector2, pickup_delay: float = 0.0, physics_drop: bool = false) -> Node:
	## Совместимость: старое оружие превращается в предмет экипировки.
	if weapon_data.is_empty():
		return null
	var item: Dictionary = GearDefs.from_weapon_data(weapon_data)
	return spawn_gear_pickup(item, pickup_pos, pickup_delay, physics_drop)


func spawn_random_gear(pickup_pos: Vector2, gear_pool: Variant = [], pickup_delay: float = 0.0, physics_drop: bool = false) -> Node:
	var item: Dictionary = {}
	var pool: Array = GearDefs.normalize_pool(gear_pool)
	if _ctx != null and _ctx.has_method("roll_gear"):
		item = _ctx.roll_gear(pool)
	else:
		item = GearDefs.roll(_fallback_loot_rng, pool)
	return spawn_gear_pickup(item, pickup_pos, pickup_delay, physics_drop)


func spawn_random_weapon(pickup_pos: Vector2, weapon_pool: Variant = [], pickup_delay: float = 0.0, physics_drop: bool = false) -> Node:
	var data: Dictionary = {}
	if _ctx != null and _ctx.has_method("roll_weapon"):
		data = _ctx.roll_weapon(WeaponDefs.normalize_pool(weapon_pool))
	else:
		data = WeaponDefs.roll(_fallback_loot_rng, WeaponDefs.normalize_pool(weapon_pool))
	return spawn_weapon_pickup(data, pickup_pos, pickup_delay, physics_drop)


func magnet_coins(player_pos: Vector2, radius: float = 150.0) -> void:
	## Магнит монет: подтягивает монеты в радиусе к игроку.
	for child in get_children():
		if not (child is Pickup) or not (child is Node2D):
			continue
		var pickup: Pickup = child as Pickup
		if pickup.kind != "coin" or pickup._taken:
			continue
		var node_2d: Node2D = child as Node2D
		var distance: float = node_2d.position.distance_to(player_pos)
		if distance <= radius and distance > 6.0:
			node_2d.position = node_2d.position.move_toward(player_pos, 42.0)


func drop_loot(kind: String, amount: int, origin: Vector2, gear_pool: Variant = []) -> Array:
	## Сундук вызывает этот метод. Раскладка детерминирована, позиции
	## обрезаются по границам комнаты, чтобы лут не улетел за экран.
	var result: Array = []
	var safe_amount: int = clampi(amount, 1, 10)
	match kind:
		"heal", "heart":
			var hearts: int = mini(2, safe_amount)
			for index in range(hearts):
				_append_loot(result, spawn_pickup_at("heart", _loot_position(origin, index), {"heal": 1}))
			for index in range(safe_amount - hearts):
				_append_loot(result, spawn_pickup_at("coin", _loot_position(origin, index + hearts), {"value": 1}))
		"relic":
			_append_loot(result, spawn_pickup_at("relic", _loot_position(origin, 0)))
			for index in range(safe_amount - 1):
				_append_loot(result, spawn_pickup_at("coin", _loot_position(origin, index + 1), {"value": 1}))
		"gear", "weapon", "random":
			var chance: float = 1.0
			if _ctx != null and _ctx.has_method("get_chest_gear_chance"):
				chance = clampf(float(_ctx.get_chest_gear_chance()), 0.0, 1.0)
			elif _ctx != null and _ctx.has_method("get_chest_weapon_chance"):
				chance = clampf(float(_ctx.get_chest_weapon_chance()), 0.0, 1.0)
			var rolled: bool = true
			if chance < 1.0:
				if _ctx != null and _ctx.has_method("loot_chance_roll"):
					rolled = bool(_ctx.loot_chance_roll(chance))
				else:
					rolled = _fallback_loot_rng.randf() < chance
			if rolled:
				_append_loot(result, spawn_random_gear(_loot_position(origin, 0), gear_pool, 0.0, true))
			else:
				for index in range(safe_amount):
					_append_loot(result, spawn_pickup_at("coin", _loot_position(origin, index), {"value": 1}))
		_:
			for index in range(safe_amount):
				_append_loot(result, spawn_pickup_at("coin", _loot_position(origin, index), {"value": 1}))
	return result


func _loot_position(origin: Vector2, index: int) -> Vector2:
	var offset: Vector2 = LOOT_OFFSETS[index % LOOT_OFFSETS.size()]
	var point: Vector2 = origin + offset
	if _room != null:
		var size: Vector2 = RoomRenderer.world_size(_room)
		point.x = clampf(point.x, 26.0, size.x - 26.0)
		point.y = clampf(point.y, 30.0, size.y - 26.0)
	return point


func _append_loot(result: Array, node: Node) -> void:
	if node != null:
		result.append(node)
