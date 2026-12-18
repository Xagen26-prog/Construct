class_name SaveSystem
extends RefCounted
## JSON-сериализация комнат: user:// и res://, список файлов, автосейв.
## Формат: {"version": 1, "meta": {...}, "layers": {...}} (см. RoomData.to_dict).
## Все ошибки возвращаются в отчёте, исключения наружу не выбрасываются.

const ROOM_DIR: String = "user://rooms"
const BACKUP_DIR: String = "user://backups"
const AUTOSAVE_LAST: String = "user://backups/autosave_last.json"
const TEMPLATE_DIR: String = "res://data/rooms"
const MAX_AUTO_BACKUPS: int = 10


static func resolve_save_path(raw_path: String) -> String:
	## Путь с user:// или res:// используется как есть (добавляется .json).
	## Простое имя сохраняется в user://rooms/<имя>.json.
	var path: String = raw_path.strip_edges()
	if path == "":
		path = "room"
	if path.begins_with("user://") or path.begins_with("res://"):
		if not path.ends_with(".json"):
			path += ".json"
		return path
	var file_name: String = path.replace("\\", "/").get_file()
	if file_name == "":
		file_name = "room"
	if not file_name.ends_with(".json"):
		file_name += ".json"
	return "%s/%s" % [ROOM_DIR, file_name]


static func save_room(room: RoomData, raw_path: String) -> Dictionary:
	## Возвращает {"ok", "errors", "warnings", "path"}.
	if room == null:
		return {"ok": false, "errors": ["Нет комнаты для сохранения."], "warnings": [], "path": ""}
	var path: String = resolve_save_path(raw_path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var data: Dictionary = room.to_dict()
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {
			"ok": false,
			"errors": ["Не удалось открыть «%s» для записи (код %d). В экспортированной игре res:// может быть только для чтения." % [path, FileAccess.get_open_error()]],
			"warnings": [],
			"path": path,
		}
	file.store_string(JSON.stringify(data, "\t") + "\n")
	file.close()
	return {"ok": true, "errors": [], "warnings": [], "path": path}


static func load_room(path: String) -> Dictionary:
	## Возвращает {"ok", "room"|null, "errors", "warnings", "source"}.
	if not FileAccess.file_exists(path):
		return {"ok": false, "room": null, "errors": ["Файл не найден: %s" % path], "warnings": [], "source": path}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "room": null, "errors": ["Не удалось открыть «%s» (код %d)." % [path, FileAccess.get_open_error()]], "warnings": [], "source": path}
	var text: String = file.get_as_text()
	file.close()
	var parser: JSON = JSON.new()
	var parse_error: int = parser.parse(text)
	if parse_error != OK:
		return {
			"ok": false,
			"room": null,
			"errors": ["Ошибка JSON в строке %d: %s" % [parser.get_error_line(), parser.get_error_message()]],
			"warnings": [],
			"source": path,
		}
	return RoomData.from_dict(parser.data, path)


static func autosave(room: RoomData) -> Dictionary:
	## Резервная копия перед тестом: user://backups/autosave_last.json
	## и копия с меткой времени. Хранится не больше MAX_AUTO_BACKUPS копий.
	if room == null:
		return {"ok": false, "errors": ["Нет комнаты для автосейва."], "warnings": [], "path": ""}
	DirAccess.make_dir_recursive_absolute(BACKUP_DIR)
	var main_result: Dictionary = save_room(room, AUTOSAVE_LAST)
	if not bool(main_result.get("ok", false)):
		return main_result
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var backup_result: Dictionary = save_room(room, "%s/autosave_%s.json" % [BACKUP_DIR, stamp])
	var warnings: Array = []
	if not bool(backup_result.get("ok", false)):
		for message in backup_result.get("errors", []):
			warnings.append("Резервная копия не создана: %s" % str(message))
	_prune_autosaves()
	return {"ok": true, "errors": [], "warnings": warnings, "path": AUTOSAVE_LAST}


static func list_rooms() -> Array:
	## Список файлов для диалога загрузки:
	## [{"path", "source": "res"|"user"|"backup", "ok", "name", "room_type", "type_title", "width", "height"}, ...]
	var entries: Array = []
	_collect_dir(entries, TEMPLATE_DIR, "res")
	_collect_dir(entries, ROOM_DIR, "user")
	_collect_dir(entries, BACKUP_DIR, "backup")
	return entries


static func _collect_dir(entries: Array, dir_path: String, source: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	var files: Array = []
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			files.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	files.sort()
	for name_value in files:
		var path: String = dir_path.path_join(str(name_value))
		entries.append(_describe_file(path, source))


static func _describe_file(path: String, source: String) -> Dictionary:
	var result: Dictionary = load_room(path)
	var entry: Dictionary = {
		"path": path,
		"source": source,
		"ok": bool(result.get("ok", false)),
		"name": path.get_file(),
		"room_type": "",
		"type_title": "",
		"width": 0,
		"height": 0,
	}
	var room: Variant = result.get("room", null)
	if room != null and room is RoomData:
		entry["name"] = room.name
		entry["room_type"] = room.room_type
		entry["type_title"] = GameConfig.room_type_title(room.room_type)
		entry["width"] = room.width
		entry["height"] = room.height
	return entry


static func _prune_autosaves() -> void:
	var dir: DirAccess = DirAccess.open(BACKUP_DIR)
	if dir == null:
		return
	var files: Array = []
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.begins_with("autosave_") and file_name != "autosave_last.json" and file_name.ends_with(".json"):
			files.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	files.sort()
	files.reverse()
	while files.size() > MAX_AUTO_BACKUPS - 1:
		var oldest: String = str(files.pop_back())
		dir.remove(oldest)
