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


static func save_room(room_or_rooms: Variant, raw_path: String) -> Dictionary:
	## Возвращает {"ok", "errors", "warnings", "path"}.
	if room_or_rooms is Array:
		return save_project(room_or_rooms, raw_path)
	var room: RoomData = room_or_rooms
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
	var project_result: Dictionary = load_project(path)
	var rooms: Array = project_result.get("rooms", [])
	var room: Variant = null
	if not rooms.is_empty():
		room = rooms[0]
	return {
		"ok": bool(project_result.get("ok", false)) and room is RoomData,
		"room": room,
		"errors": project_result.get("errors", []),
		"warnings": project_result.get("warnings", []),
		"source": path,
	}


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


static func save_project(rooms: Array, raw_path: String) -> Dictionary:
	## Сохраняет все комнаты проекта в один JSON-файл.
	## Возвращает {"ok", "errors", "warnings", "path"}.
	var valid_rooms: Array = []
	for raw_room in rooms:
		if raw_room is RoomData:
			valid_rooms.append(raw_room)
	if valid_rooms.is_empty():
		return {"ok": false, "errors": ["Нет комнат для сохранения."], "warnings": [], "path": ""}
	var path: String = resolve_save_path(raw_path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var rooms_out: Array = []
	for room in valid_rooms:
		rooms_out.append((room as RoomData).to_dict())
	var data: Dictionary = {
		"version": 2,
		"type": "project",
		"rooms": rooms_out,
		"current": 0,
	}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {
			"ok": false,
			"errors": ["Не удалось открыть «%s» для записи (код %d)." % [path, FileAccess.get_open_error()]],
			"warnings": [],
			"path": path,
		}
	file.store_string(JSON.stringify(data, "\t") + "\n")
	file.close()
	return {"ok": true, "errors": [], "warnings": [], "path": path}


static func load_project(path: String) -> Dictionary:
	## Загружает проект (все комнаты) или одиночную комнату.
	## Возвращает {"ok", "rooms": Array, "errors", "warnings", "source"}.
	if not FileAccess.file_exists(path):
		return {"ok": false, "rooms": [], "errors": ["Файл не найден: %s" % path], "warnings": [], "source": path}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "rooms": [], "errors": ["Не удалось открыть «%s» (код %d)." % [path, FileAccess.get_open_error()]], "warnings": [], "source": path}
	var text: String = file.get_as_text()
	file.close()
	var parser: JSON = JSON.new()
	var parse_error: int = parser.parse(text)
	if parse_error != OK:
		return {
			"ok": false,
			"rooms": [],
			"errors": ["Ошибка JSON в строке %d: %s" % [parser.get_error_line(), parser.get_error_message()]],
			"warnings": [],
			"source": path,
		}
	var data: Variant = parser.data
	if not (data is Dictionary):
		return {"ok": false, "rooms": [], "errors": ["Корень JSON должен быть объектом."], "warnings": [], "source": path}
	var root: Dictionary = data
	var errors: Array = []
	var warnings: Array = []
	var rooms: Array = []
	if root.has("rooms") and (root.rooms is Array):
		for raw_room in root.rooms:
			var result: Dictionary = RoomData.from_dict(raw_room, path)
			for message in result.get("errors", []):
				errors.append(str(message))
			for message in result.get("warnings", []):
				warnings.append(str(message))
			var room: Variant = result.get("room", null)
			if bool(result.get("ok", false)) and room is RoomData:
				rooms.append(room)
	else:
		var single_result: Dictionary = RoomData.from_dict(root, path)
		for message in single_result.get("errors", []):
			errors.append(str(message))
		for message in single_result.get("warnings", []):
			warnings.append(str(message))
		var single_room: Variant = single_result.get("room", null)
		if bool(single_result.get("ok", false)) and single_room is RoomData:
			rooms.append(single_room)
	if rooms.is_empty():
		if errors.is_empty():
			errors.append("В файле нет корректных комнат.")
		return {"ok": false, "rooms": [], "errors": errors, "warnings": warnings, "source": path}
	return {"ok": true, "rooms": rooms, "errors": errors, "warnings": warnings, "source": path}


static func save_rooms(rooms: Array, raw_path: String) -> Dictionary:
	return save_project(rooms, raw_path)


static func save_all_rooms(rooms: Array, raw_path: String) -> Dictionary:
	return save_project(rooms, raw_path)


static func load_rooms(path: String) -> Dictionary:
	return load_project(path)


static func delete_save(path: String) -> Dictionary:
	return delete_room(path)


static func delete_room(path: String) -> Dictionary:
	## Удаляет файл сохранения (только user:// и backups, не res://).
	if path.begins_with("res://"):
		return {"ok": false, "errors": ["Нельзя удалить встроенный файл."], "warnings": [], "path": path}
	if not FileAccess.file_exists(path):
		return {"ok": false, "errors": ["Файл не найден: %s" % path], "warnings": [], "path": path}
	var base_dir: String = path.get_base_dir()
	var file_name: String = path.get_file()
	var dir: DirAccess = DirAccess.open(base_dir)
	if dir == null:
		return {"ok": false, "errors": ["Не удалось открыть папку."], "warnings": [], "path": path}
	var remove_error: int = dir.remove(file_name)
	if remove_error != OK:
		return {"ok": false, "errors": ["Не удалось удалить файл (код %d)." % remove_error], "warnings": [], "path": path}
	return {"ok": true, "errors": [], "warnings": [], "path": path}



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
	var project_result: Dictionary = load_project(path)
	var entry: Dictionary = {
		"path": path,
		"source": source,
		"ok": bool(project_result.get("ok", false)),
		"name": path.get_file(),
		"room_type": "",
		"type_title": "",
		"width": 0,
		"height": 0,
	}
	if not bool(project_result.get("ok", false)):
		return entry
	var rooms: Array = project_result.get("rooms", [])
	if rooms.size() == 1 and rooms[0] is RoomData:
		var room: RoomData = rooms[0]
		entry["name"] = room.name
		entry["room_type"] = room.room_type
		entry["type_title"] = GameConfig.room_type_title(room.room_type)
		entry["width"] = room.width
		entry["height"] = room.height
	elif rooms.size() > 1:
		entry["name"] = "Проект (%d комнат)" % rooms.size()
		entry["room_type"] = "project"
		entry["type_title"] = "Проект"
		if rooms[0] is RoomData:
			entry["width"] = (rooms[0] as RoomData).width
			entry["height"] = (rooms[0] as RoomData).height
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
