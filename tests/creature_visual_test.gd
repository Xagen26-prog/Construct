extends SceneTree
## Проверки отрисовки существ: разворот, offset/scale, tint фаз, анимации этапов атак.
## Запуск: godot --headless --path . --script res://tests/creature_visual_test.gd

var _checks: int = 0
var _failures: int = 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: %s" % message)

func _initialize() -> void:
	call_deferred("_run_all")

func _make_frames(names: Array, counts: Dictionary = {}) -> SpriteFrames:
	var frames: SpriteFrames = SpriteFrames.new()
	if frames.has_animation("default"):
		frames.remove_animation("default")
	var img: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.8, 0.3, 0.4, 1.0))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	for n in names:
		var anim_name: String = str(n)
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, 8.0)
		frames.set_animation_loop(anim_name, anim_name in ["idle", "move", "charge_run"])
		var count: int = int(counts.get(anim_name, 1))
		for i in range(maxi(1, count)):
			frames.add_frame(anim_name, tex)
	return frames

func _spawn_creature(creature_id: String) -> Creature:
	var c: Creature = Creature.new()
	c.apply_props({"creature_id": creature_id})
	get_root().add_child(c)
	return c

func _make_floor() -> StaticBody2D:
	var floor_body: StaticBody2D = StaticBody2D.new()
	floor_body.collision_layer = GameConfig.PhysicsLayer.WORLD
	floor_body.collision_mask = 0
	floor_body.position = Vector2(0.0, 300.0)
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = Vector2(4000.0, 40.0)
	var cs: CollisionShape2D = CollisionShape2D.new()
	cs.shape = shape
	floor_body.add_child(cs)
	get_root().add_child(floor_body)
	return floor_body

func _record(seq: Array, body: AnimatedSprite2D) -> void:
	var anim_name: String = str(body.animation)
	if seq.is_empty() or str(seq[seq.size() - 1]) != anim_name:
		seq.append(anim_name)

func _first_index(seq: Array, anim_name: String) -> int:
	for i in range(seq.size()):
		if str(seq[i]) == anim_name:
			return i
	return -1

func _run_all() -> void:
	App.register_input_actions()
	await process_frame
	await _test_flip_and_transform()
	await _test_phase_tint()
	await _test_attack_animations()
	await _test_fallback_chain()
	_test_validation()
	print("CREATURE VISUAL CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)

func _test_flip_and_transform() -> void:
	var c: Creature = _spawn_creature("walker")
	await process_frame
	var body: AnimatedSprite2D = c._visual.body_sprite
	_check(body != null, "body_sprite exists")
	_check(not body.visible and body.sprite_frames == null, "no sheet keeps fallback without sprite")
	c._facing = -1
	await process_frame
	_check(body.flip_h == true, "facing left flips sprite")
	_check(body.scale.x > 0.0, "no negative scale.x when facing left")
	c._facing = 1
	await process_frame
	_check(body.flip_h == false, "facing right does not flip sprite")
	# offset and scale from JSON.
	c.def["visual"]["offset"] = [10, 4]
	c.def["visual"]["scale"] = 1.5
	c._visual._apply_from_def()
	await process_frame
	_check(body.position.is_equal_approx(Vector2(10.0, 4.0)), "offset applied when facing right")
	_check(body.scale.is_equal_approx(Vector2(1.5, 1.5)), "scale applied from JSON")
	c._facing = -1
	await process_frame
	_check(body.position.is_equal_approx(Vector2(-10.0, 4.0)), "offset.x mirrored when facing left")
	_check(body.scale.is_equal_approx(Vector2(1.5, 1.5)), "scale stays positive when facing left")
	# Defaults when fields are absent.
	c.def["visual"].erase("offset")
	c.def["visual"].erase("scale")
	c._visual._apply_from_def()
	c._facing = 1
	await process_frame
	_check(body.position.is_equal_approx(Vector2.ZERO), "default offset is zero")
	_check(body.scale.is_equal_approx(Vector2.ONE), "default scale is one")
	c.queue_free()
	await process_frame

func _test_phase_tint() -> void:
	var c: Creature = _spawn_creature("boss")
	await process_frame
	var body: AnimatedSprite2D = c._visual.body_sprite
	_check(body.modulate.is_equal_approx(Color("#9a8f98")), "initial phase tint applied to body_sprite")
	_check(c.modulate.is_equal_approx(Color.WHITE), "creature modulate stays white on spawn")
	c._apply_phase({"id": "rage", "name": "Ярость", "tint": "#ffd0b0"}, true)
	_check(c.modulate.is_equal_approx(Color.WHITE), "phase change does not touch creature modulate")
	await create_timer(0.55).timeout
	_check(body.modulate.is_equal_approx(Color("#ffd0b0")), "phase tint tween changes body_sprite modulate")
	_check(c.modulate.is_equal_approx(Color.WHITE), "creature modulate still white after tween")
	# No tint field -> white.
	c._apply_phase({"id": "plain", "name": "Без цвета"}, false)
	await create_timer(0.55).timeout
	_check(body.modulate.is_equal_approx(Color.WHITE), "missing tint resets body_sprite modulate to white")
	c.queue_free()
	await process_frame

func _test_attack_animations() -> void:
	var floor_body: StaticBody2D = _make_floor()
	var c: Creature = _spawn_creature("boss")
	c._intro_timer = 0.0
	await process_frame
	for i in range(180):
		await physics_frame
		if c.is_on_floor():
			break
	_check(c.is_on_floor(), "boss stands on test floor")
	c._intro_timer = 0.0
	var body: AnimatedSprite2D = c._visual.body_sprite
	body.sprite_frames = _make_frames(["idle", "attack_charge", "attack_jump_slam", "charge_run", "jump", "land", "attack"])
	body.visible = true
	body.play("idle")
	# Charge: telegraph -> attack_charge, active movement -> charge_run, recovery -> idle.
	var seq: Array = []
	c._start_attack({"id": "charge", "type": "charge", "telegraph": {"time": 0.25, "color": "#fbbf24"}, "active_time": 0.05, "recovery_time": 0.2, "cooldown": 1.0, "speed": 540.0, "distance_max": 120.0, "damage": 1})
	_record(seq, body)
	for i in range(300):
		await physics_frame
		_record(seq, body)
		if c._state != Creature.State.ATTACK and seq.size() > 1:
			break
	var i_attack_charge: int = _first_index(seq, "attack_charge")
	var i_charge_run: int = _first_index(seq, "charge_run")
	_check(i_attack_charge >= 0, "charge telegraph plays attack_charge")
	_check(i_charge_run > i_attack_charge, "charge movement plays charge_run after attack_charge")
	var after_charge: Array = seq.slice(i_charge_run + 1) if i_charge_run >= 0 else []
	_check(_first_index(after_charge, "idle") >= 0 or str(body.animation) == "idle", "charge recovery returns to idle")
	# Jump: telegraph -> attack_jump_slam, launch -> jump, landing -> land.
	seq.clear()
	c.velocity = Vector2.ZERO
	c._start_attack({"id": "jump_slam", "type": "jump_slam", "telegraph": {"time": 0.25, "color": "#f43f5e"}, "active_time": 0.2, "recovery_time": 0.2, "cooldown": 1.0, "damage": 1})
	_record(seq, body)
	for i in range(420):
		await physics_frame
		_record(seq, body)
		if c._state != Creature.State.ATTACK and seq.size() > 1:
			break
	var i_jump_attack: int = _first_index(seq, "attack_jump_slam")
	var i_jump: int = _first_index(seq, "jump")
	var i_land: int = _first_index(seq, "land")
	_check(i_jump_attack >= 0, "jump telegraph plays attack_jump_slam")
	_check(i_jump > i_jump_attack, "jump launch plays jump after telegraph")
	_check(i_land > i_jump, "jump landing plays land after jump")
	_check(str(body.animation) == "land", "recovery keeps last frame of land")
	c.queue_free()
	floor_body.queue_free()
	await process_frame

func _test_fallback_chain() -> void:
	var c: Creature = _spawn_creature("walker")
	await process_frame
	var body: AnimatedSprite2D = c._visual.body_sprite
	body.visible = true
	# 1. charge_run/jump/land missing: fallback to last attack_<id>.
	body.sprite_frames = _make_frames(["idle", "attack_charge", "attack_jump_slam", "attack"])
	c._visual.play_animation("attack_charge")
	_check(str(body.animation) == "attack_charge", "attack_charge plays directly")
	c._visual.play_animation("charge_run")
	_check(str(body.animation) == "attack_charge", "missing charge_run falls back to attack_<id>")
	c._visual.play_animation("attack_jump_slam")
	c._visual.play_animation("jump")
	_check(str(body.animation) == "attack_jump_slam", "missing jump falls back to attack_<id>")
	c._visual.play_animation("land")
	_check(str(body.animation) == "attack_jump_slam", "missing land falls back to attack_<id>")
	# 2. No attack_<id> and no attack: fallback to idle.
	body.sprite_frames = _make_frames(["idle", "attack_charge"])
	c._visual.play_animation("attack_charge")
	c._visual.play_animation("charge_run")
	_check(str(body.animation) == "attack_charge", "charge_run falls back to attack_charge")
	c._visual.play_animation("attack_jump_slam")
	_check(str(body.animation) == "idle", "missing attack_jump_slam falls back to idle")
	c._visual.play_animation("jump")
	_check(str(body.animation) == "idle", "missing jump falls back to idle")
	c._visual.play_animation("land")
	_check(str(body.animation) == "idle", "missing land falls back to idle")
	# 3. Only idle present.
	body.sprite_frames = _make_frames(["idle"])
	for anim_name in ["attack_charge", "charge_run", "jump", "land"]:
		c._visual.play_animation(anim_name)
		_check(str(body.animation) == "idle", "only idle: %s falls back to idle" % anim_name)
	# 4. Non-looping animation holds its last frame in recovery.
	body.sprite_frames = _make_frames(["idle", "land"], {"land": 2})
	body.sprite_frames.set_animation_loop("land", false)
	c._visual.play_animation("land")
	c._visual.play_recovery()
	_check(str(body.animation) == "land" and body.frame == 1, "recovery holds last frame of non-looping animation")
	# 5. Looping animation switches to idle in recovery.
	body.sprite_frames.set_animation_loop("land", true)
	c._visual.play_animation("land")
	c._visual.play_recovery()
	_check(str(body.animation) == "idle", "recovery switches looping animation to idle")
	c.queue_free()
	await process_frame

func _test_validation() -> void:
	# boss.json phases carry tints and validate without tint warnings.
	var boss: CreatureDef = CreatureLibrary.load_def("boss")
	var phases: Array = boss.data.get("phases", [])
	var tints: Dictionary = {}
	for p in phases:
		if p is Dictionary:
			tints[str((p as Dictionary).get("id", ""))] = str((p as Dictionary).get("tint", ""))
	_check(str(tints.get("awakening", "")) == "#9a8f98", "boss awakening tint in JSON")
	_check(str(tints.get("rage", "")) == "#ffd0b0", "boss rage tint in JSON")
	_check(str(tints.get("ash_storm", "")) == "#ffffff", "boss ash_storm tint in JSON")
	var boss_validation: Dictionary = boss.validate()
	var boss_tint_warnings: Array = []
	for w in boss_validation.get("warnings", []):
		if str(w).contains("tint"):
			boss_tint_warnings.append(w)
	_check(boss_tint_warnings.is_empty(), "boss.json tints validate without warnings")
	# Invalid tint gives a warning; valid tint does not.
	var bad: CreatureDef = CreatureDef.from_dict({"id": "tint_bad", "kind": "boss", "phases": [{"id": "p1", "hp_below": 1.0, "tint": "not-a-color"}]})
	var bad_warnings: Array = bad.validate().get("warnings", [])
	var has_tint_warning: bool = false
	for w in bad_warnings:
		if str(w).contains("tint"):
			has_tint_warning = true
	_check(has_tint_warning, "invalid tint produces validation warning")
	var good: CreatureDef = CreatureDef.from_dict({"id": "tint_good", "kind": "boss", "phases": [{"id": "p1", "hp_below": 1.0, "tint": "#ffb199"}]})
	var good_tint_warning: bool = false
	for w in good.validate().get("warnings", []):
		if str(w).contains("tint"):
			good_tint_warning = true
	_check(not good_tint_warning, "valid tint has no validation warning")
	# Sprite import knows the new stage animation names.
	_check(CreatureSpriteImport.is_known_name("charge_run"), "charge_run is known animation")
	_check(CreatureSpriteImport.is_known_name("jump"), "jump is known animation")
	_check(CreatureSpriteImport.is_known_name("land"), "land is known animation")
	_check(CreatureSpriteImport.default_loop("charge_run") == true, "charge_run loops by default")
	_check(CreatureSpriteImport.default_loop("jump") == false, "jump does not loop by default")
	_check(CreatureSpriteImport.default_loop("land") == false, "land does not loop by default")
