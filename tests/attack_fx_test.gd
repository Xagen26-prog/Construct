extends SceneTree
var _checks: int = 0
var _failures: int = 0
func _check(c: bool, m: String) -> void:
	_checks += 1
	if not c:
		_failures += 1
		print("FAIL: %s" % m)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	App.register_input_actions()
	await process_frame
	# Shape non-empty for all creature attacks.
	for cid in ["boss", "charger"]:
		var c: Creature = Creature.new()
		c.apply_props({"creature_id": cid})
		get_root().add_child(c)
		await process_frame
		for a in c.def.get("attacks", []):
			if a is Dictionary:
				var sh: Dictionary = c._attack_shape(a)
				_check(not sh.is_empty(), "shape non-empty %s %s" % [cid, str(a.get("id",""))])
				_check(sh.has("type"), "shape type %s" % str(a.get("id","")))
	# melee damage intersection test
	var c: Creature = Creature.new()
	c.apply_props({"creature_id": "boss"})
	get_root().add_child(c)
	c.global_position = Vector2(100, 100)
	var player := Player.new()
	player.position = Vector2(130, 100)
	get_root().add_child(player)
	c._player_ref = player
	c._facing = 1
	c._attack_data = {"type":"melee","damage":2,"shape":{"type":"rect","offset":[30,0],"size":[46,46]}}
	c._attack_phase = "active"
	var hp_before: int = player.hp
	c._do_melee_active()
	_check(player.hp < hp_before, "melee damage on intersect")
	# non-intersect
	var player2 := Player.new()
	player2.position = Vector2(1000, 1000)
	get_root().add_child(player2)
	c._player_ref = player2
	var hp2: int = player2.hp
	c._do_melee_active()
	_check(player2.hp == hp2, "melee no damage when far")
	# area fixed center
	var c2: Creature = Creature.new()
	c2.apply_props({"creature_id": "boss"})
	get_root().add_child(c2)
	c2.global_position = Vector2(200, 200)
	var p2 := Player.new()
	p2.position = Vector2(220, 200)
	get_root().add_child(p2)
	c2._player_ref = p2
	c2._facing = 1
	var center_before: Vector2 = p2.global_position
	c2._start_attack({"type":"area","center":"player_at_telegraph_start","shape":{"type":"circle","radius":90.0},"damage":1,"telegraph":{"time":0.3,"color":"#fbbf24"},"active_time":0.2,"recovery_time":0.2,"cooldown":1.0})
	p2.global_position += Vector2(300, 0)
	_check(c2._area_center_fixed.distance_to(center_before) < 1.0, "area center fixed")
	# AttackFx idle phase
	var fx: AttackFx = c2._attack_fx
	c2._attack_data = {}
	c2._attack_phase = ""
	_check(fx != null, "attack fx exists")
	print("ATTACK FX CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)