class_name MovingPlatform
extends AnimatableBody2D
## Движущаяся плитка: тонкая платформа, ходит по синусоиде от стартовой клетки.
## Props: distance (1..4 клеток), speed (30..160), axis (horizontal|vertical).
## AnimatableBody2D переносит стоящего на ней игрока.

var distance: int = 2
var speed: int = 70
var axis: String = "horizontal"

var _base_pos: Vector2 = Vector2.ZERO
var _phase: float = 0.0
var _ready_done: bool = false


func _ready() -> void:
	collision_layer = GameConfig.PhysicsLayer.WORLD
	collision_mask = 0
	sync_to_physics = true
	var platform_shape: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(40.0, 12.0)
	platform_shape.shape = rectangle
	add_child(platform_shape)
	_base_pos = position
	_ready_done = true
	queue_redraw()


func apply_props(props: Dictionary) -> void:
	distance = clampi(int(props.get("distance", 2)), 1, 4)
	speed = clampi(int(props.get("speed", 70)), 30, 160)
	var raw_axis: String = str(props.get("axis", "horizontal"))
	axis = raw_axis if raw_axis == "vertical" else "horizontal"
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not _ready_done:
		return
	var travel_px: float = float(distance * GameConfig.CELL_SIZE)
	_phase += delta * float(speed) / travel_px
	var offset: float = sin(_phase) * travel_px
	if axis == "vertical":
		position = _base_pos + Vector2(0.0, offset)
	else:
		position = _base_pos + Vector2(offset, 0.0)


func _draw() -> void:
	var body_color: Color = Color("#38bdf8")
	var dark: Color = Color("#075985")
	draw_rect(Rect2(-20.0, -6.0, 40.0, 12.0), body_color)
	draw_rect(Rect2(-20.0, -6.0, 40.0, 4.0), body_color.lightened(0.35))
	draw_rect(Rect2(-20.0, 3.0, 40.0, 3.0), dark)
	draw_rect(Rect2(-20.0, -6.0, 40.0, 12.0), dark, false, 2.0)
	# Стрелки направления движения.
	if axis == "vertical":
		draw_line(Vector2(0.0, -2.0), Vector2(0.0, -11.0), Color("#e0f2fe"), 2.0)
		draw_line(Vector2(0.0, 2.0), Vector2(0.0, 11.0), Color("#e0f2fe"), 2.0)
	else:
		draw_line(Vector2(-12.0, 0.0), Vector2(-24.0, 0.0), Color("#e0f2fe"), 2.0)
		draw_line(Vector2(12.0, 0.0), Vector2(24.0, 0.0), Color("#e0f2fe"), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-25.0, 0.0), Vector2(-19.0, -4.0), Vector2(-19.0, 4.0)]), Color("#e0f2fe"))
		draw_colored_polygon(PackedVector2Array([Vector2(25.0, 0.0), Vector2(19.0, -4.0), Vector2(19.0, 4.0)]), Color("#e0f2fe"))
