class_name FxSpark
extends Node2D
## Частица для FxPool. Переиспользуется: launch()/launch_ex() включают,
## deactivate() полностью сбрасывает состояние и прячет узел.

const SHAPE_SPARK: int = 0
const SHAPE_PUFF: int = 1
const SHAPE_SHARD: int = 2

var active: bool = false
var _velocity: Vector2 = Vector2.ZERO
var _life: float = 0.0
var _max_life: float = 0.0
var _color: Color = Color.WHITE
var _size: float = 3.0
var _shape: int = SHAPE_SPARK
var _gravity: float = 620.0
var _drag: float = 0.98
var _end_scale: float = 1.0
var _spin: float = 0.0


func launch(start_position: Vector2, velocity: Vector2, color: Color, life: float, size: float) -> void:
	launch_ex(start_position, velocity, color, life, size, SHAPE_SPARK, 620.0, 0.98, 1.0, 0.0)


func launch_ex(start_position: Vector2, velocity: Vector2, color: Color, life: float, size: float, shape: int = SHAPE_SPARK, gravity: float = 620.0, drag: float = 0.98, end_scale: float = 1.0, spin: float = 0.0) -> void:
	position = start_position
	_velocity = velocity
	_color = color
	_life = maxf(life, 0.01)
	_max_life = _life
	_size = maxf(size, 0.5)
	_shape = shape
	_gravity = gravity
	_drag = drag
	_end_scale = end_scale
	_spin = spin
	rotation = 0.0
	scale = Vector2.ONE
	active = true
	visible = true
	modulate = Color.WHITE
	set_process(true)
	queue_redraw()


func deactivate() -> void:
	## Полный сброс перед возвратом в ObjectPool.
	active = false
	visible = false
	set_process(false)
	_velocity = Vector2.ZERO
	_life = 0.0
	_max_life = 0.0
	_color = Color.WHITE
	_size = 3.0
	_shape = SHAPE_SPARK
	_gravity = 0.0
	_drag = 0.0
	_end_scale = 1.0
	_spin = 0.0
	rotation = 0.0
	scale = Vector2.ONE
	position = Vector2.ZERO
	modulate = Color.WHITE


func _process(delta: float) -> void:
	if not active:
		return
	_life -= delta
	if _life <= 0.0:
		deactivate()
		return
	_velocity.y += _gravity * delta
	if _drag > 0.0 and not is_equal_approx(_drag, 1.0):
		var factor: float = pow(_drag, delta * 60.0)
		_velocity *= factor
	position += _velocity * delta
	if _spin != 0.0:
		rotation += _spin * delta
	if not is_equal_approx(_end_scale, 1.0) and _max_life > 0.0:
		var t: float = clampf(1.0 - _life / _max_life, 0.0, 1.0)
		scale = Vector2.ONE * lerpf(1.0, _end_scale, t)
	modulate.a = clampf(_life / _max_life, 0.0, 1.0)


func _draw() -> void:
	match _shape:
		SHAPE_PUFF:
			draw_circle(Vector2.ZERO, _size, Color(_color.r, _color.g, _color.b, 0.78))
			draw_circle(Vector2(-_size * 0.15, -_size * 0.15), _size * 0.45, Color(1.0, 1.0, 1.0, 0.18))
		SHAPE_SHARD:
			var points: PackedVector2Array = PackedVector2Array([
				Vector2(-_size, 0.0),
				Vector2(_size * 0.45, -_size * 0.8),
				Vector2(_size * 0.7, _size * 0.75),
			])
			draw_colored_polygon(points, _color)
		_:
			draw_rect(Rect2(-_size, -_size, _size * 2.0, _size * 2.0), _color)
