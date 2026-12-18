class_name GamePackager
extends RefCounted
## Сборка манифеста и тестовый экспорт пакета комнат.
## В белый список попадают только ассеты, реально используемые комнатами:
## сцены и иконки деталей из Registry, атлас плиток и ассеты эффектов FxRegistry.
## Черновики, тестовые файлы и исходники с суффиксом _source отсекаются.

const MANIFEST_VERSION: int = 1
const COMPANION_SUFFIXES: Array = [".import", ".uid"]
const DENY_PARTS: Array = ["tests_tmp/", "/test_", "_test.", "draft", "черновик", "_source.", "/tmp/"]


static func _is_denied(path: String) -> bool:
	var lower: String = path.to_lower()
	for part in DENY_PARTS:
		if lower.find(str(part)) != -1:
			return true
	return false


static func _add_asset(paths: Dictionary, raw_path: String) -> void:
	## Добавляет файл и его .import/.uid, если они лежат рядом и не запрещены.
	if raw_path == "" or not raw_path.begins_with("res://"):
		return
	if _is_denied(raw_path) or not FileAccess.file_exists(raw_path):
		return
	paths[raw_path] = true
	for suffix in COMPANION_SUFFIXES:
		var companion: String = raw_path + str(suffix)
		if FileAccess.file_exists(companion) and not _is_denied(companion):
			paths[companion] = true


static func build_manifest(rooms: Array, _options: Dictionary = {}) -> Dictionary:
	## Возвращает {"ok", "assets", "items", "fx", "rooms", "errors", "warnings"}.
	var used_items: Dictionary = {}
	var used_fx: Dictionary = {}
	var used_backgrounds: Dictionary = {}
	var room_infos: Array = []
	for raw_room in rooms:
		if not (raw_room is RoomData):
			continue
		var room: RoomData = raw_room
		room_infos.append({
			"name": room.name, "room_type": room.room_type,
			"width": room.width, "height": room.height,
		})
		for layer_name in GameConfig.LAYERS:
			for row in room.get_ordered_entries(layer_name):
				var item_id: String = str(row.entry.id)
				used_items[item_id] = true
				var material: String = FxRegistry.material_key(item_id)
				for fx_id in FxRegistry.presets_for_material(material):
					used_fx[str(fx_id)] = true
		for fx_cell in room.fx_markers.keys():
			var accent_id: String = str(room.fx_markers[fx_cell])
			if FxRegistry.is_valid_accent(accent_id):
				used_fx[accent_id] = true
		if room.background != "":
			used_backgrounds[room.background] = true
	var errors: Array = []
	var warnings: Array = []
	if room_infos.is_empty():
		errors.append("Нет комнат для экспорта.")
		return {"ok": false, "assets": [], "items": [], "fx": [], "rooms": [], "errors": errors, "warnings": warnings}
	# Игровые эффекты (игрок, сущности) активны в любой комнате.
	for fx_id in FxRegistry.presets_by_layer(FxRegistry.LAYER_GAME):
		used_fx[str(fx_id)] = true

	var assets: Dictionary = {}
	for item_id in used_items.keys():
		_add_asset(assets, Registry.scene_path(str(item_id)))
		_add_asset(assets, Registry.icon_path(str(item_id)))
		if RoomRenderer.ATLAS_CELLS.has(str(item_id)):
			_add_asset(assets, RoomRenderer.TILE_ATLAS_PATH)
	if not used_fx.is_empty():
		for asset_path in FxRegistry.ASSETS:
			_add_asset(assets, str(asset_path))
	for bg_id in used_backgrounds.keys():
		for bg_path in Backgrounds.asset_paths(str(bg_id)):
			_add_asset(assets, str(bg_path))

	var asset_list: Array = assets.keys()
	asset_list.sort()
	var item_list: Array = used_items.keys()
	item_list.sort()
	var fx_list: Array = used_fx.keys()
	fx_list.sort()
	return {
		"ok": true,
		"assets": asset_list,
		"items": item_list,
		"fx": fx_list,
		"rooms": room_infos,
		"errors": errors,
		"warnings": warnings,
	}


static func resolve_output_dir(raw_path: String) -> String:
	var path: String = raw_path.strip_edges()
	if path == "":
		path = "export_pack"
	if path.begins_with("user://") or path.begins_with("res://"):
		return path
	return "user://exports/%s" % path


static func export_pack(rooms: Array, raw_out_path: String = "export_pack", options: Dictionary = {}) -> Dictionary:
	## Копирует только белый список ассетов и комнаты в out_dir, пишет manifest.json.
	var manifest: Dictionary = build_manifest(rooms, options)
	if not bool(manifest.get("ok", false)):
		return {
			"ok": false, "out_dir": "", "manifest": manifest,
			"copied": [], "missing": [], "rooms_written": 0,
			"errors": manifest.get("errors", []), "warnings": manifest.get("warnings", []),
		}
	var out_dir: String = resolve_output_dir(raw_out_path)
	var dir_error: int = DirAccess.make_dir_recursive_absolute(out_dir)
	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		return {
			"ok": false, "out_dir": out_dir, "manifest": manifest,
			"copied": [], "missing": [], "rooms_written": 0,
			"errors": ["Не удалось создать папку экспорта: %s" % out_dir], "warnings": manifest.get("warnings", []),
		}
	var copied: Array = []
	var missing: Array = []
	for raw_asset in manifest.get("assets", []):
		var asset: String = str(raw_asset)
		var relative: String = asset.trim_prefix("res://")
		var dest: String = out_dir.path_join(relative)
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(asset)
		if bytes.is_empty() and not FileAccess.file_exists(asset):
			missing.append(asset)
			continue
		var file: FileAccess = FileAccess.open(dest, FileAccess.WRITE)
		if file == null:
			missing.append(asset)
			continue
		file.store_buffer(bytes)
		file.close()
		copied.append(relative)
	var rooms_dir: String = out_dir.path_join("rooms")
	DirAccess.make_dir_recursive_absolute(rooms_dir)
	var rooms_written: int = 0
	var room_index: int = 0
	for raw_room in rooms:
		if not (raw_room is RoomData):
			continue
		var room: RoomData = raw_room
		var room_file: String = rooms_dir.path_join("%02d_%s.json" % [room_index, room.room_type])
		var f: FileAccess = FileAccess.open(room_file, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(room.to_dict(), "\t") + "\n")
			f.close()
			rooms_written += 1
		room_index += 1
	var manifest_copy: Dictionary = manifest.duplicate(true)
	manifest_copy["version"] = MANIFEST_VERSION
	manifest_copy["options"] = options.duplicate(true)
	var manifest_file: FileAccess = FileAccess.open(out_dir.path_join("manifest.json"), FileAccess.WRITE)
	if manifest_file != null:
		manifest_file.store_string(JSON.stringify(manifest_copy, "\t") + "\n")
		manifest_file.close()
	else:
		missing.append("manifest.json")
		manifest_copy["ok"] = false
	return {
		"ok": missing.is_empty(),
		"out_dir": out_dir,
		"manifest": manifest_copy,
		"copied": copied,
		"missing": missing,
		"rooms_written": rooms_written,
		"errors": manifest.get("errors", []),
		"warnings": manifest.get("warnings", []),
	}
