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
	await process_frame
	var room: RoomData = RoomData.new(8, 6, "combat")
	var controller: EditorController = EditorController.new(room)
	controller.set_active_item("door_left")
	controller.paint_at(Vector2i(0, 2))
	_check(room.get_connectors().size() == 1, "connector from door")
	_check(str(room.get_connectors()[0].side) == "left", "connector side")
	print("DOOR CONNECTOR CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit()