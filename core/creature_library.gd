class_name CreatureLibrary
extends RefCounted

const _CreatureDef = preload("res://core/creature_def.gd")
## Загрузка и сохранение существ. Источники: user://creatures (приоритет) и res://data/creatures.

signal changed

const USER_DIR: String = "user://creatures"
const RES_DIR: String = "res://data/creatures"
const MIGRATION_FLAG: String = "user://creatures/.migrated"

static var _defs_cache: Dictionary = {}


static func _ensure_dirs() -> void:
	DirAccess.make_dir_recursive_absolute(USER_DIR)


static func list_ids() -> Array:
	_ensure_dirs()
	var result: Array = []
	var seen: Dictionary = {}
	for dir_path in [USER_DIR, RES_DIR]:
		var dir: DirAccess = DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var file_name: String = dir.get_next()
		while file_name != "":
			if not dir.current_is_dir() and file_name.ends_with(".json") and not file_name.begins_with("."):
				var id: String = file_name.get_basename()
				if not seen.has(id):
					seen[id] = true
					result.append(id)
			file_name = dir.get_next()
		dir.list_dir_end()
	result.sort()
	return result


static func exists(id: String) -> bool:
	if id == "":
		return false
	for dir_path in [USER_DIR, RES_DIR]:
		if FileAccess.file_exists("%s/%s.json" % [dir_path, id]):
			return true
	return false


static func load_def(id: String) :
	if _defs_cache.has(id):
		return _defs_cache[id]
	_ensure_dirs()
	var path: String = ""
	for dir_path in [USER_DIR, RES_DIR]:
		var candidate: String = "%s/%s.json" % [dir_path, id]
		if FileAccess.file_exists(candidate):
			path = candidate
			break
	if path == "":
		# Встроенный шаблон по умолчанию.
		var def = _CreatureDef.from_dict(_CreatureDef.default_data())
		def.data["id"] = id
		def.data["name"] = id
		_defs_cache[id] = def
		return def
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		var fallback = _CreatureDef.from_dict(_CreatureDef.default_data())
		fallback.data["id"] = id
		fallback.data["name"] = id
		return fallback
	var text: String = file.get_as_text()
	file.close()
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		var bad = _CreatureDef.from_dict(_CreatureDef.default_data())
		bad.data["id"] = id
		bad.data["name"] = id
		return bad
	var def2 = _CreatureDef.from_dict(parser.data)
	if str(def2.data.get("id", "")) == "":
		def2.data["id"] = id
	if str(def2.data.get("name", "")) == "":
		def2.data["name"] = str(def2.data.get("id", id))
	_defs_cache[id] = def2
	return def2


static func save_def(def, overwrite: bool = true) -> Dictionary:
	_ensure_dirs()
	var id: String = str(def.data.get("id", "")).strip_edges()
	if id == "":
		return {"ok": false, "error": "Пустой id."}
	var path: String = "%s/%s.json" % [USER_DIR, id]
	if FileAccess.file_exists(path) and not overwrite:
		return {"ok": false, "error": "Существо уже существует.", "needs_choice": true}
	var validation: Dictionary = def.validate()
	if not (validation.get("errors", []) as Array).is_empty():
		return {"ok": false, "errors": validation.get("errors", []), "warnings": validation.get("warnings", [])}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Не удалось записать файл."}
	file.store_string(JSON.stringify(def.to_dict(), "\t") + "\n")
	file.close()
	_defs_cache[id] = def
	emit_changed()
	return {"ok": true, "path": path, "warnings": validation.get("warnings", [])}


static func delete_def(id: String) -> Dictionary:
	if id in _CreatureDef.BUILTIN_IDS:
		return {"ok": false, "error": "Встроенное существо нельзя удалить."}
	var path: String = "%s/%s.json" % [USER_DIR, id]
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "Файл не найден."}
	var dir: DirAccess = DirAccess.open(USER_DIR)
	if dir == null:
		return {"ok": false, "error": "Не удалось открыть папку."}
	var err: int = dir.remove(id + ".json")
	if err != OK:
		return {"ok": false, "error": "Не удалось удалить (код %d)." % err}
	_defs_cache.erase(id)
	emit_changed()
	return {"ok": true}


static func emit_changed() -> void:
	# Статический метод не имеет экземпляра; сигнал вызывается через новый объект.
	var lib: CreatureLibrary = CreatureLibrary.new()
	lib.changed.emit()


static func migrate_enemy_presets() -> void:
	# Переносит пресеты врагов в библиотеку один раз.
	if FileAccess.file_exists(MIGRATION_FLAG):
		return
	_ensure_dirs()
	# Ленивая загрузка EnemyPresets.
	var presets: Array = []
	if ClassDB.class_exists("EnemyPresets"):
		pass
	# Вызов через глобальный класс.
	var ep = load("res://core/enemy_presets.gd")
	if ep == null:
		_write_migration_flag()
		return
	var list: Array = ep.list_presets()
	for item in list:
		if not (item is Dictionary):
			continue
		var id_raw: String = str((item as Dictionary).get("id", ""))
		if id_raw == "" or id_raw == "patrol_default":
			continue
		var slug: String = id_raw
		if exists(slug):
			continue
		var preset: Dictionary = ep.load_preset(id_raw)
		var def = _CreatureDef.from_dict(_CreatureDef.default_data())
		def.data["id"] = slug
		def.data["name"] = str(preset.get("display_name", slug))
		var stats: Dictionary = def.data["stats"]
		stats["speed"] = float(ep.get_nested(preset, "physics.move_speed", 70.0))
		stats["hp"] = int(ep.get_nested(preset, "combat.max_hp", 3))
		stats["contact_damage"] = int(ep.get_nested(preset, "combat.damage", 1))
		stats["armor"] = int(ep.get_nested(preset, "combat.armor", 0))
		def.data["stats"] = stats
		var movement: Dictionary = def.data["movement"]
		movement["type"] = "walker"
		movement["patrol_cells"] = 4
		def.data["movement"] = movement
		save_def(def, true)
	_write_migration_flag()


static func _write_migration_flag() -> void:
	var file: FileAccess = FileAccess.open(MIGRATION_FLAG, FileAccess.WRITE)
	if file != null:
		file.store_string("1")
		file.close()