class_name ProcAnim
extends Node2D
## Процедурная анимация визуального узла-обёртки.
## Меняет только собственные position, scale, rotation и modulate (складывается поверх
## визуального узла-потомка). Владелец задаёт поля состояния, ProcAnim сам считает кадр.

const TURN_TIME: float = 0.18
const LAND_TIME: float = 0.2
const HURT_TIME: float = 0.3
const FLIP_TIME: float = 0.35
const ROAR_TIME: float = 0.6
const HEAL_TIME: float = 0.4
const SPAWN_TIME: float = 0.35
const RECOIL_TIME: float = 0.18
const STAGGER_TIME: float = 0.4
const PICKUP_TIME: float = 0.3
const DEATH_TIME: float = 0.5
const MAX_PARTICLES: int = 72

## Владелец выставляет false для существ вне экрана и спящих.
var active: bool = true
var action: String = "idle"
var attack_type: String = ""
var attack_phase: String = ""
var attack_progress: float = 0.0
var attack_duration: float = 0.3
var move_speed: float = 0.0
var grounded: bool = true
var facing: int = 1
## Особый тип: "", "flyer", "turret", "boss", "hero".
var kind: String = ""
var size_mult: float = 1.0
## Спрайт для проверки собственных анимаций с 2+ кадрами.
var sprite: AnimatedSprite2D = null

var _t: float = 0.0
var _action_t: float = 0.0
var _prev_action: String = ""
var _prev_attack_phase: String = ""
var _last_facing: int = 0
var _turn_t: float = 0.0
var _land_t: float = 0.0
var _hurt_t: float = 0.0
var _flip_t: float = 0.0
var _roar_t: float = 0.0
var _heal_t: float = 0.0
var _spawn_t: float = 0.0
var _recoil_t: float = 0.0
var _stagger_t: float = 0.0
var _pickup_t: float = 0.0
var _emit: Dictionary = {}
var _particles: Array = []
var _had_particles: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _rng_ready: bool = false

func bind_sprite(s: AnimatedSprite2D) -> void:
	sprite = s

func trigger(effect: String) -> void:
	## Разовый эффект-событие от владельца.
	match effect:
		"land":
			_land_t = LAND_TIME
			_spawn_dust()
		"hurt":
			_hurt_t = HURT_TIME
		"roar":
			_roar_t = ROAR_TIME
			_burst(Color(1.0, 0.92, 0.85, 0.85), 10, 2.0, 38.0)
		"flip":
			_flip_t = FLIP_TIME
		"heal":
			_heal_t = HEAL_TIME
			_burst(Color(0.45, 0.92, 0.55, 0.9), 8, -2.0, 22.0)
		"recoil":
			_recoil_t = RECOIL_TIME
		"spawn":
			_spawn_t = SPAWN_TIME
			_burst(Color(0.74, 0.74, 0.78, 0.65), 10, 0.7, 26.0)
		"stagger_start":
			_stagger_t = STAGGER_TIME
			_spawn_stars(4)
		"pickup":
			_pickup_t = PICKUP_TIME
			_burst(Color(1.0, 0.92, 0.55, 0.9), 6, -1.5, 20.0)
		_:
			pass

func reset_transform() -> void:
	position = Vector2.ZERO
	rotation = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE

func _effective_action() -> String:
	if action == "move" and move_speed <= 8.0:
		return "idle"
	return action

func _current_sprite_anims(act: String) -> Array:
	if act == "attack":
		var list: Array = []
		if attack_type == "charge" and attack_phase == "active":
			list.append("charge_run")
		if attack_type == "jump_slam" and attack_phase == "active":
			list.append("jump")
			list.append("land")
		list.append("attack_" + attack_type)
		list.append("attack")
		return list
	match act:
		"idle":
			return ["idle"]
		"move":
			return ["move", "walk", "run"]
		"turn":
			return ["idle", "move", "walk", "run"]
		"jump":
			return ["jump"]
		"fall":
			return ["fall", "jump"]
		"land":
			return ["land"]
		"hurt":
			return ["hurt"]
		"stagger":
			return ["hurt", "stagger"]
		"death":
			return ["death"]
		"spawn":
			return ["spawn"]
		"double_jump":
			return ["jump", "double_jump"]
		"wall_slide":
			return ["wall_slide"]
		"pickup":
			return ["pickup"]
		"heal":
			return ["heal"]
	return ["idle"]

func has_own_animation() -> bool:
	## true, если у спрайта есть своя анимация с 2+ кадрами для текущего действия.
	if sprite == null or not is_instance_valid(sprite) or not sprite.visible:
		return false
	var frames: SpriteFrames = sprite.sprite_frames
	if frames == null:
		return false
	for an in _current_sprite_anims(_effective_action()):
		var nm: String = str(an)
		if frames.has_animation(nm) and frames.get_frame_count(nm) >= 2:
			return true
	return false

func _process(delta: float) -> void:
	if not active or not is_visible_in_tree():
		reset_transform()
		if _had_particles or not _particles.is_empty():
			_particles.clear()
			_emit.clear()
			_had_particles = false
			queue_redraw()
		return
	if not _rng_ready:
		_rng.seed = get_instance_id()
		_rng_ready = true
	_t += delta
	var act: String = _effective_action()
	if act != _prev_action:
		_prev_action = act
		_action_t = 0.0
	else:
		_action_t += delta
	_turn_t = maxf(0.0, _turn_t - delta)
	_land_t = maxf(0.0, _land_t - delta)
	_hurt_t = maxf(0.0, _hurt_t - delta)
	_flip_t = maxf(0.0, _flip_t - delta)
	_roar_t = maxf(0.0, _roar_t - delta)
	_heal_t = maxf(0.0, _heal_t - delta)
	_spawn_t = maxf(0.0, _spawn_t - delta)
	_recoil_t = maxf(0.0, _recoil_t - delta)
	_stagger_t = maxf(0.0, _stagger_t - delta)
	_pickup_t = maxf(0.0, _pickup_t - delta)
	var f: float = float(facing if facing != 0 else 1)
	# Разворот: короткое сплющивание при смене направления.
	if _last_facing == 0:
		_last_facing = facing
	elif facing != _last_facing:
		_last_facing = facing
		_turn_t = TURN_TIME
	# Отдача снаряда в начале активной фазы.
	if act == "attack" and attack_type == "projectile" and attack_phase == "active" and _prev_attack_phase != "active":
		_recoil_t = RECOIL_TIME
	_prev_attack_phase = attack_phase if act == "attack" else ""

	var motion: bool = not has_own_animation()
	var pos: Vector2 = Vector2.ZERO
	var scl: Vector2 = Vector2.ONE
	var rot: float = 0.0
	var mod: Color = Color.WHITE

	if motion:
		match act:
			"idle":
				if kind == "flyer":
					pos.y = sin(_t * 2.6) * 4.0 - 2.0
					rot = 0.10 * sin(_t * 2.6 + 1.0)
				elif kind == "turret":
					pass
				else:
					var br: float = sin(_t * 3.0)
					scl = Vector2(1.0 - 0.02 * br, 1.0 + 0.03 * br)
					pos.y = 1.2 * br
					rot = 0.02 * sin(_t * 1.6)
			"move":
				if kind == "flyer":
					pos.y = sin(_t * 2.6) * 4.0 - 2.0
					rot = f * 0.14 + 0.05 * sin(_t * 2.6)
				elif kind == "turret":
					pass
				else:
					var step: float = absf(sin(_t * 10.0))
					pos.y = -step * 4.0
					rot = f * 0.08
					scl = Vector2(1.0 + 0.03 * (1.0 - step), 1.0 - 0.03 * (1.0 - step))
			"jump":
				var p: float = clampf(_action_t / 0.12, 0.0, 1.0)
				scl = Vector2(lerpf(1.0, 1.12, p), lerpf(1.0, 0.86, p))
				if _action_t > 0.12:
					var q: float = clampf((_action_t - 0.12) / 0.14, 0.0, 1.0)
					scl = Vector2(lerpf(1.12, 0.86, q), lerpf(0.86, 1.18, q))
			"fall":
				scl = Vector2(0.88, 1.16)
				rot = f * 0.04
			"death":
				var dp: float = clampf(_action_t / DEATH_TIME, 0.0, 1.0)
				rot = -f * PI * 0.5 * dp
				pos.y = 6.0 * dp
				scl = Vector2(1.0, 1.0 - 0.15 * dp)
				mod.a = lerpf(1.0, 0.15, dp)
			"stagger":
				pos.x = sin(_t * 46.0) * 2.0
				rot = sin(_t * 38.0) * 0.06
			"wall_slide":
				scl = Vector2(0.94, 1.04)
				pos = Vector2(-f * 2.0, 1.0 + 0.6 * sin(_t * 18.0))
				rot = f * 0.06
			"attack":
				var ap: float = clampf(attack_progress, 0.0, 1.0)
				match attack_type:
					"melee":
						if attack_phase == "telegraph":
							rot = -f * 0.35 * ap
							pos.x = -f * 5.0 * ap
						elif attack_phase == "active":
							rot = lerpf(-f * 0.35, f * 0.45, ap)
							pos.x = f * 10.0 * sin(ap * PI)
						else:
							rot = f * 0.45 * (1.0 - ap)
					"projectile":
						if attack_phase == "telegraph":
							scl = Vector2.ONE * (1.0 + 0.05 * ap + 0.02 * sin(_t * 30.0) * ap)
					"charge":
						if attack_phase == "telegraph":
							scl = Vector2(1.0 + 0.12 * ap, 1.0 - 0.2 * ap)
							pos.y = 4.0 * ap
						elif attack_phase == "active":
							rot = f * 0.38
							scl = Vector2(1.06, 0.94)
							pos.x = f * 3.0
						else:
							rot = f * 0.38 * (1.0 - ap)
							scl = Vector2(lerpf(1.06, 1.0, ap), lerpf(0.94, 1.0, ap))
					"jump_slam":
						if attack_phase == "telegraph":
							scl = Vector2(1.0 + 0.22 * ap, 1.0 - 0.3 * ap)
							pos.y = 5.0 * ap
						elif attack_phase == "active":
							scl = Vector2(0.88, 1.15)
						else:
							scl = Vector2(lerpf(0.9, 1.0, ap), lerpf(1.12, 1.0, ap))
					"area":
						if attack_phase == "telegraph":
							pos.y = -8.0 * ap
							var pulse: float = 1.0 + 0.05 * sin(_t * 22.0) * (0.35 + 0.65 * ap)
							scl = Vector2(pulse, pulse)
						elif attack_phase == "active":
							scl = Vector2(1.08, 1.08)
						else:
							scl = Vector2.ONE * lerpf(1.08, 1.0, ap)
					"summon":
						pos.x = sin(_t * 60.0) * 1.5
						rot = sin(_t * 44.0) * 0.03
					_:
						pass
			_:
				pass
		# Одноразовые наложения на трансформацию.
		if _turn_t > 0.0:
			var tk: float = _turn_t / TURN_TIME
			scl.x *= 1.0 - 0.18 * tk
			scl.y *= 1.0 + 0.18 * tk
		if _land_t > 0.0:
			var lk: float = _land_t / LAND_TIME
			scl.x *= 1.0 + 0.22 * lk
			scl.y *= 1.0 - 0.25 * lk
		if _hurt_t > 0.0:
			var hk: float = _hurt_t / HURT_TIME
			pos.x += -f * 7.0 * hk
			rot += -f * 0.12 * hk
		if _flip_t > 0.0:
			var fp: float = 1.0 - _flip_t / FLIP_TIME
			rot += f * TAU * fp
			pos.y -= sin(fp * PI) * 6.0
		if _roar_t > 0.0:
			var rp: float = sin((1.0 - _roar_t / ROAR_TIME) * PI)
			scl *= 1.0 + 0.22 * rp
		if _heal_t > 0.0:
			pos.y -= 3.0 * sin((1.0 - _heal_t / HEAL_TIME) * PI)
		if _recoil_t > 0.0:
			pos.x += -f * 7.0 * (_recoil_t / RECOIL_TIME)
		if _spawn_t > 0.0:
			var sp: float = 1.0 - _spawn_t / SPAWN_TIME
			var sk: float = lerpf(0.35, 1.0, clampf(sp * 1.15, 0.0, 1.0))
			scl *= Vector2(sk, sk)
			mod.a = minf(mod.a, lerpf(0.25, 1.0, sp))
		if _pickup_t > 0.0:
			var pk: float = sin((1.0 - _pickup_t / PICKUP_TIME) * PI)
			scl.x *= 1.0 + 0.08 * pk
			scl.y *= 1.0 - 0.10 * pk
			pos.y += 3.0 * pk

	# Вспышка урона, рёв и подсветка остаются даже при своей анимации спрайта.
	if _hurt_t > 0.0:
		var fk: float = clampf(_hurt_t / HURT_TIME * 2.0, 0.0, 1.0)
		mod = mod.lerp(Color(1.0, 0.45, 0.45, 1.0), fk)
	if _roar_t > 0.0:
		var rk: float = sin((1.0 - _roar_t / ROAR_TIME) * PI)
		mod = mod.lerp(Color(1.7, 1.55, 1.4, 1.0), rk)
	if _heal_t > 0.0:
		mod = mod.lerp(Color(0.7, 1.0, 0.75, 1.0), _heal_t / HEAL_TIME)
	if _pickup_t > 0.0:
		mod = mod.lerp(Color(1.0, 0.95, 0.75, 1.0), _pickup_t / PICKUP_TIME)
	if act == "attack":
		if attack_type == "summon":
			var glow: float = 0.55 + 0.25 * sin(_t * 20.0)
			mod = mod.lerp(Color(0.78, 0.55, 1.0, 1.0), glow)
		elif attack_type == "projectile" and attack_phase == "telegraph":
			mod = mod.lerp(Color(1.0, 0.95, 0.75, 1.0), 0.3 + 0.25 * attack_progress)

	position = pos * size_mult
	rotation = rot
	scale = scl
	modulate = mod

	_emit_effects(act, delta)
	_update_particles(delta)

func _emit_effects(act: String, delta: float) -> void:
	if act == "wall_slide" and _due("wall", 0.09, delta):
		_add_particle({
			"pos": Vector2(-float(facing) * 10.0, _rng.randf_range(-4.0, 12.0)),
			"vel": Vector2(-float(facing) * 12.0, -22.0),
			"life": 0.3, "max_life": 0.3, "color": Color(0.78, 0.78, 0.82, 0.8),
			"size": 3.0, "grav": 30.0, "kind": "smoke"})
	if _pickup_t > 0.0 and _due("pickup", 0.05, delta):
		_add_particle({
			"pos": Vector2(_rng.randf_range(-10.0, 10.0), _rng.randf_range(-8.0, 10.0)),
			"vel": Vector2(0.0, -28.0),
			"life": 0.35, "max_life": 0.35, "color": Color(1.0, 0.92, 0.55, 0.9),
			"size": 3.0, "grav": 0.0, "kind": "glow"})
	if _spawn_t > 0.0 and _due("spawn", 0.06, delta):
		_add_particle({
			"pos": Vector2(_rng.randf_range(-14.0, 14.0), _rng.randf_range(-14.0, 10.0)),
			"vel": Vector2(_rng.randf_range(-12.0, 12.0), -16.0),
			"life": 0.4, "max_life": 0.4, "color": Color(0.74, 0.74, 0.78, 0.65),
			"size": 4.0, "grav": -10.0, "kind": "smoke"})
	if _heal_t > 0.0 and _due("heal", 0.07, delta):
		_add_particle({
			"pos": Vector2(_rng.randf_range(-10.0, 10.0), _rng.randf_range(-4.0, 12.0)),
			"vel": Vector2(0.0, -34.0),
			"life": 0.4, "max_life": 0.4, "color": Color(0.45, 0.92, 0.55, 0.9),
			"size": 3.0, "grav": 0.0, "kind": "glow"})
	if _roar_t > 0.0 and _due("roar", 0.08, delta):
		_burst(Color(1.0, 0.92, 0.85, 0.8), 2, 0.5, 26.0)
	if act == "stagger" or _stagger_t > 0.0:
		if _due("stars", 0.22, delta):
			_spawn_stars(2)
	if act == "death" and _due("ash", 0.05, delta):
		_add_particle({
			"pos": Vector2(_rng.randf_range(-12.0, 12.0), _rng.randf_range(-14.0, 12.0)),
			"vel": Vector2(_rng.randf_range(-10.0, 10.0), -24.0),
			"life": 0.7, "max_life": 0.7, "color": Color(0.55, 0.55, 0.6, 0.85),
			"size": 3.0, "grav": 30.0, "kind": "ash", "spin": _rng.randf_range(-4.0, 4.0)})
	if act != "attack":
		return
	match attack_type:
		"charge":
			if attack_phase == "active" and _due("ghost", 0.06, delta):
				_add_particle({
					"pos": Vector2(_rng.randf_range(-8.0, 8.0) - float(facing) * 4.0, _rng.randf_range(-12.0, 12.0)),
					"vel": Vector2.ZERO,
					"life": 0.26, "max_life": 0.26, "color": Color(0.72, 0.78, 1.0, 0.6),
					"size": 10.0, "grav": 0.0, "kind": "ghost"})
		"projectile":
			if attack_phase == "telegraph" and _due("pglow", 0.05, delta):
				_add_particle({
					"pos": Vector2(float(facing) * 10.0 + _rng.randf_range(-4.0, 4.0), -2.0 + _rng.randf_range(-4.0, 4.0)),
					"vel": Vector2(0.0, -20.0),
					"life": 0.22, "max_life": 0.22, "color": Color(1.0, 0.9, 0.55, 0.85),
					"size": 3.0, "grav": 0.0, "kind": "glow"})
		"summon":
			if _due("summon", 0.05, delta):
				_add_particle({
					"pos": Vector2(_rng.randf_range(-16.0, 16.0), _rng.randf_range(0.0, 16.0)),
					"vel": Vector2(0.0, -24.0),
					"life": 0.4, "max_life": 0.4, "color": Color(0.75, 0.5, 1.0, 0.8),
					"size": 3.5, "grav": 0.0, "kind": "glow"})
		"melee":
			if attack_phase == "active" and _due("arc", 0.05, delta):
				var right: bool = facing >= 0
				_add_particle({
					"pos": Vector2(0.0, -4.0), "vel": Vector2.ZERO,
					"life": 0.16, "max_life": 0.16, "color": Color(1.0, 0.95, 0.75, 0.85),
					"size": 22.0, "grav": 0.0, "kind": "arc",
					"a0": -1.9 if right else PI - 0.5,
					"a1": 0.5 if right else PI + 1.9})
		_:
			pass

func _due(key: String, interval: float, delta: float) -> bool:
	var left: float = float(_emit.get(key, 0.0)) - delta
	if left <= 0.0:
		_emit[key] = interval
		return true
	_emit[key] = left
	return false

func _add_particle(p: Dictionary) -> void:
	if _particles.size() >= MAX_PARTICLES:
		_particles.pop_front()
	_particles.append(p)

func _spawn_dust() -> void:
	for i in range(6):
		var dir: float = -1.0 if i % 2 == 0 else 1.0
		_add_particle({
			"pos": Vector2(dir * (4.0 + 3.0 * float(i)), 14.0),
			"vel": Vector2(dir * (26.0 + 18.0 * float(i % 3)), -16.0 - 10.0 * float(i % 2)),
			"life": 0.35, "max_life": 0.35, "color": Color(0.78, 0.74, 0.68, 0.9),
			"size": 3.0 + float(i % 2), "grav": 60.0, "kind": "smoke"})

func _spawn_stars(count: int) -> void:
	for i in range(count):
		_add_particle({
			"pos": Vector2(_rng.randf_range(-14.0, 14.0), _rng.randf_range(-34.0, -24.0)),
			"vel": Vector2(_rng.randf_range(-14.0, 14.0), -20.0),
			"life": 0.5, "max_life": 0.5, "color": Color(1.0, 0.88, 0.3, 0.95),
			"size": 4.0, "grav": 50.0, "kind": "star", "spin": _rng.randf_range(-5.0, 5.0)})

func _burst(color: Color, count: int, rise: float, speed: float) -> void:
	for i in range(count):
		var a: float = _rng.randf_range(0.0, TAU)
		var v: float = _rng.randf_range(speed * 0.4, speed)
		_add_particle({
			"pos": Vector2(_rng.randf_range(-8.0, 8.0), _rng.randf_range(-10.0, 6.0)),
			"vel": Vector2(cos(a) * v, sin(a) * v * 0.5 + rise * 20.0),
			"life": 0.34, "max_life": 0.34, "color": color,
			"size": _rng.randf_range(2.0, 4.0), "grav": 40.0, "kind": "glow"})

func _update_particles(delta: float) -> void:
	var i: int = _particles.size() - 1
	while i >= 0:
		var p: Dictionary = _particles[i]
		p.life = float(p.get("life", 0.0)) - delta
		if float(p.life) <= 0.0:
			_particles.remove_at(i)
		else:
			var vel: Vector2 = p.get("vel", Vector2.ZERO)
			vel.y += float(p.get("grav", 0.0)) * delta
			p.vel = vel
			p.pos = (p.get("pos", Vector2.ZERO) as Vector2) + vel * delta
			if p.get("kind", "") == "smoke":
				p.size = float(p.get("size", 3.0)) + 9.0 * delta
			p.rot = float(p.get("rot", 0.0)) + float(p.get("spin", 0.0)) * delta
		i -= 1
	if not _particles.is_empty() or _had_particles:
		queue_redraw()
	_had_particles = not _particles.is_empty()

func _draw() -> void:
	for p in _particles:
		var col: Color = p.get("color", Color.WHITE)
		var k: float = clampf(float(p.get("life", 0.0)) / maxf(float(p.get("max_life", 0.001)), 0.001), 0.0, 1.0)
		col.a *= k
		var sz: float = float(p.get("size", 3.0))
		var c: Vector2 = p.get("pos", Vector2.ZERO)
		match str(p.get("kind", "glow")):
			"star":
				var r: float = sz
				draw_line(c + Vector2(-r, 0.0), c + Vector2(r, 0.0), col, 1.6)
				draw_line(c + Vector2(0.0, -r), c + Vector2(0.0, r), col, 1.6)
				draw_circle(c, r * 0.35, col)
			"arc":
				draw_arc(c, sz, float(p.get("a0", -1.9)), float(p.get("a1", 0.5)), 12, col, 3.0)
			"ghost":
				draw_circle(c, sz, Color(col.r, col.g, col.b, col.a * 0.4))
			"ash":
				draw_rect(Rect2(c - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), col)
			_:
				draw_circle(c, sz, col)
