class_name GearPickup
extends Pickup
## Предмет экипировки на полу. Подбирается касанием, как обычный Pickup.
## Новый предмет подсвечивается и показывает название с редкостью; выброшенный
## имеет задержку подбора 0.6 с и падает с простой гравитацией.
## Если сумка полна, предмет остаётся на полу.

const FALL_GRAVITY: float = 900.0
const FALL_RADIUS: float = 14.0
const RETRY_INTERVAL: float = 0.2

var gear_props: Dictionary = {}
var gear_item: Dictionary = {}
var pickup_delay_left: float = 0.0
var physics_drop: bool = false

var _falling: bool = false
var _fall_velocity_y: float = 0.0
var _highlight_left: float = 0.65
var _age: float = 0.0
var _retry_timer: float = 0.0


func _init() -> void:
	kind = "gear"
	value = 0
	amount = 1


func _ready() -> void:
	collision_layer = GameConfig.PhysicsLayer.PICKUP
	collision_mask = GameConfig.PhysicsLayer.PLAYER
	monitoring = true
	monitorable = false
	var collector: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 18.0
	collector.shape = circle
	add_child(collector)
	body_entered.connect(_on_body_entered)
	_falling = physics_drop
	queue_redraw()


func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx


func apply_props(props: Dictionary) -> void:
	gear_props = props.duplicate(true)
	gear_item = GearDefs.resolve_props(props)
	value = 0
	amount = 1
	queue_redraw()


func set_gear_item(item: Dictionary) -> void:
	if item.is_empty():
		return
	gear_item = item.duplicate(true)
	queue_redraw()


func get_gear() -> Dictionary:
	return gear_item.duplicate(true)


func get_weapon() -> Dictionary:
	var weapon: Variant = gear_item.get("weapon", {})
	if weapon is Dictionary:
		return (weapon as Dictionary).duplicate(true)
	return {}


func configure_drop(delay_seconds: float = 0.0, physics_fall: bool = false) -> void:
	pickup_delay_left = maxf(delay_seconds, 0.0)
	physics_drop = physics_fall
	_falling = physics_fall
	_fall_velocity_y = 0.0
	_highlight_left = 0.65


func _on_body_entered(body: Node) -> void:
	if _taken or not (body is Player):
		return
	if pickup_delay_left > 0.0:
		return
	_try_take(body as Player)


func _try_take(player: Player) -> bool:
	if _taken or player == null:
		return false
	var run_ctx: Node = player.ctx if player.ctx != null else ctx
	if run_ctx == null:
		return false
	if run_ctx.has_method("try_pickup_gear"):
		var accepted: bool = bool(run_ctx.try_pickup_gear(self, position))
		if accepted:
			_taken = true
			player.play_pickup()
			queue_free()
			return true
		_highlight_left = minf(_highlight_left, 0.2)
		return false
	if run_ctx.has_method("on_pickup"):
		_taken = true
		run_ctx.on_pickup(self, position)
		player.play_pickup()
		queue_free()
		return true
	return false


func _physics_process(delta: float) -> void:
	_age += delta
	if _highlight_left > 0.0:
		_highlight_left = maxf(0.0, _highlight_left - delta)
		queue_redraw()
	if pickup_delay_left > 0.0:
		pickup_delay_left = maxf(0.0, pickup_delay_left - delta)
	_retry_timer -= delta
	if _retry_timer <= 0.0 and pickup_delay_left <= 0.0 and not _taken:
		_retry_timer = RETRY_INTERVAL
		_check_overlaps()
	if _falling:
		_fall_velocity_y += FALL_GRAVITY * delta
		var step: float = _fall_velocity_y * delta
		var world: World2D = get_world_2d()
		if world == null:
			position.y += step
			return
		var space: PhysicsDirectSpaceState2D = world.direct_space_state
		if space == null:
			position.y += step
			return
		var from: Vector2 = global_position
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, step + FALL_RADIUS), GameConfig.PhysicsLayer.WORLD)
		query.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var hit_pos: Vector2 = hit.get("position", from)
			global_position = Vector2(global_position.x, hit_pos.y - FALL_RADIUS)
			_fall_velocity_y = 0.0
			_falling = false
		else:
			position.y += step
		# Insurance: if dropped below room + 200, teleport to player.
		var room_height_px: float = 900.0
		if ctx != null and "_room" in ctx and ctx._room != null:
			room_height_px = float(ctx._room.height * GameConfig.CELL_SIZE)
		if position.y > room_height_px + 200.0:
			if ctx != null and "_player" in ctx and ctx._player != null:
				position = (ctx._player as Node2D).position + Vector2(0.0, -24.0)
				_falling = false
				_fall_velocity_y = 0.0
		if position.y > 2400.0:
			_falling = false


func _check_overlaps() -> void:
	if _taken or not is_inside_tree():
		return
	for body in get_overlapping_bodies():
		if body is Player:
			if _try_take(body as Player):
				return


func _draw() -> void:
	if gear_item.is_empty():
		return
	var rarity_id: String = str(gear_item.get("rarity", "common"))
	var color: Color = GearDefs.rarity_color(rarity_id)
	var pulse: float = 0.0
	if _highlight_left > 0.0:
		pulse = clampf(_highlight_left / 0.65, 0.0, 1.0)
	if pulse > 0.0:
		draw_circle(Vector2.ZERO, 28.0 + 6.0 * pulse, Color(color.r, color.g, color.b, 0.18 + 0.32 * pulse))
	else:
		draw_circle(Vector2.ZERO, 22.0, Color(color.r, color.g, color.b, 0.14))
	draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 24, color, 2.0)
	ItemVisuals.draw_gear_icon(self, gear_item, Vector2.ZERO, 20.0)
	var title_text: String = "%s · %s" % [str(gear_item.get("name", "")), GearDefs.rarity_title(rarity_id)]
	var font: Font = ThemeDB.fallback_font
	if font != null:
		draw_string(font, Vector2(-80.0, -28.0), title_text, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 12, color.lightened(0.25))
