extends SceneTree
var _checks: int = 0
var _failures: int = 0
func _check(c: bool, m: String) -> void:
	_checks += 1
	if not c:
		_failures += 1
		print("FAIL: %s" % m)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	App.register_input_actions()
	await process_frame
	var room: RoomData = RoomData.new(40, 30, "combat", "map")
	var screen = load("res://ui/world_map_screen.gd").new()
	get_root().add_child(screen)
	screen.setup({"room": room})
	await process_frame
	screen.size = Vector2(1280, 720)
	screen._player.position = Vector2(1000, 800)
	print("size before process: ", screen.size)
	screen._process(0.1)
	print("camera after: ", screen._camera_pos, " player: ", screen._player.position)
	_check(screen._camera_pos.distance_to(Vector2(1000, 800)) < 50.0, "camera follows player")
	print("WORLD MAP CAMERA CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit()