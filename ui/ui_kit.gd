class_name UiKit
extends RefCounted
## Фабрика элементов интерфейса в едином стиле.
## Крупные цели нажатия: кнопки не ниже 48 px, поля ввода 48 px.

static var _circle_cache: Dictionary = {}


static func panel_style(bg: Color = GamePalette.PANEL, radius: int = 10, border: Color = GamePalette.STROKE, border_width: int = 1, margin_h: int = 10, margin_v: int = 10) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.set_border_width_all(border_width)
	style.border_color = border if border_width > 0 else Color(0.0, 0.0, 0.0, 0.0)
	style.content_margin_left = float(margin_h)
	style.content_margin_right = float(margin_h)
	style.content_margin_top = float(margin_v)
	style.content_margin_bottom = float(margin_v)
	return style


static func circle_texture(diameter: int, fill: Color, border: Color, border_width: float = 2.0) -> ImageTexture:
	## Круглая текстура для ползунков и экранных кнопок. Кэшируется по цвету/размеру.
	var key: String = "%d:%s:%s:%s" % [diameter, fill.to_html(), border.to_html(), str(border_width)]
	if _circle_cache.has(key):
		return _circle_cache[key]
	var image: Image = Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	var center: Vector2 = Vector2(float(diameter) * 0.5, float(diameter) * 0.5)
	var radius: float = float(diameter) * 0.5 - 1.0
	for y in range(diameter):
		for x in range(diameter):
			var distance: float = Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(center)
			if distance <= radius:
				if distance >= radius - border_width:
					image.set_pixel(x, y, border)
				else:
					image.set_pixel(x, y, fill)
			else:
				image.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_circle_cache[key] = texture
	return texture


static func label(text: String, size: int = 15, color: Color = GamePalette.TEXT, wrap: bool = false) -> Label:
	var node: Label = Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func style_button(button: Button, accent: bool = false, danger: bool = false, teal: bool = false) -> void:
	var normal: Color = GamePalette.PANEL_ALT
	var hover: Color = GamePalette.PANEL_HOVER
	var pressed: Color = GamePalette.STROKE
	var disabled: Color = GamePalette.PANEL
	var border: Color = GamePalette.STROKE
	var font_color: Color = GamePalette.TEXT
	var font_pressed: Color = GamePalette.ACCENT
	var font_disabled: Color = GamePalette.TEXT_MUTED.darkened(0.15)
	if accent:
		normal = GamePalette.ACCENT
		hover = GamePalette.ACCENT.lightened(0.14)
		pressed = GamePalette.ACCENT_DARK
		disabled = Color("#5b4a2a")
		border = GamePalette.ACCENT.lightened(0.25)
		font_color = Color("#1a1206")
		font_pressed = Color("#fff7e6")
		font_disabled = Color("#a89b86")
	elif teal:
		normal = GamePalette.TEAL_DARK
		hover = Color("#0d9488")
		pressed = Color("#115e59")
		disabled = Color("#1f3d3a")
		border = GamePalette.TEAL
		font_color = GamePalette.TEXT
		font_pressed = GamePalette.TEXT
	elif danger:
		normal = GamePalette.DANGER_DARK
		hover = Color("#b91c1c")
		pressed = Color("#7f1d1d")
		disabled = Color("#3b2424")
		border = GamePalette.DANGER
		font_color = GamePalette.TEXT
		font_pressed = GamePalette.TEXT
	button.add_theme_stylebox_override("normal", panel_style(normal, 4, border, 1, 6, 4))
	button.add_theme_stylebox_override("hover", panel_style(hover, 4, border.lightened(0.2), 1, 6, 4))
	button.add_theme_stylebox_override("pressed", panel_style(pressed, 4, GamePalette.ACCENT if not accent else GamePalette.TEXT, 2, 6, 4))
	button.add_theme_stylebox_override("disabled", panel_style(disabled, 4, border.darkened(0.35), 1, 6, 4))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", font_color)
	button.add_theme_color_override("font_hover_color", font_color.lightened(0.12) if not accent else font_color)
	button.add_theme_color_override("font_pressed_color", font_pressed)
	button.add_theme_color_override("font_hover_pressed_color", font_pressed)
	button.add_theme_color_override("font_disabled_color", font_disabled)
	button.add_theme_color_override("font_focus_color", font_color)


static func button(text: String, accent: bool = false, min_height: int = 48, min_width: int = 0, danger: bool = false, teal: bool = false) -> Button:
	## Плотная кнопка в стиле редактора Godot: чем больше min_height, тем крупнее цель.
	var node: Button = Button.new()
	node.text = text
	node.custom_minimum_size = Vector2(round(float(min_width) * 0.55), round(float(min_height) * 0.55))
	node.add_theme_font_size_override("font_size", 12)
	node.focus_mode = Control.FOCUS_NONE
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	style_button(node, accent, danger, teal)
	return node


static func input_height(node: Control, height: int = 48) -> void:
	node.custom_minimum_size.y = round(float(height) * 0.55)
	if node is LineEdit:
		node.add_theme_font_size_override("font_size", 12)
	elif node is OptionButton:
		node.add_theme_font_size_override("font_size", 12)


static func field(node: Control, height: float = 26.0, font_size: int = 12) -> void:
	## Поле ввода / список / галочка одной плотной высоты, как в инспекторе Godot.
	node.custom_minimum_size.y = height
	node.add_theme_font_size_override("font_size", font_size)


static func fill_width(node: Control) -> void:
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL


static func separator() -> ColorRect:
	var line: ColorRect = ColorRect.new()
	line.color = GamePalette.STROKE
	line.custom_minimum_size = Vector2(1.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func spacer() -> Control:
	var node: Control = Control.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node
