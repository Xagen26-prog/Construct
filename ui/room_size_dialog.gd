class_name RoomSizeDialog
extends Control
## Модальное окно изменения размера комнаты: ширина и высота в клетках.
## Поля можно править вручную или кнопками «−» / «+». Пределы — GameConfig.

signal resize_requested(width: int, height: int)
signal closed

var initial_width: int = GameConfig.DEFAULT_ROOM_SIZE.x
var initial_height: int = GameConfig.DEFAULT_ROOM_SIZE.y
var max_size: int = GameConfig.MAX_ROOM_SIZE.x

var _width_edit: LineEdit
var _height_edit: LineEdit
var _error_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_width_edit.text = str(initial_width)
	_height_edit.text = str(initial_height)


func _build() -> void:
	var scrim: ColorRect = ColorRect.new()
	scrim.color = GamePalette.SCRIM
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scrim)

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 14, GamePalette.STROKE, 1, 16, 14))
	var viewport_size: Vector2 = get_viewport_rect().size
	panel.custom_minimum_size = Vector2(clampf(viewport_size.x - 28.0, 320.0, 460.0), 0.0)
	center.add_child(panel)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 9)
	panel.add_child(root)

	root.add_child(UiKit.label("Размер комнаты", 20, GamePalette.TEXT, true))
	root.add_child(UiKit.label("Укажите ширину и высоту в клетках. При уменьшении детали за новыми границами удаляются; отмена вернёт их.", 12, GamePalette.TEXT_MUTED, true))

	_width_edit = _build_size_row(root, "Ширина, клеток")
	_height_edit = _build_size_row(root, "Высота, клеток")

	root.add_child(UiKit.label("Допустимый размер: от %d×%d до %d×%d." % [
		GameConfig.MIN_ROOM_SIZE.x, GameConfig.MIN_ROOM_SIZE.y, max_size, max_size,
	], 12, GamePalette.TEXT_MUTED, true))
	if max_size > 256:
		root.add_child(UiKit.label("Предупреждение: размер больше 256×256 может тормозить на слабых устройствах.", 12, GamePalette.DANGER, true))

	_error_label = UiKit.label("", 13, GamePalette.DANGER, true)
	_error_label.visible = false
	root.add_child(_error_label)

	var bottom: HBoxContainer = HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	root.add_child(bottom)
	var cancel_button: Button = UiKit.button("Отмена", false, 48)
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.pressed.connect(_on_cancel_pressed)
	bottom.add_child(cancel_button)
	var apply_button: Button = UiKit.button("Применить", true, 48)
	apply_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_button.pressed.connect(_on_apply_pressed)
	bottom.add_child(apply_button)


func _build_size_row(parent: VBoxContainer, title: String) -> LineEdit:
	parent.add_child(UiKit.label(title, 13, GamePalette.TEXT_MUTED))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var edit: LineEdit = LineEdit.new()
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.max_length = 3
	edit.placeholder_text = "%d..%d" % [GameConfig.MIN_ROOM_SIZE.x, max_size]
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.focus_mode = Control.FOCUS_ALL
	UiKit.input_height(edit, 48)
	edit.text_changed.connect(_on_size_text_changed)
	row.add_child(edit)
	var minus_button: Button = UiKit.button("−", false, 48, 48)
	minus_button.add_theme_font_size_override("font_size", 22)
	minus_button.pressed.connect(_step_size.bind(edit, -1))
	row.add_child(minus_button)
	var plus_button: Button = UiKit.button("+", false, 48, 48)
	plus_button.add_theme_font_size_override("font_size", 22)
	plus_button.pressed.connect(_step_size.bind(edit, 1))
	row.add_child(plus_button)
	return edit


func _on_size_text_changed(_text: String) -> void:
	if _error_label != null:
		_error_label.visible = false


func _step_size(edit: LineEdit, delta: int) -> void:
	if edit == null:
		return
	var value: int = int(edit.text.strip_edges()) if edit.text.strip_edges().is_valid_int() else GameConfig.MIN_ROOM_SIZE.x
	value = clampi(value + delta, GameConfig.MIN_ROOM_SIZE.x, max_size)
	edit.text = str(value)
	if _error_label != null:
		_error_label.visible = false


func _on_cancel_pressed() -> void:
	closed.emit()


func _on_apply_pressed() -> void:
	var width_text: String = _width_edit.text.strip_edges()
	var height_text: String = _height_edit.text.strip_edges()
	if not width_text.is_valid_int() or not height_text.is_valid_int():
		show_error("Ширина и высота должны быть целыми числами.")
		return
	var new_width: int = int(width_text)
	var new_height: int = int(height_text)
	if new_width < GameConfig.MIN_ROOM_SIZE.x or new_width > max_size:
		show_error("Ширина должна быть от %d до %d клеток." % [GameConfig.MIN_ROOM_SIZE.x, max_size])
		return
	if new_height < GameConfig.MIN_ROOM_SIZE.y or new_height > max_size:
		show_error("Высота должна быть от %d до %d клеток." % [GameConfig.MIN_ROOM_SIZE.y, max_size])
		return
	if new_width == initial_width and new_height == initial_height:
		show_error("Размер не изменился.")
		return
	_error_label.visible = false
	resize_requested.emit(new_width, new_height)


func show_error(text: String) -> void:
	if _error_label == null:
		return
	_error_label.text = text
	_error_label.visible = text.strip_edges() != ""
