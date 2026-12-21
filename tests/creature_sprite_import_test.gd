extends SceneTree
## Проверки импорта анимаций существ (чистая функция и разрешение путей).
## Запуск: godot --headless --path . --script res://tests/creature_sprite_import_test.gd

var _checks: int = 0
var _failures: int = 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: %s" % message)

func _initialize() -> void:
	call_deferred("_run_all")

func _has_warning(warnings: Array, fragment: String) -> bool:
	for w in warnings:
		if str(w).contains(fragment):
			return true
	return false

func _run_all() -> void:
	await process_frame
	# 1. Имена.
	_check(CreatureSpriteImport.normalize_name("idle.png") == "idle", "idle name")
	_check(CreatureSpriteImport.normalize_name("Idle.PNG") == "idle", "lowercase name")
	_check(CreatureSpriteImport.normalize_name("Attack Melee.png") == "attack_melee", "spaces to underscore")
	_check(CreatureSpriteImport.normalize_name("attack-boss-2.webp") == "attack_boss_2", "hyphens to underscore")
	# 2. Явный visual.frame и значения по умолчанию.
	var r1: Dictionary = CreatureSpriteImport.build_animations([
		{"name": "idle.png", "sheet": "sprites/boss/idle.png", "width": 256, "height": 64},
		{"name": "move.png", "sheet": "sprites/boss/move.png", "width": 384, "height": 64},
	], [64, 64], {})
	var a1: Dictionary = r1.get("animations", {})
	var idle: Dictionary = a1.get("idle", {})
	var move: Dictionary = a1.get("move", {})
	_check(int(idle.get("count", 0)) == 4, "idle count 4")
	_check(int(move.get("count", 0)) == 6, "move count 6")
	_check(float(idle.get("fps", 0.0)) == 8.0, "idle fps 8")
	_check(bool(idle.get("loop", false)) == true, "idle loop true")
	_check(bool(move.get("loop", false)) == true, "move loop true")
	_check(int(idle.get("first", -1)) == 0, "idle first 0")
	_check(str(idle.get("sheet", "")) == "sprites/boss/idle.png", "idle sheet relative")
	_check((r1.get("warnings", []) as Array).is_empty(), "no warnings for clean files")
	_check(str(r1.get("summary", "")) == "idle: 4 кадра, move: 6 кадров", "summary text")
	# 3. Без visual.frame: кадр квадратный по высоте листа.
	var r2: Dictionary = CreatureSpriteImport.build_animations([
		{"name": "alert.png", "width": 96, "height": 32},
	], null, {})
	var alert_anim: Dictionary = (r2.get("animations", {}) as Dictionary).get("alert", {})
	_check(int(alert_anim.get("count", 0)) == 3, "alert count by sheet height")
	_check(bool(alert_anim.get("loop", false)) == true, "alert loop true")
	# 4. loop по умолчанию для hurt, death, attack*.
	var r3: Dictionary = CreatureSpriteImport.build_animations([
		{"name": "hurt.png", "width": 128, "height": 64},
		{"name": "death.png", "width": 256, "height": 64},
		{"name": "attack_melee.png", "width": 192, "height": 64},
	], [64, 64], {})
	var a3: Dictionary = r3.get("animations", {})
	_check(bool((a3.get("hurt", {}) as Dictionary).get("loop", true)) == false, "hurt loop false")
	_check(bool((a3.get("death", {}) as Dictionary).get("loop", true)) == false, "death loop false")
	_check(bool((a3.get("attack_melee", {}) as Dictionary).get("loop", true)) == false, "attack loop false")
	# 5. Неделящаяся ширина: предупреждение, анимация добавлена.
	var r4: Dictionary = CreatureSpriteImport.build_animations([
		{"name": "idle.png", "width": 130, "height": 64},
	], [64, 64], {})
	var a4: Dictionary = r4.get("animations", {})
	_check(int((a4.get("idle", {}) as Dictionary).get("count", 0)) == 2, "indivisible width count floor")
	_check(_has_warning(r4.get("warnings", []), "не делится"), "indivisible width warning")
	# 6. Обновление существующей анимации: sheet и count новые, fps и loop прежние.
	var existing: Dictionary = {
		"idle": {"sheet": "old/idle.png", "count": 2, "fps": 12.0, "loop": false, "first": 1},
		"death": {"sheet": "old/death.png", "count": 3, "fps": 4.0, "loop": true, "first": 0},
	}
	var r5: Dictionary = CreatureSpriteImport.build_animations([
		{"name": "idle.png", "sheet": "sprites/boss/idle.png", "width": 320, "height": 64},
		{"name": "death.png", "sheet": "sprites/boss/death.png", "width": 256, "height": 64},
	], [64, 64], existing)
	var a5: Dictionary = r5.get("animations", {})
	var idle5: Dictionary = a5.get("idle", {})
	var death5: Dictionary = a5.get("death", {})
	_check(str(idle5.get("sheet", "")) == "sprites/boss/idle.png", "existing idle sheet updated")
	_check(int(idle5.get("count", 0)) == 5, "existing idle count updated")
	_check(float(idle5.get("fps", 0.0)) == 12.0, "existing idle fps kept")
	_check(bool(idle5.get("loop", true)) == false, "existing idle loop kept")
	_check(int(idle5.get("first", -1)) == 1, "existing idle first kept")
	_check(str(death5.get("sheet", "")) == "sprites/boss/death.png", "existing death sheet updated")
	_check(int(death5.get("count", 0)) == 4, "existing death count updated")
	_check(float(death5.get("fps", 0.0)) == 4.0, "existing death fps kept")
	_check(bool(death5.get("loop", false)) == true, "existing death loop kept")
	# 7. Неизвестное имя: не блокирует, но даёт предупреждение.
	var r6: Dictionary = CreatureSpriteImport.build_animations([
		{"name": "run.png", "width": 128, "height": 64},
	], [64, 64], {})
	_check((r6.get("animations", {}) as Dictionary).has("run"), "unknown name still added")
	_check(_has_warning(r6.get("warnings", []), "не используется"), "unknown name warning")
	# 8. Разрешение путей в SpriteLoader и загрузка относительного пути.
	_check(SpriteLoader.resolve_path("sprites/boss/idle.png") == "user://sprites/boss/idle.png", "relative resolves to user://")
	_check(SpriteLoader.resolve_path("res://a.png") == "res://a.png", "res path stays")
	_check(SpriteLoader.resolve_path("user://a.png") == "user://a.png", "user path stays")
	_check(SpriteLoader.resolve_path("/tmp/a.png") == "/tmp/a.png", "absolute path stays")
	var test_dir: String = "user://sprites/_import_test"
	DirAccess.make_dir_recursive_absolute(test_dir)
	var img: Image = Image.create(128, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.8, 0.2, 0.3, 1.0))
	img.save_png("%s/idle.png" % test_dir)
	SpriteLoader.clear_cache()
	var tex: Texture2D = SpriteLoader.load_texture("sprites/_import_test/idle.png")
	_check(tex != null and tex.get_width() == 128 and tex.get_height() == 64, "relative path texture loads")
	if tex != null:
		var frames: SpriteFrames = SpriteSheetAnim.build_frames("", Vector2i(64, 64), [
			{"name": "idle", "sheet": "sprites/_import_test/idle.png", "first": 0, "count": 2, "fps": 8.0, "loop": true},
		], "")
		_check(frames.has_animation("idle") and frames.get_frame_count("idle") == 2, "relative animation builds 2 frames")
	DirAccess.remove_absolute("%s/idle.png" % test_dir)
	DirAccess.remove_absolute(test_dir)
	SpriteLoader.clear_cache()
	print("CREATURE SPRITE IMPORT CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit()
