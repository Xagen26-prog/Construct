extends SceneTree
## Проверки модели существ и библиотеки (этап A).
## Запуск: godot --headless --path . --script tests/creature_def_test.gd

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
	var def: CreatureDef = CreatureDef.from_dict({"id": "test_creature", "name": "Тест", "kind": "enemy", "unknown_key": 42})
	_check(str(def.data.get("id", "")) == "test_creature", "id")
	_check(def.data.has("unknown_key"), "unknown key preserved")
	var dict: Dictionary = def.to_dict()
	_check(dict.has("unknown_key"), "to_dict preserves unknown")
	var def2: CreatureDef = CreatureDef.from_dict(dict)
	_check(str(def2.data.get("id", "")) == "test_creature", "roundtrip id")
	# Library
	CreatureLibrary.delete_def("test_creature")
	var save_result: Dictionary = CreatureLibrary.save_def(def, true)
	_check(bool(save_result.get("ok", false)), "save def")
	var loaded: CreatureDef = CreatureLibrary.load_def("test_creature")
	_check(str(loaded.data.get("name", "")) == "Тест", "load def")
	_check(CreatureLibrary.exists("walker"), "walker exists")
	var w: CreatureDef = CreatureLibrary.load_def("walker")
	_check(str(w.data.get("kind", "")) == "enemy", "walker kind")
	_check(str(w.data.get("movement", {}).get("type", "")) == "walker", "walker movement")
	# validation
	var bad: CreatureDef = CreatureDef.from_dict({"id": "", "attacks": [{"min_range": 10, "max_range": 5, "telegraph": {"time": 0.1}}]})
	var v: Dictionary = bad.validate()
	_check(not (v.get("errors", []) as Array).is_empty(), "empty id error")
	_check(not (v.get("warnings", []) as Array).is_empty(), "range warning")
	CreatureLibrary.delete_def("test_creature")
	print("CREATURE DEF CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit()