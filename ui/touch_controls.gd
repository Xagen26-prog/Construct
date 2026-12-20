class_name TouchControls
extends Control
## Экранные кнопки для Android/сенсорных экранов: мультитач через _input()
## (несколько пальцев одновременно), плюс запасной ввод мышью для проверки на ПК.
## Кнопки нажимают те же действия Input Map, что и клавиатура:
## move_left, move_right, jump, dash. Рисуются векторно, без шрифтов.

const ACTION_COLORS: Dictionary = {
	"move_left": "влево",
	"move_right": "вправо",
	"jump": "прыжок",
	"dash": "рывок",
	"attack": "атака",
	"switch_weapon": "смена оружия",
}

var dash_available: bool = true

var _active: bool = false
var _rects: Dictionary = {}
var _pressed: Dictionary = {}
var _touch_actions: Dictionary = {}
var _mouse_action: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	visible = false
	set_process_input(false)
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	_layout()


func set_active(active: bool) -> void:
	if _active == active:
		if not active:
			_release_all()
		return
	_active = active
	visible = active
	set_process_input(active)
	if active:
		_layout()
	else:
		_release_all()


func _on_resized() -> void:
	_layout()
	queue_redraw()


func _layout() -> void:
	var w: float = size.x
	var h: float = size.y
	_rects.clear()
	if w < 1.0 or h < 1.0:
		return
	if w < 560.0:
		# Узкий экран: атака над прыжком, смена оружия слева от атаки,
		# рывок над атакой; круги не пересекаются с запасом 8 px.
		_rects["move_left"] = {"center": Vector2(56.0, h - 70.0), "radius": 40.0}
		_rects["move_right"] = {"center": Vector2(144.0, h - 70.0), "radius": 40.0}
		_rects["jump"] = {"center": Vector2(w - 62.0, h - 74.0), "radius": 42.0}
		_rects["attack"] = {"center": Vector2(w - 62.0, h - 170.0), "radius": 34.0}
		_rects["switch_weapon"] = {"center": Vector2(w - 138.0, h - 170.0), "radius": 28.0}
		if dash_available:
			_rects["dash"] = {"center": Vector2(w - 62.0, h - 252.0), "radius": 32.0}
	else:
		_rects["move_left"] = {"center": Vector2(72.0, h - 80.0), "radius": 44.0}
		_rects["move_right"] = {"center": Vector2(178.0, h - 80.0), "radius": 44.0}
		_rects["jump"] = {"center": Vector2(w - 82.0, h - 82.0), "radius": 46.0}
		_rects["attack"] = {"center": Vector2(w - 136.0, h - 188.0), "radius": 34.0}
		_rects["switch_weapon"] = {"center": Vector2(w - 212.0, h - 188.0), "radius": 28.0}
		if dash_available:
			_rects["dash"] = {"center": Vector2(w - 192.0, h - 82.0), "radius": 34.0}
	queue_redraw()


func top_extent_y() -> float:
	## Верхняя граница зоны кнопок (с запасом нажатия) для панелей, которые её не перекрывают.
	var top_y: float = -1.0
	for action in _rects.keys():
		var info: Dictionary = _rects[action]
		var center: Vector2 = info.get("center", Vector2.ZERO)
		var radius: float = float(info.get("radius", 40.0)) + 8.0
		var y: float = center.y - radius
		if top_y < 0.0 or y < top_y:
			top_y = y
	return top_y


func _action_at(local_pos: Vector2) -> String:
	for action in _rects.keys():
		var info: Dictionary = _rects[action]
		var center: Vector2 = info.get("center", Vector2.ZERO)
		var radius: float = float(info.get("radius", 40.0)) + 8.0
		if local_pos.distance_to(center) <= radius:
			return str(action)
	return ""


func _local_from_viewport(viewport_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * viewport_pos


func _input(event: InputEvent) -> void:
	if not _active or not visible:
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		var local_pos: Vector2 = _local_from_viewport(touch.position)
		if touch.pressed:
			var action: String = _action_at(local_pos)
			if action != "":
				_touch_actions[touch.index] = action
				_press(action)
				get_viewport().set_input_as_handled()
		elif _touch_actions.has(touch.index):
			var released_action: String = str(_touch_actions[touch.index])
			_touch_actions.erase(touch.index)
			_release(released_action)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		if mouse.button_index != MOUSE_BUTTON_LEFT:
			return
		if mouse.pressed:
			if _mouse_action != "":
				return
			var action: String = _action_at(_local_from_viewport(mouse.position))
			if action != "":
				_mouse_action = action
				_press(action)
				get_viewport().set_input_as_handled()
		elif _mouse_action != "":
			var released_action: String = _mouse_action
			_mouse_action = ""
			_release(released_action)
			get_viewport().set_input_as_handled()


func _press(action: String) -> void:
	var count: int = int(_pressed.get(action, 0))
	_pressed[action] = count + 1
	if count == 0:
		if InputMap.has_action(action):
			Input.action_press(action)
	queue_redraw()


func _release(action: String) -> void:
	var count: int = int(_pressed.get(action, 0))
	if count <= 1:
		_pressed.erase(action)
		if InputMap.has_action(action):
			Input.action_release(action)
	else:
		_pressed[action] = count - 1
	queue_redraw()


func _release_all() -> void:
	for action in _pressed.keys():
		if InputMap.has_action(str(action)):
			Input.action_release(str(action))
	_pressed.clear()
	_touch_actions.clear()
	_mouse_action = ""
	queue_redraw()


func _exit_tree() -> void:
	_release_all()


func _draw() -> void:
	if not visible:
		return
	for action in _rects.keys():
		var info: Dictionary = _rects[action]
		var center: Vector2 = info.get("center", Vector2.ZERO)
		var radius: float = float(info.get("radius", 40.0))
		var pressed: bool = int(_pressed.get(action, 0)) > 0
		var fill: Color = Color(0.96, 0.62, 0.04, 0.82) if pressed else Color(0.10, 0.16, 0.26, 0.72)
		var border: Color = Color("#fff7e6") if pressed else Color(0.58, 0.68, 0.84, 0.55)
		draw_circle(center, radius, fill)
		draw_arc(center, radius, 0.0, TAU, 40, border, 3.0)
		var ink: Color = Color("#1a1206") if pressed else Color(0.90, 0.93, 0.97, 0.92)
		var s: float = radius / 44.0
		match str(action):
			"move_left":
				draw_colored_polygon(PackedVector2Array([
					center + Vector2(-18.0, 0.0) * s,
					center + Vector2(10.0, -15.0) * s,
					center + Vector2(10.0, 15.0) * s,
				]), ink)
			"move_right":
				draw_colored_polygon(PackedVector2Array([
					center + Vector2(18.0, 0.0) * s,
					center + Vector2(-10.0, -15.0) * s,
					center + Vector2(-10.0, 15.0) * s,
				]), ink)
			"jump":
				draw_polyline(PackedVector2Array([
					center + Vector2(-16.0, 8.0) * s,
					center + Vector2(0.0, -12.0) * s,
					center + Vector2(16.0, 8.0) * s,
				]), ink, 5.0 * s)
				draw_polyline(PackedVector2Array([
					center + Vector2(-11.0, 20.0) * s,
					center + Vector2(0.0, 8.0) * s,
					center + Vector2(11.0, 20.0) * s,
				]), ink, 4.0 * s)
			"dash":
				draw_colored_polygon(PackedVector2Array([
					center + Vector2(-9.0, -18.0) * s,
					center + Vector2(7.0, -18.0) * s,
					center + Vector2(0.0, -3.0) * s,
					center + Vector2(10.0, -3.0) * s,
					center + Vector2(-7.0, 19.0) * s,
					center + Vector2(-2.0, 2.0) * s,
					center + Vector2(-12.0, 2.0) * s,
				]), ink)
			"attack":
				draw_line(center + Vector2(-12.0, 12.0) * s, center + Vector2(12.0, -12.0) * s, ink, 5.0 * s)
				draw_line(center + Vector2(-10.0, 5.0) * s, center + Vector2(-5.0, 10.0) * s, ink, 4.0 * s)
				draw_colored_polygon(PackedVector2Array([
					center + Vector2(16.0, -16.0) * s,
					center + Vector2(9.0, -13.0) * s,
					center + Vector2(13.0, -9.0) * s,
				]), ink)
			"switch_weapon":
				draw_line(center + Vector2(-13.0, -6.0) * s, center + Vector2(8.0, -6.0) * s, ink, 4.0 * s)
				draw_colored_polygon(PackedVector2Array([
					center + Vector2(15.0, -6.0) * s,
					center + Vector2(6.0, -12.0) * s,
					center + Vector2(6.0, 0.0) * s,
				]), ink)
				draw_line(center + Vector2(13.0, 7.0) * s, center + Vector2(-8.0, 7.0) * s, ink, 4.0 * s)
				draw_colored_polygon(PackedVector2Array([
					center + Vector2(-15.0, 7.0) * s,
					center + Vector2(-6.0, 1.0) * s,
					center + Vector2(-6.0, 13.0) * s,
				]), ink)
