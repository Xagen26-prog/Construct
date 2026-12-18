class_name BackgroundDialog
extends Control
## Модальное окно выбора запечённого фона комнаты.

signal background_selected(background_id: String)
signal closed

var _selected: String = ""


func _init(selected_id: String = "") -> void:
	_selected = selected_id


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	build_ui()


func build_ui() -> void:
	var root: VBoxContainer = VBoxContainer.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	root.custom_minimum_size = Vector2(560.0, 0.0)
	root.offset_left = -280.0
	root.offset_right = 280.0
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 14, GamePalette.STROKE, 1, 16, 14))
	root.add_child(panel)
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)

	content.add_child(UiKit.label("Фон комнаты", 20, GamePalette.TEXT))
	content.add_child(UiKit.label("Фон растягивается на весь размер комнаты и двигается с параллаксом в игре.", 13, GamePalette.TEXT_MUTED))

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(528.0, 360.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)

	_add_choice(grid, "", "Без фона", null)
	for item in Backgrounds.ITEMS:
		_add_choice(grid, str(item.id), str(item.title), Backgrounds.get_texture(str(item.id)))

	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	content.add_child(buttons)
	var close_button: Button = UiKit.button("Закрыть", false, 48)
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(close_button)


func _add_choice(grid: GridContainer, background_id: String, title: String, texture: Texture2D) -> void:
	var is_selected: bool = background_id == _selected
	var button: Button = Button.new()
	button.custom_minimum_size = Vector2(250.0, 128.0)
	button.focus_mode = Control.FOCUS_NONE
	button.toggle_mode = true
	button.button_pressed = is_selected
	button.clip_contents = true
	button.add_theme_stylebox_override("normal", UiKit.panel_style(Color("#132036"), 10, GamePalette.STROKE, 1, 4, 4))
	button.add_theme_stylebox_override("hover", UiKit.panel_style(Color("#1a2c48"), 10, GamePalette.ACCENT, 1, 4, 4))
	button.add_theme_stylebox_override("pressed", UiKit.panel_style(Color("#1d3354"), 10, GamePalette.ACCENT, 2, 4, 4))
	button.add_theme_stylebox_override("focus", UiKit.panel_style(Color("#1a2c48"), 10, GamePalette.ACCENT, 2, 4, 4))
	button.pressed.connect(_on_choice_pressed.bind(background_id))
	grid.add_child(button)

	var box: Control = Control.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(box)

	if texture != null:
		var preview: TextureRect = TextureRect.new()
		preview.texture = texture
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.anchor_right = 1.0
		preview.anchor_bottom = 1.0
		preview.offset_left = 4.0
		preview.offset_top = 4.0
		preview.offset_right = -4.0
		preview.offset_bottom = -4.0
		box.add_child(preview)
	else:
		var fill: ColorRect = ColorRect.new()
		fill.color = GamePalette.ROOM_BG
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.anchor_right = 1.0
		fill.anchor_bottom = 1.0
		fill.offset_left = 4.0
		fill.offset_top = 4.0
		fill.offset_right = -4.0
		fill.offset_bottom = -4.0
		box.add_child(fill)

	var caption: Label = UiKit.label(title, 15, GamePalette.TEXT)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_constant_override("outline_size", 6)
	caption.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.95))
	caption.anchor_right = 1.0
	caption.anchor_bottom = 1.0
	caption.offset_left = 6.0
	caption.offset_top = 6.0
	caption.offset_right = -6.0
	caption.offset_bottom = -8.0
	box.add_child(caption)


func _on_choice_pressed(background_id: String) -> void:
	background_selected.emit(background_id)
