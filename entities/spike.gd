class_name Spike
extends Area2D
## Шипы: наносят урон при касании. Prop "damage" (1..5).

var damage: int = 1
var ctx: Node = null


func _ready() -> void:
	collision_layer = GameConfig.PhysicsLayer.HAZARD
	collision_mask = GameConfig.PhysicsLayer.PLAYER
	monitoring = true
	monitorable = false
	var hazard: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(40.0, 20.0)
	hazard.shape = rectangle
	hazard.position = Vector2(0.0, 13.0)
	add_child(hazard)
	body_entered.connect(_on_body_entered)
	queue_redraw()


func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx


func apply_props(props: Dictionary) -> void:
	damage = clampi(int(props.get("damage", 1)), 1, 5)


func _on_body_entered(body: Node) -> void:
	if not (body is Player):
		return
	var player: Player = body
	var run_ctx: Node = ctx if ctx != null else player.ctx
	if run_ctx != null and run_ctx.has_method("fx_play"):
		run_ctx.fx_play("spike_hit", position + Vector2(0.0, 14.0))
	if run_ctx != null and run_ctx.has_method("on_player_hit"):
		run_ctx.on_player_hit(damage, position)
	else:
		player.take_damage(damage, position)


func _draw() -> void:
	# Основание на уровне пола (низ клетки) и четыре треугольника.
	draw_rect(Rect2(-22.0, 16.0, 44.0, 8.0), Color("#475569"))
	draw_rect(Rect2(-22.0, 16.0, 44.0, 3.0), Color("#64748b"))
	for index in range(4):
		var left_x: float = -22.0 + float(index) * 11.0
		var triangle: PackedVector2Array = PackedVector2Array([
			Vector2(left_x + 1.0, 16.0),
			Vector2(left_x + 5.5, -2.0),
			Vector2(left_x + 10.0, 16.0),
		])
		draw_colored_polygon(triangle, Color("#e2e8f0"))
		draw_line(Vector2(left_x + 5.5, -2.0), Vector2(left_x + 5.5, 12.0), Color("#f87171"), 2.0)
		draw_polyline(PackedVector2Array([triangle[0], triangle[1], triangle[2]]), Color("#334155"), 1.5)
