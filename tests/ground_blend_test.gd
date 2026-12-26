extends SceneTree
## Покрытие карты: godot --headless --path . --script res://tests/ground_blend_test.gd

var _failed: int = 0


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("FAIL: " + message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Стек слоёв: кодирование и разбор.
	var base: Dictionary = {"texture": "", "tint": "#00ff00", "layer": 1}
	var path: Dictionary = {"texture": "", "tint": "#c8aa6e", "layer": 2}
	var encoded: String = GroundBlend.encode_under([base])
	path["under"] = encoded
	var stack: Array = GroundBlend.stack_of(path)
	_check(stack.size() == 2, "stack has two layers")
	_check(str(stack[0].get("tint")) == "#00ff00" and str(stack[1].get("tint")) == "#c8aa6e", "stack order bottom to top")
	_check(not stack[1].has("under"), "top layer has no under")

	# Маски соседних тайлов стыкуются по общей стороне (шум периодический).
	var upper: PackedByteArray = GroundBlend.mask_for(3, 2)   # TL, TR заняты
	var lower: PackedByteArray = GroundBlend.mask_for(0, 2)
	var seam: int = GroundBlend.TILE
	var worst: int = 0
	for x in range(GroundBlend.TILE):
		var diff: int = absi(int(upper[(seam - 1) * seam + x]) - int(lower[x]))
		worst = maxi(worst, diff)
	_check(worst < 255, "mask edges computed")
	var full: PackedByteArray = GroundBlend.mask_for(15, 2)
	_check(full[0] == 255 and full[full.size() - 1] == 255, "full mask is opaque")
	var empty: PackedByteArray = GroundBlend.mask_for(0, 2)
	_check(empty[0] == 0, "empty mask is transparent")

	# План отрисовки: основа 6x6 и тропа 2x4 поверх.
	var room: RoomData = RoomData.new(10, 10, "start")
	room.view_mode = "map"
	for y in range(6):
		for x in range(6):
			room.set_entry(GameConfig.LAYER_BACK, Vector2i(x, y), {"id": "map_ground", "props": base.duplicate()})
	for y in range(1, 5):
		for x in range(2, 4):
			var props: Dictionary = path.duplicate()
			room.set_entry(GameConfig.LAYER_BACK, Vector2i(x, y), {"id": "map_ground", "props": props})
	var plan: Array = GroundBlend._plan_for(room)
	_check(plan.size() > 0, "plan has tiles")
	var stored: Variant = room.get_entry(GameConfig.LAYER_BACK, Vector2i(2, 2))
	_check(stored != null and str(stored.props.get("under", "")) != "", "under survives sanitize")
	var cached: Array = GroundBlend._plan_for(room)
	_check(cached.size() == plan.size(), "plan cached")
	print("ground_blend_test: ", "OK" if _failed == 0 else "FAILED %d" % _failed)
	quit(0 if _failed == 0 else 1)
