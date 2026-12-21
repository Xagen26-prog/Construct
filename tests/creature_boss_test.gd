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
	var entry: Dictionary = {"id": "creature", "props": {"creature_id": "boss"}}
	room.set_entry("objects", Vector2i(2, 2), entry)
	var runtime: RoomRuntime = RoomRuntime.new()
	get_root().add_child(runtime)
	var ctx: Node = Node.new()
	get_root().add_child(ctx)
	runtime.build(room, ctx, false)
	var creatures: Array = []
	for child in runtime.get_children():
		if child is Creature:
			creatures.append(child)
	_check(creatures.size() == 1, "boss creature created")
	if creatures.size() > 0:
		var c: Creature = creatures[0]
		_check(str(c.def.get("id", "")) == "boss", "creature_id boss")
		_check(c._max_hp > 0, "boss hp")
	print("CREATURE BOSS CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit()