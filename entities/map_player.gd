class_name MapPlayer
extends CharacterBody2D
## Игрок карты мира: движение в 8 направлениях, без гравитации.

var move_speed: float = 200.0
var slow_factor: float = 1.0
var input_enabled: bool = true

func _ready() -> void:
	collision_layer = GameConfig.PhysicsLayer.PLAYER
	collision_mask = GameConfig.PhysicsLayer.WORLD
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 8.0
	shape.shape = circle
	add_child(shape)
	queue_redraw()

func _physics_process(_delta: float) -> void:
	if not input_enabled:
		velocity = Vector2.ZERO
		move_and_slide()
		return
	var input: Vector2 = Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)
	if input.length() > 1.0:
		input = input.normalized()
	velocity = input * move_speed * slow_factor
	move_and_slide()

func apply_slow_factor(factor: float) -> void:
	slow_factor = clampf(factor, 0.1, 1.0)

func _draw() -> void:
	draw_circle(Vector2.ZERO, 10.0, Color(0.18, 0.83, 0.75, 1.0))
	draw_arc(Vector2.ZERO, 10.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.8), 2.0)
