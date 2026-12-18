class_name FxSpark
extends Node2D
## Частица для FxPool. Переиспользуется: launch() включает, deactivate() прячет.

var active: bool = false
var _velocity: Vector2 = Vector2.ZERO
var _life: float = 0.0
var _max_life: float = 0.0
var _color: Color = Color.WHITE
var _size: float = 3.0


func launch(start_position: Vector2, velocity: Vector2, color: Color, life: float, size: float) -> void:
	position = start_position
	_velocity = velocity
	_color = color
	_life = maxf(life, 0.01)
	_max_life = _life
	_size = size
	active = true
	visible = true
	modulate = Color.WHITE
	set_process(true)
	queue_redraw()


func deactivate() -> void:
	active = false
	visible = false
	set_process(false)


func _process(delta: float) -> void:
	if not active:
		return
	_life -= delta
	if _life <= 0.0:
		deactivate()
		return
	_velocity.y += 620.0 * delta
	_velocity.x *= 0.98
	position += _velocity * delta
	modulate.a = clampf(_life / _max_life, 0.0, 1.0)


func _draw() -> void:
	# Квадратик-искра; цвет и размер задаются при запуске.
	draw_rect(Rect2(-_size, -_size, _size * 2.0, _size * 2.0), _color)
