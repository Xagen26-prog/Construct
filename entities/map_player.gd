class_name MapPlayer
extends CharacterBody2D
## Игрок карты мира: движение в 8 направлениях, без гравитации.

var move_speed: float = 200.0
var slow_factor: float = 1.0
var input_enabled: bool = true

func _ready() -> void:
	var shape: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 8.0
	shape.shape = circle
	add_child(shape)

func _physics_process(delta: float) -> void:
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
