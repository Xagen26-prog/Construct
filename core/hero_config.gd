class_name HeroConfig
extends RefCounted
## Настройки внешности героя: спрайт-лист тела, текстуры оружия, размеры
## коллизии, смещение, сглаживание, цвета запасного героя.
## Файл: user://hero.json (приоритет) -> res://data/hero.json -> встроенные.

const USER_PATH: String = "user://hero.json"
const PROJECT_PATH: String = "res://data/hero.json"

static func defaults() -> Dictionary:
	var attack_styles: Array = _default_attack_styles()
	var weapon_styles: Dictionary = _default_weapon_styles()
	return {
		"body_sheet": "",
		"frame_size": [96, 96],
		"attack_styles": attack_styles,
		"weapon_styles": weapon_styles,
		"animations": [
			{"name": "idle", "first": 0, "count": 1, "fps": 8.0, "loop": true},
			{"name": "run", "first": 1, "count": 4, "fps": 10.0, "loop": true},
			{"name": "jump", "first": 5, "count": 1, "fps": 8.0, "loop": false},
			{"name": "fall", "first": 6, "count": 1, "fps": 8.0, "loop": false},
			{"name": "dash", "first": 7, "count": 2, "fps": 12.0, "loop": false},
			{"name": "hurt", "first": 8, "count": 1, "fps": 8.0, "loop": false},
			{"name": "attack_melee", "first": 9, "count": 3, "fps": 12.0, "loop": false},
			{"name": "attack_ranged", "first": 12, "count": 3, "fps": 12.0, "loop": false},
			{"name": "death", "first": 15, "count": 2, "fps": 8.0, "loop": false},
		],
		"hand_anchor": [12.0, -2.0],
		"weapon_textures": {"sword": "", "spear": "", "bow": "", "arrow": ""},
		"grip": [0.0, 0.0],
		"muzzle": [0.0, 0.0],
		"collision_size": [GameConfig.PLAYER_SIZE.x, GameConfig.PLAYER_SIZE.y],
		"sprite_scale": 1.0,
		"sprite_offset": [0.0, 0.0],
		"smoothing_linear": false,
		"attack_range_scale": true,
		"fallback_colors": {
			"body": "#2dd4bf",
			"body_dark": "#0f766e",
			"skin": "#f4c9a8",
			"accent": "#f59e0b",
		},
	}


static func load_config() -> Dictionary:
	var result: Dictionary = defaults()
	if FileAccess.file_exists(PROJECT_PATH):
		var project_cfg: Dictionary = _read_json(PROJECT_PATH)
		if not project_cfg.is_empty():
			result = _merge(result, project_cfg)
	if FileAccess.file_exists(USER_PATH):
		var user_cfg: Dictionary = _read_json(USER_PATH)
		if not user_cfg.is_empty():
			result = _merge(result, user_cfg)
	var validated: Dictionary = validate(result)
	return validated.get("config", result)


static func validate(config: Variant) -> Dictionary:
	var errors: Array = []
	var warnings: Array = []
	var base: Dictionary = defaults()
	var source: Dictionary = config if config is Dictionary else {}
	var result: Dictionary = _merge(base, source)
	# collision size
	var cs: Variant = result.get("collision_size", base.collision_size)
	var size_vec: Vector2 = Vector2.ZERO
	if cs is Array and cs.size() >= 2:
		size_vec = Vector2(maxf(1.0, float(cs[0])), maxf(1.0, float(cs[1])))
	elif cs is Vector2:
		size_vec = cs
	else:
		errors.append("Неверный размер коллизии.")
		size_vec = GameConfig.PLAYER_SIZE
	result["collision_size"] = [size_vec.x, size_vec.y]
	if size_vec.x > float(GameConfig.CELL_SIZE):
		warnings.append("Герой может не пролезть в проходы")
	if size_vec.y > float(GameConfig.CELL_SIZE * 2):
		warnings.append("Герой может не пролезть в проходы")
	# sprite scale
	result["sprite_scale"] = clampf(float(result.get("sprite_scale", 1.0)), 0.5, 4.0)
	# sheet validation
	var sheet: String = str(result.get("body_sheet", ""))
	if sheet != "" and SpriteLoader.load_texture(sheet) == null:
		errors.append("Файл листа не найден: %s" % sheet)
	# frame size
	var fs: Variant = result.get("frame_size", [96, 96])
	if fs is Array and fs.size() >= 2:
		result["frame_size"] = [maxi(1, int(fs[0])), maxi(1, int(fs[1]))]
	# smoothing
	result["smoothing_linear"] = bool(result.get("smoothing_linear", false))
	# attack styles
	if not (result.get("attack_styles", []) is Array):
		result["attack_styles"] = _default_attack_styles()
	if not (result.get("weapon_styles", {}) is Dictionary):
		result["weapon_styles"] = _default_weapon_styles()
	# ensure weapon_styles covers all weapon types
	var ws: Dictionary = result["weapon_styles"]
	for type_id in WeaponDefs.TYPES:
		if not ws.has(type_id):
			ws[type_id] = str(type_id) + "_slash" if not str(type_id) in ["spear", "bow"] else ("spear_thrust" if str(type_id) == "spear" else "bow_shot")
	# fallback colors
	var colors: Dictionary = result.get("fallback_colors", {})
	var default_colors: Dictionary = base.fallback_colors
	for key in default_colors.keys():
		if not colors.has(key):
			colors[key] = default_colors[key]
	result["fallback_colors"] = colors
	return {"ok": errors.is_empty(), "errors": errors, "warnings": warnings, "config": result}


static func save_user(config: Dictionary) -> Dictionary:
	var validated: Dictionary = validate(config)
	if not bool(validated.get("ok", false)):
		return {"ok": false, "errors": validated.get("errors", []), "path": USER_PATH}
	var file: FileAccess = FileAccess.open(USER_PATH, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "errors": ["Не удалось записать user://hero.json"], "path": USER_PATH}
	file.store_string(JSON.stringify(validated.get("config", config), "\t") + "\n")
	file.close()
	return {"ok": true, "errors": [], "warnings": validated.get("warnings", []), "path": USER_PATH}


static func save_project(config: Dictionary) -> Dictionary:
	var validated: Dictionary = validate(config)
	if not bool(validated.get("ok", false)):
		return {"ok": false, "errors": validated.get("errors", []), "path": PROJECT_PATH}
	DirAccess.make_dir_recursive_absolute("res://data")
	var file: FileAccess = FileAccess.open(PROJECT_PATH, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "errors": ["Не удалось записать res://data/hero.json"], "path": PROJECT_PATH}
	file.store_string(JSON.stringify(validated.get("config", config), "\t") + "\n")
	file.close()
	return {"ok": true, "errors": [], "warnings": validated.get("warnings", []), "path": PROJECT_PATH}


static func export_to(config: Dictionary, path: String) -> Dictionary:
	var target: String = path
	if not target.ends_with(".json"):
		target += "/hero.json"
	var validated: Dictionary = validate(config)
	var file: FileAccess = FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Не удалось экспортировать."}
	file.store_string(JSON.stringify(validated.get("config", config), "\t") + "\n")
	file.close()
	return {"ok": true, "path": target}


static func import_from(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "Файл не найден."}
	var cfg: Dictionary = _read_json(path)
	if cfg.is_empty():
		return {"ok": false, "error": "Неверный JSON."}
	return {"ok": true, "config": load_config() if false else validate(cfg).get("config", cfg)}


static func _default_attack_styles() -> Array:
	var styles: Array = []
	var style_defs: Array = [
		{"id": "sword_slash", "name": "Удар мечом", "body_animation": "attack_sword", "air": ""},
		{"id": "spear_thrust", "name": "Укол копьём", "body_animation": "attack_spear", "air": ""},
		{"id": "bow_shot", "name": "Выстрел из лука", "body_animation": "attack_bow", "air": ""},
	]
	for sd in style_defs:
		var d: Dictionary = sd
		styles.append({
			"id": str(d.id),
			"name": str(d.name),
			"body_animation": str(d.body_animation),
			"body_animation_air": str(d.air),
			"phase_frames": [1, 1, 1],
			"pivot_keys": {
				"windup": [{"t": 0.0, "rot": 0.0, "off": [0.0, 0.0], "scale": 1.0, "ease": "linear"}, {"t": 1.0, "rot": 0.0, "off": [0.0, 0.0], "scale": 1.0, "ease": "linear"}],
				"active": [{"t": 0.0, "rot": 0.0, "off": [0.0, 0.0], "scale": 1.0, "ease": "linear"}, {"t": 1.0, "rot": 0.0, "off": [0.0, 0.0], "scale": 1.0, "ease": "linear"}],
				"recovery": [{"t": 0.0, "rot": 0.0, "off": [0.0, 0.0], "scale": 1.0, "ease": "linear"}, {"t": 1.0, "rot": 0.0, "off": [0.0, 0.0], "scale": 1.0, "ease": "linear"}],
			},
			"effect": {},
		})
	return styles

static func _default_weapon_styles() -> Dictionary:
	var result: Dictionary = {}
	for type_id in WeaponDefs.TYPES:
		var id: String = str(type_id)
		match id:
			"spear":
				result[id] = "spear_thrust"
			"bow":
				result[id] = "bow_shot"
			_:
				result[id] = "sword_slash"
	return result

static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		return {}
	return parser.data


static func _merge(base: Dictionary, override: Dictionary) -> Dictionary:
	var result: Dictionary = base.duplicate(true)
	for key in override.keys():
		var b: Variant = result.get(key, null)
		var o: Variant = override.get(key)
		if b is Dictionary and o is Dictionary:
			result[key] = _merge(b, o)
		else:
			result[key] = o
	return result