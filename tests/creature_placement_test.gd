extends SceneTree
## Проверки размещения существ, босса и босс-бара.
## Запуск: godot --headless --path . --script res://tests/creature_placement_test.gd

var _checks: int = 0
var _failures: int = 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: %s" % message)

func _initialize() -> void:
	call_deferred("_run_all")

func _run_all() -> void:
	App.register_input_actions()
	await process_frame
	await _test_creature_visual_loads()
	await _test_sprite_bottom_matches_hitbox()
	await _test_summoned_mob_placement()
	await _test_boss_reward_position()
	await _test_boss_bar_hidden_before_intro()
	print("CREATURE PLACEMENT CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)

func _test_creature_visual_loads() -> void:
	var visual: CreatureVisual = CreatureVisual.new()
	_check(visual != null, "CreatureVisual loads")
	var c: Creature = Creature.new()
	c.apply_props({"creature_id": "walker"})
	get_root().add_child(c)
	await process_frame
	_check(c._visual != null, "creature has visual")
	c.queue_free()
	await process_frame

func _test_sprite_bottom_matches_hitbox() -> void:
	var configs: Array = [
		{"frame": [64, 64], "scale": 1.0, "size_mult": 1.0, "feet_row": 0, "size": [30, 44]},
		{"frame": [96, 96], "scale": 1.5, "size_mult": 2.0, "feet_row": 80, "size": [30, 44]},
		{"frame": [288, 288], "scale": 1.0, "size_mult": 3.0, "feet_row": 288, "size": [28, 60]},
	]
	for cfg in configs:
		var c: Creature = Creature.new()
		c.apply_props({"creature_id": "walker"})
		get_root().add_child(c)
		await process_frame
		c.def["visual"]["frame"] = cfg["frame"]
		c.def["visual"]["scale"] = cfg["scale"]
		c.def["visual"]["feet_row"] = cfg["feet_row"]
		c.def["stats"]["size"] = cfg["size"]
		c.def["stats"]["size_mult"] = cfg["size_mult"]
		c._visual._apply_from_def()
		await process_frame
		var body: AnimatedSprite2D = c._visual.body_sprite
		var frame_h: float = float(cfg["frame"][1])
		var eff: float = float(cfg["scale"]) * float(cfg["size_mult"])
		var feet_row: float = float(cfg["feet_row"])
		if feet_row <= 0.0:
			feet_row = frame_h
		var feet_point_y: float = body.position.y + (feet_row - frame_h * 0.5) * eff
		var hitbox_bottom: float = c._get_size().y * 0.5
		_check(is_equal_approx(feet_point_y, hitbox_bottom), "sprite feet line matches hitbox bottom")
		c.queue_free()
		await process_frame

func _test_summoned_mob_placement() -> void:
	var room: RoomData = RoomData.new(16, 10, "combat")
	room.floor_layer.set_base_floor_enabled(true)
	room.floor_layer.set_base_floor_y(8)
	room.set_entry("objects", Vector2i(8, 6), {"id": "creature", "props": {"creature_id": "boss"}})
	var runtime: RoomRuntime = RoomRuntime.new()
	get_root().add_child(runtime)
	var ctx := _Ctx.new()
	get_root().add_child(ctx)
	runtime.build(room, ctx, false)
	var boss: Creature = null
	for child in runtime.get_children():
		if child is Creature:
			boss = child
	if boss == null:
		_check(false, "boss exists for summon test")
		return
	for i in range(120):
		await physics_frame
		if boss.is_on_floor():
			break
	var spawn_x: float = boss.global_position.x
	boss._spawn_summon("walker", 0.0)
	await process_frame
	var summoned: Creature = null
	for child in runtime.get_children():
		if child is Creature and child != boss:
			summoned = child
	_check(summoned != null, "summoned mob created")
	if summoned != null:
		var walker_size: Vector2 = Vector2(30.0, 44.0)
		var loaded: Variant = CreatureLibrary.load_def("walker")
		if loaded != null and loaded.has_method("to_dict"):
			var dd: Dictionary = loaded.to_dict()
			var stats: Dictionary = dd.get("stats", {}) if dd.get("stats", {}) is Dictionary else {}
			var size_arr: Variant = stats.get("size", [30, 44])
			if size_arr is Array and size_arr.size() >= 2:
				walker_size = Vector2(float(size_arr[0]), float(size_arr[1])) * float(stats.get("size_mult", 1.0))
		_check(summoned._get_size().is_equal_approx(walker_size), "summoned mob has own hitbox")
		_check(summoned._home_pos.distance_to(Vector2(spawn_x, summoned._home_pos.y)) < 200.0, "summoned mob home_pos near spawn")
	runtime.queue_free()
	await process_frame

func _test_boss_reward_position() -> void:
	var room: RoomData = RoomData.new(16, 10, "combat")
	room.floor_layer.set_base_floor_enabled(true)
	room.floor_layer.set_base_floor_y(8)
	room.set_entry("objects", Vector2i(8, 6), {"id": "creature", "props": {"creature_id": "boss"}})
	var runtime: RoomRuntime = RoomRuntime.new()
	get_root().add_child(runtime)
	var ctx := _RewardCtx.new()
	get_root().add_child(ctx)
	runtime.build(room, ctx, false)
	var boss: Creature = null
	for child in runtime.get_children():
		if child is Creature:
			boss = child
	if boss == null:
		_check(false, "boss exists for reward test")
		return
	boss._hp = 1
	boss._intro_timer = 0.0
	boss._invulnerable = false
	boss._transition_timer = 0.0
	boss.take_damage(10, boss.global_position, "melee")
	await process_frame
	_check(ctx.last_drop_pos != Vector2.ZERO, "boss reward recorded")
	if ctx.last_drop_pos != Vector2.ZERO:
		var dist: float = ctx.last_drop_pos.distance_to(boss.position)
		_check(dist < 200.0, "boss reward closer than 200 px")
		var floor_y: float = float((8 + 1) * GameConfig.CELL_SIZE)
		_check(ctx.last_drop_pos.y < floor_y, "boss reward above floor")
	runtime.queue_free()
	await process_frame

func _test_boss_bar_hidden_before_intro() -> void:
	var rs: RunScreen = RunScreen.new()
	get_root().add_child(rs)
	await process_frame
	_check(rs._boss_bar != null and not rs._boss_bar.visible, "boss bar hidden before intro")
	var c: Creature = Creature.new()
	c.apply_props({"creature_id": "boss"})
	get_root().add_child(c)
	await process_frame
	_check(not c._intro_started, "boss intro not started initially")
	c.queue_free()
	rs.queue_free()
	await process_frame

class _Ctx extends Node:
	func start_boss_intro(b, d, n): pass
	func on_boss_killed(b): pass
	func on_enemy_killed(p): pass
	func fx_play(i, p): pass
	func fx_burst(p, c, n): pass
	func on_player_hit(a, s): pass
	func roll_enemy_loot(a, b, c, d, e = 0, f = false): pass

class _RewardCtx extends Node:
	var last_drop_pos: Vector2 = Vector2.ZERO
	func start_boss_intro(b, d, n): pass
	func on_boss_killed(b): pass
	func on_enemy_killed(p): pass
	func fx_play(i, p): pass
	func fx_burst(p, c, n): pass
	func on_player_hit(a, s): pass
	func roll_enemy_loot(chance, kind, pool, local_pos, amount = 1, boss_drop = false):
		last_drop_pos = local_pos