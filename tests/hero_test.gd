extends SceneTree
## Проверки внешности героя, размеров и настроек.
## Запуск: godot --headless --path . --script tests/hero_test.gd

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
	App.register_input_actions()
	await process_frame
	await _test_size()
	await _test_spawn()
	await _test_fallback()
	await _test_config_priority()
	await _test_export_import()
	await _test_missing_file_report()
	print("HERO CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)

func _test_size() -> void:
	_check(GameConfig.PLAYER_SIZE == Vector2(28.0, 60.0), "PLAYER_SIZE default")
	var player: Player = Player.new()
	_check(player.hero_collision_size == GameConfig.PLAYER_SIZE, "player collision size from one place")
	var shape: CollisionShape2D = player.get_node_or_null("BodyShape") as CollisionShape2D
	# _ready not called; create manually by adding to tree
	var root_node: Node = Node.new()
	root.add_child(root_node)
	root_node.add_child(player)
	await physics_frame
	shape = player.get_node_or_null("BodyShape") as CollisionShape2D
	if shape != null and shape.shape is RectangleShape2D:
		_check((shape.shape as RectangleShape2D).size == GameConfig.PLAYER_SIZE, "BodyShape size")
	root_node.queue_free()
	await process_frame

func _test_spawn() -> void:
	var room: RoomData = RoomData.new(20, 10, "combat")
	for x in range(20):
		room.set_entry(GameConfig.LAYER_TERRAIN, Vector2i(x, 9), {"id": "stone", "props": {}})
	room.set_entry(GameConfig.LAYER_OBJECTS, Vector2i(2, 8), {"id": "player_spawn", "props": {}})
	var run: RunScreen = RunScreen.new()
	root.add_child(run)
	run.setup({"room": room, "options": {}})
	await physics_frame
	await physics_frame
	await physics_frame
	var expected_y: float = float((8 + 1) * GameConfig.CELL_SIZE) - GameConfig.PLAYER_SIZE.y * 0.5
	_check(is_equal_approx(run._player.position.y, expected_y), "player spawns with feet on cell floor")
	run.queue_free()
	await process_frame

func _test_fallback() -> void:
	var player: Player = Player.new()
	var holder: Node = Node.new()
	root.add_child(holder)
	holder.add_child(player)
	await physics_frame
	player.apply_hero_config(HeroConfig.defaults())
	_check(player.body_sprite != null, "Visual nodes exist")
	_check(not player.body_sprite.visible, "no texture -> fallback")
	holder.queue_free()
	await process_frame

func _test_config_priority() -> void:
	# clean
	if FileAccess.file_exists(HeroConfig.USER_PATH):
		DirAccess.remove_absolute(HeroConfig.USER_PATH)
	if FileAccess.file_exists(HeroConfig.PROJECT_PATH):
		DirAccess.remove_absolute(HeroConfig.PROJECT_PATH)
	var cfg: Dictionary = HeroConfig.defaults()
	cfg["sprite_scale"] = 2.0
	HeroConfig.save_project(cfg)
	cfg["sprite_scale"] = 3.0
	HeroConfig.save_user(cfg)
	var loaded: Dictionary = HeroConfig.load_config()
	_check(is_equal_approx(float(loaded.get("sprite_scale", 0.0)), 3.0), "user priority")
	DirAccess.remove_absolute(HeroConfig.USER_PATH)
	var loaded2: Dictionary = HeroConfig.load_config()
	_check(is_equal_approx(float(loaded2.get("sprite_scale", 0.0)), 2.0), "project fallback")
	DirAccess.remove_absolute(HeroConfig.PROJECT_PATH)

func _test_export_import() -> void:
	var cfg: Dictionary = HeroConfig.defaults()
	cfg["sprite_scale"] = 1.5
	var export_path: String = "user://hero_export_test.json"
	var res: Dictionary = HeroConfig.export_to(cfg, export_path)
	_check(bool(res.get("ok", false)), "export ok")
	var imp: Dictionary = HeroConfig.import_from(export_path)
	_check(bool(imp.get("ok", false)), "import ok")
	_check(is_equal_approx(float(imp.get("config", {}).get("sprite_scale", 0.0)), 1.5), "import keeps settings")
	DirAccess.remove_absolute(export_path)

func _test_missing_file_report() -> void:
	var cfg: Dictionary = HeroConfig.defaults()
	cfg["body_sheet"] = "user://no_such_hero_sheet.png"
	var v: Dictionary = HeroConfig.validate(cfg)
	_check(not bool(v.get("ok", false)), "missing sheet gives report")
	_check(not (v.get("errors", []) as Array).is_empty(), "missing sheet error list")
