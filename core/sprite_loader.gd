class_name SpriteLoader
extends RefCounted
## Единый загрузчик спрайтов для res:// и user:// (и внешних путей).
## Кэширует текстуры и молча возвращает null при отсутствии или битом файле,
## чтобы вызывающий код мог подставить безопасный фолбэк без ошибок в консоли.

static var _cache: Dictionary = {}
static var _failed: Dictionary = {}
static var _fallback_checked: bool = false
static var _fallback: Texture2D = null
static var _checker: Texture2D = null
static var _checker_checked: bool = false

const DEFAULT_ENEMY_SPRITE: String = "res://registry/icons/walker.svg"


static func resolve_path(path: String) -> String:
	## res://, user:// и абсолютные пути оставляем как есть.
	## Остальные пути считаем относительными к user:// (например "sprites/boss/idle.png").
	var clean: String = path.strip_edges()
	if clean == "":
		return ""
	if clean.begins_with("res://") or clean.begins_with("user://"):
		return clean
	if clean.is_absolute_path():
		return clean
	clean = clean.replace("\\", "/")
	while clean.begins_with("./"):
		clean = clean.substr(2)
	return "user://" + clean


static func load_texture(path: String) -> Texture2D:
	## Возвращает Texture2D или null. Ничего не пишет в консоль при ошибке.
	var clean: String = resolve_path(path)
	if clean == "":
		return null
	if _cache.has(clean):
		return _cache[clean]
	if _failed.has(clean):
		return null
	var texture: Texture2D = _load_internal(clean)
	if texture == null:
		_failed[clean] = true
		return null
	_cache[clean] = texture
	return texture


static func _load_internal(path: String) -> Texture2D:
	if path.begins_with("res://"):
		if not ResourceLoader.exists(path):
			return null
		var loaded: Resource = load(path)
		if loaded is Texture2D:
			return loaded
		return null
	# user://, абсолютные и прочие пути: читаем байты и декодируем Image.
	if not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var image: Image = Image.new()
	var error: int = ERR_UNAVAILABLE
	var ext: String = path.get_extension().to_lower()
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
		return null
	# Normalize to RGBA8 and disable mipmaps for stable repeat under GL Compatibility.
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	return texture


static func fallback_enemy_sprite() -> Texture2D:
	## Стандартный спрайт врага для фолбэка (может быть null, если ресурс недоступен).
	if not _fallback_checked:
		_fallback_checked = true
		_fallback = load_texture(DEFAULT_ENEMY_SPRITE)
	return _fallback


static func resolve_or_fallback(path: String) -> Texture2D:
	var texture: Texture2D = load_texture(path)
	if texture != null:
		return texture
	return fallback_enemy_sprite()


static func fallback_checker() -> Texture2D:
	## Шахматная текстура-заглушка с повтором, для битых/удалённых файлов.
	if _checker_checked:
		return _checker
	_checker_checked = true
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			var c: Color = Color(0.7, 0.7, 0.7, 1.0) if ((x + y) % 2 == 0) else Color(0.3, 0.3, 0.3, 1.0)
			image.set_pixel(x, y, c)
	_checker = ImageTexture.create_from_image(image)
	return _checker


static func clear_cache() -> void:
	_cache.clear()
	_failed.clear()
	_fallback_checked = false
	_fallback = null
	_checker_checked = false
	_checker = null
