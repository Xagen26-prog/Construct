class_name BackgroundController
extends RefCounted
## Единый контроллер фона комнаты: нормализация конфига, импорт ассетов с ПК,
## сборка слоёв и отрисовка. Используется и редактором, и рантаймом.
##
## Конфиг комнаты (лёгкий словарь, пишется в meta.background):
## {
##   "base": {"mode": "solid"|"gradient"|"shader"|"image", "color": "#..",
##            "color2": "#..", "path": "res://...", "shader": "gradient_grain",
##            "x": 0.0, "y": 0.0, "w": 1.0, "h": 1.0, "tile_x": false},
##   "parallax": {"enabled": true, "layers": [
##       {"id": "far"|"mid", "path": "res://...", "scroll_x": 0.35,
##        "scroll_y": 0.03, "x": 0.0, "y": 0.0, "w": 1.0, "h": 1.0,
##        "tile_x": false}]},
##   "props": [{"path": "res://...", "x": 0.5, "y": 0.85, "scale": 1.0,
##              "flip": false, "rotation": 0.0, "depth": 0}],
## }
## Все координаты и размеры хранятся в долях комнаты, поэтому при изменении
## её размера фон, параллакс и пропы пересчитываются автоматически.
## База и слои параллакса по умолчанию занимают всю комнату (x=0, y=0,
## w=1, h=1); их можно двигать (x, y) и менять им размер (w, h).
## При tile_x=true картинка базы или слоя бесшовно повторяется по X
## (плитка сохраняет пропорции, высота берётся из h).
## Собранный фон можно сохранить как именованный пресет (JSON).

const CUSTOM_ROOT_RES: String = "res://assets/backgrounds/custom"
const CUSTOM_ROOT_USER: String = "user://custom_backgrounds"
const PRESET_ROOT_RES: String = "res://assets/backgrounds/presets"
const PRESET_ROOT_USER: String = "user://background_presets"
const ASSET_KINDS: Array = ["base", "parallax", "prop", "tileset", "tileset47", "atlas"]
const ASSET_EXTENSIONS: Array = ["png", "webp", "jpg", "jpeg"]
const MAX_TEXTURE_SIZE: int = 2048
const MAX_PROPS: int = 200
const MAX_PARALLAX_LAYERS: int = 4
const PROP_BASE_HEIGHT: float = 0.24
const SHADER_MATERIAL_TAG: String = "bg_shader_material"
const SHADER_KEY: Color = Color(0.5019608, 0.0, 0.5019608, 1.0)
const SHADER_PRESETS: Array = [
	{"id": "gradient_grain", "title": "Градиент с зерном"},
	{"id": "soft_rays", "title": "Мягкие лучи"},
	{"id": "vignette", "title": "Градиент с виньеткой"},
]

const SHADER_CODE: String = """
shader_type canvas_item;

varying vec2 local_pos;

uniform vec4 key_color : source_color = vec4(0.501961, 0.0, 0.501961, 1.0);
uniform vec4 color_top : source_color = vec4(0.1, 0.16, 0.25, 1.0);
uniform vec4 color_bottom : source_color = vec4(0.04, 0.07, 0.12, 1.0);
uniform vec2 room_size = vec2(768.0, 480.0);
uniform int preset = 0;

void vertex() {
	local_pos = VERTEX;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	float eps = 0.004;
	bool is_key = abs(COLOR.r - key_color.r) < eps
		&& abs(COLOR.g - key_color.g) < eps
		&& abs(COLOR.b - key_color.b) < eps;
	if (!is_key) {
		COLOR = COLOR;
	} else {
		vec2 uv = clamp(local_pos / max(room_size, vec2(1.0)), vec2(0.0), vec2(1.0));
		vec3 col = mix(color_top.rgb, color_bottom.rgb, uv.y);
		if (preset == 1) {
			float ray = sin((uv.x * 5.0 + uv.y * 2.2) * 6.2831) * 0.5 + 0.5;
			col += color_top.rgb * ray * 0.16 * smoothstep(0.0, 0.55, uv.y);
		} else if (preset == 2) {
			float d = distance(uv, vec2(0.5, 0.45));
			col *= 1.0 - smoothstep(0.3, 0.95, d) * 0.4;
		}
		float grain = hash12(floor(FRAGCOORD.xy)) - 0.5;
		col += grain * 0.03;
		COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
	}
}
"""

static var _textures: Dictionary = {}
static var _shader: Shader = null
static var _materials: Dictionary = {}


# ---------------------------------------------------------------------------
# Конфиг: значение по умолчанию, нормализация, проверка
# ---------------------------------------------------------------------------

static func default_rect() -> Dictionary:
	return {"x": 0.0, "y": 0.0, "w": 1.0, "h": 1.0}


static func default_layer(path: String = "", layer_id: String = "far") -> Dictionary:
	return {
		"id": layer_id,
		"path": path,
		"scroll_x": Backgrounds.DEFAULT_FAR_SCROLL_X,
		"scroll_y": Backgrounds.DEFAULT_FAR_SCROLL_Y,
		"autoscroll_x": 0.02,
		"autoscroll_y": 0.0,
		"x": 0.0,
		"y": 0.0,
		"w": 1.0,
		"h": 1.0,
		"tile_x": false,
	}


static func config_from_theme(_theme_id: String) -> Dictionary:
	return {}


static func config_for_room(room: RoomData) -> Dictionary:
	## Конфиг комнаты. Старые комнаты без background_config — «Без фона».
	if room == null:
		return {}
	if not room.background_config.is_empty():
		return room.background_config
	return {}


static func default_base() -> Dictionary:
	return {"mode": "solid", "color": "#16233a", "color2": "#0b1322", "path": "", "shader": "gradient_grain", "x": 0.0, "y": 0.0, "w": 1.0, "h": 1.0, "tile_x": false, "tile": false, "tile_size": 512.0, "autoscroll_x": 0.02, "autoscroll_y": 0.0, "scroll_scale_x": 0.0, "scroll_scale_y": 0.0}


static func base_rect(base: Dictionary, size: Vector2) -> Rect2:
	## Прямоугольник базы-картинки в пикселях комнаты.
	return Rect2(
		Vector2(float(base.get("x", 0.0)) * size.x, float(base.get("y", 0.0)) * size.y),
		Vector2(maxf(float(base.get("w", 1.0)), 0.05) * size.x, maxf(float(base.get("h", 1.0)), 0.05) * size.y))


static func is_valid_color(text: String) -> bool:
	return Color.html_is_valid(text)


static func _clean_color(value: Variant, fallback: String) -> String:
	var text: String = str(value) if value != null else ""
	if text == "" or not Color.html_is_valid(text):
		return fallback
	return Color.html(text).to_html(false)


static func _auto_scroll_value(source: Dictionary, axis: String) -> float:
	## Скорость автоскролла для оси "x" или "y" (доли комнаты в секунду).
	## Поддерживаются алиасы autoscroll_x/auto_x/auto_scroll_x и autoscroll_y/...
	var suffixes: Array = ["autoscroll", "auto", "auto_scroll", "scroll_auto"]
	var candidates: Array = []
	for suffix in suffixes:
		candidates.append("%s_%s" % [str(suffix), axis])
		candidates.append("%s%s" % [str(suffix), axis])
	var found: Variant = null
	for key in candidates:
		if source.has(key):
			found = source.get(key)
			break
	if found == null:
		# Значение по умолчанию: лёгкий дрейф, чтобы фон «дышал» даже в покое.
		found = 0.02 if axis == "x" else 0.0
	return _clamp_float(found, -2.0, 2.0, 0.02 if axis == "x" else 0.0)


static func _base_scroll_scale(base: Dictionary, axis: String) -> float:
	## Коэффициент реакции базы на движение игрока по оси "x" или "y".
	## 0.0 — нет реакции. Поддерживаются ключи scroll_scale_x/scroll_scale_y,
	## scroll_scale (массив) и scroll_x/scroll_y.
	var index: int = 0 if axis == "x" else 1
	var raw: Variant = null
	var scalar_key: String = "scroll_scale_x" if axis == "x" else "scroll_scale_y"
	if base.has(scalar_key):
		raw = base.get(scalar_key)
	elif base.has("scroll_scale") and base.get("scroll_scale") is Array:
		var arr: Array = base.get("scroll_scale")
		if arr.size() > index:
			raw = arr[index]
	elif base.has("scroll_x" if axis == "x" else "scroll_y"):
		raw = base.get("scroll_x" if axis == "x" else "scroll_y")
	return _clamp_float(raw, 0.0, 1.5, 0.0)


static func _clamp_float(value: Variant, lo: float, hi: float, fallback: float) -> float:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return fallback
	var number: float = float(value)
	if is_nan(number) or is_inf(number):
		return fallback
	return clampf(number, lo, hi)


static func normalize_config(raw: Variant, warnings: Array = []) -> Dictionary:
	## Проверяет и чистит конфиг. Безопасен для битых данных: непонятные поля
	## отбрасываются с предупреждением. Пустой словарь — «Без фона».
	if not (raw is Dictionary):
		if raw != null:
			warnings.append("Фон: конфиг не является объектом — используется простой фон.")
		return {}
	var source: Dictionary = raw
	# Поле theme_id из старых комнат больше не используется: тем нет.
	var base_out: Dictionary = default_base()
	var base_raw: Variant = source.get("base", {})
	if base_raw is Dictionary:
		var base: Dictionary = base_raw
		base_out.color = _clean_color(base.get("color", base_out.color), str(base_out.color))
		base_out.color2 = _clean_color(base.get("color2", base_out.color2), str(base_out.color2))
		base_out.path = str(base.get("path", ""))
		var shader_id: String = str(base.get("shader", "gradient_grain"))
		var shader_ok: bool = false
		for preset in SHADER_PRESETS:
			if str(preset.id) == shader_id:
				shader_ok = true
				break
		base_out.shader = shader_id if shader_ok else "gradient_grain"
		var mode: String = str(base.get("mode", "solid"))
		if not ["solid", "gradient", "shader", "image"].has(mode):
			warnings.append("Фон: неизвестный режим базы «%s» — взята заливка." % mode)
			mode = "solid"
		if mode == "image" and (str(base_out.path) == "" or not _path_readable(str(base_out.path))):
			warnings.append("Фон: файл базы «%s» не найден — используется градиент." % str(base.get("path", "")))
			mode = "gradient"
		base_out.mode = mode
		# Картинка базы: положение и размер в долях комнаты (по умолчанию вся комната).
		base_out.x = _clamp_float(base.get("x", 0.0), -2.0, 2.0, 0.0)
		base_out.y = _clamp_float(base.get("y", 0.0), -2.0, 2.0, 0.0)
		base_out.w = _clamp_float(base.get("w", 1.0), 0.05, 4.0, 1.0)
		base_out.h = _clamp_float(base.get("h", 1.0), 0.05, 4.0, 1.0)
		base_out.tile_x = bool(base.get("tile_x", false))
		base_out.tile = bool(base.get("tile", false))
		base_out.tile_size = _clamp_float(base.get("tile_size", 512.0), 64.0, 2048.0, 512.0)
		base_out.autoscroll_x = _auto_scroll_value(base, "x")
		base_out.autoscroll_y = _auto_scroll_value(base, "y")
		# Реакция базы на движение игрока (параллакс-сдвиг). 0.0 — нет реакции.
		var base_scroll_x_raw: Variant = null
		var base_scroll_y_raw: Variant = null
		var base_scroll_scale_raw: Variant = base.get("scroll_scale", null)
		if base_scroll_scale_raw is Array:
			var scroll_arr: Array = base_scroll_scale_raw
			if scroll_arr.size() > 0:
				base_scroll_x_raw = scroll_arr[0]
			if scroll_arr.size() > 1:
				base_scroll_y_raw = scroll_arr[1]
		if base.has("scroll_scale_x"):
			base_scroll_x_raw = base.get("scroll_scale_x")
		if base.has("scroll_scale_y"):
			base_scroll_y_raw = base.get("scroll_scale_y")
		if base.has("scroll_x"):
			base_scroll_x_raw = base.get("scroll_x")
		if base.has("scroll_y"):
			base_scroll_y_raw = base.get("scroll_y")
		base_out["scroll_scale_x"] = _clamp_float(base_scroll_x_raw, 0.0, 1.5, 0.0)
		base_out["scroll_scale_y"] = _clamp_float(base_scroll_y_raw, 0.0, 1.5, 0.0)

	var parallax_out: Dictionary = {"enabled": false, "layers": []}
	var parallax_raw: Variant = source.get("parallax", {})
	if parallax_raw is Dictionary:
		var parallax: Dictionary = parallax_raw
		var layers_raw: Variant = parallax.get("layers", [])
		if layers_raw is Array:
			for raw_layer in layers_raw:
				if parallax_out.layers.size() >= MAX_PARALLAX_LAYERS:
					warnings.append("Фон: лишние слои параллакса (лимит %d) пропущены." % MAX_PARALLAX_LAYERS)
					break
				if not (raw_layer is Dictionary):
					warnings.append("Фон: слой параллакса не является объектом — пропущен.")
					continue
				var layer: Dictionary = raw_layer
				var path: String = str(layer.get("path", ""))
				if path == "" or not _path_readable(path):
					warnings.append("Фон: файл слоя параллакса «%s» не найден — слой пропущен." % path)
					continue
				var layer_id: String = str(layer.get("id", "far"))
				if not ["far", "mid"].has(layer_id):
					layer_id = "far"
				# Старый формат: height (доля высоты, слой прижат к низу комнаты).
				# Новый формат: x, y, w, h — положение и размер в долях комнаты.
				var rect_x: float = 0.0
				var rect_y: float = 0.0
				var rect_w: float = 1.0
				var rect_h: float = 1.0
				if layer.has("h"):
					rect_x = _clamp_float(layer.get("x", 0.0), -2.0, 2.0, 0.0)
					rect_y = _clamp_float(layer.get("y", 0.0), -2.0, 2.0, 0.0)
					rect_w = _clamp_float(layer.get("w", 1.0), 0.05, 4.0, 1.0)
					rect_h = _clamp_float(layer.get("h", 1.0), 0.05, 4.0, 1.0)
				elif layer.has("height"):
					var old_h: float = _clamp_float(layer.get("height", Backgrounds.DEFAULT_FAR_HEIGHT), 0.1, 1.0, Backgrounds.DEFAULT_FAR_HEIGHT)
					rect_y = 1.0 - old_h
					rect_h = old_h
				parallax_out.layers.append({
					"id": layer_id,
					"path": path,
					"scroll_x": _clamp_float(layer.get("scroll_x", 0.35), 0.0, 1.5, 0.35),
					"scroll_y": _clamp_float(layer.get("scroll_y", 0.03), 0.0, 0.5, 0.03),
					"autoscroll_x": _auto_scroll_value(layer, "x"),
					"autoscroll_y": _auto_scroll_value(layer, "y"),
					"x": rect_x,
					"y": rect_y,
					"w": rect_w,
					"h": rect_h,
					"tile_x": bool(layer.get("tile_x", layer.has("height"))),
				})
		parallax_out.enabled = bool(parallax.get("enabled", not parallax_out.layers.is_empty())) and not parallax_out.layers.is_empty()

	var props_out: Array = []
	var props_raw: Variant = source.get("props", [])
	if props_raw is Array:
		for raw_prop in props_raw:
			if props_out.size() >= MAX_PROPS:
				warnings.append("Фон: лишние пропы (лимит %d) пропущены." % MAX_PROPS)
				break
			if not (raw_prop is Dictionary):
				warnings.append("Фон: проп не является объектом — пропущен.")
				continue
			var prop: Dictionary = raw_prop
			var path: String = str(prop.get("path", ""))
			if path == "" or not _path_readable(path):
				warnings.append("Фон: файл пропа «%s» не найден — проп пропущен." % path)
				continue
			var rotation: float = _clamp_float(prop.get("rotation", 0.0), -PI * 4.0, PI * 4.0, 0.0)
			props_out.append({
				"path": path,
				"x": _clamp_float(prop.get("x", 0.5), 0.0, 1.0, 0.5),
				"y": _clamp_float(prop.get("y", 0.5), 0.0, 1.0, 0.5),
				"scale": _clamp_float(prop.get("scale", 1.0), 0.1, 4.0, 1.0),
				"flip": bool(prop.get("flip", false)),
				"rotation": rotation,
				"depth": clampi(int(_clamp_float(prop.get("depth", 0), -2.0, 2.0, 0.0)), -2, 2),
				"autoscroll_x": _auto_scroll_value(prop, "x"),
				"autoscroll_y": _auto_scroll_value(prop, "y"),
			})

	if source.is_empty():
		return {}
	return {"base": base_out, "parallax": parallax_out, "props": props_out}


static func title_of_config(config: Dictionary) -> String:
	if config.is_empty():
		return "Без фона"
	return "Свой фон"


static func title_of_room(room: RoomData) -> String:
	return title_of_config(config_for_room(room))


static func asset_paths_for_room(room: RoomData) -> Array:
	## Все файлы фона комнаты, которые нужно взять в экспорт (только res://).
	var result: Array = []
	for path in asset_paths_for_config(config_for_room(room)):
		if not result.has(path):
			result.append(path)
	# Атласы кисти тайлов: картинка и JSON с размером клетки рядом с ней.
	var back: Dictionary = room.layers.get(GameConfig.LAYER_BACK, {})
	for cell in back.keys():
		var entry: Variant = back[cell]
		if not (entry is Dictionary) or str((entry as Dictionary).get("id", "")) != "map_ground":
			continue
		var atlas_path: String = str((entry as Dictionary).get("props", {}).get("tile_atlas", ""))
		if atlas_path == "" or not atlas_path.begins_with("res://"):
			continue
		_add_res_path(result, atlas_path)
		_add_res_path(result, TileBrush.size_json_path(atlas_path))
	return result


static func asset_paths_for_config(config: Dictionary) -> Array:
	var result: Array = []
	if config.is_empty():
		return result
	var base: Dictionary = config.get("base", {})
	if str(base.get("mode", "")) == "image":
		_add_res_path(result, str(base.get("path", "")))
	var parallax: Dictionary = config.get("parallax", {})
	if bool(parallax.get("enabled", false)):
		for layer in parallax.get("layers", []):
			if layer is Dictionary:
				_add_res_path(result, str(layer.get("path", "")))
	for prop in config.get("props", []):
		if prop is Dictionary:
			_add_res_path(result, str(prop.get("path", "")))
	return result


static func _add_res_path(result: Array, path: String) -> void:
	if path != "" and path.begins_with("res://") and not result.has(path):
		result.append(path)


# ---------------------------------------------------------------------------
# Текстуры и шейдер базы
# ---------------------------------------------------------------------------

static func _path_readable(path: String) -> bool:
	if path == "":
		return false
	if not (path.begins_with("res://") or path.begins_with("user://")):
		return false
	if FileAccess.file_exists(path):
		return true
	return ResourceLoader.exists(path)


static func _load_texture(path: String) -> Texture2D:
	if path == "" or not _path_readable(path):
		return null
	if _textures.has(path):
		return _textures[path]
	var texture: Texture2D = null
	var lower: String = path.to_lower()
	if lower.ends_with(".png") or lower.ends_with(".webp") or lower.ends_with(".jpg") or lower.ends_with(".jpeg"):
		# Сначала пробуем прочитать файл напрямую (кастомные ассеты без импорта).
		var image: Image = Image.new()
		if image.load(path) == OK and not image.is_empty():
			texture = ImageTexture.create_from_image(image)
	if texture == null and ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is Texture2D:
			texture = loaded
	_textures[path] = texture
	return texture


static func clear_cache() -> void:
	_textures.clear()
	_materials.clear()


static func _get_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	return _shader


static func _shader_material(base: Dictionary, world: Vector2) -> ShaderMaterial:
	var preset_id: String = str(base.get("shader", "gradient_grain"))
	var preset_index: int = 0
	for i in range(SHADER_PRESETS.size()):
		if str(SHADER_PRESETS[i].id) == preset_id:
			preset_index = i
			break
	var top: Color = Color.html(str(base.get("color", "#1a2a40")))
	var bottom: Color = Color.html(str(base.get("color2", "#0c1626")))
	var key: String = "%s|%s|%d|%s" % [top.to_html(false), bottom.to_html(false), preset_index, str(world)]
	if _materials.has(key):
		return _materials[key]
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _get_shader()
	material.resource_name = SHADER_MATERIAL_TAG
	material.set_shader_parameter("key_color", SHADER_KEY)
	material.set_shader_parameter("color_top", top)
	material.set_shader_parameter("color_bottom", bottom)
	material.set_shader_parameter("room_size", world)
	material.set_shader_parameter("preset", preset_index)
	_materials[key] = material
	return material


static func apply_shader(canvas: CanvasItem, config: Dictionary, world: Vector2) -> void:
	## Навешивает шейдер базы на CanvasItem, если base.mode == "shader".
	## Шейдер заменяет только пиксели ключевого цвета (прямоугольник базы),
	## остальная отрисовка проходит без изменений.
	if canvas == null:
		return
	var base: Dictionary = config.get("base", {})
	if str(base.get("mode", "")) == "shader":
		var material: ShaderMaterial = _shader_material(base, world)
		if canvas.material != material:
			canvas.material = material
	elif canvas.material is ShaderMaterial and canvas.material.resource_name == SHADER_MATERIAL_TAG:
		canvas.material = null


# ---------------------------------------------------------------------------
# Пресеты: сохранить / загрузить / удалить собранный фон
# ---------------------------------------------------------------------------

static func _writable_prefix(root: String) -> String:
	if root == PRESET_ROOT_USER or root == CUSTOM_ROOT_USER:
		DirAccess.make_dir_recursive_absolute(root)
		return root
	# res:// доступен для записи только в редакторе/на ПК.
	if OS.has_feature("editor") or OS.has_feature("template_debug"):
		var absolute: String = ProjectSettings.globalize_path(root)
		if DirAccess.make_dir_recursive_absolute(absolute) == OK:
			var probe: FileAccess = FileAccess.open("%s/.probe" % root, FileAccess.WRITE)
			if probe != null:
				probe.close()
				DirAccess.remove_absolute("%s/.probe" % absolute)
				return root
	return PRESET_ROOT_USER


static func _preset_dir() -> String:
	## В редакторе пресеты лежат в проекте, в игре — в user://.
	for root in [PRESET_ROOT_RES, PRESET_ROOT_USER]:
		var dir: String = _writable_prefix(str(root))
		if dir == str(root):
			return dir
	return PRESET_ROOT_USER


static func preset_name_clean(name: String) -> String:
	var result: String = ""
	var lower: String = name.strip_edges().to_lower()
	for i in range(lower.length()):
		var ch: String = lower[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			result += ch
		elif ch == "_" or ch == "-" or ch == " " or ch == "ё" or (ch >= "а" and ch <= "я"):
			result += ch
	result = result.strip_edges().replace(" ", "_").left(40)
	return result


static func list_presets() -> Array:
	## Сохранённые фоны: [{name, path}]. Сначала пресеты проекта, потом user://.
	var result: Array = []
	var seen: Dictionary = {}
	for root in [PRESET_ROOT_RES, PRESET_ROOT_USER]:
		var dir: DirAccess = DirAccess.open(str(root))
		if dir == null:
			continue
		var files: Array = []
		dir.list_dir_begin()
		var file_name: String = dir.get_next()
		while file_name != "":
			if not dir.current_is_dir() and file_name.to_lower().ends_with(".json"):
				files.append(file_name)
			file_name = dir.get_next()
		dir.list_dir_end()
		files.sort()
		for entry in files:
			var preset_name: String = str(entry).get_basename()
			if seen.has(preset_name):
				continue
			seen[preset_name] = true
			result.append({"name": preset_name, "path": "%s/%s" % [str(root), str(entry)]})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.name) < str(b.name))
	return result


static func save_preset(name: String, config: Dictionary) -> Dictionary:
	## Сохраняет собранный фон (база + параллакс + пропы) в JSON-пресет.
	## Возвращает {ok, name, path, message}.
	var clean_name: String = preset_name_clean(name)
	if clean_name == "":
		return {"ok": false, "message": "Введите имя фона (буквы, цифры, пробел, _ или -)."}
	var clean_config: Dictionary = normalize_config(config)
	if clean_config.is_empty():
		return {"ok": false, "message": "Пустой фон нечего сохранять."}
	var dir: String = _preset_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir) if dir.begins_with("res://") else dir)
	var path: String = "%s/%s.json" % [dir, clean_name]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "message": "Не удалось записать пресет (код %d)." % FileAccess.get_open_error()}
	file.store_string(JSON.stringify(clean_config, "\t"))
	file.close()
	return {"ok": true, "name": clean_name, "path": path, "message": "Фон сохранён: %s" % clean_name}


static func load_preset(preset_name: String) -> Dictionary:
	## Читает пресет по имени. Возвращает {ok, config, message}.
	var clean_name: String = preset_name_clean(preset_name)
	if clean_name == "":
		return {"ok": false, "config": {}, "message": "Неверное имя пресета."}
	for root in [PRESET_ROOT_USER, PRESET_ROOT_RES]:
		var path: String = "%s/%s.json" % [str(root), clean_name]
		if not FileAccess.file_exists(path):
			continue
		var text: String = FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(text)
		if not (parsed is Dictionary):
			return {"ok": false, "config": {}, "message": "Файл пресета «%s» повреждён." % clean_name}
		var warnings: Array = []
		var clean_config: Dictionary = normalize_config(parsed, warnings)
		return {"ok": true, "config": clean_config, "message": "Фон загружен: %s" % clean_name, "warnings": warnings}
	return {"ok": false, "config": {}, "message": "Пресет «%s» не найден." % clean_name}


static func delete_preset(preset_name: String) -> Dictionary:
	var clean_name: String = preset_name_clean(preset_name)
	if clean_name == "":
		return {"ok": false, "message": "Неверное имя пресета."}
	for root in [PRESET_ROOT_USER, PRESET_ROOT_RES]:
		var path: String = "%s/%s.json" % [str(root), clean_name]
		if FileAccess.file_exists(path):
			var err: int = DirAccess.remove_absolute(ProjectSettings.globalize_path(path) if path.begins_with("res://") else path)
			if err != OK:
				return {"ok": false, "message": "Не удалось удалить пресет (код %d)." % err}
			return {"ok": true, "message": "Пресет удалён: %s" % clean_name}
	return {"ok": false, "message": "Пресет не найден."}


# ---------------------------------------------------------------------------
# Импорт ассетов с ПК
# ---------------------------------------------------------------------------

static func _custom_target_dir(kind: String) -> String:
	## Папка проекта для кастомных ассетов: res:// в редакторе, user:// в игре.
	for root in [CUSTOM_ROOT_RES, CUSTOM_ROOT_USER]:
		var dir: String = "%s/%s" % [str(root), kind]
		var absolute: String = ProjectSettings.globalize_path(dir) if str(root).begins_with("res://") else dir
		if str(root) == CUSTOM_ROOT_USER:
			if DirAccess.make_dir_recursive_absolute(dir) == OK:
				return dir
			continue
		# res:// доступен для записи только в редакторе/на ПК
		if OS.has_feature("editor") or OS.has_feature("template_debug"):
			if DirAccess.make_dir_recursive_absolute(absolute) == OK:
				var probe: FileAccess = FileAccess.open("%s/.probe" % dir, FileAccess.WRITE)
				if probe != null:
					probe.close()
					DirAccess.remove_absolute("%s/.probe" % absolute)
					return dir
	return "%s/%s" % [CUSTOM_ROOT_USER, kind]


static func is_supported_image(path: String) -> bool:
	return ASSET_EXTENSIONS.has(path.get_extension().to_lower())


static func check_seamless_x(image: Image) -> Dictionary:
	## Оценка бесшовного повтора по X: разница крайних столбцов против обычной
	## разницы соседних столбцов внутри картинки. <= 2.0 — стык незаметен.
	var w: int = image.get_width()
	var h: int = image.get_height()
	if w < 4 or h < 2:
		return {"ok": false, "score": 99.0, "text": "слишком маленькое изображение"}
	var rows: Array = []
	var step: int = maxi(1, h / 160)
	var y: int = 0
	while y < h:
		rows.append(y)
		y += step
	var seam: float = 0.0
	var inner: float = 0.0
	var inner_count: int = 0
	for row in rows:
		var a: Color = image.get_pixel(0, int(row))
		var b: Color = image.get_pixel(w - 1, int(row))
		seam += absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
		var cols: Array = [w / 4, w / 2, (w * 3) / 4]
		for col in cols:
			var c: Color = image.get_pixel(int(col), int(row))
			var d: Color = image.get_pixel(int(col) + 1, int(row))
			inner += absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b)
			inner_count += 1
	seam /= float(rows.size())
	inner = inner / float(maxi(inner_count, 1))
	var score: float = seam / maxf(inner, 0.004)
	if score <= 1.6:
		return {"ok": true, "score": score, "text": "повтор по X бесшовный (%.1f)" % score}
	if score <= 3.0:
		return {"ok": true, "score": score, "text": "стык по X почти незаметен (%.1f)" % score}
	return {"ok": false, "score": score, "text": "стык по X может быть виден (%.1f)" % score}


static func import_image(source_path: String, kind: String) -> Dictionary:
	## Проверяет и нормализует картинку с ПК в папку проекта.
	## Возвращает {ok, path, message, width, height, has_alpha, seamless_ok, seamless_text}.
	if not ASSET_KINDS.has(kind):
		return {"ok": false, "message": "Неизвестный тип ассета: %s" % kind}
	if not FileAccess.file_exists(source_path):
		return {"ok": false, "message": "Файл не найден: %s" % source_path}
	if not is_supported_image(source_path):
		return {"ok": false, "message": "Формат не поддерживается. Нужен PNG, WebP или JPG."}
	var image: Image = Image.new()
	var err: int = image.load(source_path)
	if err != OK or image.is_empty():
		return {"ok": false, "message": "Не удалось прочитать изображение (код %d)." % err}
	var w: int = image.get_width()
	var h: int = image.get_height()
	if w < 8 or h < 8:
		return {"ok": false, "message": "Слишком маленькое изображение: %dx%d (минимум 8x8)." % [w, h]}
	if w > 8192 or h > 8192:
		return {"ok": false, "message": "Слишком большое изображение: %dx%d (максимум 8192x8192)." % [w, h]}
	var has_alpha: bool = image.detect_alpha() != Image.ALPHA_NONE
	var seamless: Dictionary = {"ok": true, "score": 0.0, "text": "не проверялось"}
	if kind == "parallax":
		seamless = check_seamless_x(image)
	# Нормализация: ширина/высота не больше MAX_TEXTURE_SIZE, формат RGBA8.
	var max_side: int = maxi(w, h)
	if max_side > MAX_TEXTURE_SIZE:
		var factor: float = float(MAX_TEXTURE_SIZE) / float(max_side)
		var new_w: int = maxi(8, int(round(float(w) * factor)))
		var new_h: int = maxi(8, int(round(float(h) * factor)))
		image.resize(new_w, new_h, Image.INTERPOLATE_LANCZOS)
		w = image.get_width()
		h = image.get_height()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var dir: String = _custom_target_dir(kind)
	var base_name: String = source_path.get_file().get_basename().to_lower()
	var clean_name: String = ""
	for i in range(base_name.length()):
		var ch: String = base_name[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			clean_name += ch
		elif ch == "_" or ch == "-":
			clean_name += ch
	if clean_name == "":
		clean_name = "image"
	clean_name = clean_name.left(24)
	var hash_code: String = ("%s:%d:%d" % [base_name, w, h]).sha1_text().left(8)
	var dest: String = "%s/%s_%s.png" % [dir, clean_name, hash_code]
	var save_err: int = image.save_png(dest)
	if save_err != OK:
		return {"ok": false, "message": "Не удалось сохранить ассет (код %d)." % save_err}
	_textures.erase(dest)
	var notes: Array = ["%dx%d" % [w, h]]
	if has_alpha:
		notes.append("есть прозрачность")
	else:
		notes.append("без прозрачности")
	if kind == "parallax":
		notes.append(str(seamless.text))
	return {
		"ok": true,
		"path": dest,
		"message": "Загружено: %s (%s)" % [dest.get_file(), ", ".join(PackedStringArray(notes))],
		"width": w,
		"height": h,
		"has_alpha": has_alpha,
		"seamless_ok": bool(seamless.get("ok", true)),
		"seamless_text": str(seamless.get("text", "")),
	}


static func delete_custom_asset(path: String) -> Dictionary:
	## Удаляет загруженную картинку из библиотеки (только из папок кастомных ассетов).
	var in_custom: bool = false
	for root in [CUSTOM_ROOT_RES, CUSTOM_ROOT_USER]:
		if path.begins_with(str(root) + "/"):
			in_custom = true
	if not in_custom or ".." in path:
		return {"ok": false, "message": "Эту картинку нельзя удалить."}
	if not FileAccess.file_exists(path):
		return {"ok": false, "message": "Файл уже удалён."}
	var absolute: String = ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
	var err: int = DirAccess.remove_absolute(absolute)
	if err != OK:
		return {"ok": false, "message": "Не удалось удалить файл (код %d)." % err}
	_textures.erase(path)
	if "/%s/" % TileBrush.ASSET_KIND in path:
		# У атласа рядом лежит JSON с размером клетки — удаляем и его.
		var json_path: String = TileBrush.size_json_path(path)
		if FileAccess.file_exists(json_path):
			var json_abs: String = ProjectSettings.globalize_path(json_path) if json_path.begins_with("res://") else json_path
			DirAccess.remove_absolute(json_abs)
		TileBrush.clear_caches()
	return {"ok": true, "message": "Картинка удалена."}


static func list_custom_assets(kind: String = "") -> Array:
	## Уже загруженные кастомные ассеты: [{path, title, kind, width, height}].
	var result: Array = []
	var kinds: Array = [kind] if kind != "" else ASSET_KINDS
	for asset_kind in kinds:
		for root in [CUSTOM_ROOT_RES, CUSTOM_ROOT_USER]:
			var dir_path: String = "%s/%s" % [str(root), str(asset_kind)]
			var dir: DirAccess = DirAccess.open(dir_path)
			if dir == null:
				continue
			var files: Array = []
			dir.list_dir_begin()
			var file_name: String = dir.get_next()
			while file_name != "":
				if not dir.current_is_dir() and is_supported_image(file_name) and not file_name.ends_with(".import"):
					files.append(file_name)
				file_name = dir.get_next()
			dir.list_dir_end()
			files.sort()
			for entry_name in files:
				var path: String = dir_path.path_join(str(entry_name))
				var title: String = str(entry_name).get_basename()
				var image: Image = Image.new()
				var w: int = 0
				var h: int = 0
				if image.load(path) == OK:
					w = image.get_width()
					h = image.get_height()
				else:
					continue
				result.append({"path": path, "title": title, "kind": str(asset_kind), "width": w, "height": h})
	return result


# ---------------------------------------------------------------------------
# Отрисовка (редактор, превью диалога и рантайм)
# ---------------------------------------------------------------------------

static func draw(canvas: CanvasItem, room: RoomData, config: Dictionary, parallax: Vector2 = Vector2.ZERO, view_transform: Transform2D = Transform2D.IDENTITY, time: float = 0.0) -> void:
	if canvas == null or room == null:
		return
	var size: Vector2 = Vector2(float(room.width * GameConfig.CELL_SIZE), float(room.height * GameConfig.CELL_SIZE))
	var cfg: Dictionary = config
	canvas.draw_set_transform_matrix(view_transform)
	if cfg.is_empty():
		_draw_plain_fallback(canvas, room, size)
		canvas.draw_set_transform_matrix(view_transform)
		return
	_draw_base(canvas, cfg.get("base", {}), size, parallax, time)
	_draw_parallax(canvas, cfg.get("parallax", {}), size, parallax, time)
	_draw_props(canvas, cfg.get("props", []), size, parallax, view_transform, time)
	canvas.draw_set_transform_matrix(view_transform)


static func _draw_plain_fallback(canvas: CanvasItem, room: RoomData, size: Vector2) -> void:
	## Простой фон для старых комнат и битых конфигов.
	var colors: Dictionary = RoomRenderer.background_colors()
	var cell: float = float(GameConfig.CELL_SIZE)
	canvas.draw_rect(Rect2(Vector2.ZERO, size), colors["bg"])
	var band: Color = colors["band"]
	for row in range(0, room.height, 2):
		canvas.draw_rect(Rect2(0.0, float(row) * cell, size.x, cell), Color(band.r, band.g, band.b, 0.55))
	var fog: Color = colors["fog"]
	canvas.draw_rect(Rect2(0.0, 0.0, size.x, cell * 2.0), Color(fog.r, fog.g, fog.b, 0.35))
	canvas.draw_rect(Rect2(0.0, cell * 2.0, size.x, cell * 1.5), Color(fog.r, fog.g, fog.b, 0.16))
	for index in range(1, room.width, 4):
		var x: float = float(index) * cell + cell * 0.5
		var column_width: float = cell * 0.8
		var top: float = cell * 1.2
		var bottom: float = size.y - cell
		canvas.draw_rect(Rect2(x - column_width * 0.5, top, column_width, bottom - top), Color(band.r, band.g, band.b, 0.65))
		canvas.draw_rect(Rect2(x - column_width * 0.5, top, column_width * 0.28, maxf(bottom - top, 0.0)), Color(fog.r, fog.g, fog.b, 0.45))


static func _draw_base(canvas: CanvasItem, base: Dictionary, size: Vector2, shift: Vector2 = Vector2.ZERO, time: float = 0.0) -> void:
	var mode: String = str(base.get("mode", "solid"))
	var color: Color = Color.html(str(base.get("color", "#16233a")))
	var color2: Color = Color.html(str(base.get("color2", "#0b1322")))
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	match mode:
		"solid":
			canvas.draw_rect(rect, color)
		"gradient":
			_draw_gradient(canvas, rect, color, color2)
		"shader":
			var material_ok: bool = canvas.material is ShaderMaterial and canvas.material.resource_name == SHADER_MATERIAL_TAG
			if material_ok:
				canvas.draw_rect(rect, SHADER_KEY)
			else:
				_draw_gradient(canvas, rect, color, color2)
		"image":
			var texture: Texture2D = _load_texture(str(base.get("path", "")))
			if texture != null and texture.get_width() > 0 and texture.get_height() > 0:
				var image_rect: Rect2 = base_rect(base, size)
				var auto_x: float = _auto_scroll_value(base, "x")
				var auto_y: float = _auto_scroll_value(base, "y")
				# Автоскролл базы: линейный дрейф по времени.
				image_rect.position.x += time * auto_x * size.x
				image_rect.position.y += time * auto_y * size.y
				# Реакция базы на движение игрока (0.0 — нет реакции).
				var base_scroll_x: float = _base_scroll_scale(base, "x")
				var base_scroll_y: float = _base_scroll_scale(base, "y")
				image_rect.position.x -= clampf(shift.x, -1.0, 1.0) * base_scroll_x * size.x * 0.5
				image_rect.position.y -= clampf(shift.y, -1.0, 1.0) * base_scroll_y * size.y * 0.5
				if bool(base.get("tile", false)):
					_draw_tiled_all(canvas, texture, size, float(base.get("tile_size", 512.0)), image_rect.position)
				elif bool(base.get("tile_x", false)):
					_draw_tiled_x(canvas, texture, image_rect, size.x)
				else:
					canvas.draw_texture_rect(texture, image_rect, false)
			else:
				_draw_gradient(canvas, rect, color, color2)
		_:
			canvas.draw_rect(rect, color)


static func _draw_gradient(canvas: CanvasItem, rect: Rect2, top: Color, bottom: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])
	var colors_arr: PackedColorArray = PackedColorArray([top, top, bottom, bottom])
	canvas.draw_polygon(points, colors_arr)


static func layer_rect(layer: Dictionary, size: Vector2, shift: Vector2 = Vector2.ZERO, time: float = 0.0) -> Rect2:
	## Прямоугольник слоя параллакса в пикселях комнаты: положение и размер
	## в долях комнаты плюс сдвиг от камеры и автоскролл.
	var scroll_x: float = clampf(float(layer.get("scroll_x", 0.35)), 0.0, 1.5)
	var scroll_y: float = clampf(float(layer.get("scroll_y", 0.03)), 0.0, 0.5)
	var shift_x: float = -clampf(shift.x, -1.0, 1.0) * scroll_x * size.x * 0.5
	var shift_y: float = -clampf(shift.y, -1.0, 1.0) * scroll_y * size.y * 0.5
	var auto_x: float = _auto_scroll_value(layer, "x")
	var auto_y: float = _auto_scroll_value(layer, "y")
	# Линейный дрейф: для повтора по X отрисовка сама заворачивает координату.
	var auto_shift_x: float = time * auto_x * size.x
	var auto_shift_y: float = time * auto_y * size.y
	var x: float = float(layer.get("x", 0.0)) * size.x + shift_x + auto_shift_x
	var y: float = float(layer.get("y", 0.0)) * size.y + shift_y + auto_shift_y
	var w: float = maxf(float(layer.get("w", 1.0)), 0.05) * size.x
	var h: float = maxf(float(layer.get("h", 1.0)), 0.05) * size.y
	if bool(layer.get("tile_x", false)):
		# При повторе по X слой занимает всю ширину комнаты, а высота берётся из h.
		x = float(layer.get("x", 0.0)) * size.x + shift_x + auto_shift_x
		w = size.x
	return Rect2(x, y, w, h)


static func _draw_tiled_all(canvas: CanvasItem, texture: Texture2D, size: Vector2, tile_size: float, offset: Vector2) -> void:
	## Плитка по всей комнате (обе оси) обычными вызовами, без повтора текстуры на GPU.
	var tile_w: float = maxf(tile_size, 16.0)
	var tile_h: float = tile_w * float(texture.get_height()) / float(texture.get_width())
	while (size.x / tile_w + 1.0) * (size.y / tile_h + 1.0) > 20000.0:
		tile_w *= 1.5
		tile_h *= 1.5
	var start_x: float = fposmod(offset.x, tile_w) - tile_w
	var start_y: float = fposmod(offset.y, tile_h) - tile_h
	var y: float = start_y
	while y < size.y:
		var x: float = start_x
		while x < size.x:
			canvas.draw_texture_rect(texture, Rect2(x, y, tile_w, tile_h), false)
			x += tile_w
		y += tile_h


static func _draw_tiled_x(canvas: CanvasItem, texture: Texture2D, rect: Rect2, limit_x: float) -> void:
	## Бесшовный повтор по X: плитка сохраняет пропорции картинки.
	var tile_h: float = rect.size.y
	var tile_w: float = tile_h * float(texture.get_width()) / float(texture.get_height())
	var x: float = fposmod(rect.position.x, maxf(tile_w, 1.0)) - tile_w
	while x < limit_x:
		canvas.draw_texture_rect(texture, Rect2(x, rect.position.y, tile_w, tile_h), false)
		x += tile_w


static func _draw_parallax(canvas: CanvasItem, parallax: Dictionary, size: Vector2, shift: Vector2, time: float = 0.0) -> void:
	if not bool(parallax.get("enabled", false)):
		return
	for raw_layer in parallax.get("layers", []):
		if not (raw_layer is Dictionary):
			continue
		var layer: Dictionary = raw_layer
		var texture: Texture2D = _load_texture(str(layer.get("path", "")))
		if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
			continue
		var rect: Rect2 = layer_rect(layer, size, shift, time)
		if bool(layer.get("tile_x", false)):
			_draw_tiled_x(canvas, texture, rect, size.x)
		else:
			canvas.draw_texture_rect(texture, rect, false)


static func _draw_props(canvas: CanvasItem, props: Array, size: Vector2, shift: Vector2, view_transform: Transform2D, time: float = 0.0) -> void:
	if props.is_empty():
		return
	var order: Array = []
	for index in range(props.size()):
		if props[index] is Dictionary:
			order.append({"index": index, "entry": props[index]})
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: int = int((a.entry as Dictionary).get("depth", 0))
		var db: int = int((b.entry as Dictionary).get("depth", 0))
		if da != db:
			return da < db
		return int(a.index) < int(b.index)
	)
	for item in order:
		var prop: Dictionary = item.entry
		var texture: Texture2D = _load_texture(str(prop.get("path", "")))
		if texture == null or texture.get_height() <= 0:
			continue
		var depth: int = clampi(int(prop.get("depth", 0)), -2, 2)
		var prop_h: float = size.y * PROP_BASE_HEIGHT * clampf(float(prop.get("scale", 1.0)), 0.1, 4.0)
		var prop_w: float = prop_h * float(texture.get_width()) / float(texture.get_height())
		var pos: Vector2 = Vector2(clampf(float(prop.get("x", 0.5)), 0.0, 1.0) * size.x, clampf(float(prop.get("y", 0.5)), 0.0, 1.0) * size.y)
		# Лёгкий параллакс пропов в зависимости от глубины: дальние идут медленнее.
		pos.x -= clampf(shift.x, -1.0, 1.0) * size.x * 0.02 * float(depth + 2)
		# Автоскролл: проп медленно двигается даже без движения игрока.
		var prop_auto_x: float = _auto_scroll_value(prop, "x")
		var prop_auto_y: float = _auto_scroll_value(prop, "y")
		# Линейный дрейф пропа.
		pos.x += time * prop_auto_x * size.x
		pos.y += time * prop_auto_y * size.y
		var flip: bool = bool(prop.get("flip", false))
		var rotation: float = float(prop.get("rotation", 0.0))
		var local: Transform2D = Transform2D(rotation, Vector2(-1.0 if flip else 1.0, 1.0), 0.0, pos)
		canvas.draw_set_transform_matrix(view_transform * local)
		var alpha: float = 1.0 if depth >= 0 else 0.82
		var rect: Rect2 = Rect2(Vector2(-prop_w * 0.5, -prop_h * 0.5), Vector2(prop_w, prop_h))
		canvas.draw_texture_rect(texture, rect, false, Color(1.0, 1.0, 1.0, alpha))
	canvas.draw_set_transform_matrix(view_transform)
