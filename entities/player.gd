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
	if _input_enabled:
		move_dir = Input.get_axis("move_left", "move_right")
		want_jump = Input.is_action_just_pressed("jump")
		want_dash = Input.is_action_just_pressed("dash")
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
