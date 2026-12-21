extends SceneTree
## Проверки стилей атаки.
## Запуск: godot --headless --path . --script tests/attack_style_test.gd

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
	await _test_defaults()
	await _test_gear_attack_style()
	await _test_easing()
	await _test_phase_auto()
	print("ATTACK STYLE CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)

func _test_defaults() -> void:
	var cfg: Dictionary = HeroConfig.defaults()
	var styles: Array = cfg.get("attack_styles", [])
	_check(styles.size() >= 3, "default attack styles")
	var ids: Array = []
	for s in styles:
		ids.append(str((s as Dictionary).get("id", "")))
	_check(ids.has("sword_slash"), "sword style")
	_check(ids.has("spear_thrust"), "spear style")
	_check(ids.has("bow_shot"), "bow style")
	var ws: Dictionary = cfg.get("weapon_styles", {})
	_check(str(ws.get("sword", "")) == "sword_slash", "sword mapping")
	_check(str(ws.get("spear", "")) == "spear_thrust", "spear mapping")
	_check(str(ws.get("bow", "")) == "bow_shot", "bow mapping")
	# phase_frames sum check for defaults? animations may have 3 frames; styles use [1,1,1]
	for s in styles:
		var pf: Array = (s as Dictionary).get("phase_frames", [])
		_check(pf.size() == 3, "phase_frames size")

func _test_gear_attack_style() -> void:
	var item: Dictionary = GearDefs.make_item("melee", "common", "sword", {"attack_style": "custom_style"})
	_check(str(item.get("attack_style", "")) == "custom_style", "gear attack_style stored")
	var props: Dictionary = GearDefs.item_to_props(item)
	_check(str(props.get("attack_style", "")) == "custom_style", "gear attack_style roundtrip")

func _test_easing() -> void:
	var player: Player = Player.new()
	var holder: Node = Node.new()
	root.add_child(holder)
	holder.add_child(player)
	await physics_frame
	_check(is_equal_approx(player._ease_value("linear", 0.5), 0.5), "linear ease")
	_check(is_equal_approx(player._ease_value("ease_in", 0.5), 0.25), "ease_in")
	holder.queue_free()
	await process_frame

func _test_phase_auto() -> void:
	var player: Player = Player.new()
	var holder: Node = Node.new()
	root.add_child(holder)
	holder.add_child(player)
	await physics_frame
	var pf: Array = player._auto_phase_frames(9)
	_check(int(pf[0]) + int(pf[1]) + int(pf[2]) == 9, "auto frames sum")
	holder.queue_free()
	await process_frame