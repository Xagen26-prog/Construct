class_name Boss
extends CharacterBody2D
## Босс «Пепельный страж»: конечный автомат, три фазы, шесть видов атак.
##
## Поведение описано данными (default_def): статы, атаки и фазы лежат в словаре,
## который можно переопределить через props.def_override. Формат совпадает со
## схемой существ из редактора врагов, поэтому позже определение можно брать из
## библиотеки существ без правок логики.
##
## Состояния: DORMANT → INTRO → CHASE → TELEGRAPH → ACTIVE → RECOVERY → CHASE …
## Особые: STAGGER (оглушение после удара о стену при рывке, босс уязвим),
## TRANSITION (смена фазы, неуязвим), DEAD.
##
## Связь с проектом (всё проверяется через has_method):
##   ctx.on_player_hit(amount, source_pos)  — урон игроку
##   ctx.fx_play(id, local_pos), ctx.fx_burst(local_pos, color, count) — эффекты
##   ctx.on_enemy_killed(local_pos)         — счётчик убийств
##   ctx.on_boss_fight_started(boss)        — например, запереть двери
##   ctx.on_boss_defeated(boss, on_death)   — например, открыть портал
## Награда: родитель (RoomRuntime) получает drop_loot(kind, amount, pos).

signal fight_started
signal hp_changed(hp: int, max_hp: int)
signal phase_changed(index: int, phase_name: String)
signal died

enum State { DORMANT, INTRO, CHASE, TELEGRAPH, ACTIVE, RECOVERY, STAGGER, TRANSITION, DEAD }

## Предупреждение любой атаки не бывает короче этого значения (честность).
const MIN_TELEGRAPH: float = 0.25
const MAX_ACTIVE_PROJECTILES: int = 24
const FLOOR_PROBE: float = 700.0

var ctx: Node = null
var def: Dictionary = {}
var hp: int = 40
var max_hp: int = 40
var damage_mult: float = 1.0
var phase_index: int = -1
var state: int = State.DORMANT

var _stats: Dictionary = {}
var _boss: Dictionary = {}
var _body_size: Vector2 = Vector2(56.0, 76.0)
var _player: Player = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _seeded: bool = false
var _auto_start: bool = true

var _state_time: float = 0.0
var _fight_time: float = 0.0
var _gap_left: float = 0.0
var _contact_cd: float = 0.0
var _hit_iframes: float = 0.0
var _flash_left: float = 0.0
var _facing: int = -1
var _invulnerable: bool = false
var _player_frozen: bool = false
var _enraged: bool = false

var _cur: Dictionary = {}
var _tel_total: float = 0.5
var _trans_total: float = 1.0
var _hit_done: bool = false
var _cooldowns: Dictionary = {}
var _enabled_attacks: Array = []
var _weights: Dictionary = {}
var _speed_mult: float = 1.0
var _tel_mult: float = 1.0
var _gap_mult: float = 1.0
var _phase_damage_mult: float = 1.0
var _tint: Color = Color.WHITE

var _charge_dir: int = 1
var _charge_dist: float = 0.0
var _jump_target_x: float = 0.0
var _jump_floor_y: float = 0.0
var _airborne_time: float = 0.0

var _proj_pool: ObjectPool = null
var _active_projectiles: Array = []
var _all_projectiles: Array = []
var _zones: Array = []


# ---------------------------------------------------------------------------
# Данные по умолчанию: босс «Пепельный страж», три фазы
# ---------------------------------------------------------------------------

static func default_def() -> Dictionary:
	return {
		"id": "ash_warden",
		"name": "Пепельный страж",
		"stats": {
			"hp": 40,
			"contact_damage": 1,
			"speed": 78.0,
			"armor": 0,
			"preferred_range": 70.0,
			"size": [56, 76],
			"stagger_time": 1.2,
			"stagger_damage_mult": 1.5,
			"stomp_damage": 3,
			"hit_iframes": 0.08,
			"damage_taken_mult": {},
		},
		"senses": {"aggro_range": 420.0, "vertical_range": 260.0},
		"boss": {
			"display_name": "Пепельный страж",
			"local_bar": true,
			"enrage_time": 150.0,
			"intro": {"duration": 1.6, "freeze_player": true},
		},
		"attack_gap": 0.9,
		"attacks": [
			{
				"id": "slam", "name": "Удар кулаком", "type": "melee",
				"weight": 3.0, "cooldown": 1.4, "min_range": 0.0, "max_range": 110.0,
				"requires": {"on_floor": true},
				"telegraph": {"time": 0.6, "color": "#fbbf24"},
				"active_time": 0.2, "recovery_time": 0.55, "damage": 2,
				"shape": {"type": "rect", "offset": [46, 6], "size": [84, 64]},
			},
			{
				"id": "fire_bolt", "name": "Огненный сгусток", "type": "projectile",
				"weight": 2.0, "cooldown": 1.8, "min_range": 140.0, "max_range": 800.0,
				"requires": {"on_floor": true},
				"telegraph": {"time": 0.5, "color": "#fb923c"},
				"active_time": 0.1, "recovery_time": 0.5, "damage": 1,
				"projectile": {
					"count": 1, "spread_deg": 0.0, "speed": 340.0, "gravity": 0.0,
					"lifetime": 3.0, "size": [20, 20], "spawn_offset": [30, -18],
					"aim": "player", "color": "#fb923c",
				},
			},
			{
				"id": "triple_bolt", "name": "Веер огня", "type": "projectile",
				"weight": 2.0, "cooldown": 3.0, "min_range": 140.0, "max_range": 800.0,
				"requires": {"on_floor": true},
				"telegraph": {"time": 0.6, "color": "#f97316"},
				"active_time": 0.1, "recovery_time": 0.6, "damage": 1,
				"projectile": {
					"count": 3, "spread_deg": 20.0, "speed": 320.0, "gravity": 0.0,
					"lifetime": 3.0, "size": [20, 20], "spawn_offset": [30, -18],
					"aim": "player", "color": "#f97316",
				},
			},
			{
				"id": "charge", "name": "Таран", "type": "charge",
				"weight": 2.0, "cooldown": 5.0, "min_range": 180.0, "max_range": 650.0,
				"requires": {"on_floor": true},
				"telegraph": {"time": 0.75, "color": "#ef4444"},
				"active_time": 0.0, "recovery_time": 0.5, "damage": 2,
				"charge": {"speed": 560.0, "max_distance": 420.0, "stun_on_wall": true},
			},
			{
				"id": "jump_slam", "name": "Прыжок с ударом", "type": "jump_slam",
				"weight": 2.0, "cooldown": 6.0, "min_range": 120.0, "max_range": 600.0,
				"requires": {"on_floor": true},
				"telegraph": {"time": 0.6, "color": "#f97316"},
				"active_time": 0.0, "recovery_time": 0.7, "damage": 2,
				"jump": {"speed": 760.0, "max_air_dx": 420.0},
				"shock": {
					"radius": 90.0, "wave_speed": 300.0, "wave_damage": 1,
					"wave_size": [34, 26], "wave_life": 1.4,
				},
			},
			{
				"id": "fire_rain", "name": "Огненный дождь", "type": "area",
				"weight": 2.0, "cooldown": 7.0, "min_range": 0.0, "max_range": 9999.0,
				"requires": {"on_floor": true},
				"telegraph": {"time": 0.8, "color": "#ef4444"},
				"active_time": 1.2, "recovery_time": 0.7, "damage": 1,
				"zones": {
					"count": 4, "spacing": 96.0, "size": [64, 150],
					"stagger": 0.35, "active": 0.5,
				},
			},
			{
				"id": "call_minions", "name": "Призыв", "type": "summon",
				"weight": 1.0, "cooldown": 12.0, "min_range": 0.0, "max_range": 9999.0,
				"requires": {"on_floor": true},
				"telegraph": {"time": 0.9, "color": "#a78bfa"},
				"active_time": 0.3, "recovery_time": 0.6, "damage": 0,
				"summon": {"count": 2, "max_alive": 3, "offsets": [[-90, 0], [90, 0]]},
			},
		],
		"phases": [
			{
				"id": "p1", "name": "Пробуждение", "trigger": {},
				"set": {
					"speed_mult": 1.0, "telegraph_mult": 1.0, "gap_mult": 1.0,
					"damage_mult": 1.0,
					"attacks_enabled": ["slam", "fire_bolt"],
					"attack_weights": {}, "tint": "#ffffff",
				},
			},
			{
				"id": "p2", "name": "Ярость", "trigger": {"hp_below": 0.66},
				"transition": {"duration": 1.4, "invulnerable": true},
				"set": {
					"speed_mult": 1.25, "telegraph_mult": 0.9, "gap_mult": 0.85,
					"damage_mult": 1.0,
					"attacks_enabled": ["slam", "fire_bolt", "triple_bolt", "charge"],
					"attack_weights": {"slam": 2.0}, "tint": "#ffd2b0",
				},
				"on_enter": {
					"summon": {"count": 2, "max_alive": 3, "offsets": [[-110, 0], [110, 0]]},
				},
			},
			{
				"id": "p3", "name": "Пепельная буря", "trigger": {"hp_below": 0.33},
				"transition": {"duration": 1.6, "invulnerable": true},
				"set": {
					"speed_mult": 1.45, "telegraph_mult": 0.85, "gap_mult": 0.6,
					"damage_mult": 1.0,
					"attacks_enabled": ["slam", "triple_bolt", "charge", "jump_slam", "fire_rain", "call_minions"],
					"attack_weights": {"slam": 1.0, "triple_bolt": 1.5}, "tint": "#ff9a9a",
				},
			},
		],
		"minion": {"speed": 95, "hp": 1, "damage": 1},
		"on_death": {"loot_kind": "relic", "loot_amount": 8},
	}


static func _merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var result: Dictionary = base.duplicate(true)
	for key in over.keys():
		if result.has(key) and result[key] is Dictionary and over[key] is Dictionary:
			result[key] = _merge(result[key], over[key])
		else:
			result[key] = over[key]
	return result


static func _vec(value: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return fallback


static func _col(value: Variant) -> Color:
	if value is Color:
		return value
	var text: String = str(value)
	if Color.html_is_valid(text):
		return Color.html(text)
	return Color.WHITE


# ---------------------------------------------------------------------------
# Настройка
# ---------------------------------------------------------------------------

func configure(override: Dictionary) -> void:
	def = _merge(default_def(), override)
	_stats = def["stats"]
	_boss = def["boss"]
	_body_size = _vec(_stats.get("size", [56, 76]), Vector2(56.0, 76.0))
	max_hp = maxi(1, int(_stats.get("hp", 40)))
	hp = max_hp


func apply_props(props: Dictionary) -> void:
	## Вызывается RoomRuntime до добавления в дерево.
	var override: Dictionary = props.get("def_override", {})
	configure(override)
	damage_mult = clampf(float(props.get("damage_mult", 1.0)), 0.25, 4.0)
	var hp_mult: float = clampf(float(props.get("hp_mult", 1.0)), 0.25, 10.0)
	max_hp = maxi(1, int(round(float(max_hp) * hp_mult)))
	hp = max_hp
	_auto_start = bool(props.get("auto_start", true))
	if props.has("seed"):
		set_seed(int(props["seed"]))


func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx


func set_seed(value: int) -> void:
	## Детерминированный выбор атак: вызывайте с seed забега, номером комнаты и индексом.
	_rng.seed = value
	_seeded = true


func _ready() -> void:
	if def.is_empty():
		configure({})
	collision_layer = GameConfig.PhysicsLayer.ENEMY
	collision_mask = GameConfig.PhysicsLayer.WORLD
	floor_snap_length = 6.0
	var shape_node: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = _body_size
	shape_node.shape = rectangle
	add_child(shape_node)
	# Стоим ногами на нижней границе клетки, а не центром в клетке.
	position.y -= maxf(0.0, (_body_size.y - float(GameConfig.CELL_SIZE)) * 0.5)
	add_to_group("boss")
	add_to_group("must_kill")
	if not _seeded:
		_rng.seed = hash(Vector2i(int(position.x), int(position.y)))
	_proj_pool = ObjectPool.new(_make_projectile)
	queue_redraw()


func _exit_tree() -> void:
	_freeze_player(false)
	_clear_hazards()
	for p in _all_projectiles:
		if is_instance_valid(p):
			p.queue_free()
	_all_projectiles.clear()


# ---------------------------------------------------------------------------
# Главный цикл
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		velocity.x = 0.0
		_apply_gravity(delta)
		move_and_slide()
		return
	_tick_timers(delta)
	_ensure_player()
	match state:
		State.DORMANT:
			_process_dormant()
		State.INTRO:
			_process_intro()
		State.CHASE:
			_process_chase(delta)
		State.TELEGRAPH:
			_process_telegraph()
		State.ACTIVE:
			_process_active(delta)
		State.RECOVERY:
			_process_recovery(delta)
		State.STAGGER:
			_process_stagger()
		State.TRANSITION:
			_process_transition()
	_apply_gravity(delta)
	move_and_slide()
	_check_contact()
	_update_modulate()
	queue_redraw()


func _tick_timers(delta: float) -> void:
	_state_time += delta
	_contact_cd = maxf(0.0, _contact_cd - delta)
	_hit_iframes = maxf(0.0, _hit_iframes - delta)
	_flash_left = maxf(0.0, _flash_left - delta)
	for key in _cooldowns.keys():
		_cooldowns[key] = maxf(0.0, float(_cooldowns[key]) - delta)
	if state != State.DORMANT and state != State.INTRO:
		_fight_time += delta
		var enrage_time: float = float(_boss.get("enrage_time", 0.0))
		if not _enraged and enrage_time > 0.0 and _fight_time >= enrage_time:
			_enraged = true
			_fx_burst(Color("#ef4444"), 16)


func _set_state(new_state: int) -> void:
	state = new_state
	_state_time = 0.0


func _apply_gravity(delta: float) -> void:
	if is_on_floor() and velocity.y >= 0.0:
		velocity.y = 0.0
	else:
		velocity.y = minf(velocity.y + GameConfig.GRAVITY * delta, GameConfig.MAX_FALL_SPEED)


func _ensure_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player


# ---------------------------------------------------------------------------
# Состояния
# ---------------------------------------------------------------------------

func start_fight() -> void:
	## Начало боя: по приближению игрока, по первому удару или снаружи (триггер арены).
	if state != State.DORMANT:
		return
	_ensure_player()
	_enter_phase(0, true)
	_invulnerable = true
	_set_state(State.INTRO)
	var intro: Dictionary = _boss.get("intro", {})
	if bool(intro.get("freeze_player", true)):
		_freeze_player(true)
	fight_started.emit()
	hp_changed.emit(hp, max_hp)
	if ctx != null and ctx.has_method("on_boss_fight_started"):
		ctx.on_boss_fight_started(self)


func _process_dormant() -> void:
	velocity.x = 0.0
	if not _auto_start or _player == null:
		return
	var senses: Dictionary = def.get("senses", {})
	var dx: float = absf(_player.global_position.x - global_position.x)
	var dy: float = absf(_player.global_position.y - global_position.y)
	if dx <= float(senses.get("aggro_range", 420.0)) and dy <= float(senses.get("vertical_range", 260.0)):
		start_fight()


func _process_intro() -> void:
	velocity.x = 0.0
	_face_player()
	var intro: Dictionary = _boss.get("intro", {})
	if _state_time >= float(intro.get("duration", 1.5)):
		_invulnerable = false
		_freeze_player(false)
		_gap_left = 0.6
		_set_state(State.CHASE)


func _process_chase(delta: float) -> void:
	_face_player()
	var dx: float = 0.0
	if _player != null:
		dx = _player.global_position.x - global_position.x
	var direction: int = 1 if dx > 0.0 else -1
	var speed: float = float(_stats.get("speed", 78.0)) * _speed_mult * (1.2 if _enraged else 1.0)
	if absf(dx) > float(_stats.get("preferred_range", 70.0)) and not _ledge_ahead(direction):
		velocity.x = float(direction) * speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, 1800.0 * delta)
	_gap_left -= delta
	if _gap_left <= 0.0 and _player != null:
		var attack: Dictionary = _pick_attack()
		if not attack.is_empty():
			_begin_attack(attack)


func _process_telegraph() -> void:
	velocity.x = 0.0
	if _state_time < _tel_total * 0.7:
		_face_player()
		if str(_cur.get("type", "")) == "charge":
			_charge_dir = _facing
	if _state_time >= _tel_total:
		_start_active()


func _process_active(delta: float) -> void:
	var kind: String = str(_cur.get("type", ""))
	match kind:
		"charge":
			_process_charge(delta)
			return
		"jump_slam":
			_process_jump(delta)
			return
		"melee":
			velocity.x = 0.0
			if not _hit_done and _shape_hits_player(_cur.get("shape", {})):
				_hit_done = true
				_damage_player(int(_cur.get("damage", 1)), global_position)
		_:
			velocity.x = 0.0
	if _state_time >= float(_cur.get("active_time", 0.2)):
		_end_attack()


func _process_recovery(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 2400.0 * delta)
	if _state_time >= float(_cur.get("recovery_time", 0.5)):
		_cur = {}
		_gap_left = float(def.get("attack_gap", 0.9)) * _gap_mult * (0.7 if _enraged else 1.0)
		_set_state(State.CHASE)


func _process_stagger() -> void:
	velocity.x = 0.0
	if _state_time >= float(_stats.get("stagger_time", 1.2)):
		_cur = {}
		_gap_left = 0.5
		_set_state(State.CHASE)


func _process_transition() -> void:
	velocity.x = 0.0
	if _state_time >= _trans_total:
		_invulnerable = false
		_gap_left = 0.5
		_set_state(State.CHASE)
		_check_phase_triggers()


# ---------------------------------------------------------------------------
# Атаки
# ---------------------------------------------------------------------------

func _pick_attack() -> Dictionary:
	var dist: float = absf(_player.global_position.x - global_position.x)
	var candidates: Array = []
	var total: float = 0.0
	for item in def.get("attacks", []):
		var attack: Dictionary = item
		var id: String = str(attack.get("id", ""))
		if not _enabled_attacks.has(id):
			continue
		if float(_cooldowns.get(id, 0.0)) > 0.0:
			continue
		if dist < float(attack.get("min_range", 0.0)) or dist > float(attack.get("max_range", 99999.0)):
			continue
		var requires: Dictionary = attack.get("requires", {})
		if bool(requires.get("on_floor", true)) and not is_on_floor():
			continue
		var weight: float = float(_weights.get(id, attack.get("weight", 1.0)))
		if weight <= 0.0:
			continue
		candidates.append([attack, weight])
		total += weight
	if candidates.is_empty():
		return {}
	var roll: float = _rng.randf() * total
	for entry in candidates:
		roll -= float(entry[1])
		if roll <= 0.0:
			return entry[0]
	return candidates[candidates.size() - 1][0]


func _begin_attack(attack: Dictionary) -> void:
	_cur = attack
	_hit_done = false
	var telegraph: Dictionary = attack.get("telegraph", {})
	_tel_total = maxf(float(telegraph.get("time", 0.5)) * _tel_mult, MIN_TELEGRAPH)
	_set_state(State.TELEGRAPH)
	match str(attack.get("type", "")):
		"charge":
			_face_player()
			_charge_dir = _facing
		"jump_slam":
			var cfg: Dictionary = attack.get("jump", {})
			var max_dx: float = float(cfg.get("max_air_dx", 420.0))
			var target_dx: float = 0.0
			if _player != null:
				target_dx = _player.global_position.x - global_position.x
			_jump_target_x = global_position.x + clampf(target_dx, -max_dx, max_dx)
			_jump_floor_y = _floor_y_at(_jump_target_x, global_position.y)
		"area":
			_spawn_rain_zones(attack)


func _start_active() -> void:
	_set_state(State.ACTIVE)
	_hit_done = false
	match str(_cur.get("type", "")):
		"projectile":
			_fire_projectiles(_cur)
		"charge":
			_charge_dist = 0.0
		"jump_slam":
			_launch_jump()
		"summon":
			_spawn_minions(_cur.get("summon", {}))


func _end_attack() -> void:
	_start_cooldown()
	velocity.x = 0.0
	_set_state(State.RECOVERY)


func _start_cooldown() -> void:
	if _cur.is_empty():
		return
	_cooldowns[str(_cur.get("id", ""))] = float(_cur.get("cooldown", 1.0))


func _process_charge(delta: float) -> void:
	var cfg: Dictionary = _cur.get("charge", {})
	velocity.x = float(_charge_dir) * float(cfg.get("speed", 560.0))
	_charge_dist += absf(velocity.x) * delta
	if not _hit_done and _body_hits_player():
		_hit_done = true
		_damage_player(int(_cur.get("damage", 2)), global_position)
	if is_on_wall() and _charge_dist > 24.0:
		if bool(cfg.get("stun_on_wall", true)):
			_enter_stagger()
		else:
			_end_attack()
	elif _charge_dist >= float(cfg.get("max_distance", 420.0)) or _ledge_ahead(_charge_dir):
		_end_attack()


func _enter_stagger() -> void:
	## Босс врезался в стену: короткое оглушение, получает повышенный урон.
	_start_cooldown()
	velocity.x = 0.0
	_fx_burst(Color("#e2e8f0"), 14)
	_set_state(State.STAGGER)


func _launch_jump() -> void:
	var cfg: Dictionary = _cur.get("jump", {})
	var jump_speed: float = float(cfg.get("speed", 760.0))
	var air_time: float = 2.0 * jump_speed / GameConfig.GRAVITY
	velocity = Vector2((_jump_target_x - global_position.x) / air_time, -jump_speed)
	_airborne_time = 0.0


func _process_jump(delta: float) -> void:
	_airborne_time += delta
	if _airborne_time > 0.15 and is_on_floor():
		_land_slam()


func _land_slam() -> void:
	var shock: Dictionary = _cur.get("shock", {})
	var feet: Vector2 = global_position + Vector2(0.0, _body_size.y * 0.5)
	if _circle_hits_player(feet, float(shock.get("radius", 90.0))):
		_damage_player(int(_cur.get("damage", 2)), global_position)
	_spawn_wave(feet, -1.0, shock)
	_spawn_wave(feet, 1.0, shock)
	_fx_burst(Color("#f97316"), 18)
	velocity.x = 0.0
	_end_attack()


func _spawn_wave(origin: Vector2, side: float, shock: Dictionary) -> void:
	var projectile: BossProjectile = _acquire_projectile()
	if projectile == null:
		return
	var wave_size: Vector2 = _vec(shock.get("wave_size", [34, 26]), Vector2(34.0, 26.0))
	var wave_speed: float = float(shock.get("wave_speed", 300.0))
	projectile.launch(
		origin + Vector2(side * 30.0, -wave_size.y * 0.5),
		Vector2(side * wave_speed, 0.0), 0.0,
		int(shock.get("wave_damage", 1)), float(shock.get("wave_life", 1.4)),
		wave_size, Color("#fb923c"), "wave"
	)


func _fire_projectiles(attack: Dictionary) -> void:
	var cfg: Dictionary = attack.get("projectile", {})
	var count: int = maxi(1, int(cfg.get("count", 1)))
	var step: float = deg_to_rad(float(cfg.get("spread_deg", 0.0)))
	var speed: float = float(cfg.get("speed", 340.0))
	var offset: Vector2 = _vec(cfg.get("spawn_offset", [30, -18]), Vector2(30.0, -18.0))
	var origin: Vector2 = global_position + Vector2(offset.x * float(_facing), offset.y)
	var base_angle: float = 0.0 if _facing > 0 else PI
	if str(cfg.get("aim", "player")) == "player" and _player != null:
		base_angle = (_player_center() - origin).angle()
	var bolt_size: Vector2 = _vec(cfg.get("size", [20, 20]), Vector2(20.0, 20.0))
	var color: Color = _col(cfg.get("color", "#fb923c"))
	for i in range(count):
		var angle: float = base_angle + (float(i) - float(count - 1) * 0.5) * step
		var projectile: BossProjectile = _acquire_projectile()
		if projectile == null:
			return
		projectile.launch(
			origin, Vector2.from_angle(angle) * speed, float(cfg.get("gravity", 0.0)),
			int(attack.get("damage", 1)), float(cfg.get("lifetime", 3.0)), bolt_size, color, "bolt"
		)
	_fx_burst(color, 6)


func _spawn_rain_zones(attack: Dictionary) -> void:
	var cfg: Dictionary = attack.get("zones", {})
	var count: int = maxi(1, int(cfg.get("count", 4)))
	var spacing: float = float(cfg.get("spacing", 96.0))
	var zone_size: Vector2 = _vec(cfg.get("size", [64, 150]), Vector2(64.0, 150.0))
	var stagger: float = float(cfg.get("stagger", 0.35))
	var center_x: float = global_position.x
	var from_y: float = global_position.y
	if _player != null:
		center_x = _player.global_position.x
		from_y = _player.global_position.y - 40.0
	for i in range(count):
		# Порядок: под игроком, затем по очереди справа и слева.
		var ring: int = int(ceil(float(i) / 2.0))
		var side: int = 0 if i == 0 else (1 if i % 2 == 1 else -1)
		var zone_x: float = center_x + float(side * ring) * spacing
		var zone: BossZone = BossZone.new()
		zone.boss = self
		zone.size = zone_size
		zone.delay = float(i) * stagger
		zone.tel = _tel_total
		zone.act = float(cfg.get("active", 0.5))
		zone.dmg = int(attack.get("damage", 1))
		get_parent().add_child(zone)
		zone.global_position = Vector2(zone_x, _floor_y_at(zone_x, from_y))
		_zones.append(zone)


func _spawn_minions(cfg: Dictionary) -> void:
	var max_alive: int = int(cfg.get("max_alive", 3))
	var alive: int = get_tree().get_nodes_in_group("boss_minion").size()
	var minion_def: Dictionary = def.get("minion", {})
	var offsets: Array = cfg.get("offsets", [[-90, 0], [90, 0]])
	var wanted: int = int(cfg.get("count", offsets.size()))
	var spawned: int = 0
	for item in offsets:
		if alive >= max_alive or spawned >= wanted:
			break
		var spot: Vector2 = global_position + _vec(item, Vector2.ZERO)
		if _point_blocked(spot):
			spot = global_position + Vector2(0.0, -30.0)
		var minion: EnemyWalker = EnemyWalker.new()
		var toward_player: bool = _player != null and _player.global_position.x > spot.x
		minion.apply_props({
			"speed": int(minion_def.get("speed", 95)),
			"hp": int(minion_def.get("hp", 1)),
			"damage": int(minion_def.get("damage", 1)),
			"direction": "right" if toward_player else "left",
			"range": 3,
		})
		get_parent().add_child(minion)
		minion.global_position = spot
		minion.add_to_group("boss_minion")
		if ctx != null:
			minion.bind_context(ctx)
		alive += 1
		spawned += 1
	_fx_burst(Color("#a78bfa"), 12)


# ---------------------------------------------------------------------------
# Фазы
# ---------------------------------------------------------------------------

func _resolve_enabled(value: Variant) -> Array:
	if value is Array and not (value as Array).is_empty():
		return value
	var ids: Array = []
	for item in def.get("attacks", []):
		ids.append(str((item as Dictionary).get("id", "")))
	return ids


func _enter_phase(index: int, silent: bool) -> void:
	var phases: Array = def.get("phases", [])
	if index < 0 or index >= phases.size():
		_enabled_attacks = _resolve_enabled([])
		return
	var phase: Dictionary = phases[index]
	var set_cfg: Dictionary = phase.get("set", {})
	phase_index = index
	_speed_mult = float(set_cfg.get("speed_mult", 1.0))
	_tel_mult = float(set_cfg.get("telegraph_mult", 1.0))
	_gap_mult = float(set_cfg.get("gap_mult", 1.0))
	_phase_damage_mult = float(set_cfg.get("damage_mult", 1.0))
	_enabled_attacks = _resolve_enabled(set_cfg.get("attacks_enabled", []))
	_weights = set_cfg.get("attack_weights", {})
	_tint = _col(set_cfg.get("tint", "#ffffff"))
	phase_changed.emit(index, str(phase.get("name", "")))
	if silent:
		return
	# Смена фазы прерывает текущую атаку, босс на время неуязвим и ревёт.
	var transition: Dictionary = phase.get("transition", {})
	_cur = {}
	_trans_total = maxf(0.1, float(transition.get("duration", 1.2)))
	_invulnerable = bool(transition.get("invulnerable", true))
	velocity.x = 0.0
	_set_state(State.TRANSITION)
	_fx_burst(Color("#fb923c"), 16)
	var on_enter: Dictionary = phase.get("on_enter", {})
	if on_enter.has("summon"):
		_spawn_minions(on_enter["summon"])


func _check_phase_triggers() -> void:
	var phases: Array = def.get("phases", [])
	var next_index: int = phase_index + 1
	if next_index >= phases.size() or state == State.DEAD:
		return
	var phase: Dictionary = phases[next_index]
	var trigger: Dictionary = phase.get("trigger", {})
	var ratio: float = float(hp) / float(max_hp)
	if trigger.has("hp_below") and ratio <= float(trigger["hp_below"]):
		_enter_phase(next_index, false)


# ---------------------------------------------------------------------------
# Урон
# ---------------------------------------------------------------------------

func take_damage(amount: int, from_pos: Vector2 = Vector2.ZERO, kind: String = "") -> void:
	## Совместим с вызовами оружия игрока take_damage(amount, from_pos).
	if state == State.DEAD or amount <= 0:
		return
	if state == State.DORMANT:
		start_fight()
		return
	if _invulnerable or _hit_iframes > 0.0:
		_fx_burst(Color("#94a3b8"), 4)
		return
	var dmg: int = maxi(1, amount - int(_stats.get("armor", 0)))
	var kind_mults: Dictionary = _stats.get("damage_taken_mult", {})
	if kind != "" and kind_mults.has(kind):
		dmg = maxi(1, int(round(float(dmg) * float(kind_mults[kind]))))
	if state == State.STAGGER:
		dmg = int(ceil(float(dmg) * float(_stats.get("stagger_damage_mult", 1.5))))
	hp = maxi(0, hp - dmg)
	_hit_iframes = float(_stats.get("hit_iframes", 0.08))
	_flash_left = 0.1
	hp_changed.emit(hp, max_hp)
	if ctx != null and ctx.has_method("fx_play"):
		ctx.fx_play("enemy_hit", position)
	if hp <= 0:
		_die()
		return
	_check_phase_triggers()


func _die() -> void:
	state = State.DEAD
	_invulnerable = true
	velocity.x = 0.0
	_freeze_player(false)
	_clear_hazards()
	if ctx != null and ctx.has_method("fx_play"):
		ctx.fx_play("enemy_death", position)
	_fx_burst(Color("#f97316"), 28)
	if ctx != null and ctx.has_method("on_enemy_killed"):
		ctx.on_enemy_killed(position)
	var on_death: Dictionary = def.get("on_death", {})
	var room: Node = get_parent()
	if room != null and room.has_method("drop_loot"):
		room.drop_loot(str(on_death.get("loot_kind", "relic")), int(on_death.get("loot_amount", 8)), position)
	if ctx != null and ctx.has_method("on_boss_defeated"):
		ctx.on_boss_defeated(self, on_death)
	died.emit()
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 1.2)
	tween.tween_callback(queue_free)


func _check_contact() -> void:
	if state == State.DORMANT or state == State.INTRO or state == State.TRANSITION or state == State.DEAD:
		return
	if _contact_cd > 0.0 or _player == null or not is_instance_valid(_player):
		return
	if not _body_rect().intersects(_player_rect()):
		return
	if _player.is_dashing():
		return
	# Прыжок сверху работает только пока босс оглушён.
	if state == State.STAGGER and _player.velocity.y > 40.0 and _player.global_position.y < global_position.y - _body_size.y * 0.25:
		take_damage(int(_stats.get("stomp_damage", 3)), _player.global_position, "stomp")
		_player.bounce(-GameConfig.STOMP_BOUNCE_VELOCITY)
		_contact_cd = 0.4
		return
	_damage_player(int(_stats.get("contact_damage", 1)), global_position)
	_contact_cd = 0.8


func _scaled(amount: int) -> int:
	return maxi(1, int(round(float(amount) * damage_mult * _phase_damage_mult)))


func _to_parent_local(global_pos: Vector2) -> Vector2:
	var parent_2d: Node2D = get_parent() as Node2D
	if parent_2d != null:
		return parent_2d.to_local(global_pos)
	return global_pos


func _damage_player(amount: int, from_global: Vector2) -> void:
	if _player == null or not is_instance_valid(_player) or amount <= 0:
		return
	var dmg: int = _scaled(amount)
	var source: Vector2 = _to_parent_local(from_global)
	var run_ctx: Object = ctx if ctx != null else _player.ctx
	if run_ctx != null and run_ctx.has_method("on_player_hit"):
		run_ctx.on_player_hit(dmg, source)
	else:
		_player.take_damage(dmg, source)


## Вызываются снарядами и зонами.
func projectile_hits_player(rect: Rect2, amount: int) -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	if not rect.intersects(_player_rect()):
		return false
	_damage_player(amount, rect.get_center())
	return true


func zone_hits_player(rect: Rect2, amount: int) -> bool:
	return projectile_hits_player(rect, amount)


# ---------------------------------------------------------------------------
# Снаряды
# ---------------------------------------------------------------------------

func _make_projectile() -> Node:
	var projectile: BossProjectile = BossProjectile.new()
	projectile.boss = self
	projectile.visible = false
	projectile.set_physics_process(false)
	get_parent().add_child(projectile)
	_all_projectiles.append(projectile)
	return projectile


func _acquire_projectile() -> BossProjectile:
	if _active_projectiles.size() >= MAX_ACTIVE_PROJECTILES or _proj_pool == null:
		return null
	var projectile: BossProjectile = _proj_pool.acquire()
	_active_projectiles.append(projectile)
	return projectile


func release_projectile(projectile: Node) -> void:
	if not _active_projectiles.has(projectile):
		return
	_active_projectiles.erase(projectile)
	projectile.call("deactivate")
	if _proj_pool != null:
		_proj_pool.release(projectile)


func _clear_hazards() -> void:
	for projectile in _active_projectiles.duplicate():
		release_projectile(projectile)
	for zone in _zones:
		if is_instance_valid(zone):
			zone.queue_free()
	_zones.clear()


# ---------------------------------------------------------------------------
# Геометрия и мир
# ---------------------------------------------------------------------------

func _face_player() -> void:
	if _player != null and is_instance_valid(_player):
		_facing = 1 if _player.global_position.x > global_position.x else -1


func _body_rect() -> Rect2:
	return Rect2(global_position - _body_size * 0.5, _body_size)


func _body_hits_player() -> bool:
	return _body_rect().grow(4.0).intersects(_player_rect())


func _player_rect() -> Rect2:
	if _player == null or not is_instance_valid(_player):
		return Rect2()
	var size: Vector2 = Vector2(28.0, 60.0)
	var offset: Vector2 = Vector2.ZERO
	var shape_node: CollisionShape2D = _player.get_node_or_null("BodyShape") as CollisionShape2D
	if shape_node != null:
		offset = shape_node.position
		if shape_node.shape is RectangleShape2D:
			size = (shape_node.shape as RectangleShape2D).size
	return Rect2(_player.global_position + offset - size * 0.5, size)


func _player_center() -> Vector2:
	return _player_rect().get_center()


func _shape_hits_player(shape: Dictionary) -> bool:
	var player_rect: Rect2 = _player_rect()
	if player_rect.size == Vector2.ZERO:
		return false
	var offset: Vector2 = _vec(shape.get("offset", [0, 0]))
	offset.x *= float(_facing)
	var center: Vector2 = global_position + offset
	if str(shape.get("type", "rect")) == "circle":
		return _circle_hits_player(center, float(shape.get("radius", 40.0)))
	var size: Vector2 = _vec(shape.get("size", [40, 40]), Vector2(40.0, 40.0))
	return Rect2(center - size * 0.5, size).intersects(player_rect)


func _circle_hits_player(center: Vector2, radius: float) -> bool:
	var player_rect: Rect2 = _player_rect()
	if player_rect.size == Vector2.ZERO:
		return false
	var closest: Vector2 = Vector2(
		clampf(center.x, player_rect.position.x, player_rect.end.x),
		clampf(center.y, player_rect.position.y, player_rect.end.y)
	)
	return center.distance_to(closest) <= radius


func _floor_y_at(x: float, from_y: float) -> float:
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		Vector2(x, from_y), Vector2(x, from_y + FLOOR_PROBE), GameConfig.PhysicsLayer.WORLD
	)
	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return from_y + _body_size.y * 0.5
	return float((hit["position"] as Vector2).y)


func _ledge_ahead(direction: int) -> bool:
	## true, если впереди обрыв: босс не сходит с платформы.
	if not is_on_floor():
		return false
	var probe: Vector2 = global_position + Vector2(
		float(direction) * (_body_size.x * 0.5 + 8.0), _body_size.y * 0.5 - 4.0
	)
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		probe, probe + Vector2(0.0, 40.0), GameConfig.PhysicsLayer.WORLD
	)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _point_blocked(point: Vector2) -> bool:
	var query: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = GameConfig.PhysicsLayer.WORLD
	return not get_world_2d().direct_space_state.intersect_point(query, 1).is_empty()


func _freeze_player(freeze: bool) -> void:
	if freeze == _player_frozen:
		return
	_player_frozen = freeze
	if _player != null and is_instance_valid(_player) and _player.has_method("set_input_enabled"):
		_player.set_input_enabled(not freeze)


func _fx_burst(color: Color, count: int) -> void:
	if ctx != null and ctx.has_method("fx_burst"):
		ctx.fx_burst(position + Vector2(0.0, -20.0), color, count)


# ---------------------------------------------------------------------------
# Отрисовка (векторная; спрайты подключит редактор существ)
# ---------------------------------------------------------------------------

func _update_modulate() -> void:
	if state == State.DEAD:
		return
	var color: Color = _tint
	if _flash_left > 0.0:
		color = Color(1.0, 0.65, 0.65)
	elif state == State.TELEGRAPH and not _cur.is_empty():
		var telegraph: Dictionary = _cur.get("telegraph", {})
		var pulse: float = 0.25 + 0.25 * sin(_state_time * 28.0)
		color = _tint.lerp(_col(telegraph.get("color", "#fbbf24")), pulse)
	elif state == State.STAGGER:
		color = Color(0.75, 0.85, 1.0)
	elif state == State.TRANSITION:
		color = _tint.lerp(Color("#fb923c"), 0.35 + 0.3 * sin(_state_time * 20.0))
	elif _enraged:
		color = _tint.lerp(Color("#ef4444"), 0.25)
	modulate = Color(color.r, color.g, color.b, modulate.a)


func _draw() -> void:
	_draw_telegraph()
	_draw_body()
	_draw_bar()


func _draw_telegraph() -> void:
	if state != State.TELEGRAPH or _cur.is_empty():
		return
	var k: float = clampf(_state_time / maxf(_tel_total, 0.01), 0.0, 1.0)
	var telegraph: Dictionary = _cur.get("telegraph", {})
	var color: Color = _col(telegraph.get("color", "#fbbf24"))
	match str(_cur.get("type", "")):
		"melee":
			var shape: Dictionary = _cur.get("shape", {})
			var offset: Vector2 = _vec(shape.get("offset", [46, 6]), Vector2(46.0, 6.0))
			offset.x *= float(_facing)
			var size: Vector2 = _vec(shape.get("size", [84, 64]), Vector2(84.0, 64.0))
			var area: Rect2 = Rect2(offset - size * 0.5, size)
			draw_rect(area, Color(color, 0.10 + 0.30 * k))
			draw_rect(area, Color(color, 0.8), false, 2.0)
		"charge":
			var cfg: Dictionary = _cur.get("charge", {})
			var feet_y: float = _body_size.y * 0.5 - 4.0
			var tip: Vector2 = Vector2(float(_charge_dir) * float(cfg.get("max_distance", 420.0)), feet_y)
			draw_line(Vector2(0.0, feet_y), tip, Color(color, 0.30 + 0.50 * k), 6.0)
			draw_line(tip, tip + Vector2(-float(_charge_dir) * 18.0, -12.0), Color(color, 0.8), 4.0)
			draw_line(tip, tip + Vector2(-float(_charge_dir) * 18.0, 12.0), Color(color, 0.8), 4.0)
		"jump_slam":
			var shock: Dictionary = _cur.get("shock", {})
			var radius: float = float(shock.get("radius", 90.0))
			var landing: Vector2 = to_local(Vector2(_jump_target_x, _jump_floor_y))
			draw_arc(landing, radius, 0.0, TAU, 32, Color(color, 0.8), 3.0)
			draw_circle(landing, radius * k, Color(color, 0.18))
		"projectile":
			if _player != null:
				draw_line(Vector2(0.0, -18.0), to_local(_player_center()), Color(color, 0.35 * k), 2.0)
		_:
			draw_arc(Vector2.ZERO, 50.0 + 20.0 * k, 0.0, TAU, 32, Color(color, 0.7), 3.0)


func _draw_body() -> void:
	var stone: Color = Color("#475569")
	var dark: Color = Color("#1e293b")
	var ember: Color = Color("#f97316")
	var f: float = float(_facing)
	var tel_k: float = 0.0
	if state == State.TELEGRAPH:
		tel_k = clampf(_state_time / maxf(_tel_total, 0.01), 0.0, 1.0)
	# ноги и корпус
	draw_rect(Rect2(-20.0, 18.0, 16.0, 20.0), dark)
	draw_rect(Rect2(4.0, 18.0, 16.0, 20.0), dark)
	draw_rect(Rect2(-26.0, -24.0, 52.0, 46.0), stone)
	draw_rect(Rect2(-26.0, 12.0, 52.0, 10.0), stone.darkened(0.3))
	# раскалённое ядро в груди
	var glow: float = 0.55 + 0.25 * sin(float(Time.get_ticks_msec()) * 0.006)
	draw_circle(Vector2(0.0, -2.0), 13.0, Color(ember, 0.25 * glow))
	draw_circle(Vector2(0.0, -2.0), 8.0, ember)
	draw_circle(Vector2(0.0, -2.0), 3.5, Color("#fef3c7"))
	# плечи
	draw_rect(Rect2(-36.0, -32.0, 18.0, 20.0), stone.lightened(0.1))
	draw_rect(Rect2(18.0, -32.0, 18.0, 20.0), stone.lightened(0.1))
	# передняя рука: поднимается в замахе, опускается в ударе
	var arm_y: float = -10.0
	if state == State.TELEGRAPH:
		arm_y = -10.0 - 34.0 * tel_k
	elif state == State.ACTIVE:
		arm_y = 8.0
	draw_rect(Rect2(f * 30.0 - 8.0, arm_y, 16.0, 34.0), stone.darkened(0.15))
	draw_rect(Rect2(f * 30.0 - 9.0, arm_y + 28.0, 18.0, 12.0), ember.darkened(0.3))
	# голова, рога, глаза
	draw_rect(Rect2(-15.0, -52.0, 30.0, 26.0), stone.lightened(0.2))
	draw_colored_polygon(PackedVector2Array([Vector2(-15.0, -52.0), Vector2(-9.0, -66.0), Vector2(-4.0, -52.0)]), dark)
	draw_colored_polygon(PackedVector2Array([Vector2(4.0, -52.0), Vector2(9.0, -66.0), Vector2(15.0, -52.0)]), dark)
	draw_rect(Rect2(-9.0 + f * 3.0, -44.0, 7.0, 5.0), ember)
	draw_rect(Rect2(2.0 + f * 3.0, -44.0, 7.0, 5.0), ember)


func _draw_bar() -> void:
	if not bool(_boss.get("local_bar", true)):
		return
	if state == State.DORMANT or state == State.DEAD:
		return
	var ratio: float = clampf(float(hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
	draw_rect(Rect2(-40.0, -78.0, 80.0, 7.0), Color(0.05, 0.08, 0.14, 0.85))
	draw_rect(Rect2(-39.0, -77.0, 78.0 * ratio, 5.0), Color("#f87171"))
	# засечки порогов фаз
	for item in def.get("phases", []):
		var trigger: Dictionary = (item as Dictionary).get("trigger", {})
		if trigger.has("hp_below"):
			var x: float = -39.0 + 78.0 * float(trigger["hp_below"])
			draw_line(Vector2(x, -78.0), Vector2(x, -70.0), Color("#e2e8f0"), 1.0)


# ---------------------------------------------------------------------------
# Вспомогательные узлы: снаряд и зона огня
# ---------------------------------------------------------------------------

class BossProjectile extends Node2D:
	var boss: Node = null
	var vel: Vector2 = Vector2.ZERO
	var grav: float = 0.0
	var dmg: int = 1
	var life: float = 0.0
	var size: Vector2 = Vector2(18.0, 18.0)
	var color: Color = Color("#fb923c")
	var kind: String = "bolt"
	var active: bool = false

	func launch(pos: Vector2, v: Vector2, g: float, damage: int, lifetime: float, sz: Vector2, col: Color, p_kind: String) -> void:
		global_position = pos
		vel = v
		grav = g
		dmg = damage
		life = lifetime
		size = sz
		color = col
		kind = p_kind
		active = true
		visible = true
		set_physics_process(true)
		queue_redraw()

	func deactivate() -> void:
		active = false
		visible = false
		set_physics_process(false)

	func _physics_process(delta: float) -> void:
		if not active:
			return
		if boss == null or not is_instance_valid(boss):
			queue_free()
			return
		var from: Vector2 = global_position
		vel.y += grav * delta
		var to: Vector2 = from + vel * delta
		life -= delta
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, to, GameConfig.PhysicsLayer.WORLD)
		if not get_world_2d().direct_space_state.intersect_ray(query).is_empty():
			boss.call("release_projectile", self)
			return
		global_position = to
		if bool(boss.call("projectile_hits_player", Rect2(to - size * 0.5, size), dmg)) or life <= 0.0:
			boss.call("release_projectile", self)

	func _draw() -> void:
		if kind == "wave":
			draw_rect(Rect2(-size.x * 0.5, -size.y * 0.5, size.x, size.y), Color(color, 0.85))
			draw_rect(Rect2(-size.x * 0.25, -size.y * 0.5, size.x * 0.5, size.y * 0.6), Color("#fef3c7"))
			return
		draw_circle(Vector2.ZERO, size.x * 0.5 + 3.0, Color(color, 0.25))
		draw_circle(Vector2.ZERO, size.x * 0.5, color)
		draw_circle(Vector2.ZERO, size.x * 0.25, Color("#fef3c7"))


class BossZone extends Node2D:
	## Столб огня: сначала предупреждение на полу, затем удар.
	var boss: Node = null
	var size: Vector2 = Vector2(64.0, 150.0)
	var delay: float = 0.0
	var tel: float = 0.8
	var act: float = 0.5
	var dmg: int = 1
	var t: float = 0.0
	var hit_done: bool = false

	func _physics_process(delta: float) -> void:
		t += delta
		if boss == null or not is_instance_valid(boss) or t >= delay + tel + act:
			queue_free()
			return
		if not hit_done and t >= delay + tel:
			var area: Rect2 = Rect2(global_position + Vector2(-size.x * 0.5, -size.y), size)
			if bool(boss.call("zone_hits_player", area, dmg)):
				hit_done = true
		queue_redraw()

	func _draw() -> void:
		if t < delay:
			return
		var w: float = size.x
		var h: float = size.y
		if t < delay + tel:
			var k: float = clampf((t - delay) / maxf(tel, 0.01), 0.0, 1.0)
			draw_rect(Rect2(-w * 0.5, -h, w, h), Color(1.0, 0.25, 0.1, 0.10 + 0.25 * k))
			draw_rect(Rect2(-w * 0.5, -h, w, h), Color(1.0, 0.4, 0.2, 0.6), false, 2.0)
			draw_rect(Rect2(-w * 0.5, -6.0, w * k, 6.0), Color(1.0, 0.8, 0.3, 0.9))
		else:
			var k2: float = clampf((t - delay - tel) / maxf(act, 0.01), 0.0, 1.0)
			draw_rect(Rect2(-w * 0.5, -h, w, h), Color(1.0, 0.55, 0.12, 0.9 - 0.4 * k2))
			draw_rect(Rect2(-w * 0.25, -h * 0.8, w * 0.5, h * 0.8), Color(1.0, 0.9, 0.4, 0.8 - 0.5 * k2))
