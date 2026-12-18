class_name GeneratorDialog
extends Control
## Окно генератора забега: seed + «Новый seed», сложность, длина 1..100,
## размер комнат, опциональные двойной прыжок и рывок.
## «Собрать забег» отдаёт options наверх.

signal generate_requested(options: Dictionary)
signal closed

var _seed_edit: LineEdit
var _difficulty_option: OptionButton
var _length_edit: LineEdit
var _width_edit: LineEdit
var _height_edit: LineEdit
var _double_jump_check: CheckButton
var _dash_check: CheckButton
var _error_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_seed_edit.text = RunGenerator.make_seed_text()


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
	panel.custom_minimum_size = Vector2(clampf(viewport_size.x - 28.0, 320.0, 560.0), 0.0)
	center.add_child(panel)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 9)
	panel.add_child(root)

	root.add_child(UiKit.label("Генератор забега", 20, GamePalette.TEXT, true))
	root.add_child(UiKit.label("Одинаковые seed и настройки дают одинаковый забег. Комнаты сшиваются по коннекторам right → left.", 12, GamePalette.TEXT_MUTED, true))

	# --- Seed ---
	root.add_child(UiKit.label("Seed", 13, GamePalette.TEXT_MUTED))
	var seed_row: HBoxContainer = HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	root.add_child(seed_row)
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "например, 481516"
	_seed_edit.clear_button_enabled = true
	UiKit.input_height(_seed_edit, 48)
	UiKit.fill_width(_seed_edit)
	seed_row.add_child(_seed_edit)
	var new_seed_button: Button = UiKit.button("Новый seed", false, 48, 132)
	seed_row.add_child(new_seed_button)
	new_seed_button.pressed.connect(_on_new_seed_pressed)

	# --- Размер комнат ---
	root.add_child(UiKit.label("Размер комнат, клеток (от %d×%d до %d×%d)" % [
		GameConfig.MIN_ROOM_SIZE.x, GameConfig.MIN_ROOM_SIZE.y, GameConfig.MAX_ROOM_SIZE.x, GameConfig.MAX_ROOM_SIZE.y,
	], 13, GamePalette.TEXT_MUTED))
	var size_row: HBoxContainer = HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 8)
	root.add_child(size_row)
	_width_edit = _build_size_edit(size_row, "Ширина", GameConfig.DEFAULT_ROOM_SIZE.x)
	size_row.add_child(UiKit.label("×", 16, GamePalette.TEXT))
	_height_edit = _build_size_edit(size_row, "Высота", GameConfig.DEFAULT_ROOM_SIZE.y)

	# --- Сложность ---
	root.add_child(UiKit.label("Сложность", 13, GamePalette.TEXT_MUTED))
	_difficulty_option = OptionButton.new()
	_difficulty_option.custom_minimum_size = Vector2(0.0, 48.0)
	_difficulty_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_difficulty_option.focus_mode = Control.FOCUS_NONE
	for difficulty_id in RunGenerator.DIFFICULTY_ORDER:
		_difficulty_option.add_item(str(RunGenerator.DIFFICULTY_TITLES.get(difficulty_id, difficulty_id)))
	_difficulty_option.select(1)
	root.add_child(_difficulty_option)

	# --- Длина ---
	root.add_child(UiKit.label("Длина забега, комнат (от %d до %d)" % [RunGenerator.LENGTH_MIN, RunGenerator.LENGTH_MAX], 13, GamePalette.TEXT_MUTED))
	var length_row: HBoxContainer = HBoxContainer.new()
	length_row.add_theme_constant_override("separation", 8)
	root.add_child(length_row)
	var less_button: Button = UiKit.button("−", false, 48, 48)
	less_button.add_theme_font_size_override("font_size", 22)
	length_row.add_child(less_button)
	_length_edit = LineEdit.new()
	_length_edit.text = "7"
	_length_edit.max_length = 3
	_length_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_length_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	UiKit.input_height(_length_edit, 48)
	_length_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	length_row.add_child(_length_edit)
	var more_button: Button = UiKit.button("+", false, 48, 48)
	more_button.add_theme_font_size_override("font_size", 22)
	length_row.add_child(more_button)
	less_button.pressed.connect(_change_length.bind(-1))
	more_button.pressed.connect(_change_length.bind(1))
	_length_edit.text_changed.connect(func(_text: String) -> void: _error_label.visible = false)

	# --- Способности ---
	root.add_child(UiKit.label("Способности игрока", 13, GamePalette.TEXT_MUTED))
	_double_jump_check = CheckButton.new()
	_double_jump_check.text = "Двойной прыжок"
	_double_jump_check.button_pressed = true
	_double_jump_check.custom_minimum_size = Vector2(0.0, 42.0)
	_double_jump_check.focus_mode = Control.FOCUS_NONE
	root.add_child(_double_jump_check)
	_dash_check = CheckButton.new()
	_dash_check.text = "Рывок (разрушает хрупкие плитки)"
	_dash_check.button_pressed = true
	_dash_check.custom_minimum_size = Vector2(0.0, 42.0)
	_dash_check.focus_mode = Control.FOCUS_NONE
	root.add_child(_dash_check)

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
	var generate_button: Button = UiKit.button("Собрать забег", true, 48)
	generate_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	generate_button.pressed.connect(_on_generate_pressed)
	bottom.add_child(generate_button)


func _build_size_edit(parent: HBoxContainer, title: String, value: int) -> LineEdit:
	parent.add_child(UiKit.label(title, 13, GamePalette.TEXT_MUTED))
	var edit: LineEdit = LineEdit.new()
	edit.text = str(value)
	edit.max_length = 3
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	UiKit.input_height(edit, 48)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text_changed.connect(func(_text: String) -> void: _error_label.visible = false)
	parent.add_child(edit)
	return edit


func _parse_size() -> Vector2i:
	var width_text: String = _width_edit.text.strip_edges()
	var height_text: String = _height_edit.text.strip_edges()
	if not width_text.is_valid_int() or not height_text.is_valid_int():
		return Vector2i(-1, -1)
	return Vector2i(int(width_text), int(height_text))


func _change_length(delta: int) -> void:
	var current: int = int(_length_edit.text.strip_edges()) if _length_edit.text.strip_edges().is_valid_int() else 7
	var next: int = clampi(current + delta, RunGenerator.LENGTH_MIN, RunGenerator.LENGTH_MAX)
	_length_edit.text = str(next)
	_error_label.visible = false


func _parse_length() -> int:
	var text: String = _length_edit.text.strip_edges()
	if not text.is_valid_int():
		return -1
	return int(text)


func _on_new_seed_pressed() -> void:
	_seed_edit.text = RunGenerator.make_seed_text()
	_error_label.visible = false


func _on_cancel_pressed() -> void:
	closed.emit()


func _on_generate_pressed() -> void:
	var seed_text: String = _seed_edit.text.strip_edges()
	if seed_text == "":
		seed_text = RunGenerator.make_seed_text()
		_seed_edit.text = seed_text
	var length_value: int = _parse_length()
	if length_value < RunGenerator.LENGTH_MIN or length_value > RunGenerator.LENGTH_MAX:
		show_error("Длина забега должна быть целым числом от %d до %d." % [RunGenerator.LENGTH_MIN, RunGenerator.LENGTH_MAX])
		return
	var room_size: Vector2i = _parse_size()
	if room_size.x < GameConfig.MIN_ROOM_SIZE.x or room_size.x > GameConfig.MAX_ROOM_SIZE.x:
		show_error("Ширина комнат должна быть целым числом от %d до %d." % [GameConfig.MIN_ROOM_SIZE.x, GameConfig.MAX_ROOM_SIZE.x])
		return
	if room_size.y < GameConfig.MIN_ROOM_SIZE.y or room_size.y > GameConfig.MAX_ROOM_SIZE.y:
		show_error("Высота комнат должна быть целым числом от %d до %d." % [GameConfig.MIN_ROOM_SIZE.y, GameConfig.MAX_ROOM_SIZE.y])
		return
	var options: Dictionary = {
		"seed": seed_text,
		"biome": GamePalette.DEFAULT_BIOME,
		"difficulty": str(RunGenerator.DIFFICULTY_ORDER[clampi(_difficulty_option.selected, 0, RunGenerator.DIFFICULTY_ORDER.size() - 1)]),
		"length": length_value,
		"room_width": room_size.x,
		"room_height": room_size.y,
		"double_jump": _double_jump_check.button_pressed,
		"dash": _dash_check.button_pressed,
	}
	_error_label.visible = false
	generate_requested.emit(options)


func show_error(text: String) -> void:
	if _error_label == null:
		return
	_error_label.text = text
	_error_label.visible = text.strip_edges() != ""
