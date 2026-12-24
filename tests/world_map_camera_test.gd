extends SceneTree
## Проверки карты мира: камера следует за игроком, старт, локации и переходы, джойстик.
## Запуск: godot --headless --path . --script res://tests/world_map_camera_test.gd

var _checks: int = 0
var _failures: int = 0


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: %s" % message)


func _initialize() -> void:
	call_deferred("_run")


func _make_map() -> RoomData:
	var room: RoomData = RoomData.new(40, 30, "combat", "map")
	room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(5, 6), {"id": "map_start", "props": {}})
	room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(10, 6), {"id": "map_location", "props": {
		"id": "town", "name": "Город", "kind": "level", "target_type": "room", "target_file": "user://town.json"}})
	room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(20, 6), {"id": "map_location", "props": {
		"id": "empty", "name": "Пустая", "kind": "level", "target_type": "room", "target_file": ""}})
	return room


func _make_screen(payload_extra: Dictionary = {}) -> Control:
	var screen = load("res://ui/world_map_screen.gd").new()
	get_root().add_child(screen)
	var payload: Dictionary = {"room": _make_map()}
	payload.merge(payload_extra, true)
	screen.setup(payload)
	return screen


func _expected_world_pos(screen: Control, player_pos: Vector2) -> Vector2:
	var world: Vector2 = RoomRenderer.world_size(screen._room)
	var view: Vector2 = screen._view_size()
	var half: Vector2 = view * 0.5
	var desired: Vector2 = player_pos
	if world.x <= view.x:
		desired.x = world.x * 0.5
	else:
		desired.x = clampf(desired.x, half.x, world.x - half.x)
	if world.y <= view.y:
		desired.y = world.y * 0.5
	else:
		desired.y = clampf(desired.y, half.y, world.y - half.y)
	return half - desired


func _run() -> void:
	App.register_input_actions()
	await process_frame

	# --- Старт: map_start, а не player_spawn.
	var screen: Control = _make_screen()
	await process_frame
	_check(screen._player.position.is_equal_approx(GameConfig.cell_to_center(Vector2i(5, 6))), "start on map_start")

	# --- Камера следует за игроком: земля и объекты сдвигаются вместе с миром.
	screen._player.position = Vector2(1000.0, 800.0)
	screen._process(0.1)
	_check(screen._world.position.distance_to(_expected_world_pos(screen, Vector2(1000.0, 800.0))) < 1.0, "world follows player (1)")
	var before: Vector2 = screen._world.position
	screen._player.position = Vector2(1100.0, 900.0)
	screen._process(0.1)
	_check(screen._world.position.distance_to(before) > 1.0, "world moves when player moves")
	_check(screen._world.position.distance_to(_expected_world_pos(screen, Vector2(1100.0, 900.0))) < 1.0, "world follows player (2)")
	# Игрок на экране остаётся там, где камера его держит (в центре, если не у края карты).
	var screen_pos: Vector2 = screen._world.position + screen._player.position
	var view_half: Vector2 = screen._view_size() * 0.5
	_check(screen_pos.distance_to(view_half) < 1.0, "player stays at screen center away from map edges")

	# --- Локация: вход по кнопке, переход запрашивается.
	var state: Dictionary = {"closed": false}
	screen.closed.connect(func() -> void: state["closed"] = true)
	var town_pos: Vector2 = GameConfig.cell_to_center(Vector2i(10, 6))
	screen._player.position = town_pos + Vector2(10.0, 0.0)
	screen._process(0.016)
	_check(screen._nearby >= 0, "location detected nearby")
	_check(screen._enter_button.visible, "enter button visible near location")
	_check(screen.enter_nearby_location(), "enter nearby location")
	_check(str(screen.pending_transition.get("target_type", "")) == "room", "transition target_type room")
	_check(str(screen.pending_transition.get("target_file", "")) == "user://town.json", "transition target_file")
	_check(str(screen.pending_transition.get("location_id", "")) == "town", "transition location id")
	_check(bool(state["closed"]), "closed emitted on enter")
	var ret: Dictionary = screen.get_return_state()
	_check(ret.get("room") is RoomData, "return state keeps map room")
	screen.queue_free()
	await process_frame

	# --- Локация без файла цели не открывается.
	var screen2: Control = _make_screen()
	await process_frame
	screen2._player.position = GameConfig.cell_to_center(Vector2i(20, 6))
	screen2._process(0.016)
	_check(not screen2.enter_nearby_location(), "location without file does not open")
	_check(screen2.pending_transition.is_empty(), "no pending transition without file")
	# Вдали от локаций вход невозможен.
	screen2._player.position = Vector2(300.0, 900.0)
	screen2._process(0.016)
	_check(screen2._nearby == -1, "no location far away")
	_check(not screen2.enter_nearby_location(), "cannot enter far from location")
	screen2.queue_free()
	await process_frame

	# --- Возврат на карту: entry_point и start_pos.
	var screen3: Control = _make_screen({"entry_point": "town"})
	await process_frame
	_check(screen3._player.position.is_equal_approx(town_pos), "start at location by entry_point")
	screen3.queue_free()
	await process_frame
	var screen4: Control = _make_screen({"start_pos": Vector2(700.0, 700.0), "entry_point": "town"})
	await process_frame
	_check(screen4._player.position.is_equal_approx(Vector2(700.0, 700.0)), "start_pos wins over entry_point")
	screen4.queue_free()
	await process_frame

	# --- Джойстик.
	var touch: MapTouchControls = MapTouchControls.new()
	get_root().add_child(touch)
	await process_frame
	if touch.size.x > 300.0:
		var down: InputEventScreenTouch = InputEventScreenTouch.new()
		down.index = 0
		down.pressed = true
		down.position = Vector2(100.0, 300.0)
		touch._input(down)
		var drag: InputEventScreenDrag = InputEventScreenDrag.new()
		drag.index = 0
		drag.position = Vector2(100.0 + MapTouchControls.BASE_RADIUS, 300.0)
		touch._input(drag)
		_check(Input.is_action_pressed("move_right"), "joystick drag right presses move_right")
		_check(not Input.is_action_pressed("move_left"), "joystick drag right does not press move_left")
		var up: InputEventScreenTouch = InputEventScreenTouch.new()
		up.index = 0
		up.pressed = false
		up.position = drag.position
		touch._input(up)
		_check(not Input.is_action_pressed("move_right"), "joystick release frees move_right")
	touch.queue_free()
	await process_frame

	print("WORLD MAP CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
