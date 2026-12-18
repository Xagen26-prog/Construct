class_name InspectorPanel
extends PanelContainer
## Инспектор свойств выбранной детали. Строки строятся из схемы props в реестре:
## числа — «−», слайдер, значение, «+»; enum — выпадающий список; bool — переключатель.
## Изменения сразу уходят в EditorController (Undo/Redo и перерисовка canvas).

var controller: EditorController = null

var _content: VBoxContainer
var _scroll: ScrollContainer
var _rebuild_queued: bool = false
var _drag_active: bool = false
var _drag_key: String = ""
var _built: bool = false


func _ready() -> void:
	name = "InspectorPanel"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 12, GamePalette.STROKE, 1, 10, 10))
	if not _built:
		_build_shell()


func setup(p_controller: EditorController) -> void:
	controller = p_controller
	if controller == null:
		return
	# setup() может прийти до _ready() (панель ещё не в дереве) — строим узлы сразу.
	if not _built:
		_build_shell()
	if not controller.selection_changed.is_connected(_on_selection_changed):
		controller.selection_changed.connect(_on_selection_changed)
	if not controller.room_replaced.is_connected(_on_selection_changed):
		controller.room_replaced.connect(_on_selection_changed)
	_rebuild()


func _build_shell() -> void:
	if _built:
		return
	_built = true
	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	root.add_child(UiKit.label("СВОЙСТВА", 13, GamePalette.TEXT_MUTED))
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(0.0, 100.0)
	root.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	_scroll.add_child(_content)


func _on_selection_changed() -> void:
	if _rebuild_queued:
		return
	_rebuild_queued = true
	call_deferred("_rebuild_deferred")


func _rebuild_deferred() -> void:
	_rebuild_queued = false
	_rebuild()


func _clear_content() -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()


func _rebuild() -> void:
	if _content == null:
		return
	_clear_content()
	_drag_active = false
	_drag_key = ""
	if _scroll != null:
		_scroll.scroll_vertical = 0
	if controller == null:
		_content.add_child(UiKit.label("Нет контроллера.", 14, GamePalette.TEXT_MUTED, true))
		return
	var entry: Variant = controller.get_selected_entry()
	if entry == null or controller.selected_cell == null:
		var hint: Label = UiKit.label("Выберите деталь инструментом «Выделение» в верхней панели, чтобы изменить её свойства.", 14, GamePalette.TEXT_MUTED, true)
		_content.add_child(hint)
		return
	var item_id: String = str(entry.get("id", ""))
	var item: Dictionary = Registry.get_item(item_id)
	if item.is_empty():
		_content.add_child(UiKit.label("Неизвестная деталь: %s" % item_id, 14, GamePalette.DANGER, true))
		return

	var cell: Vector2i = controller.selected_cell
	var title: Label = UiKit.label(str(item.get("name", item_id)), 19, GamePalette.TEXT, true)
	_content.add_child(title)
	var layer_title: String = str(GameConfig.LAYER_TITLES.get(controller.selected_layer, controller.selected_layer))
	var meta: Label = UiKit.label("%s · клетка (%d, %d)" % [layer_title, cell.x, cell.y], 13, GamePalette.TEXT_MUTED, true)
	_content.add_child(meta)
	_content.add_child(UiKit.separator())
	_build_accent_row(cell)

	var props: Array = item.get("props", [])
	if props.is_empty():
		_content.add_child(UiKit.label("У этой детали нет параметров.", 14, GamePalette.TEXT_MUTED, true))
		return
	var values: Dictionary = entry.get("props", {})
	for schema in props:
		if schema is Dictionary:
			_build_prop_row(schema, values.get(str(schema.get("key", "")), schema.get("default")))


func _build_accent_row(cell: Vector2i) -> void:
	## Компактный выбор акцентного эффекта-эмиттера для выбранной клетки.
	## Хранится в метаданных комнаты, в клетки слоёв и JSON-карты не пишется.
	if controller == null or controller.room == null:
		return
	_content.add_child(UiKit.label("Акцентный эффект", 13, GamePalette.TEXT_MUTED, true))
	var option: OptionButton = OptionButton.new()
	option.custom_minimum_size = Vector2(0.0, 48.0)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.focus_mode = Control.FOCUS_NONE
	option.add_item("Нет")
	var ids: Array = [""]
	for fx_id in FxRegistry.accent_presets():
		var preset: Dictionary = FxRegistry.get_preset(str(fx_id))
		option.add_item(str(preset.get("title", fx_id)))
		ids.append(str(fx_id))
	var current: String = str(controller.room.fx_markers.get(cell, ""))
	var selected_index: int = maxi(ids.find(current), 0)
	if option.item_count > 0:
		option.select(selected_index)
	if ids.size() <= 1:
		option.disabled = true
	option.item_selected.connect(_on_accent_selected.bind(cell))
	_content.add_child(option)


func _on_accent_selected(index: int, cell: Vector2i) -> void:
	if controller == null:
		return
	var ids: Array = [""]
	for fx_id in FxRegistry.accent_presets():
		ids.append(str(fx_id))
	if index < 0 or index >= ids.size():
		return
	controller.set_accent_fx(cell, str(ids[index]))


func _build_prop_row(schema: Dictionary, value: Variant) -> void:
	var key: String = str(schema.get("key", ""))
	var type_name: String = str(schema.get("type", "int"))
	var label_text: String = str(schema.get("label", key))

	if type_name == "int" or type_name == "float":
		_content.add_child(UiKit.label(label_text, 13, GamePalette.TEXT_MUTED, true))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_content.add_child(row)

		var minus_button: Button = UiKit.button("−", false, 44, 44)
		minus_button.add_theme_font_size_override("font_size", 22)
		row.add_child(minus_button)

		var slider: HSlider = HSlider.new()
		slider.min_value = float(schema.get("min", 0))
		slider.max_value = float(schema.get("max", 100))
		slider.step = float(schema.get("step", 1))
		slider.value = float(value)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.custom_minimum_size = Vector2(70.0, 44.0)
		slider.focus_mode = Control.FOCUS_NONE
		row.add_child(slider)

		var value_label: Label = UiKit.label(_format_value(schema, value), 15, GamePalette.TEXT)
		value_label.custom_minimum_size = Vector2(46.0, 0.0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value_label)

		var plus_button: Button = UiKit.button("+", false, 44, 44)
		plus_button.add_theme_font_size_override("font_size", 22)
		row.add_child(plus_button)

		# Сигналы подключаются после установки значения, чтобы не создать команду.
		minus_button.pressed.connect(_on_step_pressed.bind(key, schema, slider, -1.0))
		plus_button.pressed.connect(_on_step_pressed.bind(key, schema, slider, 1.0))
		slider.drag_started.connect(_on_slider_drag_started.bind(key))
		slider.value_changed.connect(_on_slider_value_changed.bind(key, schema, value_label))
		slider.drag_ended.connect(_on_slider_drag_ended.bind(key, schema, value_label))

	elif type_name == "enum":
		_content.add_child(UiKit.label(label_text, 13, GamePalette.TEXT_MUTED, true))
		var option: OptionButton = OptionButton.new()
		option.custom_minimum_size = Vector2(0.0, 48.0)
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.focus_mode = Control.FOCUS_NONE
		var selected_index: int = 0
		var options: Array = schema.get("options", [])
		for index in range(options.size()):
			if options[index] is Dictionary:
				option.add_item(str(options[index].get("label", options[index].get("value", ""))))
				if options[index].get("value") == value:
					selected_index = index
		if option.item_count > 0:
			option.select(selected_index)
		option.item_selected.connect(_on_enum_selected.bind(key, schema))
		_content.add_child(option)

	elif type_name == "bool":
		var check: CheckButton = CheckButton.new()
		check.text = label_text
		check.button_pressed = bool(value)
		check.custom_minimum_size = Vector2(0.0, 44.0)
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(_on_bool_toggled.bind(key))
		_content.add_child(check)

	elif type_name == "string":
		_content.add_child(UiKit.label(label_text, 13, GamePalette.TEXT_MUTED, true))
		var edit: LineEdit = LineEdit.new()
		edit.text = str(value)
		edit.max_length = int(schema.get("max_len", 0))
		UiKit.input_height(edit, 48)
		UiKit.fill_width(edit)
		edit.text_submitted.connect(_on_string_submitted.bind(key))
		edit.focus_exited.connect(_on_string_focus_exited.bind(key, edit))
		_content.add_child(edit)


# ---------------------------------------------------------------------------
# Обработчики props
# ---------------------------------------------------------------------------

func _normalize_number(schema: Dictionary, raw_value: float) -> Variant:
	var type_name: String = str(schema.get("type", "int"))
	var min_v: float = float(schema.get("min", raw_value))
	var max_v: float = float(schema.get("max", raw_value))
	if min_v > max_v:
		var swap: float = min_v
		min_v = max_v
		max_v = swap
	var step_v: float = absf(float(schema.get("step", 1.0)))
	if step_v < 0.00001:
		step_v = 1.0
	var clamped: float = clampf(raw_value, min_v, max_v)
	var snapped: float = min_v + round((clamped - min_v) / step_v) * step_v
	snapped = clampf(snapped, min_v, max_v)
	if type_name == "int":
		return int(round(snapped))
	return snapped


func _format_value(schema: Dictionary, value: Variant) -> String:
	var type_name: String = str(schema.get("type", "int"))
	if type_name == "int":
		return str(int(round(float(value))))
	if type_name == "float":
		return str(snappedf(float(value), 0.01))
	if type_name == "bool":
		return "Да" if bool(value) else "Нет"
	if type_name == "enum":
		for option in schema.get("options", []):
			if option is Dictionary and option.get("value") == value:
				return str(option.get("label", option.get("value", "")))
	return str(value)


func _on_slider_drag_started(key: String) -> void:
	_drag_active = true
	_drag_key = key
	if controller != null:
		controller.begin_prop_preview(key)


func _on_slider_value_changed(raw_value: float, key: String, schema: Dictionary, value_label: Label) -> void:
	if controller == null:
		return
	var value: Variant = _normalize_number(schema, raw_value)
	value_label.text = _format_value(schema, value)
	if _drag_active and _drag_key == key:
		# Живое применение: без записи в историю, одна команда — в конце жеста.
		controller.preview_prop(key, value)
	else:
		controller.change_prop(key, value)


func _on_slider_drag_ended(_value_changed: bool, key: String, _schema: Dictionary, _value_label: Label) -> void:
	if controller == null:
		return
	if _drag_key == key:
		controller.commit_prop_preview()
	_drag_active = false
	_drag_key = ""


func _on_step_pressed(key: String, schema: Dictionary, slider: HSlider, direction: float) -> void:
	if controller == null or slider == null:
		return
	_drag_active = false
	_drag_key = ""
	var step_v: float = absf(float(schema.get("step", 1.0)))
	if step_v < 0.00001:
		step_v = 1.0
	var target: Variant = _normalize_number(schema, slider.value + step_v * direction)
	# Установка value вызывает value_changed → change_prop (одна команда).
	slider.value = float(target)


func _on_enum_selected(index: int, key: String, schema: Dictionary) -> void:
	if controller == null:
		return
	var options: Array = schema.get("options", [])
	if index < 0 or index >= options.size() or not (options[index] is Dictionary):
		return
	controller.change_prop(key, options[index].get("value"))


func _on_bool_toggled(pressed: bool, key: String) -> void:
	if controller != null:
		controller.change_prop(key, pressed)


func _on_string_submitted(text: String, key: String) -> void:
	if controller != null:
		controller.change_prop(key, text)


func _on_string_focus_exited(key: String, edit: LineEdit) -> void:
	if controller != null and edit != null:
		controller.change_prop(key, edit.text)
