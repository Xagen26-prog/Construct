class_name BreakableTile
extends StaticBody2D
## Хрупкая плитка: твёрдая, пока не разрушена рывком игрока.
## Prop "hp" (1..6) — сколько ударов рывком нужно.

var hp: int = 2
var max_hp: int = 2
var ctx: Node = null
var _broken: bool = false


func _ready() -> void:
	collision_layer = GameConfig.PhysicsLayer.WORLD
	collision_mask = 0
	var body_shape: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(44.0, 44.0)
	body_shape.shape = rectangle
	add_child(body_shape)

	# Чуть увеличенная зона ловит игрока в рывке до касания стенки.
	var dash_zone: Area2D = Area2D.new()
	dash_zone.name = "DashZone"
	dash_zone.collision_layer = 0
	dash_zone.collision_mask = GameConfig.PhysicsLayer.PLAYER
	dash_zone.monitoring = true
	dash_zone.monitorable = false
	var zone_shape: CollisionShape2D = CollisionShape2D.new()
	var zone_rectangle: RectangleShape2D = RectangleShape2D.new()
	zone_rectangle.size = Vector2(58.0, 54.0)
	zone_shape.shape = zone_rectangle
	dash_zone.add_child(zone_shape)
	add_child(dash_zone)
	dash_zone.body_entered.connect(_on_dash_zone_body_entered)
	queue_redraw()


func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx


func apply_props(props: Dictionary) -> void:
	max_hp = clampi(int(props.get("hp", 2)), 1, 6)
	hp = max_hp
	queue_redraw()


func _on_dash_zone_body_entered(body: Node) -> void:
	if _broken or not (body is Player):
		return
	var player: Player = body
	if player.is_dashing():
		take_hit(1)


func take_hit(amount: int) -> void:
	if _broken or amount <= 0:
		return
	hp -= amount
	if hp > 0:
		if ctx != null and ctx.has_method("fx_play"):
			ctx.fx_play("breakable_hit", position)
		queue_redraw()
		return
	_broken = true
	if ctx != null and ctx.has_method("fx_play"):
		ctx.fx_play("breakable_break", position)
	elif ctx != null and ctx.has_method("fx_burst"):
		ctx.fx_burst(position, Color("#d6a45f"), 10)
	if ctx != null and ctx.has_method("on_breakable_broken"):
		ctx.on_breakable_broken(position)
	queue_free()


func _draw() -> void:
	var base: Color = Color("#c9965a")
	var dark: Color = Color("#7c4f24")
	draw_rect(Rect2(-22.0, -22.0, 44.0, 44.0), base)
	draw_rect(Rect2(-22.0, -22.0, 44.0, 5.0), base.lightened(0.25))
	draw_rect(Rect2(-22.0, 15.0, 44.0, 7.0), base.darkened(0.25))
	draw_rect(Rect2(-22.0, -22.0, 44.0, 44.0), dark, false, 2.5)
	# Трещины: чем меньше HP, тем больше линий.
	var cracks: int = 2 + (max_hp - hp) * 2
	draw_line(Vector2(-8.0, -20.0), Vector2(-2.0, -8.0), dark, 2.0)
	draw_line(Vector2(-2.0, -8.0), Vector2(-8.0, 2.0), dark, 2.0)
	if cracks >= 4:
		draw_line(Vector2(10.0, -20.0), Vector2(4.0, -7.0), dark, 2.0)
		draw_line(Vector2(4.0, -7.0), Vector2(10.0, 4.0), dark, 2.0)
	if cracks >= 6:
		draw_line(Vector2(-8.0, 2.0), Vector2(-2.0, 20.0), dark, 2.0)
		draw_line(Vector2(10.0, 4.0), Vector2(2.0, 20.0), dark, 2.0)
	if cracks >= 8:
		draw_line(Vector2(-18.0, -6.0), Vector2(-8.0, -2.0), dark, 2.0)
		draw_line(Vector2(18.0, 2.0), Vector2(10.0, 8.0), dark, 2.0)
