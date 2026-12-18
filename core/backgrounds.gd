class_name Backgrounds
extends RefCounted
## Фоны комнат.
## ITEMS с "layered" = true — наборы из трёх слоёв (пиксель-арт):
## base (бесшовный вертикальный градиент), far (дальний силуэт с бесшовным
## повтором по горизонтали) и props (лист из 6 пропов на прозрачном фоне).
## Остальные — готовые запечённые картинки-сцены.

const ITEMS: Array = [
	{"id": "forest", "title": "Лес", "path": "res://assets/backgrounds/forest.png"},
	{"id": "castle", "title": "Замок", "path": "res://assets/backgrounds/castle.png"},
	{"id": "snow", "title": "Снежная пустошь", "path": "res://assets/backgrounds/snow.png"},
	{"id": "desert", "title": "Пустыня", "path": "res://assets/backgrounds/desert.png"},
	{"id": "sky", "title": "Небо", "path": "res://assets/backgrounds/sky.png"},
	{"id": "dungeon", "title": "Подземелье", "path": "res://assets/backgrounds/dungeon.png"},
	{"id": "layers_forest", "title": "Лес — слои", "layered": true, "dir": "res://assets/backgrounds/layers/forest/"},
	{"id": "layers_snow", "title": "Снежная локация", "layered": true, "dir": "res://assets/backgrounds/layers/snow/"},
	{"id": "layers_castle", "title": "Замок — слои", "layered": true, "dir": "res://assets/backgrounds/layers/castle/"},
	{"id": "layers_night", "title": "Звёздная ночь", "layered": true, "dir": "res://assets/backgrounds/layers/night/"},
	{"id": "layers_meadow", "title": "Луг с горами", "layered": true, "dir": "res://assets/backgrounds/layers/meadow/"},
	{"id": "layers_desert", "title": "Пустыня — слои", "layered": true, "dir": "res://assets/backgrounds/layers/desert/"},
]

const LAYER_NAMES: Array = ["base", "far_layer", "props_sheet"]

static var _textures: Dictionary = {}
static var _layers: Dictionary = {}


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


static func is_layered(background_id: String) -> bool:
	var item: Dictionary = get_item(background_id)
	return bool(item.get("layered", false))


static func title_of(background_id: String) -> String:
	if background_id == "":
		return "Без фона"
	var item: Dictionary = get_item(background_id)
	return str(item.get("title", background_id)) if not item.is_empty() else background_id


static func dir_of(background_id: String) -> String:
	var item: Dictionary = get_item(background_id)
	if bool(item.get("layered", false)):
		return str(item.get("dir", ""))
	return ""


static func path_of(background_id: String) -> String:
	## Превью (для запечённого фона это сама картинка, для слоистого — preview.png).
	var item: Dictionary = get_item(background_id)
	if item.is_empty():
		return ""
	if bool(item.get("layered", false)):
		return str(item.get("dir", "")) + "preview.png"
	return str(item.get("path", ""))


static func layer_path(background_id: String, layer_name: String) -> String:
	var dir: String = dir_of(background_id)
	if dir == "":
		return ""
	return "%s%s.png" % [dir, layer_name]


static func asset_paths(background_id: String) -> Array:
	## Файлы, нужные в игре: для запечённого — один, для слоистого — три слоя.
	if background_id == "":
		return []
	if is_layered(background_id):
		var result: Array = []
		for layer_name in LAYER_NAMES:
			result.append(layer_path(background_id, str(layer_name)))
		return result
	var path: String = path_of(background_id)
	return [path] if path != "" else []


static func _load_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var loaded: Resource = load(path)
	return loaded if loaded is Texture2D else null


static func get_texture(background_id: String) -> Texture2D:
	## Текстура для превью в окне выбора фона.
	if background_id == "":
		return null
	if _textures.has(background_id):
		return _textures[background_id]
	var texture: Texture2D = _load_texture(path_of(background_id))
	_textures[background_id] = texture
	return texture


static func get_layers(background_id: String) -> Dictionary:
	## Возвращает {"base", "far", "props"} для слоистого фона или пустой словарь.
	if not is_layered(background_id):
		return {}
	if _layers.has(background_id):
		return _layers[background_id]
	var result: Dictionary = {
		"base": _load_texture(layer_path(background_id, "base")),
		"far": _load_texture(layer_path(background_id, "far_layer")),
		"props": _load_texture(layer_path(background_id, "props_sheet")),
	}
	_layers[background_id] = result
	return result
