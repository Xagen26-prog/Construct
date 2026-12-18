class_name Checkpoint
extends Area2D
## Костёр-чекпоинт: один раз активируется, задаёт точку возрождения при падении
## и лечит 1 HP (логику лечения выполняет RunScreen.on_checkpoint).

var activated: bool = false
var ctx: Node = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = GameConfig.PhysicsLayer.PLAYER
	monitoring = true
	monitorable = false
	var touch_shape: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(36.0, 44.0)
	touch_shape.shape = rectangle
	touch_shape.position = Vector2(0.0, 4.0)
	add_child(touch_shape)
	body_entered.connect(_on_body_entered)
	queue_redraw()


func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx


func _on_body_entered(body: Node) -> void:
	if activated or not (body is Player):
		return
	activated = true
	queue_redraw()
	if ctx != null and ctx.has_method("fx_play"):
		ctx.fx_play("checkpoint_lit", position + Vector2(0.0, -8.0))
	elif ctx != null and ctx.has_method("fx_burst"):
		ctx.fx_burst(position + Vector2(0.0, -8.0), Color("#fb923c"), 10)
	if ctx != null and ctx.has_method("on_checkpoint"):
		ctx.on_checkpoint(position)


func _draw() -> void:
	# Брёвна
	draw_line(Vector2(-18.0, 21.0), Vector2(16.0, 15.0), Color("#78350f"), 6.0)
	draw_line(Vector2(-16.0, 15.0), Vector2(18.0, 21.0), Color("#92400e"), 6.0)
	draw_circle(Vector2(0.0, 18.0), 6.0, Color("#451a03"))
	if activated:
		# Горящий костёр
		draw_circle(Vector2(0.0, 2.0), 22.0, Color(0.98, 0.57, 0.24, 0.14))
		draw_colored_polygon(PackedVector2Array([Vector2(-12.0, 14.0), Vector2(-4.0, -8.0), Vector2(0.0, -22.0), Vector2(6.0, -6.0), Vector2(12.0, 14.0)]), Color("#fb923c"))
		draw_colored_polygon(PackedVector2Array([Vector2(-6.0, 14.0), Vector2(-1.0, 0.0), Vector2(2.0, -10.0), Vector2(5.0, 2.0), Vector2(7.0, 14.0)]), Color("#fde047"))
	else:
		# Потушенный костёр: серые угли
		draw_circle(Vector2(-4.0, 12.0), 6.0, Color("#475569"))
		draw_circle(Vector2(5.0, 13.0), 5.0, Color("#64748b"))
