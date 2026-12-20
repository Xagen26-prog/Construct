extends SceneTree
## Проверки экипировки, сумки, характеристик, быстрых слотов, лута и совместимости.
## Запуск: godot --headless --path . --script tests/gear_test.gd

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
	room.name = "gear_test"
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
		await process_frame


func _wait_frames(count: int) -> void:
	for i in range(count):
		await physics_frame


func _press_action(action: String) -> void:
	Input.action_press(action)
	await physics_frame
	Input.action_release(action)
	await physics_frame


func _run_all() -> void:
	App.register_input_actions()
	await process_frame
	await _test_pickup_and_full_bag()
	await _test_auto_equip_and_rings()
	await _test_unequip_requires_space()
	await _test_stats_and_artifact()
	await _test_block_in_take_damage()
	await _test_weapon_keys_and_quick_slots()
	await _test_deferred_switch()
	await _test_cooldown_persists_on_switch()
	await _test_same_seed_loot()
	_test_gear_save_load_and_old_json()
	await _test_restart_and_transition()
	print("GEAR CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)


func _test_pickup_and_full_bag() -> void:
	var run: RunScreen = await _make_run({"starting_gear": {}, "auto_equip": false, "bag_capacity": 1})
	var player: Player = run._player
	player.position = Vector2(120.0, 410.0)
	await physics_frame
	var first: Dictionary = GearDefs.make_item("helmet", "common")
	var pickup_one: Node = run._runtime.spawn_gear_pickup(first, Vector2(150.0, 410.0), 0.0, false)
	_check(pickup_one is GearPickup, "gear pickup spawns")
	var accepted_one: bool = run.try_pickup_gear(pickup_one, Vector2(150.0, 410.0))
	_check(accepted_one, "pickup accepted when bag has space")
	_check(player.bag.count() == 1, "picked item goes to bag")
	if pickup_one != null:
		pickup_one.queue_free()
	await process_frame
	var second: Dictionary = GearDefs.make_item("boots", "rare")
	var pickup_two: Node = run._runtime.spawn_gear_pickup(second, Vector2(160.0, 410.0), 0.0, false)
	_check(pickup_two is GearPickup, "second gear pickup spawns")
	var accepted_two: bool = run.try_pickup_gear(pickup_two, Vector2(160.0, 410.0))
	_check(not accepted_two, "full bag rejects pickup")
	_check(player.bag.count() == 1, "bag stays unchanged when full")
	_check(pickup_two != null and is_instance_valid(pickup_two) and not pickup_two.is_queued_for_deletion(), "rejected item stays on the floor")
	if pickup_two != null:
		_check(str(pickup_two.get_gear().get("name", "")) == "Сапоги", "rejected item is not taken")
	# Освобождаем место — тот же предмет снова можно подобрать.
	var first_id: int = int(player.bag.items()[0].get("id", -1))
	player.bag.remove(first_id)
	var accepted_again: bool = run.try_pickup_gear(pickup_two, Vector2(160.0, 410.0))
	_check(accepted_again and player.bag.count() == 1, "pickup works after bag has space")
	if pickup_two != null:
		pickup_two.queue_free()
	await process_frame
	await _clear_run(run)


func _test_auto_equip_and_rings() -> void:
	var run: RunScreen = await _make_run({"starting_gear": {}, "auto_equip": true, "bag_capacity": 16})
	var player: Player = run._player
	var sword: Dictionary = GearDefs.make_item("melee", "common", "sword")
	var pickup_sword: Node = run._runtime.spawn_gear_pickup(sword, Vector2(150.0, 410.0), 0.0, false)
	run.try_pickup_gear(pickup_sword, Vector2(150.0, 410.0))
	if pickup_sword != null:
		pickup_sword.queue_free()
	await process_frame
	_check(str(player.equipment.get_slot("melee").get("subtype", "")) == "sword", "auto-equip puts picked melee weapon into empty slot")
	_check(player.bag.count() == 0, "auto-equipped item passes through bag and leaves it")
	_check(player.get_active_slot() == "melee", "auto-equipped melee becomes active")
	# Второе оружие в занятый слот не автоэкипируется, а остаётся в сумке.
	var spear: Dictionary = GearDefs.make_item("melee", "rare", "spear")
	var pickup_spear: Node = run._runtime.spawn_gear_pickup(spear, Vector2(150.0, 410.0), 0.0, false)
	run.try_pickup_gear(pickup_spear, Vector2(150.0, 410.0))
	if pickup_spear != null:
		pickup_spear.queue_free()
	await process_frame
	_check(player.bag.count() == 1, "occupied slot does not auto-equip second weapon")
	var spear_id: int = int(player.bag.items()[0].get("id", -1))
	_check(player.equipment.equip(spear_id), "equip from bag swaps melee slot")
	_check(str(player.equipment.get_slot("melee").get("subtype", "")) == "spear", "new weapon is equipped")
	var sword_returned: bool = false
	for item in player.bag.items():
		if item is Dictionary and str((item as Dictionary).get("subtype", "")) == "sword":
			sword_returned = true
	_check(sword_returned, "old weapon returns to freed bag slot")
	_check(player.bag.count() == 1, "swap keeps bag size")
	# Кольца: первые два занимают ring1 и ring2, третье предлагает замену.
	player.bag.clear()
	var ring_a: Dictionary = GearDefs.make_item("ring", "common")
	var ring_b: Dictionary = GearDefs.make_item("ring", "rare")
	var ring_c: Dictionary = GearDefs.make_item("ring", "epic")
	player.bag.add(ring_a)
	player.bag.add(ring_b)
	player.bag.add(ring_c)
	_check(player.equipment.equip(int(ring_a.id), "ring1"), "first ring equips to ring1")
	_check(player.equipment.equip(int(ring_b.id), "ring2"), "second ring equips to ring2")
	# Третье кольцо без явного слота не надевается (интерфейс предлагает выбор).
	_check(not player.equipment.equip(int(ring_c.id)), "third ring cannot equip without replacement choice")
	_check(not player.equipment.get_slot("ring1").is_empty() and not player.equipment.get_slot("ring2").is_empty(), "both ring slots stay occupied")
	_check(player.equipment.equip(int(ring_c.id), "ring2"), "third ring equips into chosen ring slot")
	_check(int(player.equipment.get_slot("ring2").get("id", -1)) == int(ring_c.id), "chosen ring slot is replaced")
	var old_ring_b_in_bag: bool = player.bag.has_item(int(ring_b.id))
	_check(old_ring_b_in_bag, "replaced ring returns to bag")
	# Автоэкипировка кольца в первый свободный слот.
	player.equipment.unequip("ring2")
	var ring_d: Dictionary = GearDefs.make_item("ring", "common")
	player.bag.add(ring_d)
	var free_ring_slot: String = player.equipment.free_slot_for(ring_d)
	_check(free_ring_slot == "ring2", "free ring slot picks first empty ring slot")
	await _clear_run(run)


func _test_unequip_requires_space() -> void:
	var run: RunScreen = await _make_run({"starting_gear": {}, "auto_equip": false, "bag_capacity": 2})
	var player: Player = run._player
	var helmet: Dictionary = GearDefs.make_item("helmet", "common")
	player.bag.add(helmet)
	_check(player.equipment.equip(int(helmet.id), "helmet"), "helmet equips")
	_check(player.bag.count() == 0, "bag empty after equip")
	var filler_a: Dictionary = GearDefs.make_item("boots", "common")
	var filler_b: Dictionary = GearDefs.make_item("gloves", "common")
	player.bag.add(filler_a)
	player.bag.add(filler_b)
	_check(player.bag.is_full(), "bag is full")
	_check(not player.equipment.unequip("helmet"), "unequip fails when bag is full")
	_check(not player.equipment.get_slot("helmet").is_empty(), "item stays equipped after failed unequip")
	player.bag.remove(int(filler_a.id))
	_check(player.equipment.unequip("helmet"), "unequip succeeds when bag has space")
	_check(player.bag.has_item(int(helmet.id)), "unequipped item moves to bag")
	await _clear_run(run)


func _test_stats_and_artifact() -> void:
	var run: RunScreen = await _make_run({"starting_gear": {}, "auto_equip": false, "bag_capacity": 16})
	var player: Player = run._player
	var base: Dictionary = PlayerStats.base_stats()
	var stats: Dictionary = player.get_stats()
	_check(int(stats.get("max_hp", 0)) == int(base.get("max_hp", 0)) and int(stats.get("max_hp", 0)) == GameConfig.PLAYER_MAX_HP, "base max HP equals GameConfig")
	_check(is_equal_approx(float(stats.get("walk_speed", 0.0)), GameConfig.MOVE_SPEED), "base walk speed equals GameConfig")
	_check(is_equal_approx(player.jump_height, float(stats.get("jump_height", 0.0))) and absf(player.jump_height - GameConfig.JUMP_HEIGHT_PX) < 1.0, "base jump height equals current no-gear behaviour near GameConfig")
	_check(is_equal_approx(float(stats.get("damage_pct", -1.0)), 0.0), "base damage bonus is zero")
	_check(is_equal_approx(float(stats.get("block_chance", -1.0)), 0.0), "base block chance is zero")
	_check(is_equal_approx(player.walk_speed, GameConfig.MOVE_SPEED), "player walk speed equals base without gear")
	# Шлем увеличивает max_hp и текущее hp; снятие возвращает базу.
	var helmet: Dictionary = GearDefs.make_item("helmet", "common")
	player.bag.add(helmet)
	var hp_before: int = player.hp
	_check(player.equipment.equip(int(helmet.id), "helmet"), "helmet equips for stats")
	_check(player.max_hp == GameConfig.PLAYER_MAX_HP + 1, "helmet raises max HP")
	_check(player.hp == hp_before + 1, "current HP grows with max HP")
	# Сапоги меняют скорость ходьбы и прыжок.
	var boots: Dictionary = GearDefs.make_item("boots", "common")
	player.bag.add(boots)
	_check(player.equipment.equip(int(boots.id), "boots"), "boots equip for stats")
	_check(player.walk_speed > GameConfig.MOVE_SPEED, "boots raise walk speed")
	_check(player.jump_height > GameConfig.JUMP_HEIGHT_PX, "boots raise jump height")
	player.equipment.unequip("boots")
	_check(is_equal_approx(player.walk_speed, GameConfig.MOVE_SPEED), "removing boots restores base walk speed")
	player.equipment.unequip("helmet")
	_check(player.max_hp == GameConfig.PLAYER_MAX_HP and player.hp <= player.max_hp, "removing helmet restores max HP and clamps current HP")
	# Артефакт double_jump включает способность и выключает её при снятии.
	player.configure({"double_jump": false, "dash": false})
	_check(not player.double_jump_enabled, "double jump disabled by base settings")
	var artifact: Dictionary = GearDefs.make_item("artifact", "common", "", {"effect": "double_jump"})
	player.bag.add(artifact)
	_check(player.equipment.equip(int(artifact.id), "artifact"), "artifact equips")
	_check(player.double_jump_enabled, "double_jump artifact enables double jump")
	_check(bool(player.get_stats().get("double_jump_effect", false)), "stats report double_jump effect")
	_check(player.equipment.unequip("artifact"), "artifact unequips")
	_check(not player.double_jump_enabled, "removing double_jump artifact disables double jump")
	await _clear_run(run)


func _test_block_in_take_damage() -> void:
	var run: RunScreen = await _make_run({"starting_gear": {}, "auto_equip": false, "bag_capacity": 16})
	var player: Player = run._player
	# block_chance ограничен 0..0.6.
	var capped: Dictionary = GearDefs.resolve_props({"slot_type": "helmet", "block_chance": 0.95})
	_check(is_equal_approx(float(capped.stats.get("block_chance", 0.0)), 0.6), "block_chance is capped at 0.6")
	var helmet: Dictionary = GearDefs.create_item({"slot_type": "helmet", "block_chance": 0.6})
	player.bag.add(helmet)
	_check(player.equipment.equip(int(helmet.id), "helmet"), "block helmet equips")
	_check(is_equal_approx(float(player.get_stats().get("block_chance", 0.0)), 0.6), "block chance applied to player stats")
	var blocked: bool = false
	var block_kept_hp: bool = false
	var block_no_iframes: bool = false
	for attempt in range(60):
		player._iframes_left = 0.0
		player.hp = player.max_hp
		var applied: bool = player.take_damage(1, Vector2.ZERO, false)
		if not applied:
			blocked = true
			block_kept_hp = player.hp == player.max_hp
			block_no_iframes = is_equal_approx(player._iframes_left, 0.0)
			break
	_check(blocked, "block_chance can block a hit in take_damage")
	_check(block_kept_hp, "blocked hit deals no damage")
	_check(block_no_iframes, "blocked hit grants no i-frames")
	await _clear_run(run)


func _test_weapon_keys_and_quick_slots() -> void:
	var run: RunScreen = await _make_run({"starting_gear": {"melee": "sword", "ranged": "bow"}, "auto_equip": true})
	var player: Player = run._player
	player.position = Vector2(120.0, 410.0)
	await physics_frame
	_check(player.get_active_slot() == "melee" and str(player.get_weapon().get("type", "")) == "sword", "start loadout equips and activates melee weapon")
	await _press_action("weapon_slot_2")
	_check(player.get_active_slot() == "ranged" and str(player.get_weapon().get("type", "")) == "bow", "key 2 activates ranged weapon")
	await _wait_frames(12)
	await _press_action("weapon_slot_1")
	_check(player.get_active_slot() == "melee" and str(player.get_weapon().get("type", "")) == "sword", "key 1 activates melee weapon")
	# Готовим запасной лук в сумке, опустошаем дальний слот.
	var spare_bow: Dictionary = GearDefs.make_item("ranged", "rare", "bow")
	player.bag.add(spare_bow)
	player.equipment.drop_slot("ranged")
	await _wait_frames(12)
	await _press_action("weapon_slot_2")
	_check(player.get_active_slot() == "melee", "key 2 is ignored when ranged slot is empty")
	# Быстрый слот 3 назначаем вручную и нажимаем клавишу 3.
	_check(player.assign_quick_slot(int(spare_bow.id), 3), "quick slot 3 assigned to bow")
	await _wait_frames(12)
	await _press_action("weapon_slot_3")
	_check(int(player.equipment.get_slot("ranged").get("id", -1)) == int(spare_bow.id), "key 3 equips weapon from bag into ranged slot")
	_check(player.get_active_slot() == "ranged" and str(player.get_weapon().get("type", "")) == "bow", "quick slot weapon becomes active")
	# Один предмет не может занимать два быстрых слота.
	player.bag.add(GearDefs.make_item("melee", "common", "spear"))
	var spear_in_bag: Dictionary = player.bag.items()[0]
	_check(player.assign_quick_slot(int(spear_in_bag.id), 4), "quick slot 4 assigned")
	_check(player.assign_quick_slot(int(spear_in_bag.id), 5), "quick slot 5 reassigns same item")
	_check(not player.quick_slots.has(4) and int(player.quick_slots.get(5, -1)) == int(spear_in_bag.id), "one item occupies only one quick slot")
	# Экранная кнопка смены оружия.
	await _wait_frames(12)
	await _press_action("switch_weapon")
	_check(player.get_active_slot() == "melee", "switch_weapon action toggles active weapon")
	await _clear_run(run)


func _test_deferred_switch() -> void:
	var run: RunScreen = await _make_run({"starting_gear": {"melee": "sword", "ranged": "bow"}})
	var player: Player = run._player
	player.position = Vector2(120.0, 410.0)
	await physics_frame
	player.facing = 1
	# Минимальный интервал смены 0.15 с.
	_check(player.request_active_slot("ranged") and player.get_active_slot() == "ranged", "switch to ranged works")
	var immediate: bool = player.request_active_slot("melee")
	_check(not immediate and player.get_active_slot() == "ranged", "switch within 0.15 s is blocked")
	await _wait_frames(12)
	_check(player.request_active_slot("melee") and player.get_active_slot() == "melee", "switch works after 0.15 s")
	await _wait_frames(12)
	# Смена во время атаки (WINDUP/ACTIVE) откладывается до конца RECOVERY.
	player.request_attack()
	await _wait_frames(2)
	_check(player.get_attack_phase() == Player.AttackPhase.WINDUP, "attack is in WINDUP")
	var requested: bool = player.request_active_slot("ranged")
	_check(requested, "switch request is accepted during attack")
	_check(player.equipment.active_weapon_slot == "melee", "switch is deferred while attack is active")
	_check(str(player.get_weapon().get("type", "")) == "sword", "weapon stays melee during attack")
	await _wait_frames(45)
	_check(player.get_attack_phase() == Player.AttackPhase.IDLE, "attack finished")
	_check(player.equipment.active_weapon_slot == "ranged" and str(player.get_weapon().get("type", "")) == "bow", "deferred switch applies after RECOVERY")
	await _clear_run(run)


func _test_cooldown_persists_on_switch() -> void:
	var run: RunScreen = await _make_run({"starting_gear": {}})
	var player: Player = run._player
	player.position = Vector2(120.0, 410.0)
	await physics_frame
	var slow_sword: Dictionary = GearDefs.make_item("melee", "common", "sword", {"cooldown": 2.0})
	var bow: Dictionary = GearDefs.make_item("ranged", "common", "bow")
	player.equipment.force_equip_item(slow_sword, "melee")
	player.equipment.force_equip_item(bow, "ranged")
	player.equipment.force_active_slot("melee")
	player._refresh_active_weapon()
	player.request_attack()
	await _wait_frames(3)
	var melee_item: Dictionary = player.equipment.get_slot("melee")
	var cooldown_start: float = float(melee_item.get("cooldown_left", 0.0))
	_check(cooldown_start > 1.5, "attack start stores cooldown on weapon item")
	player.request_active_slot("ranged")
	await _wait_frames(45)
	_check(player.get_active_slot() == "ranged", "weapon switched to ranged after attack")
	var cooldown_after_switch: float = float(player.equipment.get_slot("melee").get("cooldown_left", 0.0))
	_check(cooldown_after_switch > 0.0 and cooldown_after_switch < cooldown_start, "cooldown of holstered weapon keeps running and is not reset")
	await _wait_frames(12)
	_check(player.request_active_slot("melee"), "switch back to melee")
	_check(player.get_attack_cooldown_ratio() > 0.0, "melee cooldown is still active after returning")
	player.request_attack()
	await _wait_frames(3)
	_check(player.get_attack_phase() == Player.AttackPhase.IDLE, "cooldown still blocks attack after switching back")
	await _clear_run(run)


func _test_same_seed_loot() -> void:
	var run_a: RunScreen = await _make_run({"seed": 777})
	var run_b: RunScreen = await _make_run({"seed": 777})
	var seq_a: Array = []
	var seq_b: Array = []
	for i in range(12):
		var a: Dictionary = run_a.roll_gear(GearDefs.default_pool())
		seq_a.append("%s:%s:%s" % [str(a.get("slot_type", "")), str(a.get("rarity", "")), str(a.get("subtype", ""))])
		var b: Dictionary = run_b.roll_gear(GearDefs.default_pool())
		seq_b.append("%s:%s:%s" % [str(b.get("slot_type", "")), str(b.get("rarity", "")), str(b.get("subtype", ""))])
	_check(seq_a == seq_b, "same seed gives the same gear loot sequence")
	var drops_a: Array = run_a._runtime.drop_loot("gear", 1, Vector2(220.0, 300.0), ["ring"])
	var drops_b: Array = run_b._runtime.drop_loot("gear", 1, Vector2(220.0, 300.0), ["ring"])
	_check(drops_a.size() == 1 and drops_b.size() == 1, "chest gear loot drops one item")
	if drops_a.size() == 1 and drops_b.size() == 1:
		var item_a: Dictionary = (drops_a[0] as GearPickup).get_gear()
		var item_b: Dictionary = (drops_b[0] as GearPickup).get_gear()
		_check(str(item_a.get("slot_type", "")) == "ring" and str(item_b.get("slot_type", "")) == "ring", "gear pool limits dropped slot")
		_check(str(item_a.get("rarity", "")) == str(item_b.get("rarity", "")) and str(item_a.get("name", "")) == str(item_b.get("name", "")), "same seed gives the same chest drop")
	# Пул ограничивает слот и в прямом вызове.
	var only_helmet: Dictionary = run_a.roll_gear(["helmet"])
	_check(str(only_helmet.get("slot_type", "")) == "helmet", "roll_gear respects gear pool")
	# Прямой GearDefs.roll тоже детерминирован.
	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 424242
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 424242
	var direct_a: Array = []
	var direct_b: Array = []
	for i in range(8):
		var ga: Dictionary = GearDefs.roll(rng_a, GearDefs.default_pool())
		var gb: Dictionary = GearDefs.roll(rng_b, GearDefs.default_pool())
		direct_a.append("%s:%s" % [str(ga.get("slot_type", "")), str(ga.get("rarity", ""))])
		direct_b.append("%s:%s" % [str(gb.get("slot_type", "")), str(gb.get("rarity", ""))])
	_check(direct_a == direct_b, "GearDefs.roll is deterministic for equal seeds")
	await _clear_run(run_a)
	await _clear_run(run_b)


func _test_gear_save_load_and_old_json() -> void:
	var room: RoomData = _make_room()
	var props: Dictionary = {
		"slot_type": "artifact", "rarity": "epic", "name": "Талисман", "effect": "coin_magnet",
		"damage_pct": 12.0, "attack_speed_pct": 7.0, "max_hp": 3, "block_chance": 0.2,
		"move_speed_pct": 5.0, "jump_pct": 4.0, "crit_chance": 0.15, "knockback_resist": 0.25,
	}
	_check(room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(3, 8), {"id": "gear_pickup", "props": props}), "gear_pickup entry accepted")
	var bow_props: Dictionary = {"slot_type": "ranged", "subtype": "bow", "rarity": "rare", "arrow_speed": 700.0, "max_arrows": 5}
	_check(room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(4, 8), {"id": "gear_pickup", "props": bow_props}), "bow gear_pickup entry accepted")
	_check(room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(5, 8), {"id": "chest", "props": {"loot_type": "gear", "gear_pool": ["ring", "helmet"], "amount": 2}}), "chest gear_props accepted")
	_check(room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(6, 8), {"id": "shop_altar", "props": {"loot_type": "gear", "gear_pool": ["melee"]}}), "altar gear_props accepted")
	_check(room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(7, 8), {"id": "walker", "props": {"drop_chance": 0.5, "drop_kind": "gear", "gear_pool": ["ranged"]}}), "walker gear_props accepted")
	var json_text: String = JSON.stringify(room.to_dict())
	var parsed: Variant = JSON.parse_string(json_text)
	var loaded: Dictionary = RoomData.from_dict(parsed, "gear_test")
	_check(bool(loaded.get("ok", false)), "room with gear props loads")
	var loaded_room: RoomData = loaded.get("room", null)
	if loaded_room != null:
		var artifact_entry: Variant = loaded_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(3, 8))
		_check(artifact_entry is Dictionary and str(artifact_entry.id) == "gear_pickup", "gear_pickup entry survives round-trip")
		if artifact_entry is Dictionary:
			var saved: Dictionary = artifact_entry.get("props", {})
			_check(str(saved.get("slot_type", "")) == "artifact", "slot_type saved")
			_check(str(saved.get("rarity", "")) == "epic", "rarity saved")
			_check(str(saved.get("name", "")) == "Талисман", "name saved")
			_check(str(saved.get("effect", "")) == "coin_magnet", "artifact effect saved")
			_check(is_equal_approx(float(saved.get("damage_pct", 0.0)), 12.0), "damage_pct saved")
			_check(is_equal_approx(float(saved.get("attack_speed_pct", 0.0)), 7.0), "attack_speed_pct saved")
			_check(int(saved.get("max_hp", 0)) == 3, "max_hp saved")
			_check(is_equal_approx(float(saved.get("block_chance", 0.0)), 0.2), "block_chance saved")
			_check(is_equal_approx(float(saved.get("move_speed_pct", 0.0)), 5.0), "move_speed_pct saved")
			_check(is_equal_approx(float(saved.get("jump_pct", 0.0)), 4.0), "jump_pct saved")
			_check(is_equal_approx(float(saved.get("crit_chance", 0.0)), 0.15), "crit_chance saved")
			_check(is_equal_approx(float(saved.get("knockback_resist", 0.0)), 0.25), "knockback_resist saved")
		var bow_entry: Variant = loaded_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(4, 8))
		if bow_entry is Dictionary:
			var bow_saved: Dictionary = bow_entry.get("props", {})
			_check(str(bow_saved.get("subtype", "")) == "bow", "bow subtype saved")
			_check(is_equal_approx(float(bow_saved.get("arrow_speed", 0.0)), 700.0), "bow arrow_speed saved")
			_check(int(bow_saved.get("max_arrows", 0)) == 5, "bow max_arrows saved")
		var chest_entry: Variant = loaded_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(5, 8))
		if chest_entry is Dictionary:
			var chest_props: Dictionary = chest_entry.get("props", {})
			_check(str(chest_props.get("loot_type", "")) == "gear", "chest loot_type gear saved")
			_check(chest_props.get("gear_pool", []) == ["ring", "helmet"], "chest gear_pool saved")
		var walker_entry: Variant = loaded_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(7, 8))
		if walker_entry is Dictionary:
			var walker_props: Dictionary = walker_entry.get("props", {})
			_check(str(walker_props.get("drop_kind", "")) == "gear", "walker drop_kind gear saved")
			_check(walker_props.get("gear_pool", []) == ["ranged"], "walker gear_pool saved")
	# Старый JSON без новых полей и со старыми значениями открывается.
	var legacy: Dictionary = {
		"version": 1,
		"meta": {"id": "old_gear", "name": "Old Gear", "room_type": "combat", "size": [8, 8], "connectors": [], "spawn": null},
		"layers": {
			"back": {},
			"terrain": {"0,7": {"id": "stone", "props": {}}},
			"objects": {
				"1,6": {"id": "chest", "props": {"loot_type": "weapon", "amount": 2}},
				"2,6": {"id": "shop_altar", "props": {"loot_type": "weapon", "price": 4}},
				"3,6": {"id": "walker", "props": {"drop_chance": 0.4, "drop_kind": "weapon"}},
				"4,6": {"id": "gear_pickup", "props": {"slot_type": "helmet"}},
			},
		},
	}
	var legacy_result: Dictionary = RoomData.from_dict(legacy, "legacy_gear")
	_check(bool(legacy_result.get("ok", false)), "old room JSON without gear params loads")
	var legacy_room: RoomData = legacy_result.get("room", null)
	if legacy_room != null:
		var legacy_chest: Variant = legacy_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(1, 6))
		if legacy_chest is Dictionary:
			var cp: Dictionary = legacy_chest.get("props", {})
			_check(str(cp.get("loot_type", "")) == "gear", "legacy chest weapon migrates to gear")
			_check((cp.get("gear_pool", []) as Array).size() == GearDefs.SLOT_TYPES.size(), "legacy chest gets default gear_pool")
		var legacy_altar: Variant = legacy_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(2, 6))
		if legacy_altar is Dictionary:
			var ap: Dictionary = legacy_altar.get("props", {})
			_check(str(ap.get("loot_type", "")) == "gear", "legacy altar weapon migrates to gear")
		var legacy_walker: Variant = legacy_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(3, 6))
		if legacy_walker is Dictionary:
			var wp: Dictionary = legacy_walker.get("props", {})
			_check(is_equal_approx(float(wp.get("drop_chance", 0.0)), 0.4), "legacy walker drop_chance survives")
			_check(str(wp.get("drop_kind", "")) == "gear", "legacy walker weapon migrates to gear")
			_check(not (wp.get("gear_pool", []) as Array).is_empty(), "legacy walker gets default gear_pool")
		var legacy_gear: Variant = legacy_room.get_entry(GameConfig.LAYER_OBJECTS, Vector2i(4, 6))
		if legacy_gear is Dictionary:
			var gp: Dictionary = legacy_gear.get("props", {})
			_check(str(gp.get("slot_type", "")) == "helmet", "gear_pickup with minimal props loads")
			_check(int(gp.get("max_hp", -1)) == 0 and is_equal_approx(float(gp.get("block_chance", -1.0)), 0.0), "gear_pickup missing stats get defaults")
			var resolved: Dictionary = GearDefs.resolve_props(gp)
			_check(str(resolved.get("name", "")) == "Шлем", "gear_pickup empty name uses default")
			_check(int(resolved.get("stats", {}).get("max_hp", 0)) == 1, "gear_pickup empty max_hp uses GearDefs default")
	# Невалидные значения отклоняются с отчётом.
	var invalid: Dictionary = Registry.sanitize_props("chest", {"gear_pool": ["ring", "bogus"], "loot_type": "bogus"})
	var invalid_warnings: Array = invalid.get("warnings", [])
	_check(not invalid_warnings.is_empty(), "invalid gear_pool and loot_type produce warnings")
	var invalid_props: Dictionary = invalid.get("props", {})
	_check(invalid_props.get("gear_pool", []) == ["ring"], "invalid gear_pool entries are dropped")
	_check(str(invalid_props.get("loot_type", "")) == "coin", "invalid loot_type falls back to default")


func _test_restart_and_transition() -> void:
	var run: RunScreen = await _make_run({"starting_gear": {"melee": "sword"}, "auto_equip": true, "bag_capacity": 4, "seed": 42})
	var player: Player = run._player
	player.position = Vector2(120.0, 410.0)
	await physics_frame
	_check(str(player.equipment.get_slot("melee").get("subtype", "")) == "sword", "start gear melee sword applied")
	_check(player.bag.capacity() == 4, "bag capacity from run options applied")
	var helmet: Dictionary = GearDefs.make_item("helmet", "rare")
	player.bag.add(helmet)
	var bow: Dictionary = GearDefs.make_item("ranged", "common", "bow")
	player.bag.add(bow)
	player.assign_quick_slot(int(bow.id), 3)
	# Переход в другую комнату (reset_for_room) сохраняет сумку и экипировку.
	player.reset_for_room(Vector2(180.0, 410.0), 0.0)
	await _wait_frames(2)
	_check(player.equipment.get_slot("melee").is_empty() == false, "equipment persists across room transition")
	_check(player.bag.has_item(int(helmet.id)) and player.bag.has_item(int(bow.id)), "bag persists across room transition")
	_check(int(player.quick_slots.get(3, -1)) == int(bow.id), "quick slots persist across room transition")
	# Рестарт забега очищает сумку и экипировку и снова применяет стартовую экипировку.
	run._restart_same_seed()
	await _wait_frames(4)
	_check(player.bag.count() == 0, "restart clears bag")
	_check(player.quick_slots.is_empty(), "restart clears quick slots")
	_check(player.equipment.get_slot("ranged").is_empty() and player.equipment.get_slot("helmet").is_empty(), "restart clears non-start equipment")
	_check(str(player.equipment.get_slot("melee").get("subtype", "")) == "sword", "restart reapplies only start gear")
	await _clear_run(run)
	# Без стартовой экипировки рестарт оставляет все слоты пустыми.
	var run2: RunScreen = await _make_run({"starting_gear": {}, "seed": 42})
	var player2: Player = run2._player
	var bag_sword: Dictionary = GearDefs.make_item("melee", "common", "sword")
	player2.bag.add(bag_sword)
	player2.equipment.equip(int(bag_sword.id), "melee")
	player2.bag.add(GearDefs.make_item("helmet", "common"))
	run2._restart_same_seed()
	await _wait_frames(4)
	_check(player2.bag.count() == 0 and player2.equipment.get_slot("melee").is_empty(), "restart with no start gear leaves bag and equipment empty")
	await _clear_run(run2)
