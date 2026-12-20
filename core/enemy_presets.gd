class_name EnemyPresets
extends RefCounted
## Пресеты врагов: встроенный «patrol_default» + пользовательские JSON
## в user://enemy_presets/<slug>.json. Схема едина для загрузки, инспектора,
## сохранения комнат и рантайма. В комнате у врага хранится только preset_id
## и точечные оверрайды экземпляра.

const PRESET_DIR: String = "user://enemy_presets"
const BUILTIN_ID: String = "patrol_default"
const SCHEMA_VERSION: int = 1

## Поля схемы (кроме верхнего уровня). Путь поля = "<section>.<key>".
const FIELDS: Array = [
	# visual
	{"section": "visual", "key": "scale_multiplier", "label": "Масштаб", "type": "float", "min": 0.25, "max": 4.0, "step": 0.05, "default": 1.0},
	{"section": "visual", "key": "palette_override", "label": "Палитра (hex)", "type": "string", "default": ""},
	{"section": "visual", "key": "flash_color", "label": "Цвет вспышки", "type": "string", "default": "#ffffff"},
	{"section": "visual", "key": "hitstop_scale", "label": "Hitstop", "type": "float", "min": 0.0, "max": 3.0, "step": 0.05, "default": 1.0},
	{"section": "visual", "key": "telegraph_vfx", "label": "VFX телеграфа", "type": "string", "default": ""},
	# physics
	{"section": "physics", "key": "move_speed", "label": "Скорость движения", "type": "float", "min": 0.0, "max": 600.0, "step": 5.0, "default": 70.0},
	{"section": "physics", "key": "accel", "label": "Ускорение", "type": "float", "min": 0.0, "max": 4000.0, "step": 10.0, "default": 600.0},
	{"section": "physics", "key": "gravity_scale", "label": "Гравитация", "type": "float", "min": 0.0, "max": 4.0, "step": 0.05, "default": 1.0},
	{"section": "physics", "key": "hitbox_radius", "label": "Радиус хитбокса", "type": "float", "min": 1.0, "max": 128.0, "step": 1.0, "default": 16.0},
	{"section": "physics", "key": "hurtbox_size", "label": "Хёртбокс [w, h]", "type": "array", "default": [30.0, 34.0]},
	{"section": "physics", "key": "mass", "label": "Масса", "type": "float", "min": 0.1, "max": 100.0, "step": 0.1, "default": 1.0},
	{"section": "physics", "key": "knockback_resistance", "label": "Сопротивление отбрасыванию", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
	{"section": "physics", "key": "facing_mode", "label": "Поворот", "type": "enum", "options": ["target_or_move", "move", "fixed"], "labels": ["К цели или движению", "По движению", "Фиксированный"], "default": "move"},
	# combat
	{"section": "combat", "key": "max_hp", "label": "Макс. HP", "type": "int", "min": 1, "max": 999, "step": 1, "default": 3},
	{"section": "combat", "key": "armor", "label": "Броня", "type": "int", "min": 0, "max": 99, "step": 1, "default": 0},
	{"section": "combat", "key": "poise", "label": "Стойкость", "type": "int", "min": 0, "max": 99, "step": 1, "default": 0},
	{"section": "combat", "key": "damage", "label": "Урон", "type": "int", "min": 0, "max": 99, "step": 1, "default": 1},
	{"section": "combat", "key": "crit_chance", "label": "Шанс крита", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
	{"section": "combat", "key": "aggro_range", "label": "Дистанция агрессии", "type": "float", "min": 0.0, "max": 2000.0, "step": 10.0, "default": 240.0},
	{"section": "combat", "key": "leash_range", "label": "Дистанция возврата", "type": "float", "min": 0.0, "max": 4000.0, "step": 10.0, "default": 480.0},
	{"section": "combat", "key": "attack_range", "label": "Дистанция атаки", "type": "float", "min": 0.0, "max": 1000.0, "step": 4.0, "default": 28.0},
	{"section": "combat", "key": "attack_cooldown", "label": "Кулдаун атаки", "type": "float", "min": 0.0, "max": 30.0, "step": 0.05, "default": 1.0},
	{"section": "combat", "key": "windup_time", "label": "Замах", "type": "float", "min": 0.0, "max": 10.0, "step": 0.02, "default": 0.2},
	{"section": "combat", "key": "recovery_time", "label": "Восстановление", "type": "float", "min": 0.0, "max": 10.0, "step": 0.02, "default": 0.3},
	{"section": "combat", "key": "attack_pattern", "label": "Паттерн атаки", "type": "string", "default": "contact"},
	{"section": "combat", "key": "can_parry", "label": "Может парировать", "type": "bool", "default": false},
	{"section": "combat", "key": "parry_window", "label": "Окно парирования", "type": "float", "min": 0.0, "max": 5.0, "step": 0.02, "default": 0.0},
	# ai
	{"section": "ai", "key": "archetype", "label": "Архетип", "type": "string", "default": "patrol"},
	{"section": "ai", "key": "nav_caps.can_jump", "label": "Может прыгать", "type": "bool", "default": false},
	{"section": "ai", "key": "nav_caps.can_drop", "label": "Может падать вниз", "type": "bool", "default": false},
	{"section": "ai", "key": "nav_caps.one_way_pass", "label": "Проходит односторонние", "type": "bool", "default": false},
	{"section": "ai", "key": "nav_caps.can_fly", "label": "Может летать", "type": "bool", "default": false},
	{"section": "ai", "key": "flags", "label": "Флаги (JSON)", "type": "array", "default": []},
	# resistances
	{"section": "resistances", "key": "fire", "label": "Огонь", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
	{"section": "resistances", "key": "ice", "label": "Лёд", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
	{"section": "resistances", "key": "poison", "label": "Яд", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
	{"section": "resistances", "key": "lightning", "label": "Молния", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
	{"section": "resistances", "key": "stun", "label": "Оглушение", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
	{"section": "resistances", "key": "pull", "label": "Притяжение", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
	# env_interactions
	{"section": "env_interactions", "key": "triggers_plates", "label": "Нажимает плиты", "type": "bool", "default": false},
	{"section": "env_interactions", "key": "breaks_fragile_floor", "label": "Ломает хрупкий пол", "type": "bool", "default": false},
	{"section": "env_interactions", "key": "ignites_oil", "label": "Поджигает масло", "type": "bool", "default": false},
	{"section": "env_interactions", "key": "drowns_in_liquid", "label": "Тонет в жидкости", "type": "bool", "default": false},
	{"section": "env_interactions", "key": "on_death_effect", "label": "Эффект смерти", "type": "string", "default": ""},
	# spawn
	{"section": "spawn", "key": "loot_table_id", "label": "Таблица лута", "type": "string", "default": ""},
	{"section": "spawn", "key": "xp_value", "label": "Опыт", "type": "int", "min": 0, "max": 99999, "step": 1, "default": 0},
	{"section": "spawn", "key": "currency_drop_range", "label": "Деньги [min, max]", "type": "array", "default": [0, 0]},
	{"section": "spawn", "key": "spawn_cost", "label": "Стоимость спавна", "type": "int", "min": 0, "max": 9999, "step": 1, "default": 1},
	{"section": "spawn", "key": "min_floor", "label": "Мин. этаж", "type": "int", "min": 0, "max": 999, "step": 1, "default": 1},
	{"section": "spawn", "key": "max_floor", "label": "Макс. этаж", "type": "int", "min": 0, "max": 999, "step": 1, "default": 99},
	{"section": "spawn", "key": "elite_pool", "label": "Пул элиты (JSON)", "type": "array", "default": []},
	# loot
	{"section": "loot", "key": "drop_chance", "label": "Шанс дропа", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
	{"section": "loot", "key": "drop_kind", "label": "Вид дропа", "type": "enum", "options": ["none", "coin", "heart", "gear"], "labels": ["Нет", "Монета", "Сердце", "Экипировка"], "default": "none"},
	{"section": "loot", "key": "gear_pool", "label": "Пул экипировки (JSON)", "type": "array", "default": ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring", "artifact"]},
	{"section": "loot", "key": "weapon_pool", "label": "Пул оружия (JSON, устар.)", "type": "array", "default": ["sword", "spear", "bow"]},
]

const SECTION_TITLES: Dictionary = {
	"visual": "Визуал",
	"physics": "Физика",
	"combat": "Бой",
	"ai": "ИИ",
	"resistances": "Сопротивления",
	"env_interactions": "Взаимодействие со средой",
	"spawn": "Спавн",
	"loot": "Лут",
}

const INSTANCE_KEYS: Array = [
	"preset_id", "facing", "wave_index", "spawn_delay", "patrol_points", "override_stats", "drop_override",
]

static var _field_index: Dictionary = {}
static var _fields_ready: bool = false


static func _ensure_fields() -> void:
	if _fields_ready:
		return
	_fields_ready = true
	for field in FIELDS:
		var def: Dictionary = field
		var path: String = "%s.%s" % [str(def.section), str(def.key)]
		_field_index[path] = def


static func field_def(path: String) -> Dictionary:
	_ensure_fields()
	return _field_index.get(path, {})


static func field_paths() -> Array:
	_ensure_fields()
	var result: Array = []
	for def in FIELDS:
		result.append("%s.%s" % [str(def.section), str(def.key)])
	return result


static func fields_for_section(section: String) -> Array:
	var result: Array = []
	for def in FIELDS:
		if str(def.section) == section:
			result.append(def)
	return result


static func builtin_preset() -> Dictionary:
	var preset: Dictionary = {
		"version": SCHEMA_VERSION,
		"id": BUILTIN_ID,
		"display_name": "Патрульный",
		"base_type": "walker",
		"is_builtin": true,
		"sprite_path": "",
		"generation": {"mode": "", "prompt_word": "", "seed": 0, "kit_version": ""},
	}
	for def in FIELDS:
		var section: String = str(def.section)
		if not preset.has(section):
			preset[section] = {}
		set_nested(preset[section], str(def.key), _copy_default(def.default))
	return preset


static func _copy_default(value: Variant) -> Variant:
	if value is Array or value is Dictionary:
		return value.duplicate(true)
	return value


static func set_nested(target: Dictionary, key: String, value: Variant) -> void:
	if key.contains("."):
		var parts: PackedStringArray = key.split(".", true, 1)
		var child: Variant = target.get(parts[0], null)
		if not (child is Dictionary):
			child = {}
			target[parts[0]] = child
		set_nested(child, parts[1], value)
	else:
		target[key] = value


static func get_nested(source: Dictionary, key: String, fallback: Variant = null) -> Variant:
	if key.contains("."):
		var parts: PackedStringArray = key.split(".", true, 1)
		var child: Variant = source.get(parts[0], null)
		if not (child is Dictionary):
			return fallback
		return get_nested(child, parts[1], fallback)
	return source.get(key, fallback)


static func normalize(raw: Variant, forced_id: String = "") -> Dictionary:
	## Приводит словарь пресета к полной схеме с дефолтами и нужными типами.
	var preset: Dictionary = builtin_preset()
	var source: Dictionary = raw if raw is Dictionary else {}
	preset["version"] = int(_as_float(source.get("version", SCHEMA_VERSION), float(SCHEMA_VERSION)))
	preset["id"] = forced_id if forced_id != "" else str(source.get("id", BUILTIN_ID))
	preset["display_name"] = str(source.get("display_name", "Патрульный"))
	preset["base_type"] = str(source.get("base_type", "walker"))
	preset["is_builtin"] = bool(source.get("is_builtin", preset.id == BUILTIN_ID)) or preset.id == BUILTIN_ID
	preset["sprite_path"] = str(source.get("sprite_path", ""))
	var raw_generation: Variant = source.get("generation", {})
	var gen_source: Dictionary = raw_generation if raw_generation is Dictionary else {}
	preset["generation"] = {
		"mode": str(gen_source.get("mode", "")),
		"prompt_word": str(gen_source.get("prompt_word", "")),
		"seed": int(_as_float(gen_source.get("seed", 0.0), 0.0)),
		"kit_version": str(gen_source.get("kit_version", "")),
	}
	for def in FIELDS:
		var section: String = str(def.section)
		var key: String = str(def.key)
		var raw_section: Variant = source.get(section, null)
		var raw_value: Variant = null
		if raw_section is Dictionary:
			raw_value = get_nested(raw_section, key, null)
		elif source.has(key):
			raw_value = source.get(key)
		var clean: Variant = coerce_field("%s.%s" % [section, key], raw_value)
		set_nested(preset[section], key, clean)
	return preset


static func coerce_field(path: String, raw: Variant) -> Variant:
	## Приводит одно поле схемы к типу и пределам. Неизвестный путь — null.
	_ensure_fields()
	if not _field_index.has(path):
		return null
	var def: Dictionary = _field_index[path]
	var type_name: String = str(def.get("type", "string"))
	var fallback: Variant = _copy_default(def.get("default"))
	if raw == null:
		return fallback
	match type_name:
		"int", "float":
			var number: float = fallback if fallback != null else 0.0
			if raw is int or raw is float:
				number = float(raw)
			elif raw is String and (raw as String).is_valid_float():
				number = float(raw)
			var min_v: float = float(def.get("min", number))
			var max_v: float = float(def.get("max", number))
			number = clampf(number, minf(min_v, max_v), maxf(min_v, max_v))
			if type_name == "int":
				return int(round(number))
			return number
		"bool":
			if raw is bool:
				return raw
			if raw is int or raw is float:
				return float(raw) != 0.0
			if raw is String:
				return (raw as String).to_lower() in ["true", "1", "yes", "да"]
			return fallback
		"enum":
			var options: Array = def.get("options", [])
			var raw_text: String = str(raw)
			# Совместимость старых пресетов: "weapon" теперь "gear".
			if path == "loot.drop_kind" and raw_text == "weapon":
				raw_text = "gear"
			for option in options:
				if str(option) == raw_text:
					return str(option)
			return fallback
		"array":
			if raw is Array:
				return _sanitize_array(path, raw)
			if raw is String:
				var parsed: Variant = JSON.parse_string(raw)
				if parsed is Array:
					return _sanitize_array(path, parsed)
			return fallback
		"dict":
			if raw is Dictionary:
				return _sanitize_dict(raw)
			if raw is String:
				var parsed: Variant = JSON.parse_string(raw)
				if parsed is Dictionary:
					return _sanitize_dict(parsed)
			return fallback
		"string":
			if raw is String or raw is StringName:
				return str(raw)
			return str(raw)
	return fallback


static func _sanitize_array(path: String, raw: Array) -> Array:
	var result: Array = []
	if path == "physics.hurtbox_size":
		var values: Array = raw.duplicate()
		values.resize(2)
		return [float(_as_float(values[0], 30.0)), float(_as_float(values[1], 34.0))]
	if path == "spawn.currency_drop_range":
		var values: Array = raw.duplicate()
		values.resize(2)
		var low: int = int(round(_as_float(values[0], 0.0)))
		var high: int = int(round(_as_float(values[1], 0.0)))
		if high < low:
			var tmp: int = low
			low = high
			high = tmp
		return [low, high]
	if path == "loot.gear_pool":
		return GearDefs.normalize_pool(raw)
	for item in raw:
		if item is String or item is StringName:
			result.append(str(item))
		elif item is int or item is float:
			result.append(item)
		elif item is Array:
			result.append(_sanitize_array("", item))
		elif item is Dictionary:
			result.append(_sanitize_dict(item))
	return result


static func _sanitize_dict(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in raw.keys():
		var value: Variant = raw[key]
		var text_key: String = str(key)
		if value is Dictionary:
			result[text_key] = _sanitize_dict(value)
		elif value is Array:
			result[text_key] = _sanitize_array("", value)
		elif value is bool or value is int or value is float or value is String or value is StringName:
			result[text_key] = value
		elif value == null:
			result[text_key] = null
	return result


static func _as_float(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and (value as String).is_valid_float():
		return float(value)
	return fallback


# ---------------------------------------------------------------------------
# Файлы пресетов
# ---------------------------------------------------------------------------

static func preset_path(slug: String) -> String:
	return "%s/%s.json" % [PRESET_DIR, slug]


static func slugify(name: String) -> String:
	var lower: String = name.strip_edges().to_lower()
	var translit: Dictionary = {
		"а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "e",
		"ж": "zh", "з": "z", "и": "i", "й": "y", "к": "k", "л": "l", "м": "m",
		"н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u",
		"ф": "f", "х": "h", "ц": "c", "ч": "ch", "ш": "sh", "щ": "sch", "ъ": "",
		"ы": "y", "ь": "", "э": "e", "ю": "yu", "я": "ya",
	}
	var out: String = ""
	for index in range(lower.length()):
		var ch: String = lower.substr(index, 1)
		if translit.has(ch):
			out += str(translit[ch])
		elif (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		else:
			out += "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	out = out.strip_edges().trim_prefix("_").trim_suffix("_")
	if out == "":
		out = "enemy"
	return out


static func unique_slug(base: String) -> String:
	var clean: String = slugify(base)
	if clean == BUILTIN_ID:
		clean = "enemy"
	var candidate: String = clean
	var suffix: int = 2
	while candidate == BUILTIN_ID or FileAccess.file_exists(preset_path(candidate)):
		candidate = "%s_%d" % [clean, suffix]
		suffix += 1
		if suffix > 9999:
			break
	return candidate


static func exists(slug: String) -> bool:
	if slug == "" or slug == BUILTIN_ID:
		return slug == BUILTIN_ID
	return FileAccess.file_exists(preset_path(slug))


static func load_preset(id: String) -> Dictionary:
	## Загружает пресет по id. Встроенный — всегда доступен; неизвестный
	## или битый пользовательский файл безопасно заменяется встроенным.
	if id == "" or id == BUILTIN_ID:
		return builtin_preset()
	var path: String = preset_path(id)
	if not FileAccess.file_exists(path):
		return builtin_preset()
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return builtin_preset()
	var text: String = file.get_as_text()
	file.close()
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		return builtin_preset()
	var preset: Dictionary = normalize(parser.data, id)
	preset["is_builtin"] = false
	return preset


static func list_presets() -> Array:
	## Встроенный пресет первым, затем пользовательские (по имени файла).
	_ensure_fields()
	var result: Array = []
	var builtin: Dictionary = builtin_preset()
	result.append({"id": builtin.id, "display_name": builtin.display_name, "is_builtin": true, "sprite_path": builtin.sprite_path})
	var dir: DirAccess = DirAccess.open(PRESET_DIR)
	if dir == null:
		return result
	var files: Array = []
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			files.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	files.sort()
	for raw_name in files:
		var id: String = str(raw_name).get_basename()
		if id == BUILTIN_ID:
			continue
		var path: String = preset_path(id)
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var text: String = file.get_as_text()
		file.close()
		var parser: JSON = JSON.new()
		if parser.parse(text) != OK or not (parser.data is Dictionary):
			continue
		var preset: Dictionary = normalize(parser.data, id)
		preset["is_builtin"] = false
		result.append({"id": id, "display_name": str(preset.display_name), "is_builtin": false, "sprite_path": str(preset.sprite_path)})
	return result


static func save_preset(raw_preset: Dictionary, slug: String, overwrite: bool = false) -> Dictionary:
	## Записывает пресет в user://enemy_presets/<slug>.json.
	## Возвращает {"ok", "id", "path", "error", "needs_choice"}.
	_ensure_fields()
	var clean_slug: String = slugify(slug)
	if clean_slug == BUILTIN_ID:
		return {"ok": false, "id": "", "path": "", "error": "Встроенный пресет нельзя перезаписать.", "needs_choice": false}
	var path: String = preset_path(clean_slug)
	if FileAccess.file_exists(path) and not overwrite:
		return {"ok": false, "id": clean_slug, "path": path, "error": "Пресет с таким именем уже есть.", "needs_choice": true}
	DirAccess.make_dir_recursive_absolute(PRESET_DIR)
	var preset: Dictionary = normalize(raw_preset, clean_slug)
	preset["version"] = SCHEMA_VERSION
	preset["id"] = clean_slug
	preset["is_builtin"] = false
	if str(preset.display_name).strip_edges() == "":
		preset["display_name"] = clean_slug
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "id": clean_slug, "path": path, "error": "Не удалось записать файл пресета.", "needs_choice": false}
	file.store_string(JSON.stringify(preset, "\t") + "\n")
	file.close()
	return {"ok": true, "id": clean_slug, "path": path, "error": "", "needs_choice": false}


static func save_as_copy(raw_preset: Dictionary, desired_name: String) -> Dictionary:
	var base_slug: String = slugify(desired_name)
	var slug: String = unique_slug(base_slug)
	var copy: Dictionary = raw_preset.duplicate(true)
	var name_text: String = desired_name.strip_edges()
	if name_text == "":
		name_text = str(copy.get("display_name", slug))
	copy["display_name"] = name_text
	return save_preset(copy, slug, true)


static func delete_preset(id: String) -> Dictionary:
	if id == "" or id == BUILTIN_ID:
		return {"ok": false, "error": "Встроенный пресет удалить нельзя."}
	var path: String = preset_path(id)
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "Файл пресета не найден."}
	var dir: DirAccess = DirAccess.open(PRESET_DIR)
	if dir == null:
		return {"ok": false, "error": "Не удалось открыть папку пресетов."}
	var error: int = dir.remove(id + ".json")
	if error != OK:
		return {"ok": false, "error": "Не удалось удалить пресет (код %d)." % error}
	return {"ok": true, "error": ""}


# ---------------------------------------------------------------------------
# Эффективные свойства экземпляра
# ---------------------------------------------------------------------------

static func resolve_entry(entry: Dictionary, working_preset: Dictionary = {}) -> Dictionary:
	## Пресет + оверрайды экземпляра. Возвращает полный словарь схемы.
	var props: Dictionary = entry.get("props", {})
	var id: String = str(props.get("preset_id", BUILTIN_ID))
	var preset: Dictionary = {}
	if not working_preset.is_empty() and str(working_preset.get("id", "")) == id:
		preset = normalize(working_preset, id)
	else:
		preset = load_preset(id)
	var overrides: Variant = props.get("override_stats", {})
	if overrides is Dictionary:
		for raw_key in (overrides as Dictionary).keys():
			var key: String = str(raw_key)
			var value: Variant = (overrides as Dictionary)[raw_key]
			if key == "sprite_path":
				preset["sprite_path"] = str(value)
				continue
			var clean: Variant = coerce_field(key, value)
			if clean == null:
				continue
			var parts: PackedStringArray = key.split(".", true, 1)
			if parts.size() == 2 and preset.has(parts[0]) and preset[parts[0]] is Dictionary:
				var section: Dictionary = preset[parts[0]]
				set_nested(section, parts[1], clean)
				preset[parts[0]] = section
	preset["instance"] = {
		"facing": str(props.get("facing", "left")),
		"wave_index": int(props.get("wave_index", 0)),
		"spawn_delay": float(props.get("spawn_delay", 0.0)),
		"patrol_points": props.get("patrol_points", []),
		"drop_override": str(props.get("drop_override", "")),
	}
	return preset
