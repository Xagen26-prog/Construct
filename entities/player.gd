class_name Player
extends CharacterBody2D
## Контроллер игрока рогалик-платформера.
##
## Возможности: отзывчивый разгон/торможение, койот-тайм, буфер прыжка,
## переменная высота прыжка, опциональные двойной прыжок и рывок, HP,
## i-frames, отбрасывание, лечение, отскок от врага.
##
## Контекст ctx (RunScreen, этап 2) — необязательный объект с методами:
##   is_below_room(local_y: float) -> bool
##   on_player_fell()
##   on_player_died()
## Остальные события передаются сигналами.

signal hp_changed(hp: int, max_hp: int)
signal damaged(amount: int, hp_left: int)
signal died
signal jumped(is_air_jump: bool)
signal dash_started(direction: int)
## Оружие: экипировка и события атаки.
signal weapon_changed(data: Dictionary)
signal attack_started(weapon_type: String)
signal attack_finished

const ATTACK_BUFFER_TIME: float = 0.10
enum AttackPhase { IDLE = 0, WINDUP = 1, ACTIVE = 2, RECOVERY = 3 }

var ctx: Object = null
var max_hp: int = GameConfig.PLAYER_MAX_HP
var hp: int = GameConfig.PLAYER_MAX_HP
var double_jump_enabled: bool = true
var dash_enabled: bool = true
## Скорость ходьбы и высота прыжка (настраиваются в инспекторе).
@export var walk_speed: float = GameConfig.MOVE_SPEED
@export var jump_height: float = GameConfig.JUMP_HEIGHT_PX
var facing: int = 1
var is_dead: bool = false

var _input_enabled: bool = true
var _coyote_left: float = 0.0
var _jump_buffer_left: float = 0.0
var _air_jumps_left: int = 1
var _dash_left: float = 0.0
var _dash_cooldown_left: float = 0.0
var _dash_direction: int = 1
var _iframes_left: float = 0.0
var _jump_cut_done: bool = true
var _fall_reported: bool = false
var _was_on_floor: bool = false
var _step_timer: float = 0.0
var _was_in_water: bool = false

# --- Оружие и атака ---
var _weapon_data: Dictionary = {}
var _attack_phase: int = AttackPhase.IDLE
var _attack_elapsed: float = 0.0
var _attack_total: float = 0.0
var _attack_cooldown_left: float = 0.0
var _attack_buffer_left: float = 0.0
var _attack_hit_ids: Dictionary = {}
var _attack_hit_count: int = 0
var _arrow_shot_done: bool = false
var _weapon_hitbox: Area2D = null
var _weapon_shape: CollisionShape2D = null


func _ready() -> void:
	# Слои и маска: игрок сталкивается только с твёрдым миром.
	# Враги и ловушки наносят урон через Area2D, а не через физический контакт.
	collision_layer = GameConfig.PhysicsLayer.PLAYER
	collision_mask = GameConfig.PhysicsLayer.WORLD
	floor_snap_length = 6.0
	floor_max_angle = deg_to_rad(46.0)
	# Форма задаётся кодом: сцена player.tscn содержит только корень и скрипт.
	if get_node_or_null("BodyShape") == null:
		var body_shape: CollisionShape2D = CollisionShape2D.new()
		body_shape.name = "BodyShape"
		var rectangle: RectangleShape2D = RectangleShape2D.new()
		rectangle.size = Vector2(26.0, 42.0)
		body_shape.shape = rectangle
		add_child(body_shape)
	add_to_group("player")
	# Хитбокс ближнего боя: включён только в фазе ACTIVE.
	_weapon_hitbox = Area2D.new()
	_weapon_hitbox.name = "WeaponHitbox"
	_weapon_hitbox.collision_layer = 0
	_weapon_hitbox.collision_mask = GameConfig.PhysicsLayer.ENEMY
	_weapon_hitbox.monitoring = false
	_weapon_hitbox.monitorable = false
	_weapon_shape = CollisionShape2D.new()
	var hit_rect: RectangleShape2D = RectangleShape2D.new()
	hit_rect.size = Vector2(48.0, 40.0)
	_weapon_shape.shape = hit_rect
	_weapon_hitbox.add_child(_weapon_shape)
	add_child(_weapon_hitbox)
	_air_jumps_left = 1 if double_jump_enabled else 0
	queue_redraw()


# ---------------------------------------------------------------------------
# Настройка и сброс
# ---------------------------------------------------------------------------

func bind_context(p_context: Object) -> void:
	ctx = p_context


func configure(options: Dictionary) -> void:
	## options: {"double_jump": bool, "dash": bool}
	double_jump_enabled = bool(options.get("double_jump", true))
	dash_enabled = bool(options.get("dash", true))
	if options.has("walk_speed"):
		walk_speed = float(options.get("walk_speed", walk_speed))
	if options.has("jump_height"):
		jump_height = float(options.get("jump_height", jump_height))
	_air_jumps_left = 1 if double_jump_enabled else 0
	if not dash_enabled:
		_dash_left = 0.0
		_dash_cooldown_left = 0.0


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled


# ---------------------------------------------------------------------------
# Оружие
# ---------------------------------------------------------------------------

func equip_weapon(data: Dictionary) -> void:
	## Надевает оружие. Пустой словарь — безоружный игрок.
	var clean: Dictionary = WeaponDefs.normalize(data)
	_cancel_attack()
	_weapon_data = clean
	_attack_buffer_left = 0.0
	weapon_changed.emit(_weapon_data.duplicate(true))
	queue_redraw()


func get_weapon() -> Dictionary:
	return _weapon_data.duplicate(true)


func has_weapon() -> bool:
	return not _weapon_data.is_empty()


func request_attack() -> void:
	## Ставит атаку в буфер; атака начнётся, когда позволят состояние и cooldown.
	if is_dead or not has_weapon():
		return
	_attack_buffer_left = ATTACK_BUFFER_TIME


func get_attack_phase() -> int:
	return _attack_phase


func get_attack_progress() -> float:
	if _attack_phase == AttackPhase.IDLE or _attack_total <= 0.0:
		return 0.0
	return clampf(_attack_elapsed / _attack_total, 0.0, 1.0)


func get_attack_cooldown_ratio() -> float:
	if not has_weapon():
		return 0.0
	var cooldown: float = maxf(float(_weapon_data.get("cooldown", 0.1)), 0.01)
	return clampf(_attack_cooldown_left / cooldown, 0.0, 1.0)


func is_attacking() -> bool:
	return _attack_phase != AttackPhase.IDLE


func reset_for_room(spawn_position: Vector2, grant_iframes: float = 0.35) -> void:
	## Переносит игрока в точку входа, обнуляет скорость и таймеры прыжка.
	## HP и счётчики забега не меняются.
	position = spawn_position
	velocity = Vector2.ZERO
	_coyote_left = 0.0
	_jump_buffer_left = 0.0
	_dash_left = 0.0
	_jump_cut_done = true
	_fall_reported = false
	_was_on_floor = false
	_step_timer = 0.0
	_was_in_water = false
	_cancel_attack()
	_attack_buffer_left = 0.0
	_attack_cooldown_left = 0.0
	_air_jumps_left = 1 if double_jump_enabled else 0
	if grant_iframes > 0.0:
		_iframes_left = maxf(_iframes_left, grant_iframes)


func revive(spawn_position: Vector2) -> void:
	## Полное возрождение для рестарта забега.
	is_dead = false
	hp = max_hp
	_iframes_left = GameConfig.INVULNERABILITY_TIME
	modulate.a = 1.0
	reset_for_room(spawn_position, 0.5)
	hp_changed.emit(hp, max_hp)


func grant_iframes(duration: float) -> void:
	_iframes_left = maxf(_iframes_left, duration)


# ---------------------------------------------------------------------------
# Физика
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_dead:
		velocity.x = move_toward(velocity.x, 0.0, GameConfig.FRICTION * delta)
		velocity.y = minf(velocity.y + GameConfig.GRAVITY * delta, GameConfig.MAX_FALL_SPEED)
		move_and_slide()
		return

	_tick_timers(delta)

	# Окружение: вода, лава, кислота, грязь под ногами, лёд под ногами.
	var env: Dictionary = {}
	if ctx != null and ctx.has_method("get_player_environment"):
		env = ctx.get_player_environment(position)
	var in_water: bool = bool(env.get("water", false))
	var in_lava: bool = bool(env.get("lava", false))
	var in_acid: bool = bool(env.get("acid", false))
	var in_liquid: bool = in_water or in_lava or in_acid
	var on_ground: bool = is_on_floor()
	var on_mud: bool = on_ground and bool(env.get("mud", false))
	var on_ice: bool = on_ground and bool(env.get("ice", false))
	var speed_cap: float = walk_speed
	if in_water:
		speed_cap *= GameConfig.WATER_SPEED_FACTOR
	if on_mud:
		speed_cap *= GameConfig.MUD_SPEED_FACTOR
	var accel: float = GameConfig.ACCELERATION
	var friction: float = GameConfig.FRICTION
	if on_ice:
		accel = GameConfig.ICE_ACCELERATION
		friction = GameConfig.ICE_FRICTION
	elif on_mud:
		accel *= GameConfig.MUD_ACCEL_FACTOR
	var gravity: float = GameConfig.GRAVITY * (GameConfig.WATER_GRAVITY_SCALE if in_water else 1.0)
	var max_fall: float = GameConfig.WATER_MAX_FALL_SPEED if in_water else GameConfig.MAX_FALL_SPEED
	var base_jump_velocity: float = sqrt(maxf(2.0 * gravity * jump_height, 0.0))
	var jump_impulse: float = base_jump_velocity * (GameConfig.WATER_JUMP_FACTOR if in_water else 1.0)

	var move_dir: float = 0.0
	var want_jump: bool = false
	var want_dash: bool = false
	var want_attack: bool = false
	if _input_enabled:
		move_dir = Input.get_axis("move_left", "move_right")
		want_jump = Input.is_action_just_pressed("jump")
		want_dash = Input.is_action_just_pressed("dash")
		want_attack = Input.is_action_just_pressed("attack")
	var jump_held: bool = _input_enabled and Input.is_action_pressed("jump")

	# Койот-тайм и запас воздушных прыжков обновляются, пока игрок на опоре.
	# В жидкости игрок плавает: прыжки не расходуются и можно плыть вверх.
	if is_on_floor() or in_liquid:
		_coyote_left = GameConfig.COYOTE_TIME
		_air_jumps_left = 1 if double_jump_enabled else 0

	if want_jump:
		_jump_buffer_left = GameConfig.JUMP_BUFFER_TIME
	if want_dash and can_dash():
		_start_dash(move_dir)

	if _dash_left > 0.0:
		_dash_left -= delta
		velocity.x = float(_dash_direction) * GameConfig.DASH_SPEED
		velocity.y = 0.0
		if _dash_left <= 0.0:
			# Плавный выход из рывка: сохраняем часть импульса, но не больше хода.
			velocity.x = clampf(velocity.x, -walk_speed, walk_speed) * 0.6
	else:
		var previous_facing: int = facing
		if absf(move_dir) > 0.01:
			if not is_attacking():
				facing = 1 if move_dir > 0.0 else -1
			velocity.x = move_toward(velocity.x, move_dir * speed_cap, accel * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		if facing != previous_facing:
			queue_redraw()

		# Буфер прыжка: в жидкости — плавание без ограничения, иначе земля/койот-тайм/воздушный.
		if _jump_buffer_left > 0.0:
			if in_liquid:
				_perform_jump(jump_impulse, false, false)
			elif _coyote_left > 0.0:
				_perform_jump(jump_impulse, false)
			elif _air_jumps_left > 0:
				_air_jumps_left -= 1
				_perform_jump(jump_impulse * GameConfig.DOUBLE_JUMP_FACTOR, true)
		# Удержание прыжка в жидкости — непрерывное всплытие.
		if in_liquid and jump_held and velocity.y > -jump_impulse * 0.55:
			velocity.y = -jump_impulse
			_jump_cut_done = false
			_coyote_left = 0.0

		# Переменная высота: отпускание кнопки один раз режет скорость подъёма.
		if not jump_held and not _jump_cut_done and velocity.y < 0.0:
			velocity.y *= GameConfig.JUMP_CUT_MULTIPLIER
			_jump_cut_done = true

		velocity.y = minf(velocity.y + gravity * delta, max_fall)

	var fall_speed_before: float = maxf(velocity.y, 0.0)
	move_and_slide()

	if is_on_floor():
		_coyote_left = GameConfig.COYOTE_TIME
		_air_jumps_left = 1 if double_jump_enabled else 0
		_jump_cut_done = true
		_fall_reported = false

	# Контекстные эффекты материалов и движения (всё через пул и кулдауны).
	var on_floor_now: bool = is_on_floor()
	if on_floor_now and not _was_on_floor and fall_speed_before > 120.0:
		_ctx_call("on_player_landed", [position, fall_speed_before])
	_was_on_floor = on_floor_now
	if on_floor_now and absf(velocity.x) > 90.0:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.22
			_ctx_call("on_player_step", [position])
	else:
		_step_timer = minf(_step_timer, 0.06)
	if in_water:
		if not _was_in_water:
			_ctx_call("on_player_enter_water", [position, maxf(fall_speed_before, velocity.y)])
		_ctx_call("on_player_in_water", [position])
	_was_in_water = in_water
	if on_ice and absf(velocity.x) > 120.0:
		_ctx_call("on_player_ice_slide", [position])
	if _dash_left > 0.0:
		_ctx_call("fx_play", ["dash_trail", position])

	_update_attack(delta, want_attack)

	if ctx != null and ctx.has_method("on_player_hazard"):
		if in_lava:
			ctx.on_player_hazard("lava", position)
		if in_acid:
			ctx.on_player_hazard("acid", position)

	_check_fall()


func _tick_timers(delta: float) -> void:
	_coyote_left = maxf(0.0, _coyote_left - delta)
	_jump_buffer_left = maxf(0.0, _jump_buffer_left - delta)
	_dash_cooldown_left = maxf(0.0, _dash_cooldown_left - delta)
	_iframes_left = maxf(0.0, _iframes_left - delta)
	if _iframes_left > 0.0:
		# Мигание в кадре неуязвимости; после него прозрачность возвращается.
		modulate.a = 0.45 if int(_iframes_left * 20.0) % 2 == 0 else 1.0
	elif modulate.a != 1.0:
		modulate.a = 1.0


func _update_attack(delta: float, want_attack: bool) -> void:
	_attack_cooldown_left = maxf(0.0, _attack_cooldown_left - delta)
	if want_attack:
		_attack_buffer_left = ATTACK_BUFFER_TIME
	else:
		_attack_buffer_left = maxf(0.0, _attack_buffer_left - delta)
	if _attack_phase == AttackPhase.IDLE:
		if _attack_buffer_left > 0.0 and _attack_cooldown_left <= 0.0 and not is_dashing() and has_weapon() and not is_dead:
			_start_attack()
		return
	_attack_elapsed += delta
	var windup: float = float(_weapon_data.get("windup", 0.1))
	var active_time: float = float(_weapon_data.get("active_time", 0.1))
	var next_phase: int = AttackPhase.WINDUP
	if _attack_elapsed >= windup + active_time:
		next_phase = AttackPhase.RECOVERY
	elif _attack_elapsed >= windup:
		next_phase = AttackPhase.ACTIVE
	if next_phase != _attack_phase:
		_enter_attack_phase(next_phase)
	if _attack_phase == AttackPhase.ACTIVE and str(_weapon_data.get("type", "")) != "bow":
		_process_melee_hits()
	if _attack_elapsed >= _attack_total:
		_finish_attack()
		return
	queue_redraw()


func _start_attack() -> void:
	_attack_phase = AttackPhase.WINDUP
	_attack_elapsed = 0.0
	_attack_total = maxf(float(_weapon_data.get("total_time", 0.4)), 0.05)
	_attack_buffer_left = 0.0
	_attack_cooldown_left = maxf(float(_weapon_data.get("cooldown", 0.3)), 0.05)
	_attack_hit_ids.clear()
	_attack_hit_count = 0
	_arrow_shot_done = false
	_set_hitbox_active(false)
	attack_started.emit(str(_weapon_data.get("type", "")))
	queue_redraw()


func _enter_attack_phase(phase: int) -> void:
	_attack_phase = phase
	if phase == AttackPhase.ACTIVE:
		var type_id: String = str(_weapon_data.get("type", ""))
		if type_id == "bow":
			_set_hitbox_active(false)
			if not _arrow_shot_done:
				_arrow_shot_done = true
				var dir: Vector2 = Vector2(float(facing), 0.0)
				var spawn_pos: Vector2 = position + Vector2(18.0 * float(facing), -4.0)
				_ctx_call("spawn_arrow", [spawn_pos, dir, _weapon_data.duplicate(true)])
		else:
			_prepare_melee_hitbox()
			_set_hitbox_active(true)
	else:
		_set_hitbox_active(false)
	queue_redraw()


func _finish_attack() -> void:
	var was_phase: int = _attack_phase
	_attack_phase = AttackPhase.IDLE
	_attack_elapsed = 0.0
	_attack_total = 0.0
	_set_hitbox_active(false)
	if was_phase != AttackPhase.IDLE:
		attack_finished.emit()
	queue_redraw()


func _cancel_attack() -> void:
	_attack_phase = AttackPhase.IDLE
	_attack_elapsed = 0.0
	_attack_total = 0.0
	_attack_hit_ids.clear()
	_attack_hit_count = 0
	_arrow_shot_done = false
	_set_hitbox_active(false)


func _set_hitbox_active(active: bool) -> void:
	if _weapon_hitbox == null:
		return
	_weapon_hitbox.monitoring = active
	if not active:
		_weapon_hitbox.position = Vector2.ZERO


func _prepare_melee_hitbox() -> void:
	if _weapon_hitbox == null or _weapon_shape == null:
		return
	var reach: float = maxf(float(_weapon_data.get("reach", 48.0)), 8.0)
	var width: float = maxf(float(_weapon_data.get("hit_width", 32.0)), 8.0)
	var shape: RectangleShape2D = _weapon_shape.shape as RectangleShape2D
	if shape == null:
		shape = RectangleShape2D.new()
		_weapon_shape.shape = shape
	shape.size = Vector2(reach, width)
	_weapon_hitbox.position = Vector2(float(facing) * (reach * 0.5 + 8.0), -4.0)


func _process_melee_hits() -> void:
	if _weapon_hitbox == null or not _weapon_hitbox.monitoring:
		return
	var max_targets: int = maxi(1, int(_weapon_data.get("pierce", 1)))
	if _attack_hit_count >= max_targets:
		return
	var bodies: Array = _weapon_hitbox.get_overlapping_bodies()
	for body in bodies:
		if _attack_hit_count >= max_targets:
			break
		if not is_instance_valid(body) or not (body is EnemyWalker):
			continue
		var id: int = body.get_instance_id()
		if _attack_hit_ids.has(id):
			continue
		_attack_hit_ids[id] = true
		_attack_hit_count += 1
		var enemy: EnemyWalker = body
		var hit_pos: Vector2 = enemy.position
		enemy.take_damage(int(_weapon_data.get("damage", 1)), position)
		if is_instance_valid(enemy) and enemy.has_method("apply_knockback"):
			var kb: float = float(_weapon_data.get("knockback", 0.0))
			enemy.apply_knockback(Vector2(float(facing) * kb, -kb * 0.25))
		_ctx_call("on_weapon_hit", [hit_pos])


func _perform_jump(impulse: float, is_air_jump: bool, spawn_fx: bool = true) -> void:
	velocity.y = -impulse
	_jump_buffer_left = 0.0
	_coyote_left = 0.0
	_jump_cut_done = false
	_dash_left = 0.0
	if not is_air_jump and spawn_fx:
		_ctx_call("on_player_jump", [position])
	jumped.emit(is_air_jump)


func _ctx_call(method: String, args: Array = []) -> void:
	if ctx != null and is_instance_valid(ctx) and ctx.has_method(method):
		ctx.callv(method, args)


func _start_dash(move_dir: float) -> void:
	_cancel_attack()
	_attack_buffer_left = 0.0
	_dash_direction = int(signf(move_dir)) if absf(move_dir) > 0.1 else facing
	facing = _dash_direction
	_dash_left = GameConfig.DASH_TIME
	_dash_cooldown_left = GameConfig.DASH_COOLDOWN
	_jump_buffer_left = 0.0
	_jump_cut_done = true
	queue_redraw()
	dash_started.emit(_dash_direction)


func _check_fall() -> void:
	if _fall_reported:
		return
	var below: bool = false
	if ctx != null and ctx.has_method("is_below_room"):
		below = bool(ctx.is_below_room(position.y))
	else:
		below = position.y > 2000.0
	if not below:
		return
	_fall_reported = true
	if ctx != null and ctx.has_method("on_player_fell"):
		ctx.on_player_fell()


# ---------------------------------------------------------------------------
# Урон, лечение, способности
# ---------------------------------------------------------------------------

func take_damage(amount: int, source_pos: Vector2 = Vector2.ZERO, knockback: bool = true) -> bool:
	## Возвращает true, если урон реально применён (не в i-frames).
	if is_dead or amount <= 0 or _iframes_left > 0.0:
		return false
	hp = maxi(0, hp - amount)
	_iframes_left = GameConfig.INVULNERABILITY_TIME
	_dash_left = 0.0
	_jump_cut_done = true

	# Отбрасывание от источника; если источник не задан — назад от взгляда.
	var away: float = 0.0
	if not source_pos.is_equal_approx(Vector2.ZERO) and not is_equal_approx(source_pos.x, position.x):
		away = signf(position.x - source_pos.x)
	if away == 0.0:
		away = -float(facing)
	if knockback:
		velocity = Vector2(away * GameConfig.KNOCKBACK_X, -GameConfig.KNOCKBACK_Y)

	hp_changed.emit(hp, max_hp)
	damaged.emit(amount, hp)
	if hp <= 0:
		is_dead = true
		_cancel_attack()
		if knockback:
			velocity = Vector2(away * GameConfig.KNOCKBACK_X * 0.6, -GameConfig.KNOCKBACK_Y)
		died.emit()
		if ctx != null and ctx.has_method("on_player_died"):
			ctx.on_player_died()
	return true


func heal(amount: int) -> bool:
	if is_dead or amount <= 0:
		return false
	var next_hp: int = mini(max_hp, hp + amount)
	if next_hp == hp:
		return false
	hp = next_hp
	hp_changed.emit(hp, max_hp)
	return true


func bounce(velocity_y: float = -380.0) -> void:
	## Отскок после прыжка на врага: не режется отпусканием прыжка,
	## возвращает один воздушный прыжок.
	velocity.y = velocity_y
	_dash_left = 0.0
	_jump_buffer_left = 0.0
	_jump_cut_done = true
	_fall_reported = false
	_air_jumps_left = maxi(_air_jumps_left, 1 if double_jump_enabled else 0)


func is_dashing() -> bool:
	return _dash_left > 0.0


func can_dash() -> bool:
	return dash_enabled and _dash_left <= 0.0 and _dash_cooldown_left <= 0.0


func get_dash_cooldown_ratio() -> float:
	## 1.0 — рывок недоступен, 0.0 — готов.
	if not dash_enabled:
		return 1.0
	return clampf(_dash_cooldown_left / GameConfig.DASH_COOLDOWN, 0.0, 1.0)


# ---------------------------------------------------------------------------
# Отрисовка (векторная, без ресурсов; перерисовка только при смене взгляда/рывка)
# ---------------------------------------------------------------------------

func _draw() -> void:
	# тень под ногами
	draw_circle(Vector2(0, 21), 12.0, Color(0.0, 0.0, 0.0, 0.22))
	var body_color: Color = Color("#2dd4bf")
	var body_dark: Color = Color("#0f766e")
	var skin: Color = Color("#f4c9a8")
	var accent: Color = Color("#f59e0b")
	var dark: Color = Color("#0f172a")
	# ноги
	draw_rect(Rect2(-9, 8, 7, 13), dark)
	draw_rect(Rect2(2, 8, 7, 13), dark)
	# туловище
	draw_rect(Rect2(-12, -9, 24, 21), body_color)
	draw_rect(Rect2(-12, 6, 24, 6), body_dark)
	# шарф
	draw_rect(Rect2(-9, -9, 18, 4), accent)
	# голова, капюшон, глаз
	draw_circle(Vector2(0, -16), 10.0, skin)
	draw_arc(Vector2(0, -16), 9.0, PI, TAU, 16, accent, 5.0)
	draw_circle(Vector2(4.0 * float(facing), -16), 1.8, dark)
	# рука со стороны взгляда
	if facing >= 0:
		draw_rect(Rect2(11, -4, 5, 9), skin)
	else:
		draw_rect(Rect2(-16, -4, 5, 9), skin)
	_draw_weapon(get_attack_progress(), _attack_phase)


func _draw_weapon(progress: float, phase: int) -> void:
	## Векторная отрисовка оружия и анимации удара. Не влияет на урон.
	if _weapon_data.is_empty():
		return
	var type_id: String = str(_weapon_data.get("type", "sword"))
	var reach: float = maxf(float(_weapon_data.get("reach", 48.0)), 12.0)
	var glow: Color = _weapon_data.get("color", Color("#cbd5e1")) if _weapon_data.get("color", null) is Color else Color("#cbd5e1")
	var ink: Color = Color("#f8fafc")
	var wood: Color = Color("#b45309")
	var hand: Vector2 = Vector2(12.0 * float(facing), -2.0)
	var windup: float = maxf(float(_weapon_data.get("windup", 0.1)), 0.001)
	var active_t: float = maxf(float(_weapon_data.get("active_time", 0.1)), 0.001)
	var recovery: float = maxf(float(_weapon_data.get("recovery", 0.1)), 0.001)
	var phase_local: float = 0.0
	var total_time: float = maxf(float(_weapon_data.get("total_time", 0.4)), 0.001)
	var elapsed: float = progress * total_time
	if phase == AttackPhase.WINDUP:
		phase_local = clampf(elapsed / windup, 0.0, 1.0)
	elif phase == AttackPhase.ACTIVE:
		phase_local = clampf((elapsed - windup) / active_t, 0.0, 1.0)
	elif phase == AttackPhase.RECOVERY:
		phase_local = clampf((elapsed - windup - active_t) / recovery, 0.0, 1.0)
	var facing_f: float = float(facing)
	match type_id:
		"spear":
			var thrust: float = 0.0
			if phase == AttackPhase.WINDUP:
				thrust = lerpf(0.0, -12.0, phase_local)
			elif phase == AttackPhase.ACTIVE:
				thrust = lerpf(-12.0, reach * 0.62, phase_local)
			elif phase == AttackPhase.RECOVERY:
				thrust = lerpf(reach * 0.62, 0.0, phase_local)
			var dir: Vector2 = Vector2(facing_f, 0.0)
			var tip: Vector2 = hand + dir * (reach * 0.55 + thrust)
			var butt: Vector2 = hand - dir * (14.0 - thrust * 0.2)
			draw_line(butt, tip, Color(glow.r, glow.g, glow.b, 0.35), 8.0)
			draw_line(butt, tip, wood, 3.0)
			var perp: Vector2 = Vector2(0.0, 1.0)
			draw_colored_polygon(PackedVector2Array([tip + dir * 14.0, tip + perp * 5.0, tip - perp * 5.0]), ink)
			draw_line(tip + dir * 14.0, tip, glow, 1.5)
			if phase == AttackPhase.ACTIVE:
				draw_line(tip, tip + dir * 20.0, Color(glow.r, glow.g, glow.b, 0.55), 4.0)
		"bow":
			var pull: float = 0.0
			if phase == AttackPhase.WINDUP:
				pull = lerpf(0.0, 14.0, phase_local)
			elif phase == AttackPhase.ACTIVE:
				pull = lerpf(14.0, 0.0, phase_local)
			var center: Vector2 = hand + Vector2(facing_f * 8.0, 0.0)
			var top: Vector2 = center + Vector2(0.0, -20.0)
			var bottom: Vector2 = center + Vector2(0.0, 20.0)
			var start_angle: float = -1.35 if facing >= 0 else PI - 1.35
			var end_angle: float = 1.35 if facing >= 0 else PI + 1.35
			draw_arc(center, 20.0, start_angle, end_angle, 18, Color(glow.r, glow.g, glow.b, 0.35), 7.0)
			draw_arc(center, 20.0, start_angle, end_angle, 18, wood, 3.5)
			var pull_point: Vector2 = hand - Vector2(facing_f * (4.0 + pull), 0.0)
			draw_line(top, pull_point, ink, 1.5)
			draw_line(bottom, pull_point, ink, 1.5)
			if phase == AttackPhase.WINDUP:
				draw_line(pull_point, hand + Vector2(facing_f * (22.0 + pull), 0.0), ink, 2.0)
				draw_colored_polygon(PackedVector2Array([hand + Vector2(facing_f * (26.0 + pull), 0.0), hand + Vector2(facing_f * (20.0 + pull), -3.0), hand + Vector2(facing_f * (20.0 + pull), 3.0)]), ink)
		_:
			var angle: float = deg_to_rad(-38.0)
			if phase == AttackPhase.WINDUP:
				angle = deg_to_rad(lerpf(-38.0, -118.0, phase_local))
			elif phase == AttackPhase.ACTIVE:
				angle = deg_to_rad(lerpf(-118.0, 62.0, phase_local))
			elif phase == AttackPhase.RECOVERY:
				angle = deg_to_rad(lerpf(62.0, -38.0, phase_local))
			var dir: Vector2 = Vector2(facing_f, 0.0).rotated(angle)
			var blade_len: float = maxf(reach * 0.72, 22.0)
			var base: Vector2 = hand + dir * 7.0
			var tip: Vector2 = hand + dir * blade_len
			var perp: Vector2 = dir.rotated(PI * 0.5)
			draw_line(base, tip, Color(glow.r, glow.g, glow.b, 0.35), 9.0)
			draw_line(base, tip, ink, 4.0)
			draw_line(base, tip, glow, 1.6)
			draw_line(hand - dir * 9.0, hand + dir * 2.0, wood, 4.5)
			draw_line(base - perp * 6.0, base + perp * 6.0, Color("#f59e0b"), 3.0)
			if phase == AttackPhase.ACTIVE:
				var swing_start: float = -118.0
				var swing_now: float = lerpf(-118.0, 62.0, phase_local)
				var start_vec: Vector2 = Vector2(facing_f, 0.0).rotated(deg_to_rad(swing_start))
				var end_vec: Vector2 = Vector2(facing_f, 0.0).rotated(deg_to_rad(swing_now))
				var arc_a: float = start_vec.angle()
				var arc_b: float = end_vec.angle()
				if facing < 0:
					arc_a = end_vec.angle()
					arc_b = start_vec.angle()
				draw_arc(hand, blade_len * 0.86, arc_a, arc_b, 14, Color(glow.r, glow.g, glow.b, 0.55), 5.0)
