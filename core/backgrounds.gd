class_name Backgrounds
extends RefCounted
## Встроенных тем фона больше нет: пользователь собирает свой фон сам
## (база + параллакс + пропы) в окне «Фон» и может сохранить его как пресет.
## Здесь остались только константы и совместимые заглушки старого API,
## чтобы старые комнаты с meta.background строкой открывались как «Без фона».

const ITEMS: Array = []
const DEFAULT_FAR_SCROLL_X: float = 0.35
const DEFAULT_FAR_SCROLL_Y: float = 0.03
const DEFAULT_FAR_HEIGHT: float = 0.62


static func ids() -> Array:
	return []


static func is_valid_background(_background_id: String) -> bool:
	return false


static func get_item(_background_id: String) -> Dictionary:
	return {}


static func is_layered(_background_id: String) -> bool:
	return false


static func title_of(_background_id: String) -> String:
	return "Без фона"


static func dir_of(_background_id: String) -> String:
	return ""


static func path_of(_background_id: String) -> String:
	return ""


static func layer_path(_background_id: String, _layer_name: String) -> String:
	return ""


static func asset_paths(_background_id: String) -> Array:
	return []


static func get_texture(_background_id: String) -> Texture2D:
	return null


static func theme_config(_background_id: String) -> Dictionary:
	return {}


static func get_layers(_background_id: String) -> Dictionary:
	return {}
