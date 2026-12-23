class_name Pickup
extends Area2D
## Базовый подбираемый предмет: монета, сердце, реликвия.
## Наследники задают kind в _init() и реализуют apply_props(props).

var kind: String = "coin"
var value: int = 1
## Для монеты — ценность, для сердца — лечение, для реликвии — 1.
var amount: int = 1
var ctx: Node = null
var _taken: bool = false


func _ready() -> void:
	collision_layer = GameConfig.PhysicsLayer.PICKUP
	collision_mask = GameConfig.PhysicsLayer.PLAYER
	monitoring = true
	monitorable = false
	var collector: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 15.0
	collector.shape = circle
	add_child(collector)
	body_entered.connect(_on_body_entered)
	queue_redraw()


func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx


func _on_body_entered(body: Node) -> void:
	if _taken or not (body is Player):
		return
	var player: Player = body
	var run_ctx: Node = player.ctx if player.ctx != null else ctx
	if run_ctx == null or not run_ctx.has_method("on_pickup"):
		return
	_taken = true
	if player.ctx != null and player.has_method("collect_pickup"):
		player.collect_pickup(self)
	else:
		run_ctx.on_pickup(self, position)
		player.play_pickup()
	queue_free()


func _draw() -> void:
	match kind:
		"coin":
			draw_circle(Vector2.ZERO, 13.0, Color("#fbbf24"))
			draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 24, Color("#92400e"), 2.0)
			draw_arc(Vector2.ZERO, 8.0, 0.0, TAU, 20, Color("#fef3c7"), 2.0)
			draw_line(Vector2(0, -5), Vector2(0, 5), Color("#fef3c7"), 2.5)
		"heart":
			var red: Color = Color("#f87171")
			draw_circle(Vector2(-5, -3), 7.0, red)
			draw_circle(Vector2(5, -3), 7.0, red)
			draw_colored_polygon(PackedVector2Array([Vector2(-11.5, 1), Vector2(11.5, 1), Vector2(0, 13)]), red)
			draw_circle(Vector2(-5, -4), 2.2, Color("#fecaca"))
		"relic":
			var purple: Color = Color("#c084fc")
			draw_colored_polygon(PackedVector2Array([Vector2(0, -14), Vector2(11, -3), Vector2(0, 14), Vector2(-11, -3)]), purple)
			draw_polyline(PackedVector2Array([Vector2(0, -14), Vector2(11, -3), Vector2(0, 14), Vector2(-11, -3), Vector2(0, -14)]), Color("#581c87"), 2.0)
			draw_line(Vector2(-11, -3), Vector2(11, -3), Color("#f3e8ff"), 1.5)
			draw_line(Vector2(0, -14), Vector2(0, 14), Color("#f3e8ff"), 1.5)
		_:
			draw_circle(Vector2.ZERO, 12.0, Color("#94a3b8"))
