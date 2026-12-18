class_name SafeArea
extends MarginContainer
## Отступы под вырезы и системные панели (Safe Area).
## На мобильном берёт DisplayServer.get_display_safe_area(), на ПК отступы нулевые.


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not get_viewport().size_changed.is_connected(_apply_safe_area):
		get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()


func _apply_safe_area() -> void:
	var left: int = 0
	var top: int = 0
	var right: int = 0
	var bottom: int = 0
	if OS.has_feature("mobile"):
		var window_size: Vector2 = Vector2(DisplayServer.window_get_size())
		var safe: Rect2i = DisplayServer.get_display_safe_area()
		if window_size.x > 0.0 and window_size.y > 0.0 and safe.size.x > 0 and safe.size.y > 0:
			# Переводим пиксели окна в логические единицы viewport (canvas_items).
			var visible: Vector2 = get_viewport().get_visible_rect().size
			var scale_x: float = visible.x / window_size.x
			var scale_y: float = visible.y / window_size.y
			left = maxi(0, int(round(float(safe.position.x) * scale_x)))
			top = maxi(0, int(round(float(safe.position.y) * scale_y)))
			right = maxi(0, int(round(float(window_size.x - float(safe.end.x)) * scale_x)))
			bottom = maxi(0, int(round(float(window_size.y - float(safe.end.y)) * scale_y)))
	add_theme_constant_override("margin_left", left)
	add_theme_constant_override("margin_top", top)
	add_theme_constant_override("margin_right", right)
	add_theme_constant_override("margin_bottom", bottom)
