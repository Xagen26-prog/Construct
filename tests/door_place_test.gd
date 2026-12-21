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
	var ok: bool = controller.paint_at(Vector2i(2, 2))
	_check(ok, "door paint ok")
	var entry: Variant = room.get_entry("objects", Vector2i(2, 2))
	_check(entry != null and str(entry.id) == "door_left", "door entry exists")
	print("DOOR PLACE CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit()