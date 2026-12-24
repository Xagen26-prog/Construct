class_name WorldMapScreen
extends Control
## Экран карты мира: вид сверху, движение без боя, локации ведут в комнаты и на другие карты.
##
## Мир (земля, объекты рантайма, игрок) лежит в одном узле _world, который двигается
## камерой. Раньше терраин рисовался в _draw экрана через draw_set_transform, а
## RoomRenderer.draw_background сбрасывал этот сдвиг: земля стояла на месте, а игрок уходил с экрана.

signal closed

const LOCATION_RADIUS: float = 44.0
const NOTICE_TIME: float = 2.6
const ACTION_ENTER: String = "map_enter"
const _MapPlayerScript = preload("res://entities/map_player.gd")
const _MapTouchScript = preload("res://ui/map_touch_controls.gd")

## Заполняется при выходе в локацию; читает редактор:
## {"target_type": String, "target_file": String, "entry_point": String, "location_id": String}
var pending_transition: Dictionary = {}

var _room: RoomData = null
var _world: Node2D = null
var _terrain_layer: Node2D = null
var _runtime: RoomRuntime = null
var _player = null
var _overlay_layer: Node2D = null
var _camera_pos: Vector2 = Vector2.ZERO
var _spawn: Vector2 = Vector2.ZERO
var _locations: Array = []
var _nearby: int = -1
var _touch = null
var _hud: PanelContainer = null
var _room_label: Label = null
var _enter_button: Button = null
var _notice_label: Label = null
var _notice_left: float = 0.0
var _time: float = 0.0


# Слой, который рисует землю и метки один раз (в координатах мира).
class _TerrainLayer extends Node2D:
	var screen: Control = null

	func _draw() -> void:
		if screen != null:
			screen.call("_draw_static", self)


# Слой для подсветки ближайшей локации (перерисовывается каждый кадр).
class _OverlayLayer extends Node2D:
	var screen: Control = null

	func _draw() -> void:
		if screen != null:
			screen.call("_draw_overlay", self)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process_mode(Node.PROCESS_MODE_ALWAYS)
	set_process(true)
	_ensure_enter_action()

	_world = Node2D.new()
	_world.name = "World"
	add_child(_world)

	_terrain_layer = _TerrainLayer.new()
	_terrain_layer.screen = self
	_world.add_child(_terrain_layer)

	_runtime = RoomRuntime.new()
	_world.add_child(_runtime)

	_overlay_layer = _OverlayLayer.new()
	_overlay_layer.screen = self
	_world.add_child(_overlay_layer)

	_player = _MapPlayerScript.new()
	_world.add_child(_player)

	_build_hud()

	var touch_available: bool = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	if touch_available:
		_touch = _MapTouchScript.new()
		add_child(_touch)
	if _enter_button != null:
		_enter_button.visible = false


func setup(payload: Dictionary) -> void:
	## payload: room (RoomData), start_pos (Vector2, необязательно),
	## entry_point (ID локации, где поставить игрока, необязательно).
	var room_raw: Variant = payload.get("room", null)
	if room_raw is RoomData:
		_room = (room_raw as RoomData).clone()
	else:
		_room = RoomData.new(16, 10, "combat", "map")
	pending_transition = {}
	_runtime.build(_room, self, false)
	_collect_locations()
	_player.position = _spawn_position(payload)
	_spawn = _player.position
	_camera_pos = _player.position
	_terrain_layer.queue_redraw()
	_update_camera()
	if _room_label != null:
		_room_label.text = str(_room.name)


func get_return_state() -> Dictionary:
	## Состояние, с которым редактор откроет карту заново после возврата из комнаты.
	var location_id: String = ""
	if _nearby >= 0 and _nearby < _locations.size():
		location_id = str(_locations[_nearby].get("id", ""))
	return {
		"room": _room.clone() if _room != null else null,
		"pos": _player.position if _player != null else Vector2.ZERO,
		"location_id": location_id,
	}


# ---------------------------------------------------------------------------
# Данные карты
# ---------------------------------------------------------------------------

func _collect_locations() -> void:
	_locations.clear()
	_nearby = -1
	if _room == null:
		return
	for row in _room.get_ordered_entries(GameConfig.LAYER_OBJECTS):
		var entry: Dictionary = row.entry
		if str(entry.get("id", "")) != "map_location":
			continue
		var props: Dictionary = entry.get("props", {}) if entry.get("props", {}) is Dictionary else {}
		_locations.append({
			"id": str(props.get("id", "")),
			"name": str(props.get("name", "Локация")),
			"kind": str(props.get("kind", "level")),
			"target_type": str(props.get("target_type", "room")),
			"target_file": str(props.get("target_file", "")),
			"entry_point": str(props.get("entry_point", "")),
			"pos": GameConfig.cell_to_center(row.cell),
		})


func _spawn_position(payload: Dictionary) -> Vector2:
	var start_pos: Variant = payload.get("start_pos", null)
	if start_pos is Vector2:
		return start_pos
	var entry_point: String = str(payload.get("entry_point", ""))
	if entry_point != "":
		for loc in _locations:
			if str(loc.get("id", "")) == entry_point:
				return loc.pos
	for row in _room.get_ordered_entries(GameConfig.LAYER_OBJECTS):
		if str(row.entry.get("id", "")) == "map_start":
			return GameConfig.cell_to_center(row.cell)
	var spawn_cell: Variant = _room.get_spawn_cell()
	if spawn_cell is Vector2i:
		return GameConfig.cell_to_center(spawn_cell)
	return Vector2(2.0 * GameConfig.CELL_SIZE, 2.0 * GameConfig.CELL_SIZE)


# ---------------------------------------------------------------------------
# Кадр
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _room == null or _player == null:
		return
	_time += delta
	_update_slow()
	_update_nearby()
	_update_camera()
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()
	if _notice_left > 0.0:
		_notice_left = maxf(0.0, _notice_left - delta)
		if _notice_left <= 0.0 and _notice_label != null:
			_notice_label.visible = false


func _view_size() -> Vector2:
	var view: Vector2 = size
	if view.x < 8.0 or view.y < 8.0:
		view = get_viewport_rect().size
	if view.x < 8.0 or view.y < 8.0:
		view = Vector2(1280.0, 720.0)
	return view


func _update_camera() -> void:
	## Камера следует за игроком; если карта меньше экрана, она по центру.
	if _room == null or _player == null or _world == null:
		return
	var world: Vector2 = RoomRenderer.world_size(_room)
	var view: Vector2 = _view_size()
	var half: Vector2 = view * 0.5
	var desired: Vector2 = _player.position
	if world.x <= view.x:
		desired.x = world.x * 0.5
	else:
		desired.x = clampf(desired.x, half.x, world.x - half.x)
	if world.y <= view.y:
		desired.y = world.y * 0.5
	else:
		desired.y = clampf(desired.y, half.y, world.y - half.y)
	_camera_pos = desired
	_world.position = half - _camera_pos


func _update_slow() -> void:
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var cell: Vector2i = Vector2i(int(floor(_player.position.x / cell_size)), int(floor(_player.position.y / cell_size)))
	var entry: Variant = _room.get_entry(GameConfig.LAYER_TERRAIN, cell)
	var factor: float = 1.0
	if entry is Dictionary:
		var id: String = str((entry as Dictionary).get("id", ""))
		if Registry.effect_of(id) == "slow":
			var props: Dictionary = (entry as Dictionary).get("props", {}) if (entry as Dictionary).get("props", {}) is Dictionary else {}
			factor = float(props.get("speed_factor", 0.6))
	_player.apply_slow_factor(factor)


func _update_nearby() -> void:
	var best: int = -1
	var best_dist: float = LOCATION_RADIUS
	for i in range(_locations.size()):
		var d: float = (_locations[i].pos as Vector2).distance_to(_player.position)
		if d <= best_dist:
			best_dist = d
			best = i
	_nearby = best
	if _enter_button != null:
		_enter_button.visible = best >= 0
		if best >= 0:
			_enter_button.text = "Войти: %s" % str(_locations[best].name)


# ---------------------------------------------------------------------------
# Рисование
# ---------------------------------------------------------------------------

func _draw_static(canvas: CanvasItem) -> void:
	if _room == null:
		return
	RoomRenderer.draw_background(canvas, _room)
	RoomRenderer.draw_terrain(canvas, _room)
	var font: Font = ThemeDB.fallback_font
	for loc in _locations:
		var pos: Vector2 = loc.pos
		var color: Color = _kind_color(str(loc.kind))
		canvas.draw_circle(pos, 15.0, Color(0.0, 0.0, 0.0, 0.45))
		canvas.draw_circle(pos, 12.0, color)
		canvas.draw_arc(pos, 12.0, 0.0, TAU, 24, Color(1, 1, 1, 0.9), 2.0)
		canvas.draw_string(font, pos + Vector2(-60.0, -22.0), str(loc.name), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, Color(1, 1, 1, 0.95))


func _draw_overlay(canvas: CanvasItem) -> void:
	if _nearby < 0 or _nearby >= _locations.size():
		return
	var pos: Vector2 = _locations[_nearby].pos
	var pulse: float = 0.5 + 0.5 * sin(_time * 5.0)
	canvas.draw_arc(pos, 20.0 + 3.0 * pulse, 0.0, TAU, 32, Color(1.0, 0.9, 0.3, 0.9), 3.0)


func _kind_color(kind: String) -> Color:
	match kind:
		"boss": return Color("#ef4444")
		"shop": return Color("#22c55e")
		"camp": return Color("#38bdf8")
		"finale": return Color("#a855f7")
	return Color("#f59e0b")


# ---------------------------------------------------------------------------
# Вход в локации
# ---------------------------------------------------------------------------

func _ensure_enter_action() -> void:
	if InputMap.has_action(ACTION_ENTER):
		return
	InputMap.add_action(ACTION_ENTER)
	for key in [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		var ev: InputEventKey = InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(ACTION_ENTER, ev)


func enter_nearby_location() -> bool:
	## Возвращает true, если переход начат.
	if _nearby < 0 or _nearby >= _locations.size():
		return false
	return _enter_location(_nearby)


func _enter_location(index: int) -> bool:
	var loc: Dictionary = _locations[index]
	var target_type: String = str(loc.target_type)
	var target_file: String = str(loc.target_file)
	match target_type:
		"room", "map":
			if target_file == "":
				_notify("У локации «%s» не задан файл цели" % str(loc.name))
				return false
		"ending":
			_notify("Победа! Эта локация завершает игру")
			return false
		_:
			_notify("Тип цели «%s» на карте пока не поддерживается" % target_type)
			return false
	pending_transition = {
		"target_type": target_type,
		"target_file": target_file,
		"entry_point": str(loc.entry_point),
		"location_id": str(loc.id),
		"completes": false,
	}
	_player.input_enabled = false
	if _touch != null:
		_touch.set_active(false)
	closed.emit()
	return true


func _notify(text: String) -> void:
	if _notice_label == null:
		return
	_notice_label.text = text
	_notice_label.visible = true
	_notice_left = NOTICE_TIME


# ---------------------------------------------------------------------------
# Интерфейс
# ---------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = PanelContainer.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hud.custom_minimum_size = Vector2(0.0, 52.0)
	add_child(_hud)
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	_hud.add_child(hbox)
	_room_label = Label.new()
	_room_label.text = "Карта"
	_room_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(_room_label)
	var restart_button: Button = Button.new()
	restart_button.text = "Заново"
	restart_button.focus_mode = Control.FOCUS_NONE
	restart_button.pressed.connect(_on_restart_pressed)
	hbox.add_child(restart_button)
	var pause_button: Button = Button.new()
	pause_button.text = "Пауза"
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.pressed.connect(func() -> void: closed.emit())
	hbox.add_child(pause_button)

	_enter_button = Button.new()
	_enter_button.text = "Войти"
	_enter_button.focus_mode = Control.FOCUS_NONE
	_enter_button.custom_minimum_size = Vector2(220.0, 72.0)
	_enter_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_enter_button.offset_left = -244.0
	_enter_button.offset_top = -108.0
	_enter_button.offset_right = -24.0
	_enter_button.offset_bottom = -36.0
	_enter_button.visible = false
	_enter_button.pressed.connect(enter_nearby_location)
	add_child(_enter_button)

	_notice_label = Label.new()
	_notice_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_notice_label.offset_left = -260.0
	_notice_label.offset_right = 260.0
	_notice_label.offset_top = -170.0
	_notice_label.offset_bottom = -130.0
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_label.visible = false
	add_child(_notice_label)


func _on_restart_pressed() -> void:
	if _player != null:
		_player.position = _spawn
		_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION_ENTER):
		if enter_nearby_location():
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		closed.emit()
