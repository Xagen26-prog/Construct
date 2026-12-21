class_name CreatureSpriteImport
extends RefCounted
## Чистый разбор набора PNG/WebP в visual.animations.
## Не читает файлы и не пишет на диск: получает имена и размеры листов.

const DEFAULT_FPS: float = 8.0
const LOOP_NAMES: Array = ["idle", "move", "alert", "charge_run"]
const KNOWN_NAMES: Array = ["idle", "move", "alert", "hurt", "death", "attack", "charge_run", "jump", "land"]


static func normalize_name(file_name: String) -> String:
	## idle.png -> idle, "Attack Melee-2.webp" -> attack_melee_2.
	var base: String = file_name.get_file().get_basename().to_lower()
	base = base.replace(" ", "_").replace("-", "_")
	return base


static func default_loop(anim_name: String) -> bool:
	if anim_name in LOOP_NAMES:
		return true
	if anim_name in ["hurt", "death"] or anim_name.begins_with("attack"):
		return false
	return false


static func is_known_name(anim_name: String) -> bool:
	if anim_name in KNOWN_NAMES:
		return true
	return anim_name.begins_with("attack")


static func parse_frame(value: Variant) -> Vector2i:
	## Возвращает (0, 0), если размер кадра не задан или некорректен.
	if value is Vector2i:
		var v: Vector2i = value
		if v.x > 0 and v.y > 0:
			return v
		return Vector2i.ZERO
	if value is Array and (value as Array).size() >= 2:
		var w: int = int((value as Array)[0])
		var h: int = int((value as Array)[1])
		if w > 0 and h > 0:
			return Vector2i(w, h)
	return Vector2i.ZERO


static func _entry_size(entry: Dictionary) -> Vector2i:
	if entry.has("size"):
		var parsed: Vector2i = parse_frame(entry.get("size"))
		if parsed != Vector2i.ZERO:
			return parsed
	return Vector2i(int(entry.get("width", 0)), int(entry.get("height", 0)))


static func _entry_name(entry: Dictionary) -> String:
	for key in ["name", "file_name", "path"]:
		if entry.has(key):
			return str(entry.get(key, ""))
	return ""


static func _frames_word(count: int) -> String:
	var mod100: int = count % 100
	var mod10: int = count % 10
	if mod100 >= 11 and mod100 <= 14:
		return "кадров"
	if mod10 == 1:
		return "кадр"
	if mod10 >= 2 and mod10 <= 4:
		return "кадра"
	return "кадров"


static func build_animations(files: Array, frame_size: Variant = null, existing: Dictionary = {}) -> Dictionary:
	## files: массив словарей {"name": "idle.png", "sheet": "sprites/boss/idle.png",
	## "width": 384, "height": 96} (вместо width/height можно "size": Vector2i).
	## frame_size: visual.frame ([w, h] или Vector2i) либо null — тогда кадр квадратный по высоте листа.
	## existing: текущие visual.animations; у совпавших имён сохраняются fps, loop и first.
	## Возвращает {"animations": Dictionary, "summary": String, "warnings": Array, "frame": Vector2i}.
	var animations: Dictionary = {}
	for key in existing.keys():
		if existing[key] is Dictionary:
			animations[str(key)] = (existing[key] as Dictionary).duplicate(true)
	var warnings: Array = []
	var summary_parts: Array = []
	var explicit_frame: Vector2i = parse_frame(frame_size)
	for item in files:
		if not (item is Dictionary):
			warnings.append("Пропущена запись не-объект.")
			continue
		var entry: Dictionary = item
		var file_name: String = _entry_name(entry)
		var anim_name: String = normalize_name(file_name)
		if anim_name == "":
			warnings.append("Пропущено имя файла без имени: %s" % file_name)
			continue
		var size: Vector2i = _entry_size(entry)
		if size.x <= 0 or size.y <= 0:
			warnings.append("%s: не удалось определить размер листа." % anim_name)
			continue
		var frame: Vector2i = explicit_frame
		if frame == Vector2i.ZERO:
			frame = Vector2i(size.y, size.y)
		var count: int = int(size.x / frame.x)
		if count < 1:
			warnings.append("%s: ширина %d меньше кадра %d — принят 1 кадр." % [anim_name, size.x, frame.x])
			count = 1
		elif size.x % frame.x != 0:
			warnings.append("%s: ширина %d не делится на %d — взято %d кадров." % [anim_name, size.x, frame.x, count])
		if not is_known_name(anim_name):
			warnings.append("%s: имя не используется существом." % anim_name)
		var anim: Dictionary = {}
		if animations.has(anim_name) and animations[anim_name] is Dictionary:
			anim = (animations[anim_name] as Dictionary).duplicate(true)
		# fps, loop и first у существующей анимации не затираем.
		if not anim.has("fps"):
			anim["fps"] = DEFAULT_FPS
		if not anim.has("loop"):
			anim["loop"] = default_loop(anim_name)
		if not anim.has("first"):
			anim["first"] = 0
		anim["count"] = count
		var sheet: String = str(entry.get("sheet", ""))
		if sheet != "":
			anim["sheet"] = sheet
		animations[anim_name] = anim
		summary_parts.append("%s: %d %s" % [anim_name, count, _frames_word(count)])
	var summary: String = ", ".join(summary_parts)
	return {"animations": animations, "summary": summary, "warnings": warnings, "frame": explicit_frame}
