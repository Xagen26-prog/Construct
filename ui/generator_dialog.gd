class_name GeneratorDialog
extends Control
## Окно генератора забега: seed + «Новый seed», биом, сложность, длина 5..12,
## опциональные двойной прыжок и рывок. «Собрать забег» отдаёт options наверх.

signal generate_requested(options: Dictionary)
signal closed

var _seed_edit: LineEdit
var _biome_option: OptionButton
var _difficulty_option: OptionButton
var _length_slider: HSlider
var _length_label: Label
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

	# --- Биом ---
	root.add_child(UiKit.label("Биом", 13, GamePalette.TEXT_MUTED))
	_biome_option = OptionButton.new()
	_biome_option.custom_minimum_size = Vector2(0.0, 48.0)
	_biome_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_biome_option.focus_mode = Control.FOCUS_NONE
	var default_biome_index: int = 0
	for index in range(GamePalette.BIOME_ORDER.size()):
		var biome_id: String = str(GamePalette.BIOME_ORDER[index])
		_biome_option.add_item(GamePalette.biome_title(biome_id))
		if biome_id == GamePalette.DEFAULT_BIOME:
			default_biome_index = index
	_biome_option.select(default_biome_index)
	root.add_child(_biome_option)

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
	root.add_child(UiKit.label("Длина забега, комнат", 13, GamePalette.TEXT_MUTED))
	var length_row: HBoxContainer = HBoxContainer.new()
	length_row.add_theme_constant_override("separation", 8)
	root.add_child(length_row)
	var less_button: Button = UiKit.button("−", false, 48, 48)
	less_button.add_theme_font_size_override("font_size", 22)
	length_row.add_child(less_button)
	_length_slider = HSlider.new()
	_length_slider.min_value = float(RunGenerator.LENGTH_MIN)
	_length_slider.max_value = float(RunGenerator.LENGTH_MAX)
	_length_slider.step = 1.0
	_length_slider.value = 7.0
	_length_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_length_slider.custom_minimum_size = Vector2(80.0, 44.0)
	_length_slider.focus_mode = Control.FOCUS_NONE
	length_row.add_child(_length_slider)
	var more_button: Button = UiKit.button("+", false, 48, 48)
	more_button.add_theme_font_size_override("font_size", 22)
	length_row.add_child(more_button)
	_length_label = UiKit.label("7 комнат", 15, GamePalette.TEXT)
	_length_label.custom_minimum_size = Vector2(98.0, 0.0)
	_length_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	length_row.add_child(_length_label)
	less_button.pressed.connect(_change_length.bind(-1.0))
	more_button.pressed.connect(_change_length.bind(1.0))
	_length_slider.value_changed.connect(_on_length_changed)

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


func _change_length(delta: float) -> void:
	_length_slider.value = clampf(_length_slider.value + delta, float(RunGenerator.LENGTH_MIN), float(RunGenerator.LENGTH_MAX))


func _on_length_changed(value: float) -> void:
	var count: int = int(round(value))
	_length_label.text = "%d %s" % [count, _rooms_word(count)]


func _rooms_word(count: int) -> String:
	if count % 10 == 1 and count % 100 != 11:
		return "комната"
	if count % 10 >= 2 and count % 10 <= 4 and (count % 100 < 10 or count % 100 >= 20):
		return "комнаты"
	return "комнат"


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
	var options: Dictionary = {
		"seed": seed_text,
		"biome": str(GamePalette.BIOME_ORDER[clampi(_biome_option.selected, 0, GamePalette.BIOME_ORDER.size() - 1)]),
		"difficulty": str(RunGenerator.DIFFICULTY_ORDER[clampi(_difficulty_option.selected, 0, RunGenerator.DIFFICULTY_ORDER.size() - 1)]),
		"length": int(round(_length_slider.value)),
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
