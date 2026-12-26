class_name TileBrush
extends RefCounted
## Кисть тайлов из произвольного PNG/WebP-атласа.
## Художник рисует лист целиком, поэтому клетки карты хранят адрес атласа и
## индекс тайла в нём. Размер клетки атласа лежит в JSON рядом с картинкой.

const ASSET_KIND: String = "atlas"
const DEFAULT_TILE_SIZE: int = 48
const MIN_TILE_SIZE: int = 8
const MAX_TILE_SIZE: int = 256

static var _atlas_cache: Dictionary = {}  # путь -> {"texture": Texture2D, "tile_w": int, "tile_h": int}


static func clear_caches() -> void:
	_atlas_cache.clear()


static func size_json_path(image_path: String) -> String:
	## JSON с размером клетки лежит рядом с атласом и называется так же.
	return image_path.get_basename() + ".json"


static func _int_in_range(value: Variant, fallback: int) -> int:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return clampi(int(round(float(value))), MIN_TILE_SIZE, MAX_TILE_SIZE)
	return fallback


static func tile_size_of(image_path: String) -> Vector2i:
	## Размер клетки из JSON; если файла нет или он битый — 48x48.
	var tile_w: int = DEFAULT_TILE_SIZE
	var tile_h: int = DEFAULT_TILE_SIZE
	if image_path == "":
		return Vector2i(tile_w, tile_h)
	var json_path: String = size_json_path(image_path)
	if FileAccess.file_exists(json_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
		if parsed is Dictionary:
			var data: Dictionary = parsed
			tile_w = _int_in_range(data.get("tile_w", DEFAULT_TILE_SIZE), DEFAULT_TILE_SIZE)
			tile_h = _int_in_range(data.get("tile_h", DEFAULT_TILE_SIZE), DEFAULT_TILE_SIZE)
	return Vector2i(tile_w, tile_h)


static func save_tile_size(image_path: String, size: Vector2i) -> bool:
	## Сохраняет {"tile_w":..,"tile_h":..} рядом с атласом.
	if image_path == "":
		return false
	var tile_w: int = clampi(size.x, MIN_TILE_SIZE, MAX_TILE_SIZE)
	var tile_h: int = clampi(size.y, MIN_TILE_SIZE, MAX_TILE_SIZE)
	var json_path: String = size_json_path(image_path)
	var file: FileAccess = FileAccess.open(json_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"tile_w": tile_w, "tile_h": tile_h}))
	file.close()
	_atlas_cache.erase(image_path)
	return true


static func atlas_info(image_path: String) -> Dictionary:
	## {"texture": Texture2D или null, "tile_w": int, "tile_h": int}. Текстура кэшируется.
	if _atlas_cache.has(image_path):
		return _atlas_cache[image_path]
	var size: Vector2i = tile_size_of(image_path)
	var info: Dictionary = {"texture": BackgroundController._load_texture(image_path), "tile_w": size.x, "tile_h": size.y}
	_atlas_cache[image_path] = info
	return info


static func _tile_pos(raw: Variant) -> Vector2i:
	## props.tile = [col, row]; после JSON числа могут прийти как float.
	if raw is Array and (raw as Array).size() >= 2:
		var arr: Array = raw
		if (typeof(arr[0]) == TYPE_INT or typeof(arr[0]) == TYPE_FLOAT) and (typeof(arr[1]) == TYPE_INT or typeof(arr[1]) == TYPE_FLOAT):
			return Vector2i(int(round(float(arr[0]))), int(round(float(arr[1]))))
	return Vector2i(-1, -1)


static func draw_plan(room: RoomData) -> Array:
	## План отрисовки: [текстура, цель, источник, модуляция].
	## Вызовы группируются по атласу, чтобы текстура переключалась реже.
	if room == null or room.view_mode != "map":
		return []
	var back: Dictionary = room.layers.get(GameConfig.LAYER_BACK, {})
	var grouped: Dictionary = {}
	for cell in back.keys():
		var entry: Variant = back[cell]
		if not (entry is Dictionary):
			continue
		if str((entry as Dictionary).get("id", "")) != "map_ground":
			continue
		var props: Dictionary = (entry as Dictionary).get("props", {})
		var atlas_path: String = str(props.get("tile_atlas", ""))
		if atlas_path == "":
			continue
		var tile_pos: Vector2i = _tile_pos(props.get("tile", null))
		if tile_pos.x < 0 or tile_pos.y < 0:
			continue
		var info: Dictionary = atlas_info(atlas_path)
		var texture: Texture2D = info.texture
		if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
			continue
		var tile_w: int = int(info.tile_w)
		var tile_h: int = int(info.tile_h)
		if tile_pos.x * tile_w + tile_w > texture.get_width() or tile_pos.y * tile_h + tile_h > texture.get_height():
			continue
		var cell_size: float = float(GameConfig.CELL_SIZE)
		var c: Vector2i = cell
		var dest: Rect2 = Rect2(Vector2(c) * cell_size, Vector2(cell_size, cell_size))
		var src: Rect2 = Rect2(float(tile_pos.x * tile_w), float(tile_pos.y * tile_h), float(tile_w), float(tile_h))
		if bool(props.get("flip_h", false)):
			# Отрицательная ширина региона зеркалит тайл по горизонтали.
			src.position.x += float(tile_w)
			src.size.x = -float(tile_w)
		var tint_text: String = str(props.get("tint", "#ffffff"))
		var modulate: Color = Color(tint_text) if Color.html_is_valid(tint_text) else Color.WHITE
		modulate.a = clampf(float(props.get("opacity", 1.0)), 0.0, 1.0)
		if not grouped.has(atlas_path):
			grouped[atlas_path] = []
		(grouped[atlas_path] as Array).append([texture, dest, src, modulate])
	var paths: Array = grouped.keys()
	paths.sort()
	var plan: Array = []
	for atlas_path in paths:
		for op in grouped[atlas_path]:
			plan.append(op)
	return plan


static func draw(canvas: CanvasItem, room: RoomData) -> void:
	if canvas == null or room == null or room.view_mode != "map":
		return
	for op in draw_plan(room):
		canvas.draw_texture_rect_region(op[0], op[1], op[2], op[3])
