extends SceneTree
## Зоны карты и плитка базы: godot --headless --path . --script res://tests/map_zone_test.gd

var _failed: int = 0


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("FAIL: " + message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var room: RoomData = RoomData.new(40, 30, "start")
	room.view_mode = "map"
	room.set_entry(GameConfig.LAYER_BACK, Vector2i(2, 3), {"id": "map_zone", "props": {"cells_w": 10, "cells_h": 5, "tint": "#ff0000"}})
	var found: bool = false
	for row in room.get_ordered_entries(GameConfig.LAYER_BACK):
		if str(row.entry.get("id", "")) == "map_zone":
			found = true
			var rect: Rect2 = RoomRenderer.zone_rect(row.cell, row.entry.get("props", {}))
			var cell: float = float(GameConfig.CELL_SIZE)
			_check(rect.position == Vector2(2.0, 3.0) * cell, "zone position")
			_check(rect.size == Vector2(10.0, 5.0) * cell, "zone size")
	_check(found, "zone entry stored in back layer")
	var base: Dictionary = BackgroundController.default_base()
	_check(base.has("tile") and base.has("tile_size"), "base has tile settings")
	_check(Registry.has_item("map_zone"), "map_zone registered")
	_check(Registry.supports_mode("map_zone", "map") and not Registry.supports_mode("map_zone", "side"), "zone only in map mode")
	print("map_zone_test: ", "OK" if _failed == 0 else "FAILED %d" % _failed)
	quit(0 if _failed == 0 else 1)
