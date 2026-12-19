class_name EnemySpriteGenerator
extends RefCounted
## Генератор спрайтов врагов по слову. Два режима:
##   CODE_FAST — детерминированный силуэт по ключевым словам, без ассетов;
##   KIT_COMPOSITE — сборка из заготовок user://enemy_kits/<slot>/ по якорям,
##                   с палитрой, светом и контуром (фолбэк на CODE_FAST).
## Заготовки: PNG/WebP/JPG, при импорте обрезаются по альфе и вписываются
## в бокс своей категории; опциональный manifest.json задаёт anchors.
## Результат сохраняется в user://sprites/enemies/<slug>.png.

const MODE_CODE_FAST: String = "CODE_FAST"
const MODE_KIT_COMPOSITE: String = "KIT_COMPOSITE"
const SPRITE_DIR: String = "user://sprites/enemies"
const KIT_DIR: String = "user://enemy_kits"
const RES_KIT_DIR: String = "res://enemy_kits"
const MANIFEST_NAME: String = "manifest.json"
const CANVAS_SIZE: int = 128
const KIT_SLOTS: Array = ["bodies", "heads", "visors", "weapons", "shields", "capes"]
const SLOT_TITLES: Dictionary = {
	"bodies": "Тело",
	"heads": "Голова",
	"visors": "Визор",
	"weapons": "Оружие",
	"shields": "Щит",
	"capes": "Плащ",
}
## Бокс вписывания детали (ширина, высота) для каждой категории.
const SLOT_BOXES: Dictionary = {
	"bodies": Vector2i(64, 74),
	"heads": Vector2i(44, 44),
	"visors": Vector2i(36, 20),
	"weapons": Vector2i(52, 76),
	"shields": Vector2i(44, 54),
	"capes": Vector2i(64, 70),
}
## Якоря по умолчанию на холсте 128×128: центр детали ставится в эту точку.
const DEFAULT_ANCHORS: Dictionary = {
	"anchor_body": Vector2i(64, 78),
	"anchor_head": Vector2i(64, 38),
	"anchor_visor": Vector2i(64, 37),
	"anchor_weapon": Vector2i(100, 68),
	"anchor_shield": Vector2i(28, 74),
	"anchor_cape": Vector2i(64, 66),
}
const SLOT_ANCHOR: Dictionary = {
	"bodies": "anchor_body",
	"heads": "anchor_head",
	"visors": "anchor_visor",
	"weapons": "anchor_weapon",
	"shields": "anchor_shield",
	"capes": "anchor_cape",
}
const ELEMENT_PALETTES: Dictionary = {
	"fire": {"primary": "#ef4444", "secondary": "#f97316", "accent": "#fde047", "dark": "#7f1d1d"},
	"ice": {"primary": "#3b82f6", "secondary": "#93c5fd", "accent": "#e0f2fe", "dark": "#1e3a8a"},
	"poison": {"primary": "#65a30d", "secondary": "#a3e635", "accent": "#ecfccb", "dark": "#365314"},
	"lightning": {"primary": "#a855f7", "secondary": "#facc15", "accent": "#fef9c3", "dark": "#581c87"},
	"shadow": {"primary": "#6d28d9", "secondary": "#4c1d95", "accent": "#c4b5fd", "dark": "#1e1b4b"},
	"stone": {"primary": "#64748b", "secondary": "#94a3b8", "accent": "#e2e8f0", "dark": "#1e293b"},
	"default": {"primary": "#fb7185", "secondary": "#f97316", "accent": "#fff1f2", "dark": "#881337"},
}


# ---------------------------------------------------------------------------
# Сид и разбор слов
# ---------------------------------------------------------------------------

static func seed_from_text(text: String) -> int:
	## Детерминированный FNV-1a 32-бит (не зависит от версии движка).
	var hash_value: int = 2166136261
	var data: PackedByteArray = text.to_utf8_buffer()
	for byte in data:
		hash_value = hash_value ^ int(byte)
		hash_value = (hash_value * 16777619) & 0xFFFFFFFF
	return hash_value & 0x7FFFFFFF


static func extract_prompt_subject(text: String) -> String:
	## Достаёт из запроса название врага: «сгенерируй летучую мышь» → «летучую мышь».
	var clean: String = text.strip_edges()
	if clean == "":
		return ""
	var words: PackedStringArray = clean.split(" ", false)
	var tokens: Array = []
	for part in words:
		var token: String = str(part).strip_edges()
		if token != "":
			tokens.append(token)
	if tokens.is_empty():
		return ""
	var start_words: Array = ["сгенерируй", "сгенерируйте", "сгенерировать", "сгенери", "создай", "создайте", "создать", "сделай", "сделайте", "нарисуй", "нарисуйте", "покажи", "generate", "create", "make", "draw", "спавн", "заспавни"]
	var filler_words: Array = ["мне", "пожалуйста", "нового", "новый", "новую", "новое", "please"]
	var end_words: Array = ["врага", "враг", "врагов", "монстра", "монстр", "патрульного", "патрульный", "спрайт", "спрайта", "персонажа", "персонаж", "существо", "существа", "юнита", "юнит", "enemy", "monster", "sprite", "character"]
	var changed: bool = true
	while changed and tokens.size() > 0:
		changed = false
		var first: String = str(tokens[0]).to_lower()
		if start_words.has(first) or filler_words.has(first):
			tokens.remove_at(0)
			changed = true
	var keep: bool = true
	while keep and tokens.size() > 0:
		keep = false
		var last: String = str(tokens[tokens.size() - 1]).to_lower()
		if end_words.has(last) or filler_words.has(last):
			tokens.remove_at(tokens.size() - 1)
			keep = true
	if tokens.is_empty():
		return clean
	return " ".join(tokens)


static func has_kits() -> bool:
	## Есть ли хоть одна заготовка в user:// или res://.
	var all_parts: Dictionary = list_kit_parts()
	for slot in KIT_SLOTS:
		var parts: Array = all_parts.get(slot, [])
		if not parts.is_empty():
			return true
	return false


static func parse_keywords(text: String) -> Dictionary:
	var lower: String = text.to_lower()
	var element: String = "default"
	var element_words: Dictionary = {
		"fire": ["огн", "пожар", "пламен", "адск", "жар", "инферн", "fire", "flame", "inferno", "lava", "лав"],
		"ice": ["лед", "лёд", "мороз", "студ", "снеж", "ice", "frost", "snow", "frozen"],
		"poison": ["яд", "токсич", "кислот", "болот", "poison", "toxic", "acid", "venom"],
		"lightning": ["гром", "молни", "электр", "шторм", "lightning", "storm", "electric", "thunder"],
		"shadow": ["тень", "тенев", "мрак", "тьм", "призрак", "дух", "shadow", "dark", "ghost", "wraith", "void"],
		"stone": ["камен", "скал", "землян", "гранит", "stone", "rock", "earth", "golem"],
	}
	for key in element_words.keys():
		for word in element_words[key]:
			if lower.contains(str(word)):
				element = str(key)
				break
		if element != "default":
			break
	var role: String = "walker"
	var role_words: Dictionary = {
		"ghost": ["призрак", "дозор", "дух", "парит", "парящ", "крыл", "лета", "ghost", "wraith", "drifter", "wisp", "floating"],
		"shield": ["щит", "страж", "рыцар", "защит", "guardian", "knight", "shield", "tank"],
		"spear": ["копь", "копей", "пик", "ланц", "spear", "lancer", "pike"],
		"brute": ["громил", "демон", "берсерк", "brute", "demon", "berserk", "ogre"],
		"mage": ["маг", "колдун", "чарод", "жрец", "mage", "wizard", "warlock", "priest"],
	}
	for key in role_words.keys():
		for word in role_words[key]:
			if lower.contains(str(word)):
				role = str(key)
				break
		if role != "walker":
			break
	return {
		"element": element,
		"role": role,
		"shield": role == "shield" or lower.contains("щит") or lower.contains("shield"),
		"spear": role == "spear" or lower.contains("копь") or lower.contains("пик") or lower.contains("spear") or lower.contains("lance"),
		"horns": lower.contains("рог") or lower.contains("демон") or lower.contains("horn") or lower.contains("demon") or role == "brute",
		"floating": role == "ghost" or lower.contains("пар") or lower.contains("лет") or lower.contains("крыл") or lower.contains("мыш") or lower.contains("float") or lower.contains("fly") or lower.contains("wing") or lower.contains("bat") and not lower.contains("battle") and not lower.contains("combat"),
		"cape": lower.contains("плащ") or lower.contains("мантия") or lower.contains("cape") or lower.contains("cloak") or role == "mage" or role == "ghost",
		"crown": lower.contains("король") or lower.contains("вожд") or lower.contains("корол") or lower.contains("king") or lower.contains("lord"),
	}


# ---------------------------------------------------------------------------
# Публичная генерация
# ---------------------------------------------------------------------------

static func generate(prompt_word: String, slug_override: String = "", requested_mode: String = MODE_CODE_FAST) -> Dictionary:
	## Возвращает {"ok", "path", "mode", "requested_mode", "prompt_word", "seed",
	## "kit_version", "fallback", "error"}.
	var word: String = extract_prompt_subject(prompt_word)
	if word == "":
		return _fail("Введите слово или название врага.")
	var slug: String = slug_override.strip_edges() if slug_override.strip_edges() != "" else EnemyPresets.slugify(word)
	slug = EnemyPresets.slugify(slug)
	if slug == EnemyPresets.BUILTIN_ID:
		return _fail("Встроенный пресет patrol_default перезаписать нельзя. Укажите другое название.")
	var seed_value: int = seed_from_text(word)
	var keywords: Dictionary = parse_keywords(word)
	var mode: String = requested_mode if requested_mode == MODE_KIT_COMPOSITE else MODE_CODE_FAST
	var image: Image = null
	var fallback: bool = false
	var kit_version: String = ""
	if mode == MODE_KIT_COMPOSITE:
		var kit_result: Dictionary = _compose_from_kits(seed_value, keywords)
		kit_version = str(kit_result.get("kit_version", ""))
		if bool(kit_result.get("ok", false)) and kit_result.get("image", null) is Image:
			image = kit_result.image
		else:
			# Заготовок нет или они битые — молча и безопасно уходим в CODE_FAST.
			fallback = true
			mode = MODE_CODE_FAST
	if image == null:
		image = _draw_code_fast(seed_value, keywords)
		_apply_unified_outline(image, Color(keywords_palette(keywords).dark))
	DirAccess.make_dir_recursive_absolute(SPRITE_DIR)
	var path: String = "%s/%s.png" % [SPRITE_DIR, slug]
	var save_error: int = image.save_png(path)
	if save_error != OK:
		return _fail("Не удалось сохранить спрайт в %s (код %d)." % [path, save_error])
	return {
		"ok": true,
		"path": path,
		"mode": mode,
		"requested_mode": requested_mode,
		"prompt_word": word,
		"seed": seed_value,
		"kit_version": kit_version if mode == MODE_KIT_COMPOSITE else "",
		"fallback": fallback,
		"error": "",
	}


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "path": "", "mode": "", "requested_mode": "", "prompt_word": "", "seed": 0, "kit_version": "", "fallback": false, "error": message}


static func keywords_palette(keywords: Dictionary) -> Dictionary:
	var element: String = str(keywords.get("element", "default"))
	return ELEMENT_PALETTES.get(element, ELEMENT_PALETTES["default"])


static func _color(hex: String) -> Color:
	return Color.html(hex) if Color.html_is_valid(hex) else Color("#fb7185")


# ---------------------------------------------------------------------------
# Режим 1: быстрый кодовый генератор
# ---------------------------------------------------------------------------

static func _draw_code_fast(seed_value: int, keywords: Dictionary) -> Image:
	var size: int = CANVAS_SIZE
	var image: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var palette: Dictionary = keywords_palette(keywords)
	var primary: Color = _color(str(palette.primary))
	var secondary: Color = _color(str(palette.secondary))
	var accent: Color = _color(str(palette.accent))
	var dark: Color = _color(str(palette.dark))
	var outline: Color = Color("#0b1220")
	var role: String = str(keywords.get("role", "walker"))
	var floating: bool = bool(keywords.get("floating", false))
	var has_shield: bool = bool(keywords.get("shield", false))
	var has_spear: bool = bool(keywords.get("spear", false))
	var has_horns: bool = bool(keywords.get("horns", false))
	var has_cape: bool = bool(keywords.get("cape", false))
	var cx: int = 64

	# Детерминированные вариации формы.
	var body_rx: int = 21 + (seed_value % 6)
	var body_ry: int = 27 + ((seed_value / 7) % 6)
	var cy: int = 76 if not floating else 72
	var head_r: int = 17 + ((seed_value / 13) % 4)
	var head_y: int = cy - body_ry - 4
	var eye_style: int = seed_value % 3

	# Плащ/крылья за спиной.
	if has_cape:
		var cape_color: Color = dark.lerp(primary, 0.25)
		if floating:
			_fill_triangle(image, Vector2i(cx - body_rx - 4, cy - 8), Vector2i(cx - 42, cy + 30), Vector2i(cx - 6, cy + 18), cape_color)
			_fill_triangle(image, Vector2i(cx + body_rx + 4, cy - 8), Vector2i(cx + 42, cy + 30), Vector2i(cx + 6, cy + 18), cape_color)
		else:
			_fill_ellipse(image, cx, cy + 8, body_rx + 9, body_ry + 8, cape_color)

	# Нижняя часть: ноги или парящий хвост.
	if floating:
		_fill_ellipse(image, cx, cy + body_ry + 4, body_rx - 6, 10, dark.lerp(primary, 0.35))
		_fill_ellipse(image, cx, cy + body_ry + 12, body_rx - 13, 7, primary.darkened(0.15))
	else:
		_fill_ellipse(image, cx - 12, cy + body_ry + 2, 8, 11, dark.lerp(primary, 0.15))
		_fill_ellipse(image, cx + 12, cy + body_ry + 2, 8, 11, dark.lerp(primary, 0.15))
		_fill_ellipse(image, cx - 12, cy + body_ry + 10, 10, 5, outline.lerp(primary, 0.2))
		_fill_ellipse(image, cx + 12, cy + body_ry + 10, 10, 5, outline.lerp(primary, 0.2))

	# Тело и световая подсветка.
	_fill_ellipse(image, cx, cy, body_rx, body_ry, primary)
	_fill_ellipse(image, cx - 6, cy - 7, maxi(body_rx - 10, 6), maxi(body_ry - 12, 6), primary.lightened(0.18))
	_fill_ellipse(image, cx, cy + 10, body_rx - 6, 8, secondary.darkened(0.10))
	# Пояс/эмблема элемента.
	_fill_ellipse(image, cx, cy + 4, 5, 5, accent)

	# Голова.
	_fill_ellipse(image, cx, head_y, head_r, head_r - 2, primary.lightened(0.06))
	_fill_ellipse(image, cx - 4, head_y - 5, maxi(head_r - 9, 4), maxi(head_r - 10, 3), primary.lightened(0.25))

	# Рога.
	if has_horns or (seed_value % 5) == 0:
		var horn_color: Color = accent.darkened(0.25)
		_fill_triangle(image, Vector2i(cx - head_r + 2, head_y - 8), Vector2i(cx - head_r - 8, head_y - 28), Vector2i(cx - head_r + 8, head_y - 14), horn_color)
		_fill_triangle(image, Vector2i(cx + head_r - 2, head_y - 8), Vector2i(cx + head_r + 8, head_y - 28), Vector2i(cx + head_r - 8, head_y - 14), horn_color)

	# Огненный/ледяной гребень.
	if str(keywords.get("element", "")) in ["fire", "ice", "lightning"]:
		var crest_color: Color = secondary if str(keywords.get("element", "")) != "fire" else accent
		for index in range(3):
			var ox: int = (index - 1) * 8
			_fill_triangle(image, Vector2i(cx + ox - 5, head_y - head_r + 3), Vector2i(cx + ox, head_y - head_r - 9 - index * 2), Vector2i(cx + ox + 5, head_y - head_r + 3), crest_color)

	# Корона/шлем.
	if bool(keywords.get("crown", false)):
		_fill_rect(image, cx - head_r + 2, head_y - head_r - 3, head_r * 2 - 4, 5, accent)
		for index in range(3):
			var tx: int = cx - head_r + 5 + index * (head_r - 5)
			_fill_triangle(image, Vector2i(tx - 4, head_y - head_r - 2), Vector2i(tx, head_y - head_r - 13), Vector2i(tx + 4, head_y - head_r - 2), accent)

	# Визор и глаза.
	var visor_color: Color = Color("#111827").lerp(dark, 0.35)
	_fill_rect(image, cx - head_r + 4, head_y - 5, head_r * 2 - 8, 9, visor_color)
	if eye_style == 0:
		_fill_ellipse(image, cx - 7, head_y - 1, 5, 3, accent)
		_fill_ellipse(image, cx + 7, head_y - 1, 5, 3, accent)
		_fill_ellipse(image, cx - 7, head_y - 1, 2, 2, Color.WHITE)
		_fill_ellipse(image, cx + 7, head_y - 1, 2, 2, Color.WHITE)
	elif eye_style == 1:
		_fill_rect(image, cx - 12, head_y - 3, 24, 4, accent)
		_fill_rect(image, cx - 12, head_y - 3, 24, 2, accent.lightened(0.35))
	else:
		_fill_triangle(image, Vector2i(cx - 13, head_y - 4), Vector2i(cx - 2, head_y), Vector2i(cx - 13, head_y + 4), accent)
		_fill_triangle(image, Vector2i(cx + 13, head_y - 4), Vector2i(cx + 2, head_y), Vector2i(cx + 13, head_y + 4), accent)

	# Щит слева.
	if has_shield:
		var sx: int = cx - body_rx - 12
		var sy: int = cy - 4
		_fill_ellipse(image, sx, sy, 16, 23, secondary.darkened(0.18))
		_fill_ellipse(image, sx, sy, 12, 19, secondary)
		_fill_ellipse(image, sx, sy, 7, 11, primary)
		if (seed_value % 2) == 0:
			_fill_triangle(image, Vector2i(sx, sy - 9), Vector2i(sx + 6, sy), Vector2i(sx, sy + 9), accent)
			_fill_triangle(image, Vector2i(sx, sy - 9), Vector2i(sx - 6, sy), Vector2i(sx, sy + 9), accent)
		else:
			_fill_ellipse(image, sx, sy, 5, 5, accent)

	# Копьё справа.
	if has_spear:
		var px: int = cx + body_rx + 10
		_fill_rect(image, px - 2, 18, 4, 98, dark.lerp(secondary, 0.45))
		_fill_rect(image, px - 3, 18, 2, 98, secondary.lightened(0.25))
		_fill_triangle(image, Vector2i(px - 8, 22), Vector2i(px, 4), Vector2i(px + 8, 22), accent)
		_fill_triangle(image, Vector2i(px - 3, 20), Vector2i(px, 8), Vector2i(px + 3, 20), Color.WHITE)

	# Искры/частицы стихии вокруг.
	if str(keywords.get("element", "default")) != "default":
		for index in range(3):
			var angle: float = float(seed_value % 360 + index * 120) * PI / 180.0
			var sa: Vector2i = Vector2i(cx + int(cos(angle) * 46.0), cy + int(sin(angle) * 46.0))
			_fill_ellipse(image, sa.x, sa.y, 2 + (index % 2), 2 + (index % 2), accent)

	return image


# ---------------------------------------------------------------------------
# Режим 2: гибридная сборка из заготовок
# ---------------------------------------------------------------------------

static func _compose_from_kits(seed_value: int, keywords: Dictionary) -> Dictionary:
	var parts: Dictionary = list_kit_parts()
	var bodies: Array = parts.get("bodies", [])
	var heads: Array = parts.get("heads", [])
	if bodies.is_empty() or heads.is_empty():
		return {"ok": false, "image": null, "kit_version": ""}
	var manifest: Dictionary = load_manifest()
	var anchors: Dictionary = _anchors_from_manifest(manifest)
	var canvas: Image = Image.create(CANVAS_SIZE, CANVAS_SIZE, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0, 0, 0, 0))
	var palette: Dictionary = keywords_palette(keywords)
	var primary: Color = _color(str(palette.primary))
	var secondary: Color = _color(str(palette.secondary))
	var accent: Color = _color(str(palette.accent))
	var keywords_cape: bool = bool(keywords.get("cape", false))
	var keywords_shield: bool = bool(keywords.get("shield", false))
	var keywords_spear: bool = bool(keywords.get("spear", false))
	var seed_index: int = seed_value

	# Порядок слоёв: плащ → тело → голова → визор → оружие → щит.
	if keywords_cape and not (parts.get("capes", []) as Array).is_empty():
		_paste_part(canvas, _pick(parts.capes, seed_index + 11), "capes", anchors, darken_tint(primary, 0.45))
	_paste_part(canvas, _pick(bodies, seed_index), "bodies", anchors, primary)
	_paste_part(canvas, _pick(heads, seed_index + 3), "heads", anchors, primary.lightened(0.08))
	var visors: Array = parts.get("visors", [])
	if not visors.is_empty():
		_paste_part(canvas, _pick(visors, seed_index + 5), "visors", anchors, accent)
	var weapons: Array = parts.get("weapons", [])
	if (keywords_spear or not weapons.is_empty()) and not weapons.is_empty():
		_paste_part(canvas, _pick(weapons, seed_index + 7), "weapons", anchors, secondary)
	var shields: Array = parts.get("shields", [])
	if (keywords_shield or not shields.is_empty()) and not shields.is_empty():
		_paste_part(canvas, _pick(shields, seed_index + 9), "shields", anchors, secondary)

	# Градиент по вертикали: низ темнее, верх светлее.
	for y in range(CANVAS_SIZE):
		var factor: float = lerpf(1.12, 0.72, float(y) / float(CANVAS_SIZE - 1))
		for x in range(CANVAS_SIZE):
			var pixel: Color = canvas.get_pixel(x, y)
			if pixel.a > 0.01:
				canvas.set_pixel(x, y, Color(clampf(pixel.r * factor, 0.0, 1.0), clampf(pixel.g * factor, 0.0, 1.0), clampf(pixel.b * factor, 0.0, 1.0), pixel.a))
	# Rim-light: светлые пиксели на верхней/левой кромке силуэта.
	var snapshot: Image = canvas.duplicate()
	for y in range(1, CANVAS_SIZE):
		for x in range(1, CANVAS_SIZE):
			if snapshot.get_pixel(x, y).a <= 0.01:
				continue
			var top_alpha: float = snapshot.get_pixel(x, y - 1).a
			var left_alpha: float = snapshot.get_pixel(x - 1, y).a
			if top_alpha <= 0.01 or left_alpha <= 0.01:
				var pixel: Color = canvas.get_pixel(x, y)
				canvas.set_pixel(x, y, pixel.lightened(0.28))
	_apply_unified_outline(canvas, Color(_color(str(palette.dark))).darkened(0.55))
	var version: String = "1"
	if not manifest.is_empty():
		var raw_version: Variant = manifest.get("version", 1)
		if raw_version is int or raw_version is float:
			version = str(int(round(float(raw_version))))
		else:
			version = str(raw_version)
	return {"ok": true, "image": canvas, "kit_version": "kits_v%s" % version}


static func darken_tint(color: Color, amount: float) -> Color:
	return color.darkened(amount)


static func _pick(list: Array, seed_index: int) -> Dictionary:
	return list[absi(seed_index) % maxi(list.size(), 1)]


static func _paste_part(canvas: Image, part: Dictionary, slot: String, anchors: Dictionary, tint: Color) -> void:
	var image: Image = _load_image(str(part.get("path", "")))
	if image == null:
		return
	image = _normalize_image(image, SLOT_BOXES.get(slot, Vector2i(48, 48)))
	var box: Vector2i = SLOT_BOXES.get(slot, Vector2i(48, 48))
	var anchor: Vector2i = anchors.get(SLOT_ANCHOR.get(slot, "anchor_body"), DEFAULT_ANCHORS.get(SLOT_ANCHOR.get(slot, "anchor_body"), Vector2i(64, 64)))
	var origin: Vector2i = anchor - Vector2i(image.get_width() / 2, image.get_height() / 2)
	var tint_strength: float = 0.45 if slot == "visors" else 0.28
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a <= 0.02:
				continue
			var mixed: Color = pixel.lerp(tint, tint_strength)
			if slot == "visors":
				mixed = mixed.lerp(Color.WHITE, 0.18)
			var dx: int = origin.x + x
			var dy: int = origin.y + y
			if dx < 0 or dy < 0 or dx >= canvas.get_width() or dy >= canvas.get_height():
				continue
			if canvas.get_pixel(dx, dy).a > 0.5:
				# Деталь поверх уже нарисованного: альфа-блендинг.
				var under: Color = canvas.get_pixel(dx, dy)
				canvas.set_pixel(dx, dy, Color(lerpf(under.r, mixed.r, pixel.a), lerpf(under.g, mixed.g, pixel.a), lerpf(under.b, mixed.b, pixel.a), maxf(under.a, pixel.a)))
			else:
				canvas.set_pixel(dx, dy, mixed)
	# Проверка размеров после возможного ресайза.
	if box.x <= 0:
		return


static func _anchors_from_manifest(manifest: Dictionary) -> Dictionary:
	var result: Dictionary = DEFAULT_ANCHORS.duplicate()
	if manifest.is_empty():
		return result
	var raw_anchors: Variant = manifest.get("anchors", null)
	for key in DEFAULT_ANCHORS.keys():
		var value: Variant = manifest.get(key, null)
		if value == null and raw_anchors is Dictionary:
			value = (raw_anchors as Dictionary).get(key, null)
			if value == null:
				value = (raw_anchors as Dictionary).get(str(key).trim_prefix("anchor_"), null)
		if value is Array and (value as Array).size() >= 2:
			result[key] = Vector2i(int(round(float(value[0]))), int(round(float(value[1]))))
	return result


# ---------------------------------------------------------------------------
# Хранилище заготовок
# ---------------------------------------------------------------------------

static func slot_dir(slot: String, root: String = KIT_DIR) -> String:
	return "%s/%s" % [root, slot]


static func is_valid_slot(slot: String) -> bool:
	return KIT_SLOTS.has(slot)


static func list_kit_parts() -> Dictionary:
	## {"bodies": [{"name", "path", "source"}], ...}; user:// важнее res://.
	var result: Dictionary = {}
	for slot in KIT_SLOTS:
		result[slot] = _list_slot(str(slot), KIT_DIR, "user")
		for res_part in _list_slot(str(slot), RES_KIT_DIR, "res"):
			result[slot].append(res_part)
	return result


static func _list_slot(slot: String, root: String, source: String) -> Array:
	var result: Array = []
	var dir: DirAccess = DirAccess.open(slot_dir(slot, root))
	if dir == null:
		return result
	var files: Array = []
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var ext: String = file_name.get_extension().to_lower()
			if ext in ["png", "webp", "jpg", "jpeg"]:
				files.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	files.sort()
	for raw_name in files:
		result.append({
			"name": str(raw_name).get_basename(),
			"path": "%s/%s" % [slot_dir(slot, root), str(raw_name)],
			"source": source,
		})
	return result


static func load_manifest() -> Dictionary:
	## Читает user://enemy_kits/manifest.json, затем res://enemy_kits/manifest.json.
	for root in [KIT_DIR, RES_KIT_DIR]:
		var path: String = "%s/%s" % [root, MANIFEST_NAME]
		if not FileAccess.file_exists(path):
			continue
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var text: String = file.get_as_text()
		file.close()
		var parser: JSON = JSON.new()
		if parser.parse(text) == OK and parser.data is Dictionary:
			return parser.data
	return {}


static func import_kit_files(slot: String, source_paths: Array) -> Dictionary:
	## Копирует и нормализует (обрезка по альфе + вписывание в бокс слота)
	## файлы в user://enemy_kits/<slot>/. Возвращает {"ok", "imported", "errors"}.
	if not is_valid_slot(slot):
		return {"ok": false, "imported": [], "errors": ["Неизвестная категория заготовок: %s" % slot]}
	var target_dir: String = slot_dir(slot, KIT_DIR)
	DirAccess.make_dir_recursive_absolute(target_dir)
	var imported: Array = []
	var errors: Array = []
	for raw_path in source_paths:
		var path: String = str(raw_path)
		var image: Image = _load_image(path)
		if image == null:
			errors.append("Не удалось прочитать файл: %s" % path.get_file())
			continue
		var normalized: Image = _normalize_image(image, SLOT_BOXES.get(slot, Vector2i(48, 48)))
		var base_name: String = EnemyPresets.slugify(path.get_file().get_basename())
		var file_name: String = "%s.png" % base_name
		var counter: int = 2
		while FileAccess.file_exists("%s/%s" % [target_dir, file_name]):
			file_name = "%s_%d.png" % [base_name, counter]
			counter += 1
		var out_path: String = "%s/%s" % [target_dir, file_name]
		if normalized.save_png(out_path) != OK:
			errors.append("Не удалось сохранить заготовку: %s" % file_name)
			continue
		imported.append({"slot": slot, "name": file_name.get_basename(), "path": out_path})
	return {"ok": not imported.is_empty(), "imported": imported, "errors": errors}


static func _load_image(path: String) -> Image:
	if path == "":
		return null
	var image: Image = Image.new()
	if path.begins_with("res://"):
		if not ResourceLoader.exists(path):
			return null
		if image.load(path) == OK and not image.is_empty():
			image.convert(Image.FORMAT_RGBA8)
			return image
		var loaded: Resource = load(path)
		if loaded is Texture2D:
			var tex_image: Image = (loaded as Texture2D).get_image()
			if tex_image != null and not tex_image.is_empty():
				tex_image.convert(Image.FORMAT_RGBA8)
				return tex_image
		return null
	if not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var ext: String = path.get_extension().to_lower()
	var error: int = ERR_UNAVAILABLE
	if ext == "webp":
		error = image.load_webp_from_buffer(bytes)
	elif ext == "jpg" or ext == "jpeg":
		error = image.load_jpg_from_buffer(bytes)
	elif ext == "png":
		error = image.load_png_from_buffer(bytes)
	else:
		error = image.load_png_from_buffer(bytes)
		if error != OK:
			error = image.load_jpg_from_buffer(bytes)
		if error != OK:
			error = image.load_webp_from_buffer(bytes)
	if error != OK or image.is_empty():
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


static func _normalize_image(image: Image, box: Vector2i) -> Image:
	## Обрезка прозрачных полей, вписывание в бокс категории с сохранением
	## пропорций и центрирование на прозрачном холсте размера box.
	var source: Image = image.duplicate()
	source.convert(Image.FORMAT_RGBA8)
	var used: Rect2i = source.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		used = Rect2i(Vector2i.ZERO, source.get_size())
	var trimmed: Image = source.get_region(used)
	var scale_factor: float = minf(float(box.x) / float(maxi(trimmed.get_width(), 1)), float(box.y) / float(maxi(trimmed.get_height(), 1)))
	var target_w: int = maxi(int(round(float(trimmed.get_width()) * scale_factor)), 1)
	var target_h: int = maxi(int(round(float(trimmed.get_height()) * scale_factor)), 1)
	trimmed.resize(target_w, target_h, Image.INTERPOLATE_LANCZOS)
	return trimmed


# ---------------------------------------------------------------------------
# Контур по альфе и примитивы
# ---------------------------------------------------------------------------

static func _apply_unified_outline(image: Image, outline: Color) -> void:
	## Единый тёмный контур: 2 пикселя вокруг непрозрачного силуэта.
	var width: int = image.get_width()
	var height: int = image.get_height()
	var snapshot: Image = image.duplicate()
	var outline_layer: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	outline_layer.fill(Color(outline.r, outline.g, outline.b, 0.0))
	for y in range(height):
		for x in range(width):
			if snapshot.get_pixel(x, y).a > 0.12:
				continue
			var near: bool = false
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					if dx == 0 and dy == 0:
						continue
					if dx * dx + dy * dy > 5:
						continue
					var nx: int = x + dx
					var ny: int = y + dy
					if nx < 0 or ny < 0 or nx >= width or ny >= height:
						continue
					if snapshot.get_pixel(nx, ny).a > 0.12:
						near = true
						break
				if near:
					break
			if near:
				outline_layer.set_pixel(x, y, outline)
	# Контур под силуэтом, чтобы не портить внутренние пиксели.
	for y in range(height):
		for x in range(width):
			var top_pixel: Color = snapshot.get_pixel(x, y)
			if top_pixel.a > 0.01:
				image.set_pixel(x, y, top_pixel)
			else:
				var edge: Color = outline_layer.get_pixel(x, y)
				if edge.a > 0.0:
					image.set_pixel(x, y, edge)
				else:
					image.set_pixel(x, y, Color(0, 0, 0, 0))


static func _set_px(image: Image, x: int, y: int, color: Color) -> void:
	if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
		return
	if color.a >= 0.99:
		image.set_pixel(x, y, color)
		return
	var under: Color = image.get_pixel(x, y)
	var alpha: float = color.a
	var out_a: float = alpha + under.a * (1.0 - alpha)
	if out_a <= 0.001:
		image.set_pixel(x, y, Color(0, 0, 0, 0))
		return
	var r: float = (color.r * alpha + under.r * under.a * (1.0 - alpha)) / out_a
	var g: float = (color.g * alpha + under.g * under.a * (1.0 - alpha)) / out_a
	var b: float = (color.b * alpha + under.b * under.a * (1.0 - alpha)) / out_a
	image.set_pixel(x, y, Color(r, g, b, out_a))


static func _fill_rect(image: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	for py in range(y, y + h):
		for px in range(x, x + w):
			_set_px(image, px, py, color)


static func _fill_ellipse(image: Image, cx: int, cy: int, rx: int, ry: int, color: Color) -> void:
	if rx <= 0 or ry <= 0:
		return
	for py in range(cy - ry, cy + ry + 1):
		for px in range(cx - rx, cx + rx + 1):
			var dx: float = float(px - cx) / float(rx)
			var dy: float = float(py - cy) / float(ry)
			if dx * dx + dy * dy <= 1.0:
				_set_px(image, px, py, color)


static func _fill_triangle(image: Image, a: Vector2i, b: Vector2i, c: Vector2i, color: Color) -> void:
	var min_x: int = mini(a.x, mini(b.x, c.x))
	var max_x: int = maxi(a.x, maxi(b.x, c.x))
	var min_y: int = mini(a.y, mini(b.y, c.y))
	var max_y: int = maxi(a.y, maxi(b.y, c.y))
	for py in range(min_y, max_y + 1):
		for px in range(min_x, max_x + 1):
			if _point_in_triangle(Vector2(px, py), Vector2(a), Vector2(b), Vector2(c)):
				_set_px(image, px, py, color)


static func _point_in_triangle(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var ab: float = (p.x - b.x) * (a.y - b.y) - (a.x - b.x) * (p.y - b.y)
	var bc: float = (p.x - c.x) * (b.y - c.y) - (b.x - c.x) * (p.y - c.y)
	var ca: float = (p.x - a.x) * (c.y - a.y) - (c.x - a.x) * (p.y - a.y)
	var has_neg: bool = ab < 0.0 or bc < 0.0 or ca < 0.0
	var has_pos: bool = ab > 0.0 or bc > 0.0 or ca > 0.0
	return not (has_neg and has_pos)
