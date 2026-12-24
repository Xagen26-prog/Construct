class_name Creature
extends CharacterBody2D
## Существо из библиотеки существ. Конечный автомат состояний и атаки по данным.

const _CreatureDefScript = preload("res://core/creature_def.gd")
const _ProjectileScene = preload("res://entities/creature_projectile.tscn")

enum State { IDLE, PATROL, ALERT, ATTACK, STAGGER, DEAD }

var def: Dictionary = {}
var ctx: Node = null
var _state: int = State.IDLE
var _state_timer: float = 0.0
var _player_ref: Node = null
var _home_pos: Vector2 = Vector2.ZERO
var _facing: int = -1
var _hp: int = 3
var _max_hp: int = 3
var _iframes: float = 0.0
var _poise_left: int = 0
var _poise_regen_timer: float = 0.0
var _stagger_immunity: float = 0.0

## Через сколько секунд без ударов восстанавливается poise.
const POISE_REGEN_DELAY: float = 2.0
## После срыва poise существо какое-то время нельзя оглушить повторно (защита от стан-лока).
const STAGGER_IMMUNITY_BOSS: float = 2.5
const STAGGER_IMMUNITY_ENEMY: float = 0.8
var _attack_gap: float = 0.4
var _attack_gap_timer: float = 0.0
var _attack_data: Dictionary = {}
var _attack_phase: String = ""
var _attack_timer: float = 0.0
var _attack_hit_done: bool = false
var _attack_active_started: bool = false
var _area_center_fixed: Vector2 = Vector2.ZERO
var _charge_dir: int = 1
var _charge_dist: float = 0.0
var _charge_hit_done: bool = false
var _charge_target: Vector2 = Vector2.ZERO
var _jump_target_x: float = 0.0
var _jump_floor_y: float = 0.0
var _jump_launched: bool = false
var _jump_landed: bool = false
var _stagger_timer: float = 0.0
var _memory_timer: float = 0.0
var _lost_player: bool = false
var _sleeping: bool = false
var _elite: String = "none"
var _activate: String = "always"
var _hp_mult: float = 1.0
var _damage_mult: float = 1.0
var _patrol_range_override: int = -1
var _attack_cooldowns: Dictionary = {}
var _summoned_count: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
# Boss phases.
var _is_boss: bool = false
var _boss_name: String = ""
var _intro_timer: float = 0.0
var _intro_started: bool = false
var _current_phase_id: String = ""
var _current_phase_name: String = ""
var _phase_index: int = 0
var _phase_speed_mult: float = 1.0
var _phase_telegraph_mult: float = 1.0
var _phase_gap_mult: float = 1.0
var _transition_timer: float = 0.0
var _invulnerable: bool = false
var _phase_allowed_attacks: Array = []
var _phase_tint: Color = Color.WHITE

var _body_shape: CollisionShape2D = null
var _hitbox: Area2D = null
var _visual: CreatureVisual = null
var _proc_anim: ProcAnim = null
var _proc_was_air: bool = false
var _attack_fx: AttackFx = null
var _nodes_built: bool = false
var _projectile_pool: ObjectPool = null

func _ready() -> void:
	collision_layer = GameConfig.PhysicsLayer.ENEMY
	collision_mask = GameConfig.PhysicsLayer.WORLD
	floor_snap_length = 4.0
	_home_pos = position
	_rng.randomize()
	if not _nodes_built:
		_build_nodes()
		_nodes_built = true
	queue_redraw()

func _build_nodes() -> void:
	var size: Vector2 = _get_size()
	_body_shape = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = size
	_body_shape.shape = rect
	add_child(_body_shape)

	_hitbox = Area2D.new()
	_hitbox.name = "Hitbox"
	_hitbox.collision_layer = 0
	_hitbox.collision_mask = GameConfig.PhysicsLayer.PLAYER
	_hitbox.monitoring = true
	_hitbox.monitorable = false
	var hit_rect: RectangleShape2D = RectangleShape2D.new()
	hit_rect.size = size + Vector2(4.0, 4.0)
	var hit_shape: CollisionShape2D = CollisionShape2D.new()
	hit_shape.shape = hit_rect
	_hitbox.add_child(hit_shape)
	add_child(_hitbox)
	_hitbox.body_entered.connect(_on_hitbox_body_entered)

	_proc_anim = ProcAnim.new()
	_proc_anim.name = "ProcAnim"
	add_child(_proc_anim)
	_visual = CreatureVisual.new()
	_visual.name = "Visual"
	_proc_anim.add_child(_visual)
	_attack_fx = AttackFx.new()
	_attack_fx.name = "AttackFx"
	_attack_fx.creature = self
	_attack_fx.owner_creature = self
	add_child(_attack_fx)
	if _projectile_pool == null:
		_projectile_pool = ObjectPool.new(func(): var p = _ProjectileScene.instantiate(); p.owner_creature = self; return p)
	_nodes_built = true

func apply_props(props: Dictionary) -> void:
	var creature_id: String = str(props.get("creature_id", "walker"))
	if creature_id == "":
		creature_id = "walker"
	var loaded: Variant = CreatureLibrary.load_def(creature_id)
	if loaded != null and (loaded is RefCounted) and loaded.has_method("to_dict"):
		def = loaded.to_dict()
	else:
		def = _CreatureDefScript.default_data()
		def["id"] = creature_id
		def["name"] = creature_id
	_hp_mult = clampf(float(props.get("hp_mult", 1.0)), 0.1, 10.0)
	_damage_mult = clampf(float(props.get("damage_mult", 1.0)), 0.1, 10.0)
	_patrol_range_override = int(props.get("patrol_cells_override", -1))
	_elite = str(props.get("elite", "none"))
	if def.get("kind", "enemy") == "boss":
		_elite = "none"
	_activate = str(props.get("activate", "always"))
	_facing = -1 if str(props.get("facing", "auto")) in ["left", "auto"] else 1
	if str(props.get("facing", "auto")) == "right":
		_facing = 1
	# Apply elite modifiers.
	_apply_elite()
	# Stats.
	var stats: Dictionary = def.get("stats", {})
	_max_hp = maxi(1, int(round(float(stats.get("hp", 3)) * _hp_mult)))
	_hp = _max_hp
	_poise_left = int(stats.get("poise", 0))
	if def.get("kind", "enemy") == "boss":
		_is_boss = true
		var boss_data: Variant = def.get("boss", {})
		if boss_data is Dictionary:
			_boss_name = str((boss_data as Dictionary).get("display_name", def.get("name", "Boss")))
			var intro: Variant = (boss_data as Dictionary).get("intro", {})
			if intro is Dictionary:
				_intro_timer = float((intro as Dictionary).get("duration", 0.0))
				if _intro_timer > 0.0:
					_invulnerable = true
		_init_boss_phase()
	# Visual nodes.
	if not _nodes_built:
		_build_nodes()
		_nodes_built = true
	if _visual != null:
		_visual.setup(self)
		_visual.bind_proc_anim(_proc_anim)
	_setup_proc_kind()
	if _proc_anim != null:
		_proc_anim.size_mult = get_size_mult()
		_proc_anim.trigger("spawn")
	queue_redraw()

func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx
	if ctx != null and ctx.has_method("get"):
		var p: Variant = ctx.get("_player") if "_player" in ctx else null
		if p == null:
			p = ctx.get("player") if "player" in ctx else null
		if p != null:
			_player_ref = p
	if _player_ref == null:
		_find_player()

func _find_player() -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("player"):
		_player_ref = node
		return
	# Fallback: search by class name.
	for node in tree.get_nodes_in_group(""):
		if node is Player:
			_player_ref = node
			return

func _player_rect() -> Rect2:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return Rect2()
	var size: Vector2 = Vector2(28.0, 60.0)
	var offset: Vector2 = Vector2.ZERO
	var shape_node: CollisionShape2D = null
	if _player_ref.has_method("get_node_or_null"):
		shape_node = _player_ref.get_node_or_null("BodyShape") as CollisionShape2D
	if shape_node != null:
		offset = shape_node.position
		if shape_node.shape is RectangleShape2D:
			size = (shape_node.shape as RectangleShape2D).size
	return Rect2(_player_ref.global_position + offset - size * 0.5, size)

func _attack_shape(attack: Dictionary) -> Dictionary:
	var atype: String = str(attack.get("type", "melee"))
	var result: Dictionary = {}
	if atype == "melee":
		var shape: Variant = attack.get("shape", {})
		var offset: Vector2 = Vector2.ZERO
		var size: Vector2 = Vector2(32.0, 32.0)
		if shape is Dictionary:
			var sd: Dictionary = shape
			var sm: float = get_size_mult()
			var off_arr: Variant = sd.get("offset", [0, 0])
			if off_arr is Array and off_arr.size() >= 2:
				offset = Vector2(float(off_arr[0]), float(off_arr[1])) * sm
			var size_arr: Variant = sd.get("size", [32, 32])
			if size_arr is Array and size_arr.size() >= 2:
				size = Vector2(float(size_arr[0]), float(size_arr[1])) * sm
			offset.x *= float(_facing)
		result = {"type": "rect", "center": global_position + offset, "size": size}
	elif atype == "area":
		var center_mode: String = str(attack.get("center", "self"))
		var center: Vector2 = _area_center_fixed if center_mode == "player_at_telegraph_start" else global_position
		var shape: Variant = attack.get("shape", {})
		var radius: float = 48.0
		var size: Vector2 = Vector2(64.0, 64.0)
		var offset: Vector2 = Vector2.ZERO
		var stype: String = "circle"
		var sm_area: float = get_size_mult()
		if shape is Dictionary:
			var sd: Dictionary = shape
			stype = str(sd.get("type", "circle"))
			if stype == "circle":
				radius = float(sd.get("radius", 48.0)) * sm_area
			else:
				var sarr: Variant = sd.get("size", [64, 64])
				if sarr is Array and sarr.size() >= 2:
					size = Vector2(float(sarr[0]), float(sarr[1])) * sm_area
			var oarr: Variant = sd.get("offset", [0, 0])
			if oarr is Array and oarr.size() >= 2:
				offset = Vector2(float(oarr[0]), float(oarr[1])) * sm_area
			offset.x *= float(_facing)
			center += offset
		if stype == "circle":
			result = {"type": "circle", "center": center, "radius": radius}
		else:
			result = {"type": "rect", "center": center, "size": size}
	elif atype == "charge":
		var cfg: Dictionary = attack.get("charge", {}) if attack.get("charge", {}) is Dictionary else {}
		var max_dist: float = float(cfg.get("max_distance", attack.get("distance_max", 200.0))) * get_size_mult()
		result = {"type": "line", "from": global_position, "to": global_position + Vector2(float(_facing) * max_dist, 0.0)}
	elif atype == "jump_slam":
		var shock: Variant = attack.get("shock", {})
		var radius: float = 64.0
		if shock is Dictionary:
			radius = float((shock as Dictionary).get("radius", 64.0)) * get_size_mult()
		result = {"type": "circle", "center": Vector2(_jump_target_x, _jump_floor_y), "radius": radius}
	elif atype == "projectile":
		result = {"type": "line", "from": global_position, "to": global_position + Vector2(float(_facing) * 100.0, 0.0)}
	elif atype == "summon":
		result = {"type": "rect", "center": global_position, "size": Vector2(16.0, 16.0)}
	else:
		result = {"type": "rect", "center": global_position, "size": Vector2(32.0, 32.0)}
	return result

func get_size_mult() -> float:
	var stats: Dictionary = def.get("stats", {})
	return clampf(float(stats.get("size_mult", 1.0)), 0.5, 6.0)

func _get_size() -> Vector2:
	var stats: Dictionary = def.get("stats", {})
	var size_arr: Variant = stats.get("size", [30, 44])
	var base: Vector2 = Vector2(30.0, 44.0)
	if size_arr is Array and size_arr.size() >= 2:
		base = Vector2(float(size_arr[0]), float(size_arr[1]))
	return base * get_size_mult()

func _get_stat(key: String, fallback: Variant) -> Variant:
	var stats: Dictionary = def.get("stats", {})
	return stats.get(key, fallback)

func _get_movement() -> Dictionary:
	var m: Variant = def.get("movement", {})
	if m is Dictionary:
		return m
	return {}

func _get_senses() -> Dictionary:
	var s: Variant = def.get("senses", {})
	if s is Dictionary:
		return s
	return {}

func _boss_phases() -> Array:
	var phases: Variant = def.get("phases", [])
	if phases is Array:
		return phases
	return []

func _init_boss_phase() -> void:
	if not _is_boss:
		return
	var phases: Array = _boss_phases()
	if phases.is_empty():
		_current_phase_id = ""
		_phase_allowed_attacks = []
		return
	# Sort by hp_below desc.
	var sorted: Array = phases.duplicate()
	sorted.sort_custom(func(a, b): return float((a as Dictionary).get("hp_below", 0.0)) < float((b as Dictionary).get("hp_below", 0.0)))
	var ratio: float = 1.0
	if _max_hp > 0:
		ratio = float(_hp) / float(_max_hp)
	var chosen: Dictionary = sorted[sorted.size() - 1]
	for p in sorted:
		if p is Dictionary and ratio <= float((p as Dictionary).get("hp_below", 0.0)):
			chosen = p
			break
	_apply_phase(chosen, false)

func _apply_phase(phase: Dictionary, transition: bool) -> void:
	if not (phase is Dictionary):
		return
	_current_phase_id = str(phase.get("id", ""))
	_current_phase_name = str(phase.get("name", _current_phase_id))
	_phase_speed_mult = float(phase.get("speed_mult", 1.0))
	_phase_telegraph_mult = float(phase.get("telegraph_mult", 1.0))
	_phase_gap_mult = float(phase.get("gap_mult", 1.0))
	var allowed: Variant = phase.get("attacks_enabled", phase.get("attacks", []))
	if (not (allowed is Array)) and phase.has("set") and phase.get("set") is Dictionary:
		allowed = (phase.get("set") as Dictionary).get("attacks_enabled", [])
	if allowed is Array:
		_phase_allowed_attacks = (allowed as Array).duplicate()
	else:
		_phase_allowed_attacks = []
	var tint_raw: String = str(phase.get("tint", "#ffffff"))
	_phase_tint = Color(tint_raw) if Color.html_is_valid(tint_raw) else Color.WHITE
	if _visual != null:
		_visual.set_tint(_phase_tint, 0.4)
	if transition:
		if _proc_anim != null:
			_proc_anim.trigger("roar")
		_transition_timer = float(phase.get("transition_time", phase.get("invulnerable_time", 0.0)))
		if _transition_timer > 0.0:
			_invulnerable = true
		var summon: Variant = phase.get("summon_on_enter", phase.get("summon", null))
		if summon is Dictionary:
			_summon_phase_minions(summon as Dictionary)
	# Boss intro handling in context.

func _summon_phase_minions(data: Dictionary) -> void:
	var creature_id: String = str(data.get("creature_id", "walker"))
	if creature_id == "":
		return
	var count: int = int(data.get("count", 1))
	var offsets: Variant = data.get("offsets", data.get("spawn_offsets", []))
	var max_alive: int = int(data.get("max_alive", 3))
	var alive: int = 0
	if get_parent() != null:
		for child in get_parent().get_children():
			if child is Creature and child != self and str(child.def.get("id", "")) == creature_id:
				alive += 1
	var to_spawn: int = mini(count, maxi(0, max_alive - alive))
	for i in range(to_spawn):
		var x_offset: float = float(i * 24 - (to_spawn - 1) * 12)
		if offsets is Array and i < offsets.size() and offsets[i] is Array and (offsets[i] as Array).size() >= 1:
			x_offset = float((offsets[i] as Array)[0])
		_spawn_summon(creature_id, x_offset)

func _check_phase_transition() -> void:
	if not _is_boss or _hp <= 0:
		return
	var phases: Array = _boss_phases()
	if phases.is_empty():
		return
	var sorted: Array = phases.duplicate()
	sorted.sort_custom(func(a, b): return float((a as Dictionary).get("hp_below", 0.0)) < float((b as Dictionary).get("hp_below", 0.0)))
	var ratio: float = float(_hp) / float(maxi(_max_hp, 1))
	var target: Dictionary = sorted[sorted.size() - 1]
	for p in sorted:
		if p is Dictionary and ratio <= float((p as Dictionary).get("hp_below", 0.0)):
			target = p
			break
	var new_id: String = str(target.get("id", ""))
	if new_id == "" or new_id == _current_phase_id:
		return
	# Only move forward to lower hp phases.
	var current_index: int = 0
	var target_index: int = 0
	for i in range(sorted.size()):
		if str((sorted[i] as Dictionary).get("id", "")) == _current_phase_id:
			current_index = i
		if str((sorted[i] as Dictionary).get("id", "")) == new_id:
			target_index = i
	if target_index >= current_index:
		return
	_apply_phase(target, true)

func _physics_process(delta: float) -> void:
	# Poise regeneration and stagger immunity tick in every state.
	if _stagger_immunity > 0.0:
		_stagger_immunity = maxf(0.0, _stagger_immunity - delta)
	if _poise_regen_timer > 0.0:
		_poise_regen_timer = maxf(0.0, _poise_regen_timer - delta)
		if _poise_regen_timer <= 0.0:
			_poise_left = int(def.get("stats", {}).get("poise", 0))
	# Cooldowns must tick even during intro, transitions, attacks and stagger.
	for key in _attack_cooldowns.keys():
		_attack_cooldowns[key] = maxf(0.0, float(_attack_cooldowns[key]) - delta)
	if _hp <= 0:
		return
	# Intro timer for bosses.
	if _is_boss and _intro_timer > 0.0:
		_intro_timer = maxf(0.0, _intro_timer - delta)
		if not _intro_started and ctx != null and ctx.has_method("start_boss_intro"):
			_intro_started = true
			ctx.start_boss_intro(self, _intro_timer + delta, _boss_name)
		if _intro_timer <= 0.0:
			_invulnerable = false
		# Still gravity.
		var gravity_on: bool = bool(_get_stat("gravity", true))
		if gravity_on:
			velocity.y = 0.0 if is_on_floor() else minf(velocity.y + 1200.0 * delta, 800.0)
		else:
			velocity.y = 0.0
		move_and_slide()
		_update_proc_visibility()
		_sync_visual_animation()
		queue_redraw()
		return
	# Transition timer.
	if _transition_timer > 0.0:
		_transition_timer = maxf(0.0, _transition_timer - delta)
		if _transition_timer <= 0.0:
			_invulnerable = false
	# Sleep if far from camera/player.
	if _should_sleep():
		velocity = Vector2.ZERO
		move_and_slide()
		if _proc_anim != null:
			_proc_anim.active = false
		return
	_find_player_if_needed()
	if _iframes > 0.0:
		_iframes = maxf(0.0, _iframes - delta)
	if _iframes <= 0.0:
		modulate = Color(1.0, 1.0, 1.0, 1.0)
	if _attack_gap_timer > 0.0:
		_attack_gap_timer = maxf(0.0, _attack_gap_timer - delta)
	if _memory_timer > 0.0:
		_memory_timer = maxf(0.0, _memory_timer - delta)
	_update_proc_visibility()
	_sync_visual_animation()
	if _state == State.STAGGER:
		_stagger_timer = maxf(0.0, _stagger_timer - delta)
		velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
		velocity.y = 0.0 if is_on_floor() else minf(velocity.y + 1200.0 * delta, 800.0)
		move_and_slide()
		if _stagger_timer <= 0.0:
			_state = State.IDLE
		return
	if _state == State.ATTACK:
		_update_attack(delta)
		return
	# Perception.
	var can_see: bool = _can_see_player()
	if can_see:
		# ALERT только при первом замечании игрока (до обновления таймера памяти).
		var first_notice: bool = _memory_timer <= 0.0
		_memory_timer = float(_get_senses().get("memory_time", 2.0))
		if first_notice and (_state == State.IDLE or _state == State.PATROL):
			_state = State.ALERT
			_state_timer = 0.3
	else:
		if _memory_timer <= 0.0 and _state in [State.ALERT, State.ATTACK]:
			_state = State.PATROL
	# State timer.
	if _state == State.ALERT:
		_state_timer = maxf(0.0, _state_timer - delta)
		if _state_timer <= 0.0:
			_state = State.PATROL
	# Movement.
	_do_movement(delta)
	# Try attack.
	if _state in [State.PATROL, State.ALERT, State.IDLE]:
		_try_start_attack()
	# Gravity.
	var gravity_on: bool = bool(_get_stat("gravity", true))
	if gravity_on:
		velocity.y = 0.0 if is_on_floor() else minf(velocity.y + 1200.0 * delta, 800.0)
	else:
		velocity.y = 0.0
	move_and_slide()
	# Turn at wall.
	var mtype: String = str(_get_movement().get("type", "walker"))
	if mtype == "walker" and is_on_wall():
		_facing = -_facing

func _should_sleep() -> bool:
	if _player_ref == null:
		return false
	var dist: float = global_position.distance_to(_player_ref.global_position)
	if _activate == "near":
		return dist > 320.0
	if _activate == "on_screen":
		var viewport: Viewport = get_viewport()
		if viewport != null:
			var rect: Rect2 = viewport.get_visible_rect()
			var screen_pos: Vector2 = viewport.get_canvas_transform() * global_position
			if not rect.grow(64.0).has_point(screen_pos):
				return true
	return dist > 1200.0

func _find_player_if_needed() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		_find_player()

func _can_see_player() -> bool:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return false
	var senses: Dictionary = _get_senses()
	var aggro: float = float(senses.get("aggro_range", 260.0))
	var dist: float = global_position.distance_to(_player_ref.global_position)
	if dist > aggro:
		return false
	if not bool(senses.get("need_line_of_sight", true)):
		return true
	return _line_of_sight()

func _line_of_sight() -> bool:
	if _player_ref == null:
		return false
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, _player_ref.global_position)
	q.collision_mask = GameConfig.PhysicsLayer.WORLD
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return true
	var collider: Object = hit.get("collider")
	return collider == _player_ref

func _do_movement(delta: float) -> void:
	var mtype: String = str(_get_movement().get("type", "walker"))
	var stats: Dictionary = def.get("stats", {})
	var speed: float = float(stats.get("speed", 70)) * _phase_speed_mult
	match mtype:
		"walker":
			if _is_boss and _memory_timer > 0.0:
				_do_boss_chase(delta, speed)
			else:
				_do_walker(delta, speed)
		"chaser":
			_do_chaser(delta, speed)
		"jumper":
			_do_jumper(delta, speed)
		"flyer":
			_do_flyer(delta, speed)
		"turret":
			_do_turret(delta)
		"charger":
			_do_chaser(delta, speed * 0.5)
		_:
			velocity.x = 0.0

func _do_walker(delta: float, speed: float) -> void:
	var m: Dictionary = _get_movement()
	var patrol_cells: int = int(m.get("patrol_cells", 4))
	if _patrol_range_override >= 0:
		patrol_cells = _patrol_range_override
	var left_limit: float = _home_pos.x - float(patrol_cells * GameConfig.CELL_SIZE)
	var right_limit: float = _home_pos.x + float(patrol_cells * GameConfig.CELL_SIZE)
	if global_position.x <= left_limit:
		_facing = 1
	elif global_position.x >= right_limit:
		_facing = -1
	# Ledge check: turn before walking off an edge.
	if is_on_floor():
		var sm: float = get_size_mult()
		var size: Vector2 = _get_size()
		var probe_x: float = global_position.x + float(_facing) * (size.x * 0.5 + 6.0 * sm)
		var probe_y: float = global_position.y + size.y * 0.5 - 2.0 * sm
		var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
		var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(Vector2(probe_x, probe_y), Vector2(probe_x, probe_y + 32.0 * sm))
		q.collision_mask = GameConfig.PhysicsLayer.WORLD
		if space.intersect_ray(q).is_empty():
			_facing = -_facing
	velocity.x = float(_facing) * speed
	# We'll rely on is_on_wall after move; edge handled by ray below.

func _do_boss_chase(delta: float, speed: float) -> void:
	## Босс не патрулирует, пока видит игрока: идёт к нему и останавливается на дистанции ближнего боя.
	if _player_ref == null or not is_instance_valid(_player_ref):
		_do_walker(delta, speed)
		return
	var dx: float = _player_ref.global_position.x - global_position.x
	var dir: int = 1 if dx > 0.0 else -1
	_facing = dir
	var stop_distance: float = 48.0
	if absf(dx) > stop_distance and not _boss_ledge_ahead(dir):
		velocity.x = float(dir) * speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * delta * 8.0)

func _boss_ledge_ahead(direction: int) -> bool:
	## true, если впереди обрыв: босс не сходит с платформы.
	if not is_on_floor():
		return false
	var sm: float = get_size_mult()
	var half: Vector2 = _get_size() * 0.5
	var probe: Vector2 = global_position + Vector2(float(direction) * (half.x + 8.0 * sm), half.y - 4.0 * sm)
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(probe, probe + Vector2(0.0, 40.0 * sm))
	q.collision_mask = GameConfig.PhysicsLayer.WORLD
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()

func _floor_y_at(x: float, from_y: float) -> float:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(Vector2(x, from_y), Vector2(x, from_y + 200.0))
	q.collision_mask = GameConfig.PhysicsLayer.WORLD
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return from_y
	return float((hit.get("position") as Vector2).y)

func _do_chaser(delta: float, speed: float) -> void:
	var senses: Dictionary = _get_senses()
	var lose: float = float(senses.get("lose_range", 420.0))
	if _player_ref != null and is_instance_valid(_player_ref):
		var dist: float = global_position.distance_to(_player_ref.global_position)
		if dist <= lose and _memory_timer > 0.0:
			var dir: int = 1 if _player_ref.global_position.x > global_position.x else -1
			_facing = dir
			velocity.x = float(dir) * speed
			return
	# Return home.
	if absf(global_position.x - _home_pos.x) > 4.0:
		var dir: int = 1 if _home_pos.x > global_position.x else -1
		_facing = dir
		velocity.x = float(dir) * speed
	else:
		velocity.x = 0.0

func _do_jumper(delta: float, speed: float) -> void:
	var m: Dictionary = _get_movement()
	var interval: float = float(m.get("interval", 2.0))
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state_timer = interval
		if is_on_floor():
			var jump_height: float = float(m.get("jump_height", 96.0))
			velocity.y = -sqrt(2.0 * 1200.0 * jump_height)
			if bool(m.get("jump_towards_player", true)) and _player_ref != null and is_instance_valid(_player_ref):
				var dx: float = _player_ref.global_position.x - global_position.x
				velocity.x = clampf(dx, -speed, speed)
	velocity.x = move_toward(velocity.x, 0.0, speed * delta * 2.0)

func _do_flyer(delta: float, speed: float) -> void:
	var m: Dictionary = _get_movement()
	var hover: float = float(m.get("hover_height", 64.0))
	var amp: float = float(m.get("amplitude", 8.0))
	var freq: float = float(m.get("frequency", 1.5))
	var target_y: float = _home_pos.y - hover
	# Sine bob.
	target_y += sin(Time.get_ticks_msec() / 1000.0 * freq * TAU) * amp
	var dy: float = target_y - global_position.y
	velocity.y = clampf(dy * 4.0, -speed, speed)
	if _player_ref != null and is_instance_valid(_player_ref):
		var senses: Dictionary = _get_senses()
		var aggro: float = float(senses.get("aggro_range", 260.0))
		if global_position.distance_to(_player_ref.global_position) <= aggro:
			var dx: float = _player_ref.global_position.x - global_position.x
			velocity.x = clampf(dx, -speed, speed)
			_facing = 1 if dx > 0 else -1
			return
	velocity.x = move_toward(velocity.x, 0.0, speed * delta * 2.0)

func _do_turret(delta: float) -> void:
	velocity.x = 0.0
	if _player_ref != null and is_instance_valid(_player_ref):
		_facing = 1 if _player_ref.global_position.x > global_position.x else -1

func _try_start_attack() -> void:
	if _attack_gap_timer > 0.0:
		return
	var attacks: Array = def.get("attacks", [])
	if not (attacks is Array) or attacks.is_empty():
		return
	# Boss phase attack filtering.
	if _is_boss and not _phase_allowed_attacks.is_empty():
		var filtered: Array = []
		for a in attacks:
			if a is Dictionary and _phase_allowed_attacks.has(str((a as Dictionary).get("id", ""))):
				filtered.append(a)
		attacks = filtered
		if attacks.is_empty():
			return
	var available: Array = []
	for a in attacks:
		if not (a is Dictionary):
			continue
		var ad: Dictionary = a
		var attack_id: String = str(ad.get("id", ""))
		if _attack_cooldowns.get(attack_id, 0.0) > 0.0:
			continue
		if not _attack_available(ad):
			continue
		available.append(ad)
	if available.is_empty():
		return
	var total_weight: float = 0.0
	for a in available:
		total_weight += float((a as Dictionary).get("weight", 1))
	if total_weight <= 0.0:
		return
	var roll: float = _rng.randf() * total_weight
	var acc: float = 0.0
	for a in available:
		acc += float((a as Dictionary).get("weight", 1))
		if roll <= acc:
			_start_attack(a as Dictionary)
			return

func _attack_available(ad: Dictionary) -> bool:
	var player: Node = _player_ref
	if player == null or not is_instance_valid(player):
		return false
	var dist: float = global_position.distance_to(player.global_position)
	var sm: float = get_size_mult()
	var min_r: float = float(ad.get("min_range", 0)) * sm
	var max_r: float = float(ad.get("max_range", 9999)) * sm
	if dist < min_r or dist > max_r:
		return false
	var requires: Variant = ad.get("requires", {})
	if requires is Dictionary:
		var rd: Dictionary = requires
		if bool(rd.get("on_floor", false)) and not is_on_floor():
			return false
		if bool(rd.get("line_of_sight", false)) and not _line_of_sight():
			return false
	var phases: Variant = ad.get("phases", [])
	if phases is Array and not (phases as Array).is_empty():
		if not (phases as Array).has(_current_phase_id):
			return false
	var gravity_on: bool = bool(_get_stat("gravity", true))
	var atype: String = str(ad.get("type", "melee"))
	if atype == "jump_slam" and not gravity_on:
		return false
	if atype == "jump_slam":
		var need: float = _get_size().y + 2.0 * float(GameConfig.CELL_SIZE)
		var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
		var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0.0, -need))
		q.collision_mask = GameConfig.PhysicsLayer.WORLD
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			return false
	return true

func _start_attack(ad: Dictionary) -> void:
	_attack_data = ad.duplicate(true)
	_attack_phase = "telegraph"
	_attack_timer = float(ad.get("telegraph", {}).get("time", 0.45)) * _phase_telegraph_mult
	if _attack_timer < 0.25:
		_attack_timer = 0.25
	_attack_hit_done = false
	_attack_active_started = false
	_charge_hit_done = false
	_charge_dist = 0.0
	_jump_launched = false
	_jump_landed = false
	# Fix area center at telegraph start.
	var atype: String = str(ad.get("type", "melee"))
	if atype == "area":
		var center_mode: String = str(ad.get("center", "self"))
		if center_mode == "player_at_telegraph_start" and _player_ref != null and is_instance_valid(_player_ref):
			_area_center_fixed = _player_ref.global_position
		else:
			_area_center_fixed = global_position
	# Fix jump landing at telegraph start.
	if atype == "jump_slam":
		var cfg: Dictionary = ad.get("jump", {}) if ad.get("jump", {}) is Dictionary else {}
		var max_dx: float = float(cfg.get("max_air_dx", cfg.get("max_dx", 420.0))) * get_size_mult()
		var target_dx: float = 0.0
		if _player_ref != null and is_instance_valid(_player_ref):
			target_dx = _player_ref.global_position.x - global_position.x
		_jump_target_x = global_position.x + clampf(target_dx, -max_dx, max_dx)
		_jump_floor_y = _floor_y_at(_jump_target_x, global_position.y)
	# Face player for charge.
	if atype == "charge" and _player_ref != null and is_instance_valid(_player_ref):
		_facing = 1 if _player_ref.global_position.x > global_position.x else -1
		_charge_dir = _facing
		var cfg: Dictionary = ad.get("charge", {}) if ad.get("charge", {}) is Dictionary else {}
		_charge_target = global_position + Vector2(float(_charge_dir) * float(cfg.get("distance_max", cfg.get("max_distance", 200.0))) * get_size_mult(), 0.0)
	_state = State.ATTACK
	if _visual != null:
		var telegraph_color: Color = Color("#fbbf24")
		var t: Variant = _attack_data.get("telegraph", {})
		if t is Dictionary:
			telegraph_color = Color(str((t as Dictionary).get("color", "#fbbf24")))
		_visual.set_telegraph(float(_attack_data.get("telegraph", {}).get("time", 0.45)), telegraph_color)
		_visual.play_animation("attack_" + str(_attack_data.get("id", "")))
	# Movement multiplier during telegraph.
	velocity.x *= float(ad.get("move_during", 0.0))

func _update_attack(delta: float) -> void:
	_attack_timer -= delta
	if _attack_phase == "telegraph":
		# Face player during early telegraph for charge/jump.
		var atype0: String = str(_attack_data.get("type", "melee"))
		if atype0 in ["charge", "jump_slam"] and _player_ref != null and is_instance_valid(_player_ref) and _attack_timer > 0.0:
			_facing = 1 if _player_ref.global_position.x > global_position.x else -1
			if atype0 == "charge":
				_charge_dir = _facing
		if _attack_timer <= 0.0:
			_attack_phase = "active"
			_attack_timer = float(_attack_data.get("active_time", 0.15))
			_attack_active_started = false
			var atype: String = str(_attack_data.get("type", "melee"))
			if atype == "charge":
				if _visual != null:
					_visual.play_animation("charge_run")
			elif atype != "jump_slam":
				_do_attack_active()
		return
	if _attack_phase == "active":
		var atype: String = str(_attack_data.get("type", "melee"))
		if atype == "charge":
			if _do_charge_active(delta):
				_attack_phase = "recovery"
				_attack_timer = float(_attack_data.get("recovery_time", 0.4))
				if _visual != null:
					_visual.play_recovery()
			return
		elif atype == "jump_slam":
			if _do_jump_slam_active(delta):
				_attack_phase = "recovery"
				_attack_timer = float(_attack_data.get("recovery_time", 0.4))
				if _visual != null:
					_visual.play_recovery()
			return
		else:
			if not _attack_active_started:
				_attack_active_started = true
				_do_attack_active()
			if _attack_timer <= 0.0:
				_attack_phase = "recovery"
				_attack_timer = float(_attack_data.get("recovery_time", 0.4))
				if _visual != null:
					_visual.play_recovery()
			return
	# recovery
	if _attack_timer <= 0.0:
		var cd: float = float(_attack_data.get("cooldown", 1.0))
		var aid: String = str(_attack_data.get("id", ""))
		_attack_cooldowns[aid] = cd
		_attack_gap_timer = _attack_gap * _phase_gap_mult
		_attack_data = {}
		_state = State.PATROL

func _do_attack_active() -> void:
	var atype: String = str(_attack_data.get("type", "melee"))
	match atype:
		"melee":
			_do_melee_active()
		"projectile":
			_do_projectile_active()
		"area":
			_do_area_active()
		"charge":
			pass
		"jump_slam":
			pass
		"summon":
			_do_summon_active()

func _do_melee_active() -> void:
	if _attack_hit_done:
		return
	if _player_ref == null or not is_instance_valid(_player_ref):
		return
	var shape: Variant = _attack_data.get("shape", {})
	var sm: float = get_size_mult()
	var offset: Vector2 = Vector2.ZERO
	var size: Vector2 = Vector2(32.0, 32.0)
	if shape is Dictionary:
		var sd: Dictionary = shape
		var off_arr: Variant = sd.get("offset", [0, 0])
		if off_arr is Array and off_arr.size() >= 2:
			offset = Vector2(float(off_arr[0]), float(off_arr[1])) * sm
		var size_arr: Variant = sd.get("size", [32, 32])
		if size_arr is Array and size_arr.size() >= 2:
			size = Vector2(float(size_arr[0]), float(size_arr[1])) * sm
	offset.x *= float(_facing)
	var center: Vector2 = global_position + offset
	var prect: Rect2 = Rect2(center - size * 0.5, size)
	var player_rect: Rect2 = _player_rect()
	if player_rect.size != Vector2.ZERO and prect.intersects(player_rect):
		var player: Player = _player_ref
		var dmg: int = int(round(float(_attack_data.get("damage", 1)) * _damage_mult))
		var kb: Variant = _attack_data.get("knockback", [0, 0])
		var kx: float = 0.0
		var ky: float = 0.0
		if kb is Array and kb.size() >= 2:
			kx = float(kb[0]) * float(_facing)
			ky = float(kb[1])
		player.take_damage(dmg, global_position)
		if player.has_method("apply_knockback"):
			player.apply_knockback(Vector2(kx, ky))
		_attack_hit_done = true

func _do_projectile_active() -> void:
	var count: int = int(_attack_data.get("count", 1))
	var spread: float = float(_attack_data.get("spread_deg", 0.0))
	var speed: float = float(_attack_data.get("speed", 200.0))
	var grav: float = float(_attack_data.get("gravity", 0.0))
	var life: float = float(_attack_data.get("lifetime", 2.5))
	var pierce: int = int(_attack_data.get("pierce", 0))
	var dmg: int = int(round(float(_attack_data.get("damage", 1)) * _damage_mult))
	var offset_arr: Variant = _attack_data.get("spawn_offset", [0, 0])
	# Cap active projectiles.
	var active_count: int = 0
	if get_parent() != null:
		for child in get_parent().get_children():
			if child is CreatureProjectile:
				active_count += 1
	if active_count >= 24:
		return
	var sm: float = get_size_mult()
	var offset: Vector2 = Vector2.ZERO
	if offset_arr is Array and offset_arr.size() >= 2:
		offset = Vector2(float(offset_arr[0]), float(offset_arr[1])) * sm
	offset.x *= float(_facing)
	var aim: String = str(_attack_data.get("aim", "facing"))
	for i in range(count):
		var angle_deg: float = 0.0
		if aim == "at_player" and _player_ref != null and is_instance_valid(_player_ref):
			var to_player: Vector2 = _player_ref.global_position - (global_position + offset)
			angle_deg = rad_to_deg(to_player.angle())
		elif aim == "fixed_angle":
			angle_deg = float(_attack_data.get("fixed_angle", 0.0))
		if count > 1:
			angle_deg += (float(i) - float(count - 1) * 0.5) * spread
		var vel: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(angle_deg)) * speed
		vel.x *= float(_facing) if aim == "facing" else 1.0
		var proj = _acquire_projectile()
		proj.global_position = global_position + offset
		proj.size = Vector2(12.0, 12.0) * get_size_mult()
		var proj_color: Color = Color("#fb923c")
		var cvar: Variant = _attack_data.get("color", null)
		if cvar != null:
			proj_color = Color(str(cvar))
		proj.setup(vel, dmg, life, grav, pierce, proj_color)

func _do_area_active() -> void:
	# Telegraph already waited; apply damage now in a zone.
	var center_mode: String = str(_attack_data.get("center", "self"))
	var center: Vector2 = global_position
	if center_mode == "player_at_telegraph_start":
		center = _area_center_fixed
	var shape: Variant = _attack_data.get("shape", {})
	var sm: float = get_size_mult()
	var radius: float = 48.0
	var size: Vector2 = Vector2(64.0, 64.0)
	var offset: Vector2 = Vector2.ZERO
	if shape is Dictionary:
		var sd: Dictionary = shape
		if str(sd.get("type", "circle")) == "circle":
			radius = float(sd.get("radius", 48.0)) * sm
		else:
			var sarr: Variant = sd.get("size", [64, 64])
			if sarr is Array and sarr.size() >= 2:
				size = Vector2(float(sarr[0]), float(sarr[1])) * sm
		var oarr: Variant = sd.get("offset", [0, 0])
		if oarr is Array and oarr.size() >= 2:
			offset = Vector2(float(oarr[0]), float(oarr[1])) * sm
	offset.x *= float(_facing)
	center += offset
	var dmg: int = int(round(float(_attack_data.get("damage", 1)) * _damage_mult))
	if _player_ref != null and is_instance_valid(_player_ref):
		var in_zone: bool = false
		var player_rect: Rect2 = _player_rect()
		if shape is Dictionary and str((shape as Dictionary).get("type", "circle")) == "circle":
			if player_rect.size == Vector2.ZERO:
				in_zone = false
			else:
				# circle vs rect intersection
				var closest: Vector2 = Vector2(clampf(center.x, player_rect.position.x, player_rect.end.x), clampf(center.y, player_rect.position.y, player_rect.end.y))
				in_zone = center.distance_to(closest) <= radius
		else:
			var rect: Rect2 = Rect2(center - size * 0.5, size)
			in_zone = player_rect.size != Vector2.ZERO and rect.intersects(player_rect)
		if in_zone:
			var player: Player = _player_ref
			player.take_damage(dmg, global_position)

func _do_charge_active(delta: float) -> bool:
	# Returns true when charge finished.
	var cfg: Dictionary = _attack_data.get("charge", {}) if _attack_data.get("charge", {}) is Dictionary else {}
	var speed: float = float(cfg.get("speed", _attack_data.get("speed", 400.0)))
	var max_dist: float = float(cfg.get("max_distance", _attack_data.get("distance_max", 200.0))) * get_size_mult()
	var stun_on_wall: bool = bool(cfg.get("stun_on_wall", _attack_data.get("stun_on_wall", false)))
	var stun_time: float = float(cfg.get("stun_time", _attack_data.get("stun_time", 0.8)))
	var gravity_on: bool = bool(_get_stat("gravity", true))
	if not gravity_on:
		# Flyer: straight line to player (fixed target at telegraph start).
		if _charge_dist <= 0.0:
			_charge_target = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else global_position + Vector2(float(_charge_dir) * max_dist, 0.0)
		var to_target: Vector2 = _charge_target - global_position
		var dist_left: float = to_target.length()
		if dist_left <= 4.0 or _charge_dist >= max_dist:
			velocity = Vector2.ZERO
			return true
		var step: float = minf(speed * delta, dist_left)
		var dir_vec: Vector2 = to_target.normalized()
		# Wall check.
		var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
		var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, global_position + dir_vec * step)
		q.collision_mask = GameConfig.PhysicsLayer.WORLD
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			velocity = Vector2.ZERO
			return true
		global_position += dir_vec * step
		_charge_dist += step
		# Damage on contact.
		if not _charge_hit_done and _player_ref != null and is_instance_valid(_player_ref):
			if not (_player_ref.is_dashing() if _player_ref.has_method("is_dashing") else false):
				var body_rect: Rect2 = Rect2(global_position - _get_size() * 0.5, _get_size())
				if body_rect.intersects(_player_rect()):
					var player: Player = _player_ref
					var dmg: int = int(round(float(_attack_data.get("damage", 1)) * _damage_mult))
					player.take_damage(dmg, global_position)
					if player.has_method("apply_knockback"):
						var kb: Variant = _attack_data.get("knockback", [0, 0])
						var kx: float = 0.0
						if kb is Array and kb.size() >= 1:
							kx = float(kb[0]) * float(_charge_dir)
						player.apply_knockback(Vector2(kx, 0.0))
			_charge_hit_done = true
		velocity = dir_vec * speed
		return false
	# Walker: horizontal charge.
	if _charge_dist <= 0.0:
		_charge_dir = _facing
	var dir: int = _charge_dir
	var start_x: float = global_position.x
	# Wall raycast to max distance.
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var target: Vector2 = global_position + Vector2(float(dir) * max_dist, 0.0)
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, target)
	q.collision_mask = GameConfig.PhysicsLayer.WORLD
	var hit: Dictionary = space.intersect_ray(q)
	var wall_hit: bool = not hit.is_empty()
	var wall_x: float = target.x
	if wall_hit:
		wall_x = float((hit.get("position") as Vector2).x)
	# Movement this frame.
	var move_speed: float = speed
	velocity.x = float(dir) * move_speed
	velocity.y = 0.0 if is_on_floor() else minf(velocity.y + 1200.0 * delta, 800.0)
	move_and_slide()
	_charge_dist += absf(velocity.x) * delta
	# Damage on contact.
	if not _charge_hit_done and _player_ref != null and is_instance_valid(_player_ref):
		if not (_player_ref.is_dashing() if _player_ref.has_method("is_dashing") else false):
			var body_rect: Rect2 = Rect2(global_position - _get_size() * 0.5, _get_size())
			if body_rect.intersects(_player_rect()):
				var player: Player = _player_ref
				var dmg: int = int(round(float(_attack_data.get("damage", 1)) * _damage_mult))
				player.take_damage(dmg, global_position)
				if player.has_method("apply_knockback"):
					var kb: Variant = _attack_data.get("knockback", [0, 0])
					var kx: float = 0.0
					if kb is Array and kb.size() >= 1:
						kx = float(kb[0]) * float(dir)
					player.apply_knockback(Vector2(kx, 0.0))
				_charge_hit_done = true
	# End conditions.
	var reached_wall: bool = wall_hit and absf(global_position.x - wall_x) < 8.0 and is_on_wall()
	var ledge: bool = _boss_ledge_ahead(dir)
	if reached_wall:
		velocity.x = 0.0
		if stun_on_wall:
			_enter_stagger(stun_time)
		return true
	if _charge_dist >= max_dist or ledge or is_on_wall():
		if is_on_wall() and stun_on_wall:
			_enter_stagger(stun_time)
			return true
		velocity.x = 0.0
		return true
	return false

func _do_jump_slam_active(delta: float) -> bool:
	var cfg: Dictionary = _attack_data.get("jump", {}) if _attack_data.get("jump", {}) is Dictionary else {}
	var shock: Dictionary = _attack_data.get("shock", {}) if _attack_data.get("shock", {}) is Dictionary else {}
	var jump_speed: float = float(cfg.get("speed", 760.0))
	var max_dx: float = float(cfg.get("max_air_dx", cfg.get("max_dx", 420.0)))
	if not _jump_launched:
		_jump_launched = true
		if _visual != null:
			_visual.play_animation("jump")
		var air_time: float = 2.0 * jump_speed / 1200.0
		if air_time <= 0.0:
			air_time = 0.5
		velocity = Vector2((_jump_target_x - global_position.x) / air_time, -jump_speed)
	# Gravity.
	velocity.y = minf(velocity.y + 1200.0 * delta, 800.0)
	move_and_slide()
	# Landing check.
	if _jump_launched and is_on_floor() and velocity.y >= 0.0:
		# land
		_jump_landed = true
		if _visual != null:
			_visual.play_animation("land")
		if _proc_anim != null:
			_proc_anim.trigger("land")
		var radius: float = float(shock.get("radius", 64.0)) * get_size_mult()
		var feet: Vector2 = global_position + Vector2(0.0, _get_size().y * 0.5)
		if _player_ref != null and is_instance_valid(_player_ref):
			if not (_player_ref.is_dashing() if _player_ref.has_method("is_dashing") else false):
				var closest: Vector2 = Vector2(clampf(feet.x, _player_rect().position.x, _player_rect().end.x), clampf(feet.y, _player_rect().position.y, _player_rect().end.y))
				if feet.distance_to(closest) <= radius:
					var player: Player = _player_ref
					var dmg: int = int(round(float(_attack_data.get("damage", 1)) * _damage_mult))
					player.take_damage(dmg, global_position)
					if player.has_method("apply_knockback"):
						player.apply_knockback(Vector2(0.0, -120.0))
		# Spawn waves.
		_spawn_jump_waves(feet, shock)
		velocity.x = 0.0
		return true
	return false

func _spawn_jump_waves(origin: Vector2, shock: Dictionary) -> void:
	var wave_speed: float = float(shock.get("wave_speed", 300.0))
	var wave_damage: int = int(shock.get("wave_damage", 1))
	var wave_life: float = float(shock.get("wave_life", 1.4))
	var wave_size: Vector2 = Vector2(34.0, 26.0) * get_size_mult()
	var ws: Variant = shock.get("wave_size", [34, 26])
	if ws is Array and ws.size() >= 2:
		wave_size = Vector2(float(ws[0]), float(ws[1])) * get_size_mult()
	for side in [-1.0, 1.0]:
		var proj = _acquire_projectile()
		proj.global_position = origin + Vector2(side * 30.0 * get_size_mult(), -wave_size.y * 0.5)
		proj.setup(Vector2(side * wave_speed, 0.0), wave_damage, wave_life, 0.0, 0)
		if "size" in proj:
			proj.size = wave_size
		if "color" in proj:
			proj.color = Color("#fb923c")
		if "kind" in proj:
			proj.kind = "wave"

func _acquire_projectile() -> CreatureProjectile:
	if _projectile_pool == null:
		_projectile_pool = ObjectPool.new(func(): var p = _ProjectileScene.instantiate(); p.owner_creature = self; return p)
	var proj: CreatureProjectile = _projectile_pool.acquire() as CreatureProjectile
	if proj == null:
		proj = _ProjectileScene.instantiate()
		proj.owner_creature = self
	if proj.get_parent() == null and get_parent() != null:
		get_parent().add_child(proj)
	proj.owner_creature = self
	return proj

func _release_projectile(proj: CreatureProjectile) -> void:
	if proj == null or not is_instance_valid(proj):
		return
	if _projectile_pool != null:
		_projectile_pool.release(proj)
	else:
		proj.queue_free()

func _do_summon_active() -> void:
	var creature_id: String = str(_attack_data.get("creature_id", ""))
	if creature_id == "":
		return
	var count: int = int(_attack_data.get("count", 1))
	var max_alive: int = int(_attack_data.get("max_alive", 3))
	# Count alive summoned of same id in parent.
	var alive: int = 0
	for child in get_parent().get_children():
		if child is Creature and child != self and str(child.def.get("id", "")) == creature_id:
			alive += 1
	var to_spawn: int = mini(count, maxi(0, max_alive - alive))
	var offsets: Variant = _attack_data.get("spawn_offsets", [])
	for i in range(to_spawn):
		var x_offset: float = float(i * 24 - (to_spawn - 1) * 12)
		if offsets is Array and i < offsets.size() and offsets[i] is Array and (offsets[i] as Array).size() >= 1:
			x_offset = float((offsets[i] as Array)[0])
		_spawn_summon(creature_id, x_offset)

func _spawn_summon(creature_id: String, x_offset: float) -> void:
	var sm: float = get_size_mult()
	var x: float = global_position.x + x_offset * sm
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var from_y: float = global_position.y - _get_size().y * 0.5
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(Vector2(x, from_y), Vector2(x, from_y + 800.0))
	q.collision_mask = GameConfig.PhysicsLayer.WORLD
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return
	var hit_y: float = float((hit.get("position") as Vector2).y)
	# Mob size from its def.
	var mob_size: Vector2 = Vector2(30.0, 44.0)
	var mob_sm: float = 1.0
	var summoned_no_loot_def: bool = false
	var loaded: Variant = CreatureLibrary.load_def(creature_id)
	if loaded != null and loaded.has_method("to_dict"):
		var dd: Dictionary = loaded.to_dict()
		var stats: Dictionary = dd.get("stats", {}) if dd.get("stats", {}) is Dictionary else {}
		var size_arr: Variant = stats.get("size", [30, 44])
		if size_arr is Array and size_arr.size() >= 2:
			mob_size = Vector2(float(size_arr[0]), float(size_arr[1]))
		if stats.has("size_mult"):
			mob_sm = clampf(float(stats.get("size_mult", 1.0)), 0.5, 6.0)
		mob_size = mob_size * mob_sm
		if bool(dd.get("summoned_no_loot", false)):
			summoned_no_loot_def = true
	if bool(def.get("summoned_no_loot", false)):
		summoned_no_loot_def = true
	var mob_hitbox_h: float = mob_size.y
	var spawn_y: float = hit_y - mob_hitbox_h / 2.0 - 1.0
	# Inside wall check.
	var pq: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	pq.position = Vector2(x, spawn_y)
	pq.collision_mask = GameConfig.PhysicsLayer.WORLD
	var point_hits: Array = space.intersect_point(pq)
	if not point_hits.is_empty():
		return
	var new_creature = load("res://entities/creature.tscn").instantiate()
	new_creature.global_position = Vector2(x, spawn_y)
	new_creature.apply_props({"creature_id": creature_id})
	if summoned_no_loot_def:
		if new_creature.def is Dictionary:
			new_creature.def["loot"] = {"drops": [], "guaranteed": []}
	new_creature.bind_context(ctx)
	if get_parent() != null:
		get_parent().add_child(new_creature)

func _on_hitbox_body_entered(body: Node) -> void:
	if _hp <= 0 or not (body is Player):
		return
	var player: Player = body
	if player.is_dashing():
		take_damage(1, player.global_position, "melee")
		return
	if player.velocity.y > 40.0 and player.global_position.y < global_position.y - 8.0:
		var stats: Dictionary = def.get("stats", {})
		if bool(stats.get("stompable", true)):
			take_damage(int(stats.get("stomp_damage", 1)), player.global_position, "stomp")
			if player.has_method("bounce"):
				player.bounce(-GameConfig.STOMP_BOUNCE_VELOCITY)
			return
	var run_ctx: Node = ctx if ctx != null else (player.ctx if "ctx" in player else null)
	var contact_damage: int = int(round(float(_get_stat("contact_damage", 1)) * _damage_mult))
	if run_ctx != null and run_ctx.has_method("on_player_hit"):
		run_ctx.on_player_hit(contact_damage, global_position)
	elif player.has_method("take_damage"):
		player.take_damage(contact_damage, global_position)

func take_damage(amount: int, from_pos: Vector2 = Vector2.ZERO, kind: String = "melee") -> void:
	if _hp <= 0 or amount <= 0 or _iframes > 0.0 or _invulnerable or _intro_timer > 0.0 or _transition_timer > 0.0:
		return
	var stats: Dictionary = def.get("stats", {})
	var armor: int = int(stats.get("armor", 0))
	var final_amount: int = maxi(1, amount - armor)
	# Damage multipliers by kind.
	var mults: Variant = def.get("damage_taken_mult", {})
	if mults is Dictionary and mults.has(kind):
		final_amount = maxi(1, int(round(float(final_amount) * float(mults[kind]))))
	if _state == State.STAGGER:
		final_amount = maxi(1, int(round(float(final_amount) * float(stats.get("stagger_damage_mult", 1.5)))))
	_hp -= final_amount
	_iframes = float(stats.get("hit_iframes", 0.1))
	_check_phase_transition()
	# Knockback.
	var kb_resist: float = clampf(float(stats.get("knockback_resist", 0.0)), 0.0, 1.0)
	var dir: float = 1.0 if from_pos.x < global_position.x else -1.0
	var impulse: Vector2 = Vector2(dir * 180.0 * (1.0 - kb_resist), -120.0 * (1.0 - kb_resist))
	velocity += impulse
	# Stagger / poise.
	var super_armor: bool = false
	if _state == State.ATTACK:
		var atype: String = str(_attack_data.get("type", ""))
		if _attack_phase == "active" and (atype == "charge" or atype == "jump_slam"):
			super_armor = true
		else:
			super_armor = bool(_attack_data.get("super_armor", false))
	var poise: int = int(stats.get("poise", 0))
	if poise > 0:
		_poise_left -= 1
		_poise_regen_timer = POISE_REGEN_DELAY
		if _poise_left <= 0 and not super_armor and _stagger_immunity <= 0.0:
			_poise_left = poise
			_stagger_immunity = STAGGER_IMMUNITY_BOSS if _is_boss else STAGGER_IMMUNITY_ENEMY
			_enter_stagger(0.3)
	else:
		if not super_armor:
			_enter_stagger(0.2)
	# Flash.
	modulate = Color(1.0, 0.7, 0.7)
	if _proc_anim != null:
		_proc_anim.trigger("hurt")
	queue_redraw()
	if _hp > 0:
		return
	_die()

func _enter_stagger(duration: float) -> void:
	if _state == State.ATTACK and not _attack_data.is_empty():
		# Атака сорвана: ставим её кулдаун и паузу, чтобы после оглушения не было мусорного состояния.
		_attack_cooldowns[str(_attack_data.get("id", ""))] = float(_attack_data.get("cooldown", 1.0))
		_attack_gap_timer = _attack_gap * _phase_gap_mult
		_attack_data = {}
		_attack_phase = ""
	_state = State.STAGGER
	_stagger_timer = duration
	velocity.x *= 0.3
	if _proc_anim != null:
		_proc_anim.trigger("stagger_start")

func _die() -> void:
	_state = State.DEAD
	if _visual != null:
		_visual.play_animation("death")
	if _proc_anim != null:
		_proc_anim.action = "death"
	_hp = 0
	if ctx != null and ctx.has_method("fx_play"):
		ctx.fx_play("enemy_death", global_position)
	elif ctx != null and ctx.has_method("fx_burst"):
		ctx.fx_burst(global_position, Color("#fb7185"), 10)
	if ctx != null and ctx.has_method("on_enemy_killed"):
		ctx.on_enemy_killed(global_position)
	var drop_pos: Vector2 = global_position
	if _is_boss:
		var hb: Vector2 = _get_size()
		drop_pos = Vector2(global_position.x, global_position.y + hb.y / 2.0 - 24.0)
	_roll_loot(drop_pos)
	if _is_boss:
		var boss_data: Variant = def.get("boss", {})
		if boss_data is Dictionary:
			var on_death: Variant = (boss_data as Dictionary).get("on_death", {})
			if on_death is Dictionary:
				var gear: Variant = (on_death as Dictionary).get("guaranteed_gear", null)
				if gear is Dictionary and ctx != null and ctx.has_method("roll_enemy_loot"):
					var slot: String = str((gear as Dictionary).get("slot", "any"))
					var pool: Array = [slot]
					if slot == "any":
						pool = ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring", "artifact"]
					ctx.roll_enemy_loot(1.0, "gear", pool, drop_pos, 1, true)
		if ctx != null and ctx.has_method("on_boss_killed"):
			ctx.on_boss_killed(self)
	queue_free()

func _roll_loot(origin: Vector2 = global_position) -> void:
	var loot: Variant = def.get("loot", {})
	if not (loot is Dictionary):
		return
	var ld: Dictionary = loot
	var drops: Variant = ld.get("drops", [])
	if drops is Array:
		for d in drops:
			if not (d is Dictionary):
				continue
			var dd: Dictionary = d
			var chance: float = clampf(float(dd.get("chance", 0.0)), 0.0, 1.0)
			if _rng.randf() > chance:
				continue
			var kind: String = str(dd.get("kind", "none"))
			match kind:
				"coin":
					var minv: int = int(dd.get("min", 1))
					var maxv: int = int(dd.get("max", 1))
					var amount: int = _rng.randi_range(minv, maxi(minv, maxv))
					if ctx != null and ctx.has_method("roll_enemy_loot"):
						ctx.roll_enemy_loot(1.0, "coin", [], origin, amount, _is_boss)
				"heart":
					if ctx != null and ctx.has_method("roll_enemy_loot"):
						ctx.roll_enemy_loot(1.0, "heart", [], origin, 1, _is_boss)
				"gear":
					var pool: Array = dd.get("gear_pool", [])
					if ctx != null and ctx.has_method("roll_enemy_loot"):
						ctx.roll_enemy_loot(1.0, "gear", pool, origin, 1, _is_boss)
				_:
					pass
	var guaranteed: Variant = ld.get("guaranteed", [])
	if guaranteed is Array:
		for g in guaranteed:
			if not (g is Dictionary):
				continue
			var gd: Dictionary = g
			var gkind: String = str(gd.get("kind", "coin"))
			if gkind == "coin":
				var gmin: int = int(gd.get("min", 1))
				var gmax: int = int(gd.get("max", 1))
				var gamount: int = _rng.randi_range(gmin, maxi(gmin, gmax))
				if ctx != null and ctx.has_method("roll_enemy_loot"):
					ctx.roll_enemy_loot(1.0, "coin", [], origin, gamount, _is_boss)
			elif gkind == "heart":
				if ctx != null and ctx.has_method("roll_enemy_loot"):
					ctx.roll_enemy_loot(1.0, "heart", [], origin, 1, _is_boss)
			elif gkind == "gear":
				var gpool: Array = gd.get("gear_pool", [])
				if ctx != null and ctx.has_method("roll_enemy_loot"):
					ctx.roll_enemy_loot(1.0, "gear", gpool, origin, 1, _is_boss)

func _apply_elite() -> void:
	match _elite:
		"fast":
			var stats: Dictionary = def.get("stats", {})
			stats["speed"] = float(stats.get("speed", 70)) * 1.4
			def["stats"] = stats
		"armored":
			var stats: Dictionary = def.get("stats", {})
			stats["hp"] = float(stats.get("hp", 3)) * 2.0
			def["stats"] = stats
		_:
			pass

func _setup_proc_kind() -> void:
	if _proc_anim == null:
		return
	var mtype: String = str(_get_movement().get("type", "walker"))
	if _is_boss:
		_proc_anim.kind = "boss"
	elif mtype == "flyer":
		_proc_anim.kind = "flyer"
	elif mtype == "turret":
		_proc_anim.kind = "turret"
	else:
		_proc_anim.kind = ""

func _update_proc_visibility() -> void:
	## Анимируем только то, что на экране.
	if _proc_anim == null:
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		_proc_anim.active = true
		return
	var rect: Rect2 = vp.get_visible_rect().grow(128.0)
	var screen_pos: Vector2 = vp.get_canvas_transform() * global_position
	_proc_anim.active = rect.has_point(screen_pos)

func _feed_proc_attack(proc: ProcAnim) -> void:
	var atype: String = str(_attack_data.get("type", "melee"))
	var phase: String = _attack_phase
	var duration: float = 0.3
	var progress: float = 0.0
	if phase == "telegraph":
		duration = maxf(float(_attack_data.get("telegraph", {}).get("time", 0.45)) * _phase_telegraph_mult, 0.05)
		progress = clampf(1.0 - _attack_timer / duration, 0.0, 1.0)
		proc.action = "attack"
	elif phase == "active":
		if atype == "jump_slam":
			if _jump_landed:
				proc.action = "land"
			elif _jump_launched and not is_on_floor():
				proc.action = "jump" if velocity.y < 0.0 else "fall"
			else:
				proc.action = "attack"
			progress = 1.0 if _jump_landed else 0.0
			duration = maxf(float(_attack_data.get("active_time", 0.2)), 0.05)
		elif atype == "charge":
			var cfg: Dictionary = _attack_data.get("charge", {}) if _attack_data.get("charge", {}) is Dictionary else {}
			duration = maxf(float(cfg.get("distance_max", _attack_data.get("distance_max", 200.0))), 1.0)
			progress = clampf(_charge_dist / duration, 0.0, 1.0)
			proc.action = "attack"
		else:
			duration = maxf(float(_attack_data.get("active_time", 0.15)), 0.05)
			progress = clampf(1.0 - _attack_timer / duration, 0.0, 1.0)
			proc.action = "attack"
	else:
		duration = maxf(float(_attack_data.get("recovery_time", 0.4)), 0.05)
		progress = clampf(1.0 - _attack_timer / duration, 0.0, 1.0)
		proc.action = "attack"
	proc.attack_type = atype
	proc.attack_phase = phase
	proc.attack_progress = progress
	proc.attack_duration = duration

func _sync_visual_animation() -> void:
	if _visual == null:
		return
	var proc: ProcAnim = _proc_anim
	var moving: bool = absf(velocity.x) > 8.0
	if proc != null:
		proc.facing = _facing
		proc.move_speed = absf(velocity.x)
		if not is_on_floor():
			_proc_was_air = true
		elif _proc_was_air:
			_proc_was_air = false
			proc.trigger("land")
	match _state:
		State.IDLE:
			_visual.play_animation("idle")
			if proc != null:
				proc.action = "idle"
		State.PATROL:
			_visual.play_animation("move" if moving else "idle")
			if proc != null:
				proc.action = "move" if moving else "idle"
		State.ALERT:
			_visual.play_animation("alert")
			if proc != null:
				proc.action = "move" if moving else "idle"
		State.STAGGER:
			_visual.play_animation("hurt")
			if proc != null:
				proc.action = "stagger"
		State.DEAD:
			_visual.play_animation("death")
			if proc != null:
				proc.action = "death"
	if _state == State.ATTACK and proc != null:
		_feed_proc_attack(proc)


func _draw() -> void:
	if _is_boss:
		return
	# HP bar if damaged.
	if _hp < _max_hp:
		var ratio: float = clampf(float(_hp) / float(maxi(_max_hp, 1)), 0.0, 1.0)
		draw_rect(Rect2(-17.0, -30.0, 34.0, 5.0), Color(0.05, 0.08, 0.14, 0.85))
		draw_rect(Rect2(-16.0, -29.0, 32.0 * ratio, 3.0), Color("#f87171"))