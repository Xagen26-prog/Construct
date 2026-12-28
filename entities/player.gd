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
## Сумка, экипировка и характеристики.
signal stats_changed(stats: Dictionary)
signal inventory_changed
signal active_slot_changed(slot: String)

const ATTACK_BUFFER_TIME: float = 0.10
## Предел скорости падения при скольжении по стене.
const WALL_SLIDE_MAX_FALL: float = 90.0
enum AttackPhase { IDLE = 0, WINDUP = 1, ACTIVE = 2, RECOVERY = 3 }

## Узел векторной заглушки героя: лежит под ProcAnim и анимируется вместе с ним.
class HeroFallbackDraw extends Node2D:
	var player: Player = null
	func _draw() -> void:
		if player != null:
			player._draw_fallback(self)

var ctx: Object = null
var max_hp: int = GameConfig.PLAYER_MAX_HP
var hp: int = GameConfig.PLAYER_MAX_HP
var double_jump_enabled: bool = true
var dash_enabled: bool = true
## Сумка и экипировка персонажа. Создаются в _ready.
var bag: Bag = null
var equipment: Equipment = null
var auto_equip: bool = true
## Быстрые слоты оружия: номер (3..9) -> id предмета в сумке.
var quick_slots: Dictionary = {}
## Скорость ходьбы и высота прыжка (настраиваются в инспекторе).
@export var walk_speed: float = GameConfig.MOVE_SPEED
@export var jump_height: float = GameConfig.JUMP_HEIGHT_PX
var facing: int = 1
var is_dead: bool = false
## Внешность героя: узлы создаются в _ready, если их нет в сцене.
var visual: Node2D = null
var _proc_anim: ProcAnim = null
var _fallback_draw: HeroFallbackDraw = null
var _wall_sliding: bool = false
var body_sprite: AnimatedSprite2D = null
var weapon_pivot: Node2D = null
var weapon_sprite: Sprite2D = null
var hero_collision_size: Vector2 = GameConfig.PLAYER_SIZE
var hero_config: Dictionary = {}
var hero_sprite_scale: float = 1.0
var hero_sprite_offset: Vector2 = Vector2.ZERO
var hero_muzzle: Vector2 = Vector2.ZERO  ## точка вылета стрелы относительно героя (px, x зеркалится по взгляду)
var hero_smoothing_linear: bool = false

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
var _attack_in_air: bool = false
var _attack_style: Dictionary = {}
var attack_effect_spawn_count: int = 0
var _attack_elapsed: float = 0.0
var _attack_total: float = 0.0
var _attack_cooldown_left: float = 0.0
var _attack_buffer_left: float = 0.0
var _attack_hit_ids: Dictionary = {}
var _attack_hit_count: int = 0
var _arrow_shot_done: bool = false
var _weapon_hitbox: Area2D = null
var _weapon_shape: CollisionShape2D = null
# --- Экипировка, переключение оружия и характеристики ---
var _stats: Dictionary = {}
var _base_walk_speed: float = GameConfig.MOVE_SPEED
var _base_jump_height: float = GameConfig.JUMP_HEIGHT_PX
var _base_double_jump: bool = true
var _base_dash: bool = true
var _pending_weapon_slot: String = ""
var _weapon_switch_lock: float = 0.0
var _block_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _crit_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _magnet_timer: float = 0.0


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
		rectangle.size = hero_collision_size
		body_shape.shape = rectangle
		add_child(body_shape)
	add_to_group("player")
	_ensure_visual_nodes()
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
	_base_walk_speed = walk_speed
	_base_jump_height = jump_height
	_base_double_jump = double_jump_enabled
	_base_dash = dash_enabled
	_block_rng.seed = 20261220
	_crit_rng.seed = 77123
	_ensure_inventory()
	_apply_stats(PlayerStats.compute(equipment, _base_walk_speed, _base_jump_height), false)
	_air_jumps_left = 1 if double_jump_enabled else 0
	queue_redraw()


# ---------------------------------------------------------------------------
# Настройка и сброс
# ---------------------------------------------------------------------------

func bind_context(p_context: Object) -> void:
	ctx = p_context


func configure(options: Dictionary) -> void:
	## options: {"double_jump": bool, "dash": bool, "walk_speed": float, "jump_height": float}
	_base_double_jump = bool(options.get("double_jump", true))
	_base_dash = bool(options.get("dash", true))
	double_jump_enabled = _base_double_jump
	dash_enabled = _base_dash
	if options.has("walk_speed"):
		walk_speed = float(options.get("walk_speed", walk_speed))
	if options.has("jump_height"):
		jump_height = float(options.get("jump_height", jump_height))
	_base_walk_speed = walk_speed
	_base_jump_height = jump_height
	_ensure_inventory()
	_apply_stats(PlayerStats.compute(equipment, _base_walk_speed, _base_jump_height), false)
	_air_jumps_left = 1 if double_jump_enabled else 0
	if not dash_enabled:
		_dash_left = 0.0
		_dash_cooldown_left = 0.0


func _ensure_inventory() -> void:
	if bag == null:
		bag = Bag.new()
	if equipment == null:
		equipment = Equipment.new(bag)
	if not equipment.changed.is_connected(_on_equipment_changed):
		equipment.changed.connect(_on_equipment_changed)
	if not equipment.active_weapon_changed.is_connected(_on_active_weapon_changed):
		equipment.active_weapon_changed.connect(_on_active_weapon_changed)
	if not bag.changed.is_connected(_on_bag_changed):
		bag.changed.connect(_on_bag_changed)
	if _stats.is_empty():
		_stats = PlayerStats.compute(equipment, _base_walk_speed, _base_jump_height)


func get_stats() -> Dictionary:
	return _stats.duplicate(true)


func has_gear_effect(effect_id: String) -> bool:
	return bool(_stats.get(effect_id, false))


func apply_stats(stats: Dictionary) -> void:
	_apply_stats(stats, true)


func _apply_stats(stats: Dictionary, emit_hp: bool) -> void:
	_stats = stats.duplicate(true)
	var old_max: int = max_hp
	walk_speed = maxf(float(stats.get("walk_speed", _base_walk_speed)), 10.0)
	jump_height = maxf(float(stats.get("jump_height", _base_jump_height)), 10.0)
	var new_max: int = maxi(1, int(stats.get("max_hp", GameConfig.PLAYER_MAX_HP)))
	max_hp = new_max
	if new_max > old_max:
		hp = mini(new_max, hp + (new_max - old_max))
	elif hp > new_max:
		hp = new_max
	double_jump_enabled = _base_double_jump or bool(stats.get("double_jump_effect", false))
	dash_enabled = _base_dash or bool(stats.get("dash_effect", false))
	_air_jumps_left = 1 if double_jump_enabled else 0
	if not dash_enabled:
		_dash_left = 0.0
		_dash_cooldown_left = 0.0
	_refresh_active_weapon()
	stats_changed.emit(get_stats())
	if emit_hp:
		hp_changed.emit(hp, max_hp)


func _on_equipment_changed() -> void:
	apply_stats(PlayerStats.compute(equipment, _base_walk_speed, _base_jump_height))
	inventory_changed.emit()


func _on_active_weapon_changed(_item: Dictionary) -> void:
	_refresh_active_weapon()
	inventory_changed.emit()


func _on_bag_changed() -> void:
	inventory_changed.emit()


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled


# ---------------------------------------------------------------------------
# Оружие
# ---------------------------------------------------------------------------

func equip_weapon(data: Dictionary) -> void:
	## Совместимость со старым API: кладёт оружие в слот напрямую, без сумки.
	## Пустой словарь — безоружный игрок.
	_ensure_inventory()
	_cancel_attack()
	_pending_weapon_slot = ""
	_attack_buffer_left = 0.0
	if data.is_empty():
		if equipment != null:
			if not equipment.get_slot("melee").is_empty():
				equipment.drop_slot("melee")
			if not equipment.get_slot("ranged").is_empty():
				equipment.drop_slot("ranged")
			equipment.force_active_slot("melee")
		_refresh_active_weapon()
		return
	var item: Dictionary = GearDefs.from_weapon_data(data)
	if item.is_empty():
		return
	var slot: String = "ranged" if str(item.get("slot_type", "melee")) == "ranged" else "melee"
	equipment.force_equip_item(item, slot)
	equipment.force_active_slot(slot)
	_refresh_active_weapon()


func _build_effective_weapon() -> Dictionary:
	if equipment == null:
		return {}
	var item: Dictionary = equipment.get_active_item()
	if item.is_empty():
		return {}
	var base: Variant = item.get("weapon", {})
	if not (base is Dictionary) or (base as Dictionary).is_empty():
		return {}
	var data: Dictionary = (base as Dictionary).duplicate(true)
	var damage_pct: float = float(_stats.get("damage_pct", 0.0))
	var attack_speed_pct: float = float(_stats.get("attack_speed_pct", 0.0))
	data["damage"] = maxi(1, int(round(float(data.get("damage", 1)) * (1.0 + damage_pct / 100.0))))
	var speed_mult: float = maxf(1.0 + attack_speed_pct / 100.0, 0.2)
	var windup: float = float(data.get("windup", 0.1)) / speed_mult
	var active_time: float = float(data.get("active_time", 0.1))
	var recovery: float = float(data.get("recovery", 0.1)) / speed_mult
	data["windup"] = windup
	data["active_time"] = active_time
	data["recovery"] = recovery
	data["total_time"] = windup + active_time + recovery
	data["gear_id"] = int(item.get("id", 0))
	data["attack_style"] = str(item.get("attack_style", ""))
	data["gear_slot"] = equipment.active_weapon_slot
	data["name"] = str(item.get("name", data.get("name", "")))
	data["rarity"] = str(item.get("rarity", "common"))
	data["rarity_title"] = GearDefs.rarity_title(str(item.get("rarity", "common")))
	data["color"] = GearDefs.rarity_color(str(item.get("rarity", "common")))
	data["crit_chance"] = float(_stats.get("crit_chance", 0.0))
	return data


func _refresh_active_weapon() -> void:
	var next_data: Dictionary = _build_effective_weapon()
	if next_data == _weapon_data:
		return
	_weapon_data = next_data
	_update_weapon_sprite_texture()
	if _weapon_data.is_empty() and _attack_phase != AttackPhase.IDLE:
		_cancel_attack()
	weapon_changed.emit(_weapon_data.duplicate(true))
	queue_redraw()


func get_weapon() -> Dictionary:
	return _weapon_data.duplicate(true)


func has_weapon() -> bool:
	return not _weapon_data.is_empty()


func _own_attack_anim() -> Dictionary:
	var anim_name: String = "attack_" + str(_weapon_data.get("type", "sword"))
	for a in hero_config.get("animations", []):
		if a is Dictionary and str((a as Dictionary).get("name", "")) == anim_name:
			return a
	return {}


func _weapon_art_in_sheet() -> bool:
	## Если для оружия загружен свой лист атаки (attack_<тип> с sheet), оружие уже нарисовано в кадрах:
	## векторное оружие и спрайт оружия не рисуем.
	if _weapon_data.is_empty() or body_sprite == null or body_sprite.sprite_frames == null:
		return false
	var anim_name: String = "attack_" + str(_weapon_data.get("type", "sword"))
	if not body_sprite.sprite_frames.has_animation(anim_name):
		return false
	for a in hero_config.get("animations", []):
		if a is Dictionary and str((a as Dictionary).get("name", "")) == anim_name and str((a as Dictionary).get("sheet", "")) != "":
			return true
	return false


func get_active_slot() -> String:
	return equipment.active_weapon_slot if equipment != null else "melee"


func get_quick_slot_item(number: int) -> Dictionary:
	if number < 3 or number > 9:
		return {}
	if bag == null or equipment == null:
		return {}
	if not quick_slots.has(number):
		return {}
	var id: int = int(quick_slots.get(number, -1))
	var item: Dictionary = bag.get_item(id)
	if item.is_empty():
		item = equipment.find_item(id)
	return item


func assign_quick_slot(item_id: int, number: int) -> bool:
	## Назначает оружие из сумки (или надетое) на быстрый слот 3..9.
	if number < 3 or number > 9 or bag == null or equipment == null:
		return false
	var item: Dictionary = bag.get_item(item_id)
	if item.is_empty():
		item = equipment.find_item(item_id)
	if item.is_empty():
		return false
	var slot_type: String = str(item.get("slot_type", ""))
	if slot_type != "melee" and slot_type != "ranged":
		return false
	for key in quick_slots.keys():
		if int(quick_slots[key]) == item_id:
			quick_slots.erase(key)
	quick_slots[number] = item_id
	inventory_changed.emit()
	return true


func clear_quick_slot(number: int) -> void:
	if quick_slots.has(number):
		quick_slots.erase(number)
		inventory_changed.emit()


func use_quick_slot(number: int) -> bool:
	## Экипирует оружие из быстрого слота в его слот (с обменом) и делает активным.
	if number < 3 or number > 9 or bag == null or equipment == null or is_dead:
		return false
	if not quick_slots.has(number):
		return false
	var id: int = int(quick_slots.get(number, -1))
	var item: Dictionary = bag.get_item(id)
	if item.is_empty():
		item = equipment.find_item(id)
		if item.is_empty():
			quick_slots.erase(number)
			inventory_changed.emit()
			return false
		return request_active_slot(str(item.get("slot_type", "")))
	var slot_type: String = str(item.get("slot_type", ""))
	if slot_type != "melee" and slot_type != "ranged":
		return false
	if not equipment.equip(id):
		return false
	return request_active_slot(slot_type)


func request_active_slot(slot: String) -> bool:
	## Переключает активное оружие. Во время WINDUP/ACTIVE смена откладывается
	## до конца RECOVERY; минимальный интервал между сменами — 0.15 с.
	if is_dead or equipment == null:
		return false
	if slot != "melee" and slot != "ranged":
		return false
	if equipment.get_slot(slot).is_empty():
		return false
	if equipment.active_weapon_slot == slot and _pending_weapon_slot == "":
		return true
	if _attack_phase == AttackPhase.WINDUP or _attack_phase == AttackPhase.ACTIVE:
		_pending_weapon_slot = slot
		return true
	if _weapon_switch_lock > 0.0:
		return false
	return _apply_active_slot(slot)


func _apply_active_slot(slot: String) -> bool:
	if equipment == null or equipment.get_slot(slot).is_empty():
		return false
	_weapon_switch_lock = 0.15
	_pending_weapon_slot = ""
	if _attack_phase != AttackPhase.IDLE:
		_cancel_attack()
	var ok: bool = equipment.set_active_slot(slot)
	if ok:
		active_slot_changed.emit(slot)
		_refresh_active_weapon()
	return ok


func toggle_active_weapon() -> bool:
	if equipment == null:
		return false
	var target: String = "ranged" if equipment.active_weapon_slot == "melee" else "melee"
	return request_active_slot(target)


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


func _active_cooldown_left() -> float:
	if equipment == null:
		return 0.0
	var item: Dictionary = equipment.get_active_item()
	if item.is_empty():
		return 0.0
	return maxf(float(item.get("cooldown_left", 0.0)), 0.0)


func get_attack_cooldown_left() -> float:
	return _active_cooldown_left()


func get_attack_cooldown_ratio() -> float:
	if not has_weapon():
		return 0.0
	var cooldown: float = maxf(float(_weapon_data.get("cooldown", 0.1)), 0.01)
	return clampf(_active_cooldown_left() / cooldown, 0.0, 1.0)


func _tick_weapon_cooldowns(delta: float) -> void:
	## Перезарядка хранится у предмета: идёт, даже пока оружие не в руках.
	if equipment == null or bag == null:
		return
	for slot in Equipment.SLOTS:
		var item: Dictionary = equipment.get_slot(str(slot))
		if item.is_empty():
			continue
		var id: int = int(item.get("id", -1))
		if item.has("cooldown_left"):
			var left: float = maxf(float(item.get("cooldown_left", 0.0)) - delta, 0.0)
			item["cooldown_left"] = left
	for item in bag.items():
		if not (item is Dictionary):
			continue
		var bag_item: Dictionary = item
		if bag_item.has("cooldown_left"):
			bag_item["cooldown_left"] = maxf(float(bag_item.get("cooldown_left", 0.0)) - delta, 0.0)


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
	_wall_sliding = false
	_cancel_attack()
	_attack_buffer_left = 0.0
	_attack_cooldown_left = 0.0
	_pending_weapon_slot = ""
	_weapon_switch_lock = 0.0
	_air_jumps_left = 1 if double_jump_enabled else 0
	if grant_iframes > 0.0:
		_iframes_left = maxf(_iframes_left, grant_iframes)


func clear_inventory() -> void:
	## Полная очистка сумки и экипировки (рестарт забега).
	_ensure_inventory()
	quick_slots.clear()
	_pending_weapon_slot = ""
	_weapon_switch_lock = 0.0
	_attack_buffer_left = 0.0
	_cancel_attack()
	bag.clear()
	equipment.clear()
	_refresh_active_weapon()
	inventory_changed.emit()


func revive(spawn_position: Vector2) -> void:
	## Полное возрождение для рестарта забега: сумка и экипировка очищаются.
	_ensure_inventory()
	clear_inventory()
	is_dead = false
	_apply_stats(PlayerStats.compute(equipment, _base_walk_speed, _base_jump_height), false)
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
		_wall_sliding = false
		velocity.x = move_toward(velocity.x, 0.0, GameConfig.FRICTION * delta)
		velocity.y = minf(velocity.y + GameConfig.GRAVITY * delta, GameConfig.MAX_FALL_SPEED)
		move_and_slide()
		_update_body_animation()
		_update_proc_anim()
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
		_handle_weapon_input()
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

	_wall_sliding = false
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
		# Скольжение по стене: в воздухе у стены с зажимом к ней падаем медленнее.
		if not in_liquid and not is_on_floor() and is_on_wall() and velocity.y > 0.0:
			var wall_nx: float = get_wall_normal().x
			if absf(wall_nx) > 0.5 and move_dir * wall_nx <= 0.01:
				_wall_sliding = true
				velocity.y = minf(velocity.y, WALL_SLIDE_MAX_FALL)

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
		if _proc_anim != null:
			_proc_anim.trigger("land")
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

	if bool(_stats.get("coin_magnet", false)):
		_magnet_timer -= delta
		if _magnet_timer <= 0.0:
			_magnet_timer = 0.12
			_ctx_call("on_coin_magnet", [position])

	_update_attack(delta, want_attack)

	if ctx != null and ctx.has_method("on_player_hazard"):
		if in_lava:
			ctx.on_player_hazard("lava", position)
		if in_acid:
			ctx.on_player_hazard("acid", position)

	_update_body_animation()
	_update_proc_anim()

	_check_fall()


func _just_pressed_action(action: StringName) -> bool:
	return InputMap.has_action(action) and Input.is_action_just_pressed(action)


func _handle_weapon_input() -> void:
	if _just_pressed_action("weapon_slot_1"):
		request_active_slot("melee")
	if _just_pressed_action("weapon_slot_2"):
		request_active_slot("ranged")
	for number in range(3, 10):
		if _just_pressed_action(StringName("weapon_slot_%d" % number)):
			use_quick_slot(number)
	if _just_pressed_action("weapon_prev") or _just_pressed_action("weapon_next") or _just_pressed_action("switch_weapon"):
		toggle_active_weapon()


func _unhandled_input(event: InputEvent) -> void:
	if not _input_enabled or is_dead:
		return
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		if mouse.pressed and (mouse.button_index == MOUSE_BUTTON_WHEEL_UP or mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			toggle_active_weapon()
			get_viewport().set_input_as_handled()


func _tick_timers(delta: float) -> void:
	_weapon_switch_lock = maxf(0.0, _weapon_switch_lock - delta)
	_tick_weapon_cooldowns(delta)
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
	if want_attack:
		_attack_buffer_left = ATTACK_BUFFER_TIME
	else:
		_attack_buffer_left = maxf(0.0, _attack_buffer_left - delta)
	if _attack_phase == AttackPhase.IDLE:
		if _attack_buffer_left > 0.0 and _active_cooldown_left() <= 0.0 and not is_dashing() and has_weapon() and not is_dead:
			_start_attack()
		return
	_attack_elapsed += delta
	var windup: float = float(_weapon_data.get("windup", 0.1))
	var active_time: float = float(_weapon_data.get("active_time", 0.1))
	# Кадр выстрела/удара из листа атаки: момент удара = кадр / fps.
	var own_attack: Dictionary = _own_attack_anim()
	if not own_attack.is_empty() and float(own_attack.get("play_fps", 0.0)) > 0.0 and int(own_attack.get("release_frame", 0)) > 0:
		windup = float(int(own_attack.get("release_frame", 0))) / float(own_attack.get("play_fps", 1.0))
	var next_phase: int = AttackPhase.WINDUP
	if _attack_elapsed >= windup + active_time:
		next_phase = AttackPhase.RECOVERY
	elif _attack_elapsed >= windup:
		next_phase = AttackPhase.ACTIVE
	if next_phase != _attack_phase:
		_enter_attack_phase(next_phase)
	_sync_attack_animation_frame()
	_sync_weapon_pivot()
	if _attack_phase == AttackPhase.ACTIVE and str(_weapon_data.get("type", "")) != "bow":
		_process_melee_hits()
	if _attack_elapsed >= _attack_total:
		_finish_attack()
		return
	queue_redraw()


func _start_attack() -> void:
	_attack_phase = AttackPhase.WINDUP
	_attack_in_air = not is_on_floor()
	_attack_style = _resolve_attack_style()
	attack_effect_spawn_count = 0
	_attack_elapsed = 0.0
	_attack_total = maxf(float(_weapon_data.get("total_time", 0.4)), 0.05)
	# Лист атаки со своим fps проигрывается целиком: удар не обрывается на полуслове.
	var own_anim_name: String = "attack_" + str(_weapon_data.get("type", "sword"))
	for hero_anim in hero_config.get("animations", []):
		if hero_anim is Dictionary and str((hero_anim as Dictionary).get("name", "")) == own_anim_name:
			var own_fps: float = float((hero_anim as Dictionary).get("play_fps", 0.0))
			if own_fps > 0.0:
				_attack_total = maxf(_attack_total, float((hero_anim as Dictionary).get("count", 1)) / own_fps)
			break
	_attack_buffer_left = 0.0
	_attack_cooldown_left = maxf(float(_weapon_data.get("cooldown", 0.3)), 0.05)
	if equipment != null:
		var active_item: Dictionary = equipment.get_active_item()
		if not active_item.is_empty():
			active_item["cooldown_left"] = _attack_cooldown_left
	_attack_hit_ids.clear()
	_attack_hit_count = 0
	_arrow_shot_done = false
	_set_hitbox_active(false)
	attack_started.emit(str(_weapon_data.get("type", "")))
	queue_redraw()


func _enter_attack_phase(phase: int) -> void:
	_attack_phase = phase
	if phase == AttackPhase.ACTIVE:
		# Эффект создаётся один раз за удар в начале ACTIVE.
		var effect_data: Variant = _attack_style.get("effect", {})
		if effect_data is Dictionary and not (effect_data as Dictionary).is_empty() and attack_effect_spawn_count == 0:
			attack_effect_spawn_count += 1
		var type_id: String = str(_weapon_data.get("type", ""))
		if type_id == "bow":
			_set_hitbox_active(false)
			if not _arrow_shot_done:
				_arrow_shot_done = true
				var dir: Vector2 = Vector2(float(facing), 0.0)
				var spawn_pos: Vector2 = position + Vector2(18.0 * float(facing), -4.0)
				if hero_muzzle != Vector2.ZERO:
					spawn_pos = position + Vector2(hero_muzzle.x * float(facing), hero_muzzle.y)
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
	_attack_style = {}
	_attack_elapsed = 0.0
	_attack_total = 0.0
	_set_hitbox_active(false)
	_reset_weapon_pivot()
	if was_phase != AttackPhase.IDLE:
		attack_finished.emit()
	queue_redraw()
	# Отложенная смена оружия выполняется сразу после завершения атаки.
	if _pending_weapon_slot != "":
		var pending: String = _pending_weapon_slot
		_pending_weapon_slot = ""
		if equipment != null and equipment.can_activate(pending):
			_apply_active_slot(pending)


func _cancel_attack() -> void:
	_attack_phase = AttackPhase.IDLE
	_attack_style = {}
	_reset_weapon_pivot()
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
	var range_scale: float = hero_sprite_scale if bool(hero_config.get("attack_range_scale", true)) else 1.0
	var reach: float = maxf(float(_weapon_data.get("reach", 48.0)) * range_scale, 8.0)
	var width: float = maxf(float(_weapon_data.get("hit_width", 32.0)), 8.0)
	var shape: RectangleShape2D = _weapon_shape.shape as RectangleShape2D
	if shape == null:
		shape = RectangleShape2D.new()
		_weapon_shape.shape = shape
	shape.size = Vector2(reach, width)
	_weapon_hitbox.position = Vector2(float(facing) * (reach * 0.5 + 8.0), -4.0)


func _is_enemy_target(body: Variant) -> bool:
	if not (body is Node):
		return false
	if not body.has_method("take_damage"):
		return false
	if body.is_in_group("enemies"):
		return true
	if body is CollisionObject2D:
		return (body.collision_layer & GameConfig.PhysicsLayer.ENEMY) != 0
	return false

func _call_take_damage(target: Node, amount: int, from_pos: Vector2, kind: String) -> void:
	var method_info: Dictionary = {}
	for m in target.get_method_list():
		if str(m.get("name", "")) == "take_damage":
			method_info = m
			break
	var args: Array = method_info.get("args", [])
	var defaults: Array = method_info.get("default_args", [])
	var max_args: int = args.size()
	if max_args >= 3:
		target.take_damage(amount, from_pos, kind)
	elif max_args >= 2:
		target.take_damage(amount, from_pos)
	else:
		target.take_damage(amount)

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
		if not is_instance_valid(body) or not _is_enemy_target(body):
			continue
		var id: int = body.get_instance_id()
		if _attack_hit_ids.has(id):
			continue
		_attack_hit_ids[id] = true
		_attack_hit_count += 1
		var enemy: Node = body
		var hit_pos: Vector2 = enemy.position
		var hit_damage: int = int(_weapon_data.get("damage", 1))
		var is_crit: bool = _crit_rng.randf() < float(_stats.get("crit_chance", 0.0))
		if is_crit:
			hit_damage = maxi(hit_damage + 1, int(ceil(float(hit_damage) * 1.5)))
		_call_take_damage(enemy, hit_damage, position, "melee")
		if is_crit:
			_ctx_call("on_weapon_crit", [hit_pos])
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
	if is_air_jump and _proc_anim != null:
		_proc_anim.trigger("flip")
	jumped.emit(is_air_jump)


func _ctx_call(method: String, args: Array = []) -> void:
	if ctx != null and is_instance_valid(ctx) and ctx.has_method(method):
		ctx.callv(method, args)


func _start_dash(move_dir: float) -> void:
	_cancel_attack()
	_attack_buffer_left = 0.0
	if _pending_weapon_slot != "":
		var pending: String = _pending_weapon_slot
		_pending_weapon_slot = ""
		if equipment != null and equipment.can_activate(pending):
			_apply_active_slot(pending)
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
	## Возвращает true, если урон реально применён (не в i-frames и не блок).
	if is_dead or amount <= 0 or _iframes_left > 0.0:
		return false
	var block_chance: float = float(_stats.get("block_chance", 0.0))
	if block_chance > 0.0 and _block_rng.randf() < block_chance:
		# Блок: урон не проходит, i-frames не выдаются, показываем эффект «блок».
		_ctx_call("on_player_block", [position, source_pos])
		return false
	if _proc_anim != null:
		_proc_anim.trigger("hurt")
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
		var resist: float = clampf(float(_stats.get("knockback_resist", 0.0)), 0.0, 1.0)
		var kb_scale: float = 1.0 - resist
		velocity = Vector2(away * GameConfig.KNOCKBACK_X * kb_scale, -GameConfig.KNOCKBACK_Y * kb_scale)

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
	if _proc_anim != null:
		_proc_anim.trigger("heal")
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


func is_wall_sliding() -> bool:
	return _wall_sliding and not is_on_floor()


func collect_pickup(pickup: Node) -> bool:
	## Подбор предмета героем: передаёт предмет в контекст и включает анимацию подбора.
	if is_dead or pickup == null or not is_instance_valid(pickup) or ctx == null:
		return false
	if not ctx.has_method("on_pickup") and not ctx.has_method("try_pickup_gear"):
		return false
	var local_pos: Vector2 = pickup.position
	var ok: bool = false
	if ctx.has_method("try_pickup_gear") and pickup.has_method("get_gear"):
		ok = bool(ctx.try_pickup_gear(pickup, local_pos))
	elif ctx.has_method("on_pickup"):
		ctx.on_pickup(pickup, local_pos)
		ok = true
	if ok:
		play_pickup()
	return ok


func play_pickup() -> void:
	if _proc_anim != null:
		_proc_anim.trigger("pickup")


func can_dash() -> bool:
	return dash_enabled and _dash_left <= 0.0 and _dash_cooldown_left <= 0.0


func get_dash_cooldown_ratio() -> float:
	## 1.0 — рывок недоступен, 0.0 — готов.
	if not dash_enabled:
		return 1.0
	return clampf(_dash_cooldown_left / GameConfig.DASH_COOLDOWN, 0.0, 1.0)


# ---------------------------------------------------------------------------
# Внешность героя (спрайты и оружие)
# ---------------------------------------------------------------------------

func _ensure_visual_nodes() -> void:
	if _proc_anim == null:
		_proc_anim = get_node_or_null("ProcAnim") as ProcAnim
		if _proc_anim == null:
			_proc_anim = ProcAnim.new()
			_proc_anim.name = "ProcAnim"
			add_child(_proc_anim)
	var existing_visual: Node = get_node_or_null("Visual")
	if existing_visual == null:
		existing_visual = _proc_anim.get_node_or_null("Visual")
	if existing_visual == null:
		visual = Node2D.new()
		visual.name = "Visual"
		_proc_anim.add_child(visual)
	else:
		visual = existing_visual as Node2D
		if visual.get_parent() != _proc_anim:
			visual.reparent(_proc_anim)
	if _fallback_draw == null:
		var fd: Node = _proc_anim.get_node_or_null("FallbackDraw")
		if fd == null:
			_fallback_draw = HeroFallbackDraw.new()
			_fallback_draw.name = "FallbackDraw"
			_fallback_draw.player = self
			_proc_anim.add_child(_fallback_draw)
		else:
			_fallback_draw = fd as HeroFallbackDraw
			_fallback_draw.player = self
	_proc_anim.move_child(_fallback_draw, 0)
	if visual.get_node_or_null("Body") == null:
		body_sprite = AnimatedSprite2D.new()
		body_sprite.name = "Body"
		visual.add_child(body_sprite)
	else:
		body_sprite = visual.get_node("Body") as AnimatedSprite2D
	if visual.get_node_or_null("WeaponPivot") == null:
		weapon_pivot = Node2D.new()
		weapon_pivot.name = "WeaponPivot"
		visual.add_child(weapon_pivot)
	else:
		weapon_pivot = visual.get_node("WeaponPivot") as Node2D
	if weapon_pivot.get_node_or_null("WeaponSprite") == null:
		weapon_sprite = Sprite2D.new()
		weapon_sprite.name = "WeaponSprite"
		weapon_pivot.add_child(weapon_sprite)
	else:
		weapon_sprite = weapon_pivot.get_node("WeaponSprite") as Sprite2D
	# Смещение спрайта подбирается, чтобы ноги стояли на полу.
	if visual != null:
		visual.position = hero_sprite_offset
		visual.scale = Vector2(hero_sprite_scale, hero_sprite_scale)
	if body_sprite != null:
		body_sprite.visible = false
	if weapon_sprite != null:
		weapon_sprite.visible = false
	if _proc_anim != null:
		_proc_anim.bind_sprite(body_sprite)


func apply_hero_config(config: Dictionary) -> void:
	## Применяет настройки внешности героя.
	hero_config = config.duplicate(true)
	if config.has("collision_size"):
		var size_val: Variant = config.get("collision_size")
		if size_val is Vector2:
			hero_collision_size = size_val
		elif size_val is Array and size_val.size() >= 2:
			hero_collision_size = Vector2(float(size_val[0]), float(size_val[1]))
	if config.has("sprite_scale"):
		hero_sprite_scale = clampf(float(config.get("sprite_scale", 1.0)), 0.1, 4.0)
	if config.has("sprite_offset"):
		var off: Variant = config.get("sprite_offset")
		if off is Vector2:
			hero_sprite_offset = off
		elif off is Array and off.size() >= 2:
			hero_sprite_offset = Vector2(float(off[0]), float(off[1]))
	if config.has("muzzle"):
		var muz: Variant = config.get("muzzle")
		if muz is Vector2:
			hero_muzzle = muz
		elif muz is Array and muz.size() >= 2:
			hero_muzzle = Vector2(float(muz[0]), float(muz[1]))
	if config.has("smoothing_linear"):
		hero_smoothing_linear = bool(config.get("smoothing_linear", false))
	# Обновляем коллизию.
	var body_shape: CollisionShape2D = get_node_or_null("BodyShape") as CollisionShape2D
	if body_shape != null and body_shape.shape is RectangleShape2D:
		(body_shape.shape as RectangleShape2D).size = hero_collision_size
	_ensure_visual_nodes()
	_push_out_of_walls()
	if visual != null:
		visual.position = hero_sprite_offset
		visual.scale = Vector2(hero_sprite_scale, hero_sprite_scale)
	# Текстура тела.
	_build_body_frames(config)
	# Текстуры оружия.
	_apply_weapon_textures(config)
	queue_redraw()


func _build_body_frames(config: Dictionary) -> void:
	if body_sprite == null:
		return
	var sheet_path: String = str(config.get("body_sheet", ""))
	var texture: Texture2D = SpriteLoader.load_texture(sheet_path)
	# Если общий лист отсутствует, но анимации задают свои листы, продолжаем.
	var has_sheet_anim: bool = false
	for a in config.get("animations", []):
		if a is Dictionary and str((a as Dictionary).get("sheet", "")) != "":
			has_sheet_anim = true
			break
	if texture == null and not has_sheet_anim:
		body_sprite.sprite_frames = null
		body_sprite.visible = false
		return
	var frame_size: Vector2i = GameConfig.PLAYER_SPRITE_FRAME_SIZE
	if config.has("frame_size"):
		var fs: Variant = config.get("frame_size")
		if fs is Vector2i:
			frame_size = fs
		elif fs is Array and fs.size() >= 2:
			frame_size = Vector2i(int(fs[0]), int(fs[1]))
	var frames: SpriteFrames = SpriteFrames.new()
	# Удаляем пустую анимацию "default", чтобы корректно определять отсутствие спрайта.
	if frames.has_animation("default"):
		frames.remove_animation("default")
	var anims: Array = config.get("animations", [])
	if anims.is_empty():
		# Одна анимация idle по умолчанию.
		anims = [{"name": "idle", "first": 0, "count": 1, "fps": 8.0, "loop": true}]
	for anim in anims:
		if not (anim is Dictionary):
			continue
		var d: Dictionary = anim
		var name: String = str(d.get("name", "idle"))
		# Лист для этой анимации: свой путь или общий body_sheet.
		var anim_sheet_path: String = str(d.get("sheet", sheet_path))
		if anim_sheet_path == "":
			anim_sheet_path = sheet_path
		var anim_texture: Texture2D = SpriteLoader.load_texture(anim_sheet_path)
		if anim_texture == null:
			continue
		var anim_frame_size: Vector2i = frame_size
		if d.has("frame_size"):
			var afs: Variant = d.get("frame_size")
			if afs is Vector2i:
				anim_frame_size = afs
			elif afs is Array and afs.size() >= 2:
				anim_frame_size = Vector2i(int(afs[0]), int(afs[1]))
		var anim_cols: int = maxi(1, int(anim_texture.get_width()) / maxi(1, anim_frame_size.x))
		var first: int = int(d.get("first", 0))
		var count: int = maxi(1, int(d.get("count", 1)))
		var fps: float = float(d.get("fps", 8.0))
		var loop: bool = bool(d.get("loop", true))
		frames.add_animation(name)
		frames.set_animation_speed(name, fps)
		frames.set_animation_loop(name, loop)
		for i in range(count):
			var index: int = first + i
			var x: int = (index % anim_cols) * anim_frame_size.x
			var y: int = int(index / anim_cols) * anim_frame_size.y
			var atlas: AtlasTexture = AtlasTexture.new()
			atlas.atlas = anim_texture
			atlas.region = Rect2(x, y, anim_frame_size.x, anim_frame_size.y)
			frames.add_frame(name, atlas)
	var has_frames: bool = false
	for anim_name in frames.get_animation_names():
		if frames.get_frame_count(anim_name) > 0:
			has_frames = true
			break
	if not has_frames:
		body_sprite.sprite_frames = null
		body_sprite.visible = false
		return
	# Ближайшие отсутствующие анимации заменяются.
	for required in ["idle", "run", "jump", "fall", "dash", "hurt", "attack_melee", "attack_ranged", "death"]:
		if not frames.has_animation(required):
			var fallback_name: String = "idle" if frames.has_animation("idle") else (frames.get_animation_names()[0] if frames.get_animation_names().size() > 0 else "")
			if fallback_name != "" and fallback_name != required:
				frames.add_animation(required)
				frames.set_animation_speed(required, frames.get_animation_speed(fallback_name))
				frames.set_animation_loop(required, frames.get_animation_loop(fallback_name))
				for f in frames.get_frame_count(fallback_name):
					frames.add_frame(required, frames.get_frame_texture(fallback_name, f))
	body_sprite.sprite_frames = frames
	body_sprite.visible = true
	# Фильтр текстур.
	if body_sprite.material == null:
		pass
	body_sprite.texture_filter = (CanvasItem.TEXTURE_FILTER_LINEAR if hero_smoothing_linear else CanvasItem.TEXTURE_FILTER_NEAREST)


func _apply_weapon_textures(config: Dictionary) -> void:
	if weapon_sprite == null:
		return
	var weapon_textures: Dictionary = config.get("weapon_textures", {})
	# Сохраняем пути; видимость оружия определяется в _update (или при смене).
	weapon_sprite.set_meta("textures", weapon_textures)
	weapon_sprite.set_meta("grip", config.get("grip", Vector2.ZERO))
	weapon_sprite.set_meta("muzzle", config.get("muzzle", Vector2.ZERO))
	weapon_sprite.visible = has_weapon()


# ---------------------------------------------------------------------------
# Отрисовка (векторная, без ресурсов; перерисовка только при смене взгляда/рывка)
# ---------------------------------------------------------------------------

func _sync_visuals() -> void:
	if body_sprite != null:
		body_sprite.flip_h = facing < 0
	if weapon_pivot != null:
		weapon_pivot.scale.x = -1.0 if facing < 0 else 1.0
	if visual != null:
		visual.position = hero_sprite_offset
		visual.scale = Vector2(hero_sprite_scale, hero_sprite_scale)
	if weapon_sprite != null:
		weapon_sprite.visible = has_weapon() and not _weapon_art_in_sheet()


func _process(_delta: float) -> void:
	_sync_visuals()
	if _fallback_draw != null:
		var sprite_on: bool = body_sprite != null and body_sprite.visible and body_sprite.sprite_frames != null
		var weapon_tex: bool = weapon_sprite != null and weapon_sprite.visible and weapon_sprite.texture != null
		if not sprite_on or (has_weapon() and not weapon_tex):
			_fallback_draw.queue_redraw()


func _update_weapon_sprite_texture() -> void:
	if weapon_sprite == null:
		return
	if _weapon_data.is_empty():
		weapon_sprite.visible = false
		weapon_sprite.texture = null
		return
	var textures: Dictionary = {}
	if weapon_sprite.has_meta("textures"):
		textures = weapon_sprite.get_meta("textures")
	var type_id: String = str(_weapon_data.get("type", "sword"))
	var path: String = str(textures.get(type_id, ""))
	weapon_sprite.texture = SpriteLoader.load_texture(path)
	weapon_sprite.visible = true


func _push_out_of_walls() -> void:
	if not is_inside_tree():
		return
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space == null:
		return
	var body_shape: CollisionShape2D = get_node_or_null("BodyShape") as CollisionShape2D
	if body_shape == null or not (body_shape.shape is Shape2D):
		return
	for _i in range(120):
		var params: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
		params.shape = body_shape.shape
		params.transform = global_transform
		params.collision_mask = collision_mask
		var hits: Array = space.intersect_shape(params, 1)
		if hits.is_empty():
			break
		global_position.y -= 1.0


func _resolve_attack_style() -> Dictionary:
	var weapon_type: String = str(_weapon_data.get("type", "sword"))
	# Переопределение у предмета главнее типа.
	var style_id: String = str(_weapon_data.get("attack_style", ""))
	if style_id == "" and _weapon_data.has("gear_item"):
		# gear_item может хранить attack_style
		var gi: Variant = _weapon_data.get("gear_item", {})
		if gi is Dictionary:
			style_id = str((gi as Dictionary).get("attack_style", ""))
	if style_id == "":
		var ws: Dictionary = hero_config.get("weapon_styles", {})
		style_id = str(ws.get(weapon_type, ""))
	var styles: Array = hero_config.get("attack_styles", [])
	for s in styles:
		if s is Dictionary and str((s as Dictionary).get("id", "")) == style_id:
			return (s as Dictionary).duplicate(true)
	return {}


func _attack_body_animation_name(in_air: bool) -> String:
	var frames: SpriteFrames = body_sprite.sprite_frames if body_sprite != null else null
	var weapon_type: String = str(_weapon_data.get("type", "sword"))
	# Цепочка: body_animation стиля -> attack_<type> -> общая атака.
	var style: Dictionary = _attack_style if not _attack_style.is_empty() else _resolve_attack_style()
	var candidate: String = ""
	if in_air:
		candidate = str(style.get("body_animation_air", ""))
	if candidate == "":
		candidate = str(style.get("body_animation", ""))
	if candidate != "" and frames != null and frames.has_animation(candidate):
		return candidate
	var specific_anim: String = "attack_" + weapon_type
	if frames != null and frames.has_animation(specific_anim):
		return specific_anim
	if weapon_type == "bow" and frames != null and frames.has_animation("attack_ranged"):
		return "attack_ranged"
	if frames != null and frames.has_animation("attack_melee"):
		return "attack_melee"
	if frames != null and frames.has_animation("attack_ranged"):
		return "attack_ranged"
	return "idle"


func _auto_phase_frames(total_frames: int) -> Array:
	var base: int = int(total_frames / 3)
	var rem: int = total_frames - base * 3
	var w: int = base
	var a: int = base
	var r: int = base
	if rem > 0:
		a += 1
		rem -= 1
	if rem > 0:
		w += 1
		rem -= 1
	if rem > 0:
		r += 1
	return [maxi(1, w), maxi(1, a), maxi(1, r)]


func _phase_frames_for_current(anim_name: String, total_frames: int) -> Array:
	var style: Dictionary = _attack_style if not _attack_style.is_empty() else _resolve_attack_style()
	var pf: Variant = style.get("phase_frames", [])
	var frames_arr: Array = pf if pf is Array else []
	if frames_arr.size() < 3:
		frames_arr = _auto_phase_frames(total_frames)
	var w: int = maxi(0, int(frames_arr[0]))
	var a: int = maxi(0, int(frames_arr[1]))
	var r: int = maxi(0, int(frames_arr[2]))
	if w + a + r != total_frames or (w == 0 and a == 0 and r == 0):
		return _auto_phase_frames(total_frames)
	# Допускается 0 кадров в фазе, но тогда корректируем минимум 1.
	if w == 0:
		w = 1
	if a == 0:
		a = 1
	if r == 0:
		r = 1
	# Если после коррекции сумма не совпала, авто-разметка.
	if w + a + r != total_frames:
		return _auto_phase_frames(total_frames)
	return [w, a, r]


func _sync_attack_animation_frame() -> void:
	if body_sprite == null or body_sprite.sprite_frames == null:
		return
	if _attack_phase == AttackPhase.IDLE:
		return
	var frames: SpriteFrames = body_sprite.sprite_frames
	var anim_name: String = _attack_body_animation_name(_attack_in_air)
	if not frames.has_animation(anim_name):
		return
	if body_sprite.animation != anim_name:
		body_sprite.animation = anim_name
	body_sprite.stop()
	var total_frames: int = frames.get_frame_count(anim_name)
	if total_frames <= 0:
		return
	# Свой fps для листа атаки: кадры идут по времени, а не по фазам удара.
	var play_fps: float = 0.0
	for hero_anim in hero_config.get("animations", []):
		if hero_anim is Dictionary and str((hero_anim as Dictionary).get("name", "")) == anim_name:
			play_fps = float((hero_anim as Dictionary).get("play_fps", 0.0))
			break
	if play_fps > 0.0:
		body_sprite.frame = clampi(int(_attack_elapsed * play_fps), 0, total_frames - 1)
		return
	var pf: Array = _phase_frames_for_current(anim_name, total_frames)
	var w_frames: int = int(pf[0])
	var a_frames: int = int(pf[1])
	var r_frames: int = int(pf[2])
	var windup: float = maxf(float(_weapon_data.get("windup", 0.1)), 0.001)
	var active_time: float = maxf(float(_weapon_data.get("active_time", 0.1)), 0.001)
	var recovery: float = maxf(float(_weapon_data.get("recovery", 0.1)), 0.001)
	var elapsed: float = _attack_elapsed
	var phase_index: int = 0
	var progress: float = 0.0
	if elapsed < windup:
		phase_index = 0
		progress = elapsed / windup
	elif elapsed < windup + active_time:
		phase_index = 1
		progress = (elapsed - windup) / active_time
	else:
		phase_index = 2
		progress = (elapsed - windup - active_time) / recovery
	progress = clampf(progress, 0.0, 1.0)
	var phase_counts: Array = [w_frames, a_frames, r_frames]
	var start: int = 0
	for i in range(phase_index):
		start += int(phase_counts[i])
	var count: int = maxi(1, int(phase_counts[phase_index]))
	var local: int = clampi(int(progress * float(count)), 0, count - 1)
	var frame_index: int = clampi(start + local, 0, total_frames - 1)
	body_sprite.frame = frame_index


func _ease_value(ease_name: String, t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	match ease_name:
		"ease_in":
			return t * t
		"ease_out":
			return 1.0 - (1.0 - t) * (1.0 - t)
		"ease_in_out":
			if t < 0.5:
				return 2.0 * t * t
			else:
				return 1.0 - pow(-2.0 * t + 2.0, 2.0) / 2.0
		_:
			return t


func _interp_keys(keys: Array, progress: float) -> Dictionary:
	# Возвращает интерполированные rot/off/scale для прогресса фазы 0..1.
	if keys.is_empty():
		return {"rot": 0.0, "off": Vector2.ZERO, "scale": 1.0}
	if keys.size() == 1:
		var k0: Dictionary = keys[0] if keys[0] is Dictionary else {}
		return {"rot": float(k0.get("rot", 0.0)), "off": _vec2_from_variant(k0.get("off", [0.0, 0.0])), "scale": float(k0.get("scale", 1.0))}
	# Найти соседние ключи.
	var prev: Dictionary = keys[0] if keys[0] is Dictionary else {}
	var next: Dictionary = keys[keys.size() - 1] if keys[keys.size() - 1] is Dictionary else {}
	for i in range(keys.size() - 1):
		var a: Dictionary = keys[i] if keys[i] is Dictionary else {}
		var b: Dictionary = keys[i + 1] if keys[i + 1] is Dictionary else {}
		var ta: float = float(a.get("t", 0.0))
		var tb: float = float(b.get("t", 1.0))
		if progress <= tb:
			prev = a
			next = b
			break
		if i == keys.size() - 2:
			prev = a
			next = b
	var ta: float = float(prev.get("t", 0.0))
	var tb: float = float(next.get("t", 1.0))
	var span: float = maxf(tb - ta, 0.0001)
	var local: float = clampf((progress - ta) / span, 0.0, 1.0)
	var ease_name: String = str(prev.get("ease", "linear"))
	var eased: float = _ease_value(ease_name, local)
	var rot: float = lerpf(float(prev.get("rot", 0.0)), float(next.get("rot", 0.0)), eased)
	var off_prev: Vector2 = _vec2_from_variant(prev.get("off", [0.0, 0.0]))
	var off_next: Vector2 = _vec2_from_variant(next.get("off", [0.0, 0.0]))
	var off: Vector2 = off_prev.lerp(off_next, eased)
	var sc: float = lerpf(float(prev.get("scale", 1.0)), float(next.get("scale", 1.0)), eased)
	return {"rot": rot, "off": off, "scale": sc}


func _vec2_from_variant(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float((v as Array)[0]), float((v as Array)[1]))
	return Vector2.ZERO


func _sync_weapon_pivot() -> void:
	if weapon_pivot == null:
		return
	if _attack_phase == AttackPhase.IDLE:
		_reset_weapon_pivot()
		return
	var style: Dictionary = _attack_style if not _attack_style.is_empty() else _resolve_attack_style()
	var pivot_keys: Variant = style.get("pivot_keys", {})
	if not (pivot_keys is Dictionary):
		_reset_weapon_pivot()
		return
	var pk: Dictionary = pivot_keys
	# Определяем прогресс фазы.
	var windup: float = maxf(float(_weapon_data.get("windup", 0.1)), 0.001)
	var active_time: float = maxf(float(_weapon_data.get("active_time", 0.1)), 0.001)
	var recovery: float = maxf(float(_weapon_data.get("recovery", 0.1)), 0.001)
	var elapsed: float = _attack_elapsed
	var phase_name: String = "windup"
	var progress: float = 0.0
	if elapsed < windup:
		phase_name = "windup"
		progress = elapsed / windup
	elif elapsed < windup + active_time:
		phase_name = "active"
		progress = (elapsed - windup) / active_time
	else:
		phase_name = "recovery"
		progress = (elapsed - windup - active_time) / recovery
	progress = clampf(progress, 0.0, 1.0)
	var keys: Array = pk.get(phase_name, []) if pk.get(phase_name, []) is Array else []
	var res: Dictionary = _interp_keys(keys, progress)
	weapon_pivot.rotation_degrees = float(res.get("rot", 0.0))
	weapon_pivot.position = res.get("off", Vector2.ZERO)
	var sc: float = float(res.get("scale", 1.0))
	weapon_pivot.scale = Vector2(sc, sc)


func _reset_weapon_pivot() -> void:
	if weapon_pivot == null:
		return
	weapon_pivot.rotation_degrees = 0.0
	weapon_pivot.position = Vector2.ZERO
	weapon_pivot.scale = Vector2.ONE


func _update_proc_anim() -> void:
	## Передаёт состояние героя в ProcAnim (только визуал, физика не меняется).
	if _proc_anim == null:
		return
	_proc_anim.kind = "hero"
	_proc_anim.facing = facing
	_proc_anim.grounded = is_on_floor()
	_proc_anim.move_speed = absf(velocity.x)
	_proc_anim.attack_type = ""
	_proc_anim.attack_phase = ""
	if is_dead:
		_proc_anim.action = "death"
		return
	if _attack_phase != AttackPhase.IDLE:
		var wtype: String = str(_weapon_data.get("type", "sword"))
		var windup: float = maxf(float(_weapon_data.get("windup", 0.1)), 0.001)
		var active_time: float = maxf(float(_weapon_data.get("active_time", 0.1)), 0.001)
		var recovery: float = maxf(float(_weapon_data.get("recovery", 0.1)), 0.001)
		var elapsed: float = _attack_elapsed
		_proc_anim.action = "attack"
		_proc_anim.attack_type = "projectile" if wtype == "bow" else "melee"
		if _attack_phase == AttackPhase.WINDUP:
			_proc_anim.attack_phase = "telegraph"
			_proc_anim.attack_progress = clampf(elapsed / windup, 0.0, 1.0)
			_proc_anim.attack_duration = windup
		elif _attack_phase == AttackPhase.ACTIVE:
			_proc_anim.attack_phase = "active"
			_proc_anim.attack_progress = clampf((elapsed - windup) / active_time, 0.0, 1.0)
			_proc_anim.attack_duration = active_time
		else:
			_proc_anim.attack_phase = "recovery"
			_proc_anim.attack_progress = clampf((elapsed - windup - active_time) / recovery, 0.0, 1.0)
			_proc_anim.attack_duration = recovery
		return
	if not is_on_floor():
		if is_wall_sliding():
			_proc_anim.action = "wall_slide"
		else:
			_proc_anim.action = "jump" if velocity.y < 0.0 else "fall"
	elif absf(velocity.x) > 10.0:
		_proc_anim.action = "move"
	else:
		_proc_anim.action = "idle"


func _update_body_animation() -> void:
	if body_sprite == null or body_sprite.sprite_frames == null:
		return
	var frames: SpriteFrames = body_sprite.sprite_frames
	var desired: String = "idle"
	if is_dead:
		desired = "death"
	elif _attack_phase != AttackPhase.IDLE:
		desired = _attack_body_animation_name(_attack_in_air)
	elif is_dashing():
		desired = "dash" if frames.has_animation("dash") else "run"
	elif is_wall_sliding() and frames.has_animation("wall_slide"):
		desired = "wall_slide"
	elif not is_on_floor():
		desired = "jump" if velocity.y < 0.0 else "fall"
	elif absf(velocity.x) > 10.0:
		desired = "run"
	else:
		desired = "idle"
	if not frames.has_animation(desired):
		if frames.has_animation("idle"):
			desired = "idle"
		elif frames.get_animation_names().size() > 0:
			desired = str(frames.get_animation_names()[0])
	if desired == "":
		return
	if body_sprite.animation != desired:
		body_sprite.play(desired)
	# Подгонка fps атаки под длительность фаз.
	if desired.begins_with("attack_") and _attack_total > 0.0:
		var count: int = frames.get_frame_count(desired)
		if count > 0:
			frames.set_animation_speed(desired, float(count) / _attack_total)


func _draw() -> void:
	# тень под ногами (остаётся на корне, не анимируется ProcAnim)
	draw_circle(Vector2(0.0, GameConfig.PLAYER_SIZE.y * 0.5), 12.0, Color(0.0, 0.0, 0.0, 0.22))


func _draw_fallback(canvas: CanvasItem) -> void:
	## Векторное тело и оружие-заглушка рисуются на узле под ProcAnim.
	var sprite_active: bool = body_sprite != null and body_sprite.visible and body_sprite.sprite_frames != null
	if not sprite_active:
		var colors: Dictionary = hero_config.get("fallback_colors", {})
		var body_color: Color = Color(str(colors.get("body", "#2dd4bf")))
		var body_dark: Color = Color(str(colors.get("body_dark", "#0f766e")))
		var skin: Color = Color(str(colors.get("skin", "#f4c9a8")))
		var accent: Color = Color(str(colors.get("accent", "#f59e0b")))
		var dark: Color = Color("#0f172a")
		# ноги
		canvas.draw_rect(Rect2(-9, 8, 7, 13), dark)
		canvas.draw_rect(Rect2(2, 8, 7, 13), dark)
		# туловище
		canvas.draw_rect(Rect2(-12, -9, 24, 21), body_color)
		canvas.draw_rect(Rect2(-12, 6, 24, 6), body_dark)
		# шарф
		canvas.draw_rect(Rect2(-9, -9, 18, 4), accent)
		# голова, капюшон, глаз
		canvas.draw_circle(Vector2(0, -16), 10.0, skin)
		canvas.draw_arc(Vector2(0, -16), 9.0, PI, TAU, 16, accent, 5.0)
		canvas.draw_circle(Vector2(4.0 * float(facing), -16), 1.8, dark)
		# рука со стороны взгляда
		if facing >= 0:
			canvas.draw_rect(Rect2(11, -4, 5, 9), skin)
		else:
			canvas.draw_rect(Rect2(-16, -4, 5, 9), skin)
	# Векторное оружие рисуется только если нет текстуры оружия.
	var weapon_texture_active: bool = weapon_sprite != null and weapon_sprite.visible and weapon_sprite.texture != null
	if not weapon_texture_active and not _weapon_art_in_sheet():
		_draw_weapon(get_attack_progress(), _attack_phase, canvas)


func _draw_weapon(progress: float, phase: int, canvas: CanvasItem = null) -> void:
	if canvas == null:
		canvas = self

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
			canvas.draw_line(butt, tip, Color(glow.r, glow.g, glow.b, 0.35), 8.0)
			canvas.draw_line(butt, tip, wood, 3.0)
			var perp: Vector2 = Vector2(0.0, 1.0)
			canvas.draw_colored_polygon(PackedVector2Array([tip + dir * 14.0, tip + perp * 5.0, tip - perp * 5.0]), ink)
			canvas.draw_line(tip + dir * 14.0, tip, glow, 1.5)
			if phase == AttackPhase.ACTIVE:
				canvas.draw_line(tip, tip + dir * 20.0, Color(glow.r, glow.g, glow.b, 0.55), 4.0)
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
			canvas.draw_arc(center, 20.0, start_angle, end_angle, 18, Color(glow.r, glow.g, glow.b, 0.35), 7.0)
			canvas.draw_arc(center, 20.0, start_angle, end_angle, 18, wood, 3.5)
			var pull_point: Vector2 = hand - Vector2(facing_f * (4.0 + pull), 0.0)
			canvas.draw_line(top, pull_point, ink, 1.5)
			canvas.draw_line(bottom, pull_point, ink, 1.5)
			if phase == AttackPhase.WINDUP:
				canvas.draw_line(pull_point, hand + Vector2(facing_f * (22.0 + pull), 0.0), ink, 2.0)
				canvas.draw_colored_polygon(PackedVector2Array([hand + Vector2(facing_f * (26.0 + pull), 0.0), hand + Vector2(facing_f * (20.0 + pull), -3.0), hand + Vector2(facing_f * (20.0 + pull), 3.0)]), ink)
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
			canvas.draw_line(base, tip, Color(glow.r, glow.g, glow.b, 0.35), 9.0)
			canvas.draw_line(base, tip, ink, 4.0)
			canvas.draw_line(base, tip, glow, 1.6)
			canvas.draw_line(hand - dir * 9.0, hand + dir * 2.0, wood, 4.5)
			canvas.draw_line(base - perp * 6.0, base + perp * 6.0, Color("#f59e0b"), 3.0)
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
				canvas.draw_arc(hand, blade_len * 0.86, arc_a, arc_b, 14, Color(glow.r, glow.g, glow.b, 0.55), 5.0)
