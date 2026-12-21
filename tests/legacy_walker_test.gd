extends SceneTree
## Проверка совместимости старых комнат с врагом walker.

var _checks: int = 0
var _failures: int = 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: %s" % message)

func _initialize() -> void:
	call_deferred("_run_all")

func _run_all() -> void:
	await process_frame
	var room: RoomData = RoomData.new(8, 6, "start")
	var entry: Dictionary = {"id": "walker", "props": {"speed": 100, "hp": 5, "damage": 2, "direction": "right", "range": 2}}
	room.set_entry("objects", Vector2i(1, 1), entry)
	var path: String = "user://legacy_walker_test.json"
	var save_result: Dictionary = SaveSystem.save_room(room, path)
	_check(bool(save_result.get("ok", false)), "save legacy room")
	var load_result: Dictionary = SaveSystem.load_room(path)
	_check(bool(load_result.get("ok", false)), "load legacy room")
	var loaded_room: RoomData = load_result.get("room", null)
	if loaded_room != null:
		var loaded_entry: Variant = loaded_room.get_entry("objects", Vector2i(1, 1))
		_check(loaded_entry != null, "entry exists")
		if loaded_entry != null:
			var props: Dictionary = loaded_entry.get("props", {})
			_check(not props.has("speed"), "legacy speed migrated")
			_check(not props.has("hp"), "legacy hp migrated")
			var overrides: Dictionary = props.get("override_stats", {})
			_check(overrides.has("physics.move_speed"), "move_speed override")
			_check(str(props.get("facing", "")) == "right", "facing migrated")
	var cleanup: DirAccess = DirAccess.open("user://")
	if cleanup != null:
		cleanup.remove("legacy_walker_test.json")
	_finish()

func _finish() -> void:
	print("LEGACY WALKER CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit()