class_name MapTouchControls
extends Control
## Плавающий виртуальный джойстик для карты мира (вид сверху).
## Касание в левой половине экрана задаёт центр джойстика; смещение пальца
## превращается в действия move_left/right/up/down с аналоговой силой.

const DEADZONE: float = 0.2
const BASE_RADIUS: float = 72.0
const KNOB_RADIUS: float = 30.0
const TOP_RESERVED: float = 64.0
const ACTIONS: Array = ["move_left", "move_right", "move_up", "move_down"]

var _touch_index: int = -1
var _center: Vector2 = Vector2.ZERO
var _vec: Vector2 = Vector2.ZERO
var _held: Dictionary = {}
var _active: bool = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_active(active: bool) -> void:
	_active = active
	if not active:
		_reset()


func _input(event: InputEvent) -> void:
	if not _active or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _touch_index != -1:
				return
			var local: Vector2 = _to_local(touch.position)
			if local.x > size.x * 0.5 or local.y < TOP_RESERVED:
				return
			_touch_index = touch.index
			_center = local
			_vec = Vector2.ZERO
			_apply()
			queue_redraw()
		elif touch.index == _touch_index:
			_reset()
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index != _touch_index:
			return
		var delta: Vector2 = _to_local(drag.position) - _center
		_vec = (delta / BASE_RADIUS).limit_length(1.0)
		_apply()
		queue_redraw()


func _to_local(viewport_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * viewport_pos


func _apply() -> void:
	_set_action("move_left", maxf(-_vec.x, 0.0))
	_set_action("move_right", maxf(_vec.x, 0.0))
	_set_action("move_up", maxf(-_vec.y, 0.0))
	_set_action("move_down", maxf(_vec.y, 0.0))


func _set_action(action: String, strength: float) -> void:
	if not InputMap.has_action(action):
		return
	if strength > DEADZONE:
		Input.action_press(action, strength)
		_held[action] = true
	elif bool(_held.get(action, false)):
		Input.action_release(action)
		_held[action] = false


func _reset() -> void:
	_touch_index = -1
	_vec = Vector2.ZERO
	for action in ACTIONS:
		if bool(_held.get(action, false)) and InputMap.has_action(action):
			Input.action_release(action)
		_held[action] = false
	queue_redraw()


func _exit_tree() -> void:
	_reset()


func _draw() -> void:
	if _touch_index == -1:
		return
	draw_circle(_center, BASE_RADIUS, Color(1.0, 1.0, 1.0, 0.12))
	draw_arc(_center, BASE_RADIUS, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.45), 2.0)
	draw_circle(_center + _vec * BASE_RADIUS, KNOB_RADIUS, Color(0.18, 0.83, 0.75, 0.75))
