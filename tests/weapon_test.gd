extends SceneTree
## Проверки оружия, урона, стрел, лута и совместимости JSON.
## Запуск: godot --headless --path . --script tests/weapon_test.gd

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run_all")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: %s" % message)


func _make_room() -> RoomData:
	var room: RoomData = RoomData.new(20, 10, "combat")
	room.name = "weapon_test"
	for x in range(20):
		room.set_entry(GameConfig.LAYER_TERRAIN, Vector2i(x, 9), {"id": "stone", "props": {}})
	room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(2, 8), {"id": "player_spawn", "props": {}})
	return room


func _make_run(options: Dictionary = {}) -> RunScreen:
	var run: RunScreen = RunScreen.new()
	root.add_child(run)
	var payload: Dictionary = {"room": _make_room(), "options": options}
	run.setup(payload)
	await physics_frame
	await physics_frame
	await physics_frame
	return run


func _clear_run(run: RunScreen) -> void:
	if run != null and is_instance_valid(run):
		run.queue_free()
	await process_frame


func _spawn_enemy(run: RunScreen, x: float, hp: int = 5) -> EnemyWalker:
	var enemy: EnemyWalker = EnemyWalker.new()
	enemy.apply_props({"speed": 0, "hp": hp, "direction": "right", "range": 1, "drop_chance": 0.0, "drop_kind": "none"})
	enemy.position = Vector2(x, 410.0)
	run._runtime.add_child(enemy)
	enemy.bind_context(run)
	return enemy


func _wait_frames(count: int) -> void:
	for i in range(count):
		await physics_frame


func _run_all() -> void:
	App.register_input_actions()
	await process_frame
	await _test_sword_single_hit()
	await _test_spear_pierce()
	await _test_arrow_wall()
	await _test_cooldown_blocks()
	await _test_unarmed_cannot_attack()
	await _test_weapon_swap_drop()
	_test_save_load_and_legacy_json()
	await _test_deterministic_loot()
	print("WEAPON CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)


func _place_player(run: RunScreen) -> void:
	run._player.position = Vector2(120.0, 410.0)
	run._player.velocity = Vector2.ZERO
	run._player.facing = 1
	await physics_frame
	await physics_frame


func _test_sword_single_hit() -> void:
	var run: RunScreen = await _make_run({"start_weapon": "none"})
	await _place_player(run)
	var enemy: EnemyWalker = _spawn_enemy(run, 168.0, 5)
	await physics_frame
	run._player.equip_weapon(WeaponDefs.make_weapon("sword", "common"))
	var damage: int = int(run._player.get_weapon().get("damage", 0))
	run._player.request_attack()
	await _wait_frames(40)
	_check(enemy.hp == 5 - damage or (not is_instance_valid(enemy) and enemy.hp <= 0), "sword hits enemy exactly once (hp %d)" % (enemy.hp if is_instance_valid(enemy) else -1))
	_check(run._player.get_attack_phase() == Player.AttackPhase.IDLE, "sword attack returns to IDLE")
	await _clear_run(run)


func _test_spear_pierce() -> void:
	var run: RunScreen = await _make_run({"start_weapon": "none"})
	await _place_player(run)
	var enemy_a: EnemyWalker = _spawn_enemy(run, 166.0, 5)
	var enemy_b: EnemyWalker = _spawn_enemy(run, 214.0, 5)
	await physics_frame
	run._player.equip_weapon(WeaponDefs.make_weapon("spear", "common"))
	var damage: int = int(run._player.get_weapon().get("damage", 0))
	run._player.request_attack()
	await _wait_frames(55)
	_check(enemy_a.hp == 5 - damage, "spear hits first enemy (hp %d)" % enemy_a.hp)
	_check(enemy_b.hp == 5 - damage, "spear pierces second enemy in line (hp %d)" % enemy_b.hp)
	await _clear_run(run)


func _test_arrow_wall() -> void:
	var run: RunScreen = await _make_run({"start_weapon": "none"})
	await _place_player(run)
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = GameConfig.PhysicsLayer.WORLD
	wall.collision_mask = 0
	wall.position = Vector2(300.0, 360.0)
	var wall_shape: CollisionShape2D = CollisionShape2D.new()
	var wall_rect: RectangleShape2D = RectangleShape2D.new()
	wall_rect.size = Vector2(24.0, 220.0)
	wall_shape.shape = wall_rect
	wall.add_child(wall_shape)
	run._runtime.add_child(wall)
	await physics_frame
	run._player.equip_weapon(WeaponDefs.make_weapon("bow", "common"))
	run._player.request_attack()
	await _wait_frames(70)
	_check(run._active_arrows.is_empty(), "arrow disappears at wall")
	_check(run._arrow_pool.free_count() >= 1, "arrow returns to ObjectPool")
	await _clear_run(run)


func _test_cooldown_blocks() -> void:
	var run: RunScreen = await _make_run({"start_weapon": "none"})
	await _place_player(run)
	run._player.equip_weapon(WeaponDefs.resolve({"weapon_type": "sword", "cooldown": 1.0}))
	run._player.request_attack()
	await _wait_frames(32)
	_check(run._player.get_attack_phase() == Player.AttackPhase.IDLE, "attack finished before cooldown test")
	_check(run._player.get_attack_cooldown_ratio() > 0.2, "cooldown is still active")
	run._player.request_attack()
	await _wait_frames(3)
	_check(run._player.get_attack_phase() == Player.AttackPhase.IDLE, "attack does not start during cooldown")
	await _wait_frames(45)
	run._player.request_attack()
	await _wait_frames(3)
	_check(run._player.get_attack_phase() != Player.AttackPhase.IDLE, "attack starts after cooldown")
	await _clear_run(run)


func _test_unarmed_cannot_attack() -> void:
	var run: RunScreen = await _make_run({"start_weapon": "none"})
	await _place_player(run)
	run._player.equip_weapon({})
	run._player.request_attack()
	await _wait_frames(5)
	_check(run._player.get_attack_phase() == Player.AttackPhase.IDLE, "unarmed player cannot attack")
	await _clear_run(run)


func _test_weapon_swap_drop() -> void:
	var run: RunScreen = await _make_run({"start_weapon": "none"})
	await _place_player(run)
	run._player.equip_weapon(WeaponDefs.make_weapon("sword", "common"))
	var pickup_node: Node = run._runtime.spawn_weapon_pickup(WeaponDefs.make_weapon("spear", "rare"), run._player.position, 0.0, false)
	_check(pickup_node is GearPickup, "weapon pickup spawns as gear pickup")
	if pickup_node is GearPickup:
		var pickup: GearPickup = pickup_node
		var picked_item: Dictionary = pickup.get_gear()
		var picked_id: int = int(picked_item.get("id", -1))
		var accepted: bool = run.try_pickup_gear(pickup, pickup.position)
		pickup.queue_free()
		await process_frame
		await physics_frame
		_check(accepted, "picked weapon goes to bag")
		_check(run._player.bag.count() == 1, "bag has one picked weapon")
		var equipped: Dictionary = run._player.get_weapon()
		_check(str(equipped.get("type", "")) == "sword", "melee slot stays occupied")
		var picked: Dictionary = run._player.bag.get_item(picked_id)
		_check(str(picked.get("subtype", "")) == "spear", "picked spear is in the bag")
		# Надевание из сумки в занятый слот обменивает предметы: старый меч идёт в сумку.
		if not picked.is_empty():
			_check(run._player.equipment.equip(picked_id, "melee"), "equip from bag swaps melee slot")
			_check(str(run._player.get_weapon().get("type", "")) == "spear", "player equips new weapon")
			var old_in_bag: bool = false
			for item in run._player.bag.items():
				if item is Dictionary and str((item as Dictionary).get("subtype", "")) == "sword":
					old_in_bag = true
			_check(old_in_bag, "old weapon returns to the bag")
	await _clear_run(run)


func _test_save_load_and_legacy_json() -> void:
	var room: RoomData = _make_room()
	var props: Dictionary = {
		"weapon_type": "bow",
		"rarity": "epic",
		"damage": 4.0,
		"cooldown": 0.5,
		"reach": 80.0,
		"knockback": 100.0,
		"arrow_speed": 700.0,
		"max_arrows": 5,
	}
	var set_ok: bool = room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(3, 8), {"id": "weapon_pickup", "props": props})
	_check(set_ok, "weapon_pickup entry is accepted")
	var json_text: String = JSON.stringify(room.to_dict())
	var parsed: Variant = JSON.parse_string(json_text)
	var loaded: Dictionary = RoomData.from_dict(parsed, "test")
	_check(bool(loaded.get("ok", false)), "room with weapon_pickup loads")
	var loaded_room: RoomData = loaded.get("room", null)
	if loaded_room != null:
		var entry: Variant = loaded_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(3, 8))
		_check(entry is Dictionary and str(entry.id) == "weapon_pickup", "weapon_pickup entry survives round-trip")
		if entry is Dictionary:
			var saved_props: Dictionary = entry.get("props", {})
			_check(str(saved_props.get("weapon_type", "")) == "bow", "weapon_type saved")
			_check(str(saved_props.get("rarity", "")) == "epic", "rarity saved")
			_check(is_equal_approx(float(saved_props.get("damage", 0.0)), 4.0), "damage saved")
			_check(is_equal_approx(float(saved_props.get("cooldown", 0.0)), 0.5), "cooldown saved")
			_check(is_equal_approx(float(saved_props.get("reach", 0.0)), 80.0), "reach saved")
			_check(is_equal_approx(float(saved_props.get("knockback", 0.0)), 100.0), "knockback saved")
			_check(is_equal_approx(float(saved_props.get("arrow_speed", 0.0)), 700.0), "arrow_speed saved")
			_check(int(saved_props.get("max_arrows", 0)) == 5, "max_arrows saved")
	var legacy: Dictionary = {
		"version": 1,
		"meta": {"id": "old", "name": "Old", "room_type": "combat", "size": [8, 8], "connectors": [], "spawn": null},
		"layers": {
			"back": {},
			"terrain": {"0,7": {"id": "stone", "props": {}}},
			"objects": {
				"1,6": {"id": "chest", "props": {"loot_type": "heal", "amount": 2}},
				"2,6": {"id": "walker", "props": {}},
			},
		},
	}
	var legacy_result: Dictionary = RoomData.from_dict(legacy, "legacy")
	_check(bool(legacy_result.get("ok", false)), "old room JSON without new props loads")
	var legacy_room: RoomData = legacy_result.get("room", null)
	if legacy_room != null:
		var chest: Variant = legacy_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(1, 6))
		_check(chest is Dictionary, "legacy chest survives")
		if chest is Dictionary:
			var chest_props: Dictionary = chest.get("props", {})
			_check(str(chest_props.get("loot_type", "")) == "heart", "legacy chest heal migrates to heart")
			_check(chest_props.has("weapon_pool"), "legacy chest gets default weapon_pool")
		var walker: Variant = legacy_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(2, 6))
		if walker is Dictionary:
			var walker_props: Dictionary = walker.get("props", {})
			_check(is_equal_approx(float(walker_props.get("drop_chance", -1.0)), 0.0), "legacy walker gets drop_chance 0")
			_check(str(walker_props.get("drop_kind", "")) == "none", "legacy walker gets drop_kind none")


func _test_deterministic_loot() -> void:
	var first: Array = []
	var second: Array = []
	for run_index in range(2):
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 424242
		var sequence: Array = []
		for i in range(12):
			var weapon: Dictionary = WeaponDefs.roll(rng, ["sword", "spear", "bow"])
			sequence.append("%s:%s" % [str(weapon.get("type", "")), str(weapon.get("rarity", ""))])
		if run_index == 0:
			first = sequence
		else:
			second = sequence
	_check(first == second, "same seed gives the same loot sequence")
	var run_a: RunScreen = await _make_run({"start_weapon": "none", "seed": 777})
	var roll_a: Array = []
	for i in range(6):
		var w: Dictionary = run_a.roll_weapon(["sword", "spear", "bow"])
		roll_a.append("%s:%s" % [str(w.get("type", "")), str(w.get("rarity", ""))])
	await _clear_run(run_a)
	var run_b: RunScreen = await _make_run({"start_weapon": "none", "seed": 777})
	var roll_b: Array = []
	for i in range(6):
		var w2: Dictionary = run_b.roll_weapon(["sword", "spear", "bow"])
		roll_b.append("%s:%s" % [str(w2.get("type", "")), str(w2.get("rarity", ""))])
	await _clear_run(run_b)
	_check(roll_a == roll_b, "RunScreen loot RNG is deterministic by run seed")
