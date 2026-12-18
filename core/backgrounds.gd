class_name Backgrounds
extends RefCounted
## Запечённые фоны комнат: 6 вариантов с готовым свечением и глубиной.
## Хранятся в assets/backgrounds и растягиваются на размер комнаты.

const ITEMS: Array = [
	{"id": "forest", "title": "Лес", "path": "res://assets/backgrounds/forest.png"},
	{"id": "castle", "title": "Замок", "path": "res://assets/backgrounds/castle.png"},
	{"id": "snow", "title": "Снежная пустошь", "path": "res://assets/backgrounds/snow.png"},
	{"id": "desert", "title": "Пустыня", "path": "res://assets/backgrounds/desert.png"},
	{"id": "sky", "title": "Небо", "path": "res://assets/backgrounds/sky.png"},
	{"id": "dungeon", "title": "Подземелье", "path": "res://assets/backgrounds/dungeon.png"},
]

static var _textures: Dictionary = {}


static func ids() -> Array:
	var result: Array = []
	for item in ITEMS:
		result.append(str(item.id))
	return result


static func is_valid_background(background_id: String) -> bool:
	return background_id == "" or not get_item(background_id).is_empty()


static func get_item(background_id: String) -> Dictionary:
	for item in ITEMS:
		if str(item.id) == background_id:
			return item
	return {}


static func title_of(background_id: String) -> String:
	if background_id == "":
		return "Без фона"
	var item: Dictionary = get_item(background_id)
	return str(item.get("title", background_id)) if not item.is_empty() else background_id


static func path_of(background_id: String) -> String:
	var item: Dictionary = get_item(background_id)
	return str(item.get("path", "")) if not item.is_empty() else ""


static func get_texture(background_id: String) -> Texture2D:
	if background_id == "":
		return null
	if _textures.has(background_id):
		return _textures[background_id]
	var texture: Texture2D = null
	var path: String = path_of(background_id)
	if path != "" and ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is Texture2D:
			texture = loaded
	_textures[background_id] = texture
	return texture
