class_name FloorThemes
extends RefCounted
## Пользовательские темы пола: спрайт пола и спрайт кромки.
## Сохраняются в user://floor_themes/<id>.json, картинки копируются в
## user://floor_themes/<id>/floor.png и edge.png. Встроенные темы
## (earth, dungeon, castle) рисуются процедурно и сюда не пишутся.
##
## Размеры спрайтов (пример):
##   спрайт пола   — 48×48 px (квадрат, растягивается на клетку пола);
##   спрайт кромки — 48×16 px (верхняя кромка клетки).

const THEME_DIR: String = "user://floor_themes"
const FLOOR_SIZE: Vector2i = Vector2i(48, 48)
const EDGE_SIZE: Vector2i = Vector2i(48, 16)
const HINT_TEXT: String = "Спрайты любого размера подгоняются: пол — 48×48 px, кромка — 48×16 px. PNG, WebP или JPG. Файлы копируются в тему пола."


static func theme_path(id: String) -> String:
	return "%s/%s.json" % [THEME_DIR, id]


static func is_builtin(id: String) -> bool:
	return FloorLayer.is_valid_theme(id)


static func basic_colors(id: String) -> Dictionary:
	return FloorLayer.theme_colors(id)


static func builtin_look(id: String) -> Dictionary:
	return {
		"id": id,
		"title": str(FloorLayer.THEME_TITLES.get(id, id)),
		"base_theme": id,
		"floor_sprite": "",
		"edge_sprite": "",
		"is_builtin": true,
	}


static func _normalize_user(raw: Variant, fallback_id: String) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var data: Dictionary = raw
	var id: String = str(data.get("id", fallback_id)).strip_edges()
	if id == "":
		id = fallback_id
	if id == "" or is_builtin(id):
		return {}
	var base_theme: String = str(data.get("base_theme", "earth"))
	if not FloorLayer.is_valid_theme(base_theme):
		base_theme = "earth"
	var title: String = str(data.get("title", id)).strip_edges()
	if title == "":
		title = id
	return {
		"id": id,
		"title": title,
		"base_theme": base_theme,
		"floor_sprite": str(data.get("floor_sprite", "")),
		"edge_sprite": str(data.get("edge_sprite", "")),
		"is_builtin": false,
	}


static func load_user(id: String) -> Dictionary:
	if id == "" or is_builtin(id):
		return {}
	var path: String = theme_path(id)
	if not FileAccess.file_exists(path):
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	return _normalize_user(parsed, id)


static func list_user() -> Array:
	var result: Array = []
	var dir: DirAccess = DirAccess.open(THEME_DIR)
	if dir == null:
		return result
	var files: PackedStringArray = dir.get_files()
	var ids: Array = []
	for file_name in files:
		if file_name.to_lower().ends_with(".json"):
			ids.append(file_name.get_basename())
	ids.sort()
	for raw_id in ids:
		var entry: Dictionary = load_user(str(raw_id))
		if not entry.is_empty():
			result.append(entry)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("title", "")).to_lower() < str(b.get("title", "")).to_lower())
	return result


static func list_all() -> Array:
	var result: Array = []
	for theme_id in FloorLayer.THEME_ORDER:
		result.append(builtin_look(str(theme_id)))
	result.append_array(list_user())
	return result


static func exists(id: String) -> bool:
	if id == "":
		return false
	if is_builtin(id):
		return true
	return not load_user(id).is_empty()


static func look_title(id: String) -> String:
	if id == "":
		return "Как у темы"
	if is_builtin(id):
		return str(FloorLayer.THEME_TITLES.get(id, id))
	var user: Dictionary = load_user(id)
	if user.is_empty():
		return id
	return str(user.get("title", id))


static func resolve_look(floor_id: String, theme_id: String) -> Dictionary:
	## Итоговый вид пола: выбранный пол отдельно от темы, иначе сама тема.
	var theme_clean: String = theme_id if FloorLayer.is_valid_theme(theme_id) else "earth"
	if floor_id == "":
		return builtin_look(theme_clean)
	if is_builtin(floor_id):
		return builtin_look(floor_id)
	var user: Dictionary = load_user(floor_id)
	if not user.is_empty():
		return user
	return builtin_look(theme_clean)


static func look_colors(look: Dictionary) -> Dictionary:
	var base_theme: String = str(look.get("base_theme", "earth"))
	if not FloorLayer.is_valid_theme(base_theme):
		base_theme = "earth"
	var colors: Dictionary = FloorLayer.theme_colors(base_theme)
	colors["base_theme"] = base_theme
	return colors


static func _decode_image(path: String) -> Dictionary:
	var clean: String = path.strip_edges()
	if clean == "":
		return {"ok": false, "error": "Файл не выбран."}
	if not FileAccess.file_exists(clean):
		return {"ok": false, "error": "Файл не найден: %s" % clean}
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(clean)
	if bytes.is_empty():
		return {"ok": false, "error": "Файл пустой: %s" % clean}
	var image: Image = Image.new()
	var error: int = ERR_UNAVAILABLE
	var ext: String = clean.get_extension().to_lower()
	match ext:
		"png":
			error = image.load_png_from_buffer(bytes)
		"webp":
			error = image.load_webp_from_buffer(bytes)
		"jpg", "jpeg":
			error = image.load_jpg_from_buffer(bytes)
		_:
			error = image.load_png_from_buffer(bytes)
			if error != OK:
				error = image.load_jpg_from_buffer(bytes)
			if error != OK:
				error = image.load_webp_from_buffer(bytes)
	if error != OK or image.is_empty():
		return {"ok": false, "error": "Не удалось прочитать изображение: %s" % clean}
	return {"ok": true, "error": "", "image": image}


static func _expected_for(kind: String) -> Dictionary:
	if kind == "edge":
		return {"size": EDGE_SIZE, "label": "Спрайт кромки"}
	return {"size": FLOOR_SIZE, "label": "Спрайт пола"}


static func validate_sprite(path: String, kind: String) -> Dictionary:
	## Читает картинку и подгоняет её до размера спрайта. kind: "floor" или "edge".
	var expected: Dictionary = _expected_for(kind)
	var expected_size: Vector2i = expected.size
	var decoded: Dictionary = _decode_image(path)
	if not bool(decoded.get("ok", false)):
		return {"ok": false, "error": str(decoded.get("error", "Не удалось прочитать изображение.")), "image": null, "resized": false, "original_size": Vector2i.ZERO}
	var image: Image = decoded.image
	var actual: Vector2i = Vector2i(image.get_width(), image.get_height())
	var resized: bool = actual != expected_size
	if resized:
		image.resize(expected_size.x, expected_size.y, Image.INTERPOLATE_LANCZOS)
	return {"ok": true, "error": "", "image": image, "resized": resized, "original_size": actual}


static func _unique_id(title: String) -> String:
	var base: String = EnemyPresets.slugify(title)
	if base == "" or base == "enemy":
		base = "floor_theme"
	# Встроенные темы не перезаписываем: к имени добавляется префикс custom_.
	if is_builtin(base):
		base = "custom_%s" % base
	return base


static func save_theme(title: String, base_theme: String, floor_source: String, edge_source: String) -> Dictionary:
	## Сохраняет спрайт пола и кромку в тему user://floor_themes/<id>/.
	## Возвращает {"ok", "id", "look", "error"}.
	var clean_title: String = title.strip_edges()
	if clean_title == "":
		return {"ok": false, "id": "", "look": {}, "error": "Введите название темы пола."}
	var floor_src: String = floor_source.strip_edges()
	var edge_src: String = edge_source.strip_edges()
	if floor_src == "" and edge_src == "":
		return {"ok": false, "id": "", "look": {}, "error": "Выберите спрайт пола или спрайт кромки."}
	var base_clean: String = base_theme if FloorLayer.is_valid_theme(base_theme) else "earth"
	var floor_image: Image = null
	var edge_image: Image = null
	if floor_src != "":
		var floor_check: Dictionary = validate_sprite(floor_src, "floor")
		if not bool(floor_check.get("ok", false)):
			return {"ok": false, "id": "", "look": {}, "error": str(floor_check.get("error", ""))}
		floor_image = floor_check.image
	if edge_src != "":
		var edge_check: Dictionary = validate_sprite(edge_src, "edge")
		if not bool(edge_check.get("ok", false)):
			return {"ok": false, "id": "", "look": {}, "error": str(edge_check.get("error", ""))}
		edge_image = edge_check.image
	var id: String = _unique_id(clean_title)
	var target_dir: String = "%s/%s" % [THEME_DIR, id]
	var dir_error: int = DirAccess.make_dir_recursive_absolute(target_dir)
	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		return {"ok": false, "id": "", "look": {}, "error": "Не удалось создать папку %s." % target_dir}
	var floor_path: String = ""
	var edge_path: String = ""
	if floor_image != null:
		floor_path = "%s/floor.png" % target_dir
		if floor_image.save_png(floor_path) != OK:
			return {"ok": false, "id": "", "look": {}, "error": "Не удалось сохранить спрайт пола."}
	if edge_image != null:
		edge_path = "%s/edge.png" % target_dir
		if edge_image.save_png(edge_path) != OK:
			return {"ok": false, "id": "", "look": {}, "error": "Не удалось сохранить спрайт кромки."}
	var entry: Dictionary = {
		"id": id,
		"title": clean_title,
		"base_theme": base_clean,
		"floor_sprite": floor_path,
		"edge_sprite": edge_path,
		"version": 1,
	}
	var file: FileAccess = FileAccess.open(theme_path(id), FileAccess.WRITE)
	if file == null:
		return {"ok": false, "id": "", "look": {}, "error": "Не удалось записать тему пола."}
	file.store_string(JSON.stringify(entry, "\t"))
	file.close()
	SpriteLoader.clear_cache()
	return {"ok": true, "id": id, "look": _normalize_user(entry, id), "error": ""}


static func delete_user(id: String) -> Dictionary:
	var clean: String = id.strip_edges()
	if clean == "" or is_builtin(clean):
		return {"ok": false, "error": "Встроенную тему пола удалить нельзя."}
	if load_user(clean).is_empty():
		return {"ok": false, "error": "Тема пола не найдена."}
	var json_path: String = theme_path(clean)
	if FileAccess.file_exists(json_path):
		DirAccess.remove_absolute(json_path)
	var sprite_dir: String = "%s/%s" % [THEME_DIR, clean]
	for file_name in ["floor.png", "edge.png"]:
		var path: String = "%s/%s" % [sprite_dir, file_name]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(sprite_dir)
	SpriteLoader.clear_cache()
	return {"ok": true, "error": ""}
