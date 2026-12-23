extends SceneTree
## Проверки процедурной анимации ProcAnim.
## Запуск: godot --headless --path . --script res://tests/proc_anim_test.gd

var _checks: int = 0
var _failures: int = 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: %s" % message)

func _initialize() -> void:
	call_deferred("_run_all")

class PickCtx extends Node:
	var picked: int = 0
	func on_pickup(_pickup: Node, _pos: Vector2) -> void:
		picked += 1

class FakePickup extends Area2D:
	pass

func _make_frames(names: Array, count: int = 2) -> SpriteFrames:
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
		frames.set_animation_loop(anim_name, anim_name in ["idle", "move"])
		for i in range(maxi(1, count)):
			frames.add_frame(anim_name, tex)
	return frames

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

func _spawn_creature(creature_id: String, x: float) -> Creature:
	var c: Creature = Creature.new()
	c.position = Vector2(x, 250.0)
	c.apply_props({"creature_id": creature_id})
	get_root().add_child(c)
	return c

func _wait_physics(frames: int) -> void:
	for i in range(frames):
		await physics_frame

func _xf_changed(proc: ProcAnim, p0: Vector2, s0: Vector2, r0: float) -> bool:
	return not proc.position.is_equal_approx(p0) or not proc.scale.is_equal_approx(s0) or absf(proc.rotation - r0) > 0.0001

func _is_base(proc: ProcAnim) -> bool:
	return proc.position.is_equal_approx(Vector2.ZERO) and proc.scale.is_equal_approx(Vector2.ONE) and absf(proc.rotation) < 0.001

func _run_all() -> void:
	App.register_input_actions()
	await process_frame
	_make_floor()
	await _test_idle_move_and_hitbox()
	await _test_own_animation()
	await _test_reset_after_attack_and_hurt()
	await _test_hero()
	print("PROC ANIM CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)

func _test_idle_move_and_hitbox() -> void:
	var c: Creature = _spawn_creature("walker", 100.0)
	c._patrol_range_override = 30
	c._facing = 1
	await _wait_physics(50)
	var proc: ProcAnim = c._proc_anim
	_check(proc != null, "walker has ProcAnim")
	_check(proc.active, "onscreen walker is animated")
	_check(c._visual.get_parent() == proc, "Visual is wrapped by ProcAnim")
	# Запоминаем хитбокс и трансформацию визуального узла до анимаций.
	var hit: Area2D = c._hitbox
	var hit_xf: Transform2D = hit.transform
	var hit_shape: CollisionShape2D = hit.get_child(0) as CollisionShape2D
	var hit_size: Vector2 = (hit_shape.shape as RectangleShape2D).size
	var body_xf: Transform2D = c._body_shape.transform
	var visual_pos: Vector2 = c._visual.position
	var visual_scale: Vector2 = c._visual.scale
	# idle.
	c._state = Creature.State.IDLE
	await _wait_physics(2)
	_check(proc.action == "idle", "idle action fed to ProcAnim")
	var p0: Vector2 = proc.position
	var s0: Vector2 = proc.scale
	var r0: float = proc.rotation
	await _wait_physics(12)
	_check(_xf_changed(proc, p0, s0, r0), "idle changes transform")
	# move.
	c._state = Creature.State.PATROL
	await _wait_physics(4)
	_check(proc.action == "move", "move action fed to ProcAnim")
	p0 = proc.position
	s0 = proc.scale
	r0 = proc.rotation
	await _wait_physics(12)
	_check(_xf_changed(proc, p0, s0, r0), "move changes transform")
	# Хитбокс и визуальный узел не изменились (в локальных координатах существа).
	_check(hit.get_parent() == c and not proc.is_ancestor_of(hit), "hitbox stays outside ProcAnim")
	_check(hit.transform.is_equal_approx(hit_xf), "hitbox transform unchanged")
	_check((hit_shape.shape as RectangleShape2D).size.is_equal_approx(hit_size), "hitbox size unchanged")
	_check(c._body_shape.transform.is_equal_approx(body_xf), "body collision transform unchanged")
	_check(c._visual.position.is_equal_approx(visual_pos) and c._visual.scale.is_equal_approx(visual_scale), "visual node own transform untouched")
	# Вне экрана не анимируется: существо уводим далеко за пределы вида.
	c.global_position = Vector2(5000.0, 200.0)
	await _wait_physics(3)
	_check(not proc.active, "offscreen creature disables ProcAnim")
	_check(_is_base(proc), "inactive ProcAnim resets transform")
	c.queue_free()
	await process_frame

func _test_own_animation() -> void:
	var c: Creature = _spawn_creature("walker", 100.0)
	c._patrol_range_override = 30
	c._facing = 1
	await _wait_physics(50)
	var proc: ProcAnim = c._proc_anim
	var body: AnimatedSprite2D = c._visual.body_sprite
	body.sprite_frames = _make_frames(["idle", "move", "attack_melee", "hurt"], 2)
	body.visible = true
	c._state = Creature.State.IDLE
	await _wait_physics(3)
	var p0: Vector2 = proc.position
	var s0: Vector2 = proc.scale
	var r0: float = proc.rotation
	await _wait_physics(12)
	_check(not _xf_changed(proc, p0, s0, r0), "own 2+ frame idle animation disables motion")
	_check(_is_base(proc), "own idle animation keeps base transform")
	c._state = Creature.State.PATROL
	await _wait_physics(4)
	p0 = proc.position
	s0 = proc.scale
	r0 = proc.rotation
	await _wait_physics(12)
	_check(not _xf_changed(proc, p0, s0, r0), "own 2+ frame move animation disables motion")
	# Вспышка урона остаётся при своей анимации.
	proc.trigger("hurt")
	await _wait_physics(2)
	_check(not proc.modulate.is_equal_approx(Color.WHITE), "hurt flash works with own animation")
	_check(_is_base(proc), "hurt flash does not move body with own animation")
	await create_timer(0.45).timeout
	_check(proc.modulate.is_equal_approx(Color.WHITE), "hurt flash fades out")
	body.sprite_frames = null
	body.visible = false
	c.queue_free()
	await process_frame

func _test_reset_after_attack_and_hurt() -> void:
	var t: Creature = _spawn_creature("turret", 100.0)
	await _wait_physics(50)
	var proc: ProcAnim = t._proc_anim
	_check(proc != null and proc.active, "turret has active ProcAnim")
	_check(proc.kind == "turret", "turret kind set")
	_check(_is_base(proc), "turret idle does not breathe")
	# Атака projectile: накопление свечения, отдача, возврат.
	t._start_attack({"id": "shot", "type": "projectile", "telegraph": {"time": 0.4, "color": "#fbbf24"}, "active_time": 0.1, "recovery_time": 0.3, "cooldown": 0.5, "damage": 1, "speed": 200})
	await _wait_physics(12)
	_check(proc.action == "attack" and proc.attack_phase == "telegraph", "attack phase fed to ProcAnim")
	_check(not _is_base(proc) or not proc.modulate.is_equal_approx(Color.WHITE), "projectile telegraph animates")
	for i in range(180):
		await physics_frame
		if t._state != Creature.State.ATTACK:
			break
	await _wait_physics(3)
	_check(t._state != Creature.State.ATTACK, "attack finished")
	_check(_is_base(proc), "transform returns to base after attack")
	_check(proc.modulate.is_equal_approx(Color.WHITE), "modulate returns to base after attack")
	# Урон: вспышка и отшатывание, возврат.
	var hp_before: int = t._hp
	t.take_damage(1, t.global_position + Vector2(10.0, 0.0))
	await _wait_physics(3)
	_check(t._hp < hp_before, "turret took damage")
	_check(not proc.position.is_equal_approx(Vector2.ZERO) or not proc.modulate.is_equal_approx(Color.WHITE), "hurt animates")
	await _wait_physics(35)
	_check(_is_base(proc), "transform returns to base after hurt")
	_check(proc.modulate.is_equal_approx(Color.WHITE), "modulate returns to base after hurt")
	t.queue_free()
	await process_frame

func _test_hero() -> void:
	var p: Player = Player.new()
	p.position = Vector2(160.0, 250.0)
	get_root().add_child(p)
	await _wait_physics(45)
	_check(p._proc_anim != null, "player has ProcAnim")
	_check(p._proc_anim.active, "player ProcAnim active")
	_check(p.visual.get_parent() == p._proc_anim, "player Visual wrapped by ProcAnim")
	_check(p._fallback_draw != null and p._fallback_draw.get_parent() == p._proc_anim, "hero fallback draw under ProcAnim")
	_check(p.visual.position.is_equal_approx(p.hero_sprite_offset), "player visual offset preserved")
	var proc: ProcAnim = p._proc_anim
	var p0: Vector2 = proc.position
	var s0: Vector2 = proc.scale
	var r0: float = proc.rotation
	await _wait_physics(12)
	_check(_xf_changed(proc, p0, s0, r0), "hero idle changes transform")
	p._perform_jump(400.0, true)
	await _wait_physics(6)
	_check(absf(proc.rotation) > 0.05, "double jump flips hero")
	p.hp = 1
	p.heal(1)
	await _wait_physics(2)
	_check(not proc.modulate.is_equal_approx(Color.WHITE), "heal highlights hero")
	await _wait_physics(30)
	_check(p.visual.position.is_equal_approx(p.hero_sprite_offset), "player visual offset intact after animations")
	# Скольжение по стене: стена справа, герой падает вдоль неё.
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = GameConfig.PhysicsLayer.WORLD
	wall.collision_mask = 0
	wall.position = Vector2(250.0, 150.0)
	var wshape: RectangleShape2D = RectangleShape2D.new()
	wshape.size = Vector2(20.0, 300.0)
	var wcs: CollisionShape2D = CollisionShape2D.new()
	wcs.shape = wshape
	wall.add_child(wcs)
	get_root().add_child(wall)
	p.global_position = Vector2(226.0, 100.0)
	p.velocity = Vector2.ZERO
	await _wait_physics(12)
	_check(p.is_wall_sliding(), "hero wall slides near wall")
	_check(p.velocity.y <= Player.WALL_SLIDE_MAX_FALL + 1.0, "wall slide caps fall speed")
	_check(proc.action == "wall_slide", "wall slide action fed to ProcAnim")
	wall.queue_free()
	p.global_position = Vector2(160.0, 270.0)
	p.velocity = Vector2.ZERO
	await _wait_physics(3)
	# Подбор предмета: анимация и передача в контекст.
	var pctx: PickCtx = PickCtx.new()
	get_root().add_child(pctx)
	p.bind_context(pctx)
	var pk: FakePickup = FakePickup.new()
	p.add_child(pk)
	var ok: bool = p.collect_pickup(pk)
	_check(ok and pctx.picked == 1, "collect_pickup forwards to ctx")
	await _wait_physics(2)
	_check(not proc.modulate.is_equal_approx(Color.WHITE), "pickup highlights hero")
	p.queue_free()
	pctx.queue_free()
	await process_frame
