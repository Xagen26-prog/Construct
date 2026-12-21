class_name ExitPortal
extends Area2D
## Портал выхода: при касании игроком сообщает RunScreen.on_exit_reached().

var fired: bool = false
var ctx: Node = null
var props: Dictionary = {}

func apply_props(p_props: Dictionary) -> void:
	props = p_props.duplicate(true)


func _ready() -> void:
	collision_layer = 0
	collision_mask = GameConfig.PhysicsLayer.PLAYER
	monitoring = true
	monitorable = false
	var touch_shape: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(42.0, 52.0)
	touch_shape.shape = rectangle
	add_child(touch_shape)
	body_entered.connect(_on_body_entered)
	queue_redraw()


func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx


func _on_body_entered(body: Node) -> void:
	if fired or not (body is Player):
		return
	fired = true
	if ctx != null and ctx.has_method("on_exit_reached"):
		ctx.on_exit_reached(self)


func _draw() -> void:
	var teal: Color = Color("#2dd4bf")
	draw_circle(Vector2.ZERO, 34.0, Color(teal.r, teal.g, teal.b, 0.10))
	draw_circle(Vector2.ZERO, 25.0, Color("#0f766e"))
	draw_arc(Vector2.ZERO, 25.0, 0.0, TAU, 32, teal, 4.0)
	draw_arc(Vector2.ZERO, 17.0, 0.0, TAU, 28, Color("#5eead4"), 3.0)
	draw_circle(Vector2.ZERO, 10.0, Color("#042f2e"))
	draw_arc(Vector2.ZERO, 10.0, 0.0, TAU, 24, Color("#99f6e4"), 2.0)
	draw_circle(Vector2.ZERO, 3.5, Color("#ccfbf1"))
	# Маленькие «искры» вокруг портала
	for index in range(6):
		var angle: float = float(index) * TAU / 6.0 + 0.4
		var point: Vector2 = Vector2(cos(angle), sin(angle)) * 30.0
		draw_circle(point, 2.2, teal.lightened(0.3))
