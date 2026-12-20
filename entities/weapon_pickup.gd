class_name WeaponPickup
extends Pickup
## Оружие на полу. Подбирается касанием, как обычный Pickup.
## Новое оружие подсвечивается и показывает название; выпавшее старое
## имеет задержку подбора 0.6 с и падает с простой гравитацией.

const FALL_GRAVITY: float = 900.0
const FALL_RADIUS: float = 14.0

var weapon_props: Dictionary = {}
var weapon_data: Dictionary = {}
var pickup_delay_left: float = 0.0
var physics_drop: bool = false

var _falling: bool = false
var _fall_velocity_y: float = 0.0
var _highlight_left: float = 0.65
var _age: float = 0.0
var _overlap_checked: bool = false


func _init() -> void:
	kind = "weapon"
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


func apply_props(props: Dictionary) -> void:
	weapon_props = props.duplicate(true)
	weapon_data = WeaponDefs.resolve(props)
	value = 0
	amount = 1
	queue_redraw()


func configure_drop(delay_seconds: float = 0.0, physics_fall: bool = false) -> void:
	pickup_delay_left = maxf(delay_seconds, 0.0)
	physics_drop = physics_fall
	_falling = physics_fall
	_fall_velocity_y = 0.0
	_highlight_left = 0.65


func get_weapon() -> Dictionary:
	return weapon_data.duplicate(true)


func _on_body_entered(body: Node) -> void:
	if _taken or not (body is Player):
		return
	if pickup_delay_left > 0.0:
		return
	_take(body as Player)


func _take(player: Player) -> void:
	if _taken:
		return
	var run_ctx: Node = player.ctx if player.ctx != null else ctx
	if run_ctx == null or not run_ctx.has_method("on_pickup"):
		return
	_taken = true
	run_ctx.on_pickup(self, position)
	queue_free()


func _physics_process(delta: float) -> void:
	_age += delta
	if _highlight_left > 0.0:
		_highlight_left = maxf(0.0, _highlight_left - delta)
		queue_redraw()
	if pickup_delay_left > 0.0:
		pickup_delay_left = maxf(0.0, pickup_delay_left - delta)
		if pickup_delay_left <= 0.0 and not _overlap_checked:
			_overlap_checked = true
			_check_overlaps()
	if _falling:
		_fall_velocity_y += FALL_GRAVITY * delta
		var step: float = _fall_velocity_y * delta
		var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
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
		if position.y > 2400.0:
			_falling = false


func _check_overlaps() -> void:
	if _taken:
		return
	for body in get_overlapping_bodies():
		if body is Player:
			_take(body as Player)
			return


func _draw() -> void:
	if weapon_data.is_empty():
		return
	var color: Color = weapon_data.get("color", Color("#cbd5e1")) if weapon_data.get("color", null) is Color else Color("#cbd5e1")
	var type_id: String = str(weapon_data.get("type", "sword"))
	var pulse: float = 0.0
	if _highlight_left > 0.0:
		pulse = clampf(_highlight_left / 0.65, 0.0, 1.0)
	# Короткая подсветка при появлении.
	if pulse > 0.0:
		draw_circle(Vector2.ZERO, 28.0 + 6.0 * pulse, Color(color.r, color.g, color.b, 0.18 + 0.32 * pulse))
	else:
		draw_circle(Vector2.ZERO, 22.0, Color(color.r, color.g, color.b, 0.14))
	draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 24, color, 2.0)
	_draw_weapon_icon(type_id, color)
	var title_text: String = "%s · %s" % [str(weapon_data.get("name", "")), str(weapon_data.get("rarity_title", ""))]
	var font: Font = ThemeDB.fallback_font
	if font != null:
		draw_string(font, Vector2(-70.0, -28.0), title_text, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 12, color.lightened(0.25))


func _draw_weapon_icon(type_id: String, color: Color) -> void:
	var ink: Color = Color("#f8fafc")
	match type_id:
		"spear":
			draw_line(Vector2(-17.0, 12.0), Vector2(13.0, -10.0), Color("#b45309"), 3.0)
			draw_line(Vector2(-15.0, 10.0), Vector2(14.0, -11.0), color, 1.5)
			draw_colored_polygon(PackedVector2Array([Vector2(18.0, -14.0), Vector2(8.0, -12.0), Vector2(12.0, -4.0)]), ink)
		"bow":
			var center: Vector2 = Vector2(4.0, 0.0)
			draw_arc(center, 15.0, -1.45, 1.45, 16, color, 3.0)
			draw_arc(center, 15.0, -1.45, 1.45, 16, ink, 1.4)
			draw_line(center + Vector2(-2.0, -14.0), center + Vector2(-12.0, 0.0), Color("#e2e8f0"), 1.5)
			draw_line(center + Vector2(-2.0, 14.0), center + Vector2(-12.0, 0.0), Color("#e2e8f0"), 1.5)
			draw_line(center + Vector2(-12.0, 0.0), center + Vector2(14.0, 0.0), ink, 1.8)
		_:
			draw_line(Vector2(-10.0, 10.0), Vector2(11.0, -11.0), Color("#78350f"), 4.0)
			draw_line(Vector2(-8.0, 8.0), Vector2(12.0, -12.0), ink, 3.0)
			draw_line(Vector2(-8.0, 8.0), Vector2(12.0, -12.0), color, 1.5)
			draw_line(Vector2(-14.0, 4.0), Vector2(-4.0, 14.0), Color("#78350f"), 3.0)
			draw_line(Vector2(10.0, -12.0), Vector2(14.0, -8.0), color, 2.0)
