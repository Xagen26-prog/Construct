extends SceneTree
## Проверка рантайма существа (этап B/E): создание, применение данных, кадры.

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
	var packed: PackedScene = load("res://entities/creature.tscn")
	_check(packed != null, "creature scene loads")
	if packed == null:
		_finish()
		return
	var node: Node = packed.instantiate()
	get_root().add_child(node)
	node.apply_props({"creature_id": "walker", "facing": "right"})
	node.bind_context(null)
	_check(int(node._hp) > 0, "hp initialized")
	for i in range(10):
		await process_frame
	_check(is_instance_valid(node), "creature survives frames")
	# Projectile.
	var proj_packed: PackedScene = load("res://entities/creature_projectile.tscn")
	_check(proj_packed != null, "projectile scene loads")
	if proj_packed != null:
		var proj: Node = proj_packed.instantiate()
		get_root().add_child(proj)
		proj.setup(Vector2(100.0, 0.0), 1, 0.5, 0.0, 0)
		for i in range(5):
			await process_frame
		_check(not is_instance_valid(proj) or proj._life_left <= 0.5, "projectile updates")
	node.queue_free()
	_finish()

func _finish() -> void:
	print("CREATURE RUNTIME CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit()