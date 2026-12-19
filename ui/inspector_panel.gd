class_name InspectorPanel
extends PanelContainer
## Инспектор свойств выбранной детали. Строки строятся из схемы props в реестре:
## числа — «−», слайдер, значение, «+»; enum — выпадающий список; bool — переключатель.
## Для врага «walker» дополнительно показываются все секции пресета
## (visual, physics, combat, ai, resistances, env_interactions, spawn),
## выбор спрайта и кнопка «Сохранить как пресет».

var controller: EditorController = null

var _content: VBoxContainer
var _scroll: ScrollContainer
var _rebuild_queued: bool = false
var _drag_active: bool = false
var _drag_key: String = ""
var _built: bool = false

var _sprite_dialog: FileDialog = null
var _sprite_preview: TextureRect = null
var _sprite_path_label: Label = null
var _preset_dialog: Control = null
var _kit_dialog: Control = null
var _kit_slot_option: OptionButton = null
var _kit_list_label: Label = null
var _kit_preview_row: HBoxContainer = null
var _kit_file_dialog: FileDialog = null
var _kit_selected_slot: String = "bodies"
var _generate_message: Label = null
var _floor_file_dialog: FileDialog = null
var _floor_file_kind: String = "floor"
var _floor_floor_source: String = ""
var _floor_edge_source: String = ""
var _terrain_file_dialog: FileDialog = null
var _terrain_file_kind: String = "fill"
var _terrain_file_poly_index: int = -1
var _terrain_fill_preview: TextureRect = null
var _terrain_edge_preview: TextureRect = null
var _floor_title_edit: LineEdit = null
var _floor_sprites_message: Label = null
var _floor_floor_preview: TextureRect = null
var _floor_edge_preview: TextureRect = null
var _scroll_context_key: String = ""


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
	if not controller.enemy_presets_changed.is_connected(_on_selection_changed):
		controller.enemy_presets_changed.connect(_on_selection_changed)
	if not controller.history_changed.is_connected(_on_selection_changed):
		controller.history_changed.connect(_on_selection_changed)
	if not controller.grid_changed.is_connected(_on_grid_changed):
		controller.grid_changed.connect(_on_grid_changed)
	if not controller.tool_changed.is_connected(_on_tool_changed):
		controller.tool_changed.connect(_on_tool_changed)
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


func _on_grid_changed(_enabled: bool) -> void:
	_on_selection_changed()


func _on_tool_changed(_tool_id: String) -> void:
	_on_selection_changed()


func _next_scroll_context_key() -> String:
	if controller == null:
		return ""
	var room_id: int = controller.room.get_instance_id() if controller.room != null else 0
	var cell: Vector2i = controller.selected_cell if controller.selected_cell != null else Vector2i(-1, -1)
	return "%d|%s|%d,%d|%s" % [room_id, controller.selected_layer, cell.x, cell.y, controller.tool]


func _rebuild_deferred() -> void:
	_rebuild_queued = false
	_rebuild()


func _restore_scroll_deferred(target: int) -> void:
	## Возвращает прокрутку после пересборки, когда контейнер уже посчитал размеры.
	if target <= 0 or _scroll == null or not is_instance_valid(_scroll):
		return
	if not is_inside_tree():
		_scroll.scroll_vertical = target
		return
	await get_tree().process_frame
	if _scroll != null and is_instance_valid(_scroll):
		_scroll.scroll_vertical = target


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
	_sprite_preview = null
	_sprite_path_label = null
	_floor_title_edit = null
	_floor_sprites_message = null
	_floor_floor_preview = null
	_floor_edge_preview = null
	_terrain_fill_preview = null
	_terrain_edge_preview = null
	# Прокрутка сохраняется при обновлении свойств (базовый пол, Undo и т.п.)
	# и сбрасывается вверх только при смене выделения, комнаты или инструмента.
	var prev_scroll: int = _scroll.scroll_vertical if _scroll != null else 0
	var context_key: String = _next_scroll_context_key()
	var keep_scroll: bool = context_key == _scroll_context_key
	_scroll_context_key = context_key
	var target_scroll: int = prev_scroll if keep_scroll else 0
	if _scroll != null:
		_scroll.scroll_vertical = target_scroll
		call_deferred("_restore_scroll_deferred", target_scroll)
	if controller == null:
		_content.add_child(UiKit.label("Нет контроллера.", 14, GamePalette.TEXT_MUTED, true))
		return
	if _build_floor_section():
		_content.add_child(UiKit.separator())
	if controller.tool == "terrain_polygon" or controller.tool == "terrain_cut":
		_build_terrain_polygon_controls()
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
	var title_text: String = str(item.get("name", item_id))
	if item_id == "walker":
		title_text = "Патрульный: %s" % controller.active_enemy_preset_name()
	var title: Label = UiKit.label(title_text, 19, GamePalette.TEXT, true)
	_content.add_child(title)
	var layer_title: String = str(GameConfig.LAYER_TITLES.get(controller.selected_layer, controller.selected_layer))
	var meta: Label = UiKit.label("%s · клетка (%d, %d)" % [layer_title, cell.x, cell.y], 13, GamePalette.TEXT_MUTED, true)
	_content.add_child(meta)
	_content.add_child(UiKit.separator())
	_build_accent_row(cell)

	if item_id == "walker":
		_build_walker_inspector(item, entry)
		return

	var props: Array = item.get("props", [])
	if props.is_empty():
		_content.add_child(UiKit.label("У этой детали нет параметров.", 14, GamePalette.TEXT_MUTED, true))
		return
	var values: Dictionary = entry.get("props", {})
	for schema in props:
		if schema is Dictionary:
			_build_prop_row(schema, values.get(str(schema.get("key", "")), schema.get("default")))


# ---------------------------------------------------------------------------
# Настройки пола (Mario Maker): тема, базовый пол, сброс, сетка
# ---------------------------------------------------------------------------

func _build_floor_section() -> bool:
	# Свойства пола показываются только для инструментов пола и «сворачиваются»
	# при выборе других инструментов.
	if controller == null or controller.room == null or controller.room.floor_layer == null:
		return false
	if not controller.is_floor_tool():
		return false
	var floor: FloorLayer = controller.room.floor_layer
	_content.add_child(UiKit.label("ПОЛ", 13, GamePalette.TEXT_MUTED, true))
	# Тема пола.
	_content.add_child(UiKit.label("Тема пола", 13, GamePalette.TEXT_MUTED, true))
	var theme_option: OptionButton = OptionButton.new()
	theme_option.custom_minimum_size = Vector2(0.0, 48.0)
	theme_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	theme_option.focus_mode = Control.FOCUS_NONE
	var selected_theme: int = 0
	for index in range(FloorLayer.THEME_ORDER.size()):
		var theme_id: String = str(FloorLayer.THEME_ORDER[index])
		theme_option.add_item(str(FloorLayer.THEME_TITLES.get(theme_id, theme_id)))
		if theme_id == floor.theme_id:
			selected_theme = index
	if theme_option.item_count > 0:
		theme_option.select(selected_theme)
	theme_option.item_selected.connect(_on_floor_theme_selected)
	_content.add_child(theme_option)
	# Выбор общего пола комнаты отдельно от темы.
	_content.add_child(UiKit.label("Общий пол комнаты (отдельно от темы)", 13, GamePalette.TEXT_MUTED, true))
	var look_option: OptionButton = OptionButton.new()
	look_option.custom_minimum_size = Vector2(0.0, 48.0)
	look_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look_option.focus_mode = Control.FOCUS_NONE
	var look_ids: Array = [""]
	look_option.add_item("Как у темы")
	for entry in controller.list_floor_looks():
		if not (entry is Dictionary):
			continue
		var entry_id: String = str(entry.get("id", ""))
		if entry_id == "":
			continue
		look_option.add_item(str(entry.get("title", entry_id)))
		look_ids.append(entry_id)
	var selected_look: int = look_ids.find(floor.floor_id)
	if selected_look < 0:
		selected_look = 0
	if look_option.item_count > 0:
		look_option.select(selected_look)
	look_option.item_selected.connect(_on_floor_look_selected.bind(look_ids))
	_content.add_child(look_option)
	if floor.floor_id != "" and not FloorThemes.is_builtin(floor.floor_id):
		var delete_theme_button: Button = UiKit.button("Удалить тему пола", false, 44)
		delete_theme_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		delete_theme_button.add_theme_font_size_override("font_size", 13)
		delete_theme_button.pressed.connect(_on_floor_delete_theme_pressed)
		_content.add_child(delete_theme_button)
	# Отдельный пол для рисования кистью: меняет только нарисованные клетки.
	_content.add_child(UiKit.label("Пол для рисования кистью", 13, GamePalette.TEXT_MUTED, true))
	var paint_option: OptionButton = OptionButton.new()
	paint_option.custom_minimum_size = Vector2(0.0, 48.0)
	paint_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paint_option.focus_mode = Control.FOCUS_NONE
	var paint_ids: Array = [""]
	paint_option.add_item("Как общий пол (основной)")
	for entry in controller.list_floor_looks():
		if not (entry is Dictionary):
			continue
		var entry_id: String = str(entry.get("id", ""))
		if entry_id == "":
			continue
		paint_option.add_item(str(entry.get("title", entry_id)))
		paint_ids.append(entry_id)
	var selected_paint: int = paint_ids.find(controller.floor_paint_id)
	if selected_paint < 0:
		selected_paint = 0
	if paint_option.item_count > 0:
		paint_option.select(selected_paint)
	paint_option.item_selected.connect(_on_floor_paint_selected.bind(paint_ids))
	_content.add_child(paint_option)
	var paint_hint: Label = UiKit.label("Выберите пол и рисуйте инструментом «Пол»: изменится только эта клетка, тема комнаты останется прежней.", 12, GamePalette.TEXT_MUTED, true)
	paint_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(paint_hint)
	if controller.tool == "floor_piece":
		_build_floor_piece_controls(floor)
	if controller.tool == "floor_carve":
		_build_floor_carve_controls()
	# Свои спрайты пола и кромки -> тема пола.
	_content.add_child(UiKit.label("Свои спрайты: тема пола", 13, GamePalette.TEXT_MUTED, true))
	var floor_hint: Label = UiKit.label(FloorThemes.HINT_TEXT, 12, GamePalette.TEXT_MUTED, true)
	floor_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(floor_hint)
	_floor_title_edit = LineEdit.new()
	_floor_title_edit.placeholder_text = "Название темы пола"
	_floor_title_edit.text = str(FloorLayer.THEME_TITLES.get(floor.theme_id, floor.theme_id))
	_floor_title_edit.max_length = 64
	UiKit.input_height(_floor_title_edit, 44)
	UiKit.fill_width(_floor_title_edit)
	_content.add_child(_floor_title_edit)
	var floor_row: HBoxContainer = HBoxContainer.new()
	floor_row.add_theme_constant_override("separation", 6)
	_content.add_child(floor_row)
	_floor_floor_preview = TextureRect.new()
	_floor_floor_preview.custom_minimum_size = Vector2(48.0, 48.0)
	_floor_floor_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_floor_floor_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	floor_row.add_child(_floor_floor_preview)
	var floor_pick_button: Button = UiKit.button("Спрайт пола…", false, 44)
	floor_pick_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	floor_pick_button.add_theme_font_size_override("font_size", 13)
	floor_pick_button.pressed.connect(_open_floor_file_dialog.bind("floor"))
	floor_row.add_child(floor_pick_button)
	var edge_row: HBoxContainer = HBoxContainer.new()
	edge_row.add_theme_constant_override("separation", 6)
	_content.add_child(edge_row)
	_floor_edge_preview = TextureRect.new()
	_floor_edge_preview.custom_minimum_size = Vector2(48.0, 48.0)
	_floor_edge_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_floor_edge_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	edge_row.add_child(_floor_edge_preview)
	var edge_pick_button: Button = UiKit.button("Кромка…", false, 44)
	edge_pick_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edge_pick_button.add_theme_font_size_override("font_size", 13)
	edge_pick_button.pressed.connect(_open_floor_file_dialog.bind("edge"))
	edge_row.add_child(edge_pick_button)
	var save_theme_button: Button = UiKit.button("Сохранить в тему пола", true, 48)
	save_theme_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_theme_button.add_theme_font_size_override("font_size", 13)
	save_theme_button.pressed.connect(_on_floor_save_theme_pressed)
	_content.add_child(save_theme_button)
	_floor_sprites_message = UiKit.label("", 12, GamePalette.DANGER, true)
	_floor_sprites_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_floor_sprites_message.visible = false
	_content.add_child(_floor_sprites_message)
	_update_floor_source_previews()
	# Базовый пол: строка и включение.
	var base_check: CheckButton = CheckButton.new()
	base_check.text = "Базовый пол включён"
	base_check.button_pressed = floor.enabled_base_floor
	base_check.custom_minimum_size = Vector2(0.0, 44.0)
	base_check.focus_mode = Control.FOCUS_NONE
	base_check.toggled.connect(_on_floor_base_enabled_toggled)
	_content.add_child(base_check)
	_content.add_child(UiKit.label("Строка базового пола (Y): %d" % floor.base_floor_y, 13, GamePalette.TEXT_MUTED, true))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(row)
	var minus_button: Button = UiKit.button("−", false, 44, 44)
	minus_button.add_theme_font_size_override("font_size", 22)
	minus_button.pressed.connect(_on_floor_base_step.bind(-1))
	row.add_child(minus_button)
	var slider: HSlider = HSlider.new()
	slider.min_value = 0.0
	slider.max_value = float(maxi(floor.grid_height - 1, 0))
	slider.step = 1.0
	slider.value = float(floor.base_floor_y)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(70.0, 44.0)
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)
	var value_label: Label = UiKit.label(str(floor.base_floor_y), 15, GamePalette.TEXT)
	value_label.custom_minimum_size = Vector2(30.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	var plus_button: Button = UiKit.button("+", false, 44, 44)
	plus_button.add_theme_font_size_override("font_size", 22)
	plus_button.pressed.connect(_on_floor_base_step.bind(1))
	row.add_child(plus_button)
	slider.value_changed.connect(_on_floor_base_slider_value.bind(value_label))
	slider.drag_ended.connect(_on_floor_base_slider_drag_ended.bind(slider))
	# Сброс до ровной линии.
	var reset_button: Button = UiKit.button("Сбросить пол до ровной линии", false, 48)
	reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_button.pressed.connect(_on_floor_reset_pressed)
	_content.add_child(reset_button)
	# Показ сетки.
	var grid_check: CheckButton = CheckButton.new()
	grid_check.text = "Показывать сетку"
	grid_check.button_pressed = controller.show_grid
	grid_check.custom_minimum_size = Vector2(0.0, 44.0)
	grid_check.focus_mode = Control.FOCUS_NONE
	grid_check.toggled.connect(_on_show_grid_toggled)
	_content.add_child(grid_check)
	return true


func _build_floor_piece_controls(floor: FloorLayer) -> void:
	## Плита пола: размер (доля клетки), угол поворота, выбор и удаление.
	_content.add_child(UiKit.label("Плита пола: размер и поворот", 13, GamePalette.TEXT_MUTED, true))
	var piece_hint: Label = UiKit.label("Клик по пустому месту ставит плиту, клик по плите выбирает её, перетаскивание двигает. Зажмите Shift и ведите мышью — плиты ставятся непрерывно под выбранным углом. Пол берётся из «Пол для рисования кистью».", 12, GamePalette.TEXT_MUTED, true)
	piece_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(piece_hint)
	var current_size: Vector2 = controller.active_floor_piece_size()
	var size_row1: HBoxContainer = HBoxContainer.new()
	size_row1.add_theme_constant_override("separation", 4)
	_content.add_child(size_row1)
	var size_presets1: Array = [
		{"title": "1×1", "size": Vector2(1.0, 1.0)},
		{"title": "½×1", "size": Vector2(0.5, 1.0)},
		{"title": "1×½", "size": Vector2(1.0, 0.5)},
		{"title": "½×½", "size": Vector2(0.5, 0.5)},
	]
	for preset in size_presets1:
		var preset_size: Vector2 = preset.get("size", Vector2.ONE)
		var active: bool = absf(current_size.x - preset_size.x) < 0.01 and absf(current_size.y - preset_size.y) < 0.01
		var size_button: Button = UiKit.button(str(preset.get("title", "?")), active, 40)
		size_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_button.add_theme_font_size_override("font_size", 12)
		size_button.focus_mode = Control.FOCUS_NONE
		size_button.pressed.connect(_on_floor_piece_size_pressed.bind(preset_size))
		size_row1.add_child(size_button)
	var size_row2: HBoxContainer = HBoxContainer.new()
	size_row2.add_theme_constant_override("separation", 4)
	_content.add_child(size_row2)
	var size_presets2: Array = [
		{"title": "¼×¼", "size": Vector2(0.25, 0.25)},
		{"title": "¼×1", "size": Vector2(0.25, 1.0)},
		{"title": "1×¼", "size": Vector2(1.0, 0.25)},
		{"title": "2×½", "size": Vector2(2.0, 0.5)},
	]
	for preset in size_presets2:
		var preset_size2: Vector2 = preset.get("size", Vector2.ONE)
		var active2: bool = absf(current_size.x - preset_size2.x) < 0.01 and absf(current_size.y - preset_size2.y) < 0.01
		var size_button2: Button = UiKit.button(str(preset.get("title", "?")), active2, 40)
		size_button2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_button2.add_theme_font_size_override("font_size", 12)
		size_button2.focus_mode = Control.FOCUS_NONE
		size_button2.pressed.connect(_on_floor_piece_size_pressed.bind(preset_size2))
		size_row2.add_child(size_button2)
	var current_angle: float = controller.active_floor_piece_angle()
	var angle_label: Label = UiKit.label("Угол поворота: %d°" % int(round(current_angle)), 13, GamePalette.TEXT_MUTED, true)
	_content.add_child(angle_label)
	var angle_row: HBoxContainer = HBoxContainer.new()
	angle_row.add_theme_constant_override("separation", 4)
	_content.add_child(angle_row)
	var minus15: Button = UiKit.button("−15°", false, 40)
	minus15.add_theme_font_size_override("font_size", 12)
	minus15.focus_mode = Control.FOCUS_NONE
	minus15.pressed.connect(_on_floor_piece_rotate_pressed.bind(-15.0))
	angle_row.add_child(minus15)
	var angle_slider: HSlider = HSlider.new()
	angle_slider.min_value = -180.0
	angle_slider.max_value = 180.0
	angle_slider.step = 1.0
	angle_slider.value = current_angle
	angle_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	angle_slider.custom_minimum_size = Vector2(60.0, 40.0)
	angle_slider.focus_mode = Control.FOCUS_NONE
	angle_row.add_child(angle_slider)
	var plus15: Button = UiKit.button("+15°", false, 40)
	plus15.add_theme_font_size_override("font_size", 12)
	plus15.focus_mode = Control.FOCUS_NONE
	plus15.pressed.connect(_on_floor_piece_rotate_pressed.bind(15.0))
	angle_row.add_child(plus15)
	angle_slider.value_changed.connect(_on_floor_piece_angle_changed.bind(angle_label))
	angle_slider.drag_ended.connect(_on_floor_piece_angle_drag_ended)
	var fine_row: HBoxContainer = HBoxContainer.new()
	fine_row.add_theme_constant_override("separation", 4)
	_content.add_child(fine_row)
	var fine_steps: Array = [
		{"title": "−45°", "delta": -45.0},
		{"title": "−5°", "delta": -5.0},
		{"title": "0°", "delta": -current_angle},
		{"title": "+5°", "delta": 5.0},
		{"title": "+45°", "delta": 45.0},
	]
	for step in fine_steps:
		var delta: float = float(step.get("delta", 0.0))
		var fine_button: Button = UiKit.button(str(step.get("title", "?")), false, 36)
		fine_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fine_button.add_theme_font_size_override("font_size", 11)
		fine_button.focus_mode = Control.FOCUS_NONE
		fine_button.pressed.connect(_on_floor_piece_set_angle_delta.bind(delta))
		fine_row.add_child(fine_button)
	var preset_row: HBoxContainer = HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 4)
	_content.add_child(preset_row)
	var diagonal_button: Button = UiKit.button("Диагональ 45°", false, 38)
	diagonal_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diagonal_button.add_theme_font_size_override("font_size", 12)
	diagonal_button.focus_mode = Control.FOCUS_NONE
	diagonal_button.pressed.connect(_on_floor_piece_set_angle.bind(45.0))
	preset_row.add_child(diagonal_button)
	var flip_button: Button = UiKit.button("Развернуть на 90°", false, 38)
	flip_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flip_button.add_theme_font_size_override("font_size", 12)
	flip_button.focus_mode = Control.FOCUS_NONE
	flip_button.pressed.connect(_on_floor_piece_rotate_pressed.bind(90.0))
	preset_row.add_child(flip_button)
	if controller.selected_piece_valid():
		var piece: Dictionary = floor.pieces[controller.selected_piece]
		var selected_info: Label = UiKit.label("Выбрана плита: %.2f×%.2f клетки, %d°" % [float(piece.get("w", 1.0)), float(piece.get("h", 1.0)), int(round(float(piece.get("angle", 0.0))))], 12, GamePalette.ACCENT, true)
		selected_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_content.add_child(selected_info)
		var delete_piece_button: Button = UiKit.button("Удалить выбранную плиту", false, 42)
		delete_piece_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		delete_piece_button.add_theme_font_size_override("font_size", 13)
		delete_piece_button.pressed.connect(_on_floor_piece_delete_pressed)
		_content.add_child(delete_piece_button)


func _build_floor_carve_controls() -> void:
	_content.add_child(UiKit.label("Обрезка пола: кромка", 13, GamePalette.TEXT_MUTED, true))
	var carve_hint: Label = UiKit.label("Рисуйте по полу — он вырезается. «Делать кромку» рисует обрыв/кромку на месте выреза; без неё край остаётся гладким.", 12, GamePalette.TEXT_MUTED, true)
	carve_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(carve_hint)
	var carve_check: CheckButton = CheckButton.new()
	carve_check.text = "Делать кромку на месте выреза"
	carve_check.button_pressed = controller.floor_carve_make_edge_enabled()
	carve_check.custom_minimum_size = Vector2(0.0, 44.0)
	carve_check.focus_mode = Control.FOCUS_NONE
	carve_check.toggled.connect(_on_floor_carve_edge_toggled)
	_content.add_child(carve_check)
	# Радиус свободной кисти.
	var radius_label: Label = UiKit.label("Радиус кисти: %.1f клетки" % controller.floor_carve_radius_value(), 13, GamePalette.TEXT_MUTED, true)
	_content.add_child(radius_label)
	var radius_slider: HSlider = HSlider.new()
	radius_slider.min_value = 0.2
	radius_slider.max_value = 3.0
	radius_slider.step = 0.1
	radius_slider.value = controller.floor_carve_radius_value()
	radius_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	radius_slider.custom_minimum_size = Vector2(60.0, 40.0)
	radius_slider.focus_mode = Control.FOCUS_NONE
	radius_slider.value_changed.connect(_on_floor_carve_radius_changed.bind(radius_label))
	radius_slider.drag_ended.connect(_on_floor_carve_radius_drag_ended)
	_content.add_child(radius_slider)


func _build_terrain_polygon_controls() -> void:
	_content.add_child(UiKit.label("Полигон наклонного пола", 13, GamePalette.TEXT_MUTED, true))
	var hint: Label = UiKit.label("Кликайте точки — замкните полигон (клик по первой точке или Enter). Резак: кликайте точки линии реза, Enter — разрезать.", 12, GamePalette.TEXT_MUTED, true)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(hint)
	# Выбор полигона
	var poly_count: int = 0
	if controller.room != null:
		poly_count = controller.room.terrain_polygons.size()
	var sel_label: Label = UiKit.label("Полигонов: %d" % poly_count, 12, GamePalette.TEXT_MUTED, true)
	_content.add_child(sel_label)
	if poly_count > 0:
		var poly_option: OptionButton = OptionButton.new()
		poly_option.custom_minimum_size = Vector2(0.0, 40.0)
		poly_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		poly_option.focus_mode = Control.FOCUS_NONE
		for i in range(poly_count):
			poly_option.add_item("Полигон %d" % (i + 1))
		var sel_idx: int = controller.terrain_polygon_selected
		if sel_idx < 0 or sel_idx >= poly_count:
			sel_idx = 0
		poly_option.select(sel_idx)
		poly_option.item_selected.connect(_on_terrain_poly_selected_changed)
		_content.add_child(poly_option)
	# Свойства выбранного полигона
	if controller.terrain_polygon_selected >= 0 and controller.room != null and controller.terrain_polygon_selected < controller.room.terrain_polygons.size():
		var poly: Dictionary = controller.room.terrain_polygons[controller.terrain_polygon_selected]
		var idx: int = controller.terrain_polygon_selected
		# fill_tint
		var tint_row: HBoxContainer = HBoxContainer.new()
		tint_row.add_theme_constant_override("separation", 6)
		_content.add_child(tint_row)
		tint_row.add_child(UiKit.label("Оттенок:", 12, GamePalette.TEXT_MUTED, false))
		var tint_edit: LineEdit = LineEdit.new()
		tint_edit.text = str(poly.get("fill_tint", "#ffffff"))
		tint_edit.custom_minimum_size = Vector2(120.0, 36.0)
		tint_edit.text_changed.connect(_on_terrain_poly_tint_changed.bind(idx))
		tint_row.add_child(tint_edit)
		# fill_scale
		var scale_label: Label = UiKit.label("Масштаб текстуры: %.2f" % float(poly.get("fill_scale", 1.0)), 12, GamePalette.TEXT_MUTED, true)
		_content.add_child(scale_label)
		var scale_slider: HSlider = HSlider.new()
		scale_slider.min_value = 0.1
		scale_slider.max_value = 4.0
		scale_slider.step = 0.1
		scale_slider.value = float(poly.get("fill_scale", 1.0))
		scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scale_slider.value_changed.connect(_on_terrain_poly_scale_changed.bind(scale_label, idx))
		_content.add_child(scale_slider)
		# Текстура заливки
		var fill_row: HBoxContainer = HBoxContainer.new()
		fill_row.add_theme_constant_override("separation", 6)
		_content.add_child(fill_row)
		_terrain_fill_preview = TextureRect.new()
		_terrain_fill_preview.custom_minimum_size = Vector2(40.0, 40.0)
		_terrain_fill_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_terrain_fill_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_terrain_fill_preview.texture = SpriteLoader.load_texture(str(poly.get("fill_texture_path", "")))
		fill_row.add_child(_terrain_fill_preview)
		var fill_path: LineEdit = LineEdit.new()
		fill_path.text = str(poly.get("fill_texture_path", ""))
		fill_path.placeholder_text = "Путь к текстуре заливки"
		fill_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.input_height(fill_path, 36)
		fill_path.text_changed.connect(_on_terrain_poly_fill_path_changed.bind(idx))
		fill_row.add_child(fill_path)
		var fill_button: Button = UiKit.button("…", false, 36, 36)
		fill_button.pressed.connect(_open_terrain_file_dialog.bind("fill", idx))
		fill_row.add_child(fill_button)
		# use_world_uv
		var uv_check: CheckButton = CheckButton.new()
		uv_check.text = "UV от мировых координат"
		uv_check.button_pressed = bool(poly.get("use_world_uv", true))
		uv_check.toggled.connect(_on_terrain_poly_uv_toggled.bind(idx))
		_content.add_child(uv_check)
		# edge_thickness
		var edge_label: Label = UiKit.label("Толщина кромки: %.1f" % float(poly.get("edge_thickness", 4.0)), 12, GamePalette.TEXT_MUTED, true)
		_content.add_child(edge_label)
		var edge_slider: HSlider = HSlider.new()
		edge_slider.min_value = 1.0
		edge_slider.max_value = 16.0
		edge_slider.step = 1.0
		edge_slider.value = float(poly.get("edge_thickness", 4.0))
		edge_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edge_slider.value_changed.connect(_on_terrain_poly_edge_changed.bind(edge_label, idx))
		_content.add_child(edge_slider)
		# Текстура кромки
		var edge_tex_row: HBoxContainer = HBoxContainer.new()
		edge_tex_row.add_theme_constant_override("separation", 6)
		_content.add_child(edge_tex_row)
		_terrain_edge_preview = TextureRect.new()
		_terrain_edge_preview.custom_minimum_size = Vector2(40.0, 40.0)
		_terrain_edge_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_terrain_edge_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_terrain_edge_preview.texture = SpriteLoader.load_texture(str(poly.get("edge_texture_path", "")))
		edge_tex_row.add_child(_terrain_edge_preview)
		var edge_tex_path: LineEdit = LineEdit.new()
		edge_tex_path.text = str(poly.get("edge_texture_path", ""))
		edge_tex_path.placeholder_text = "Путь к текстуре кромки"
		edge_tex_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.input_height(edge_tex_path, 36)
		edge_tex_path.text_changed.connect(_on_terrain_poly_edge_path_changed.bind(idx))
		edge_tex_row.add_child(edge_tex_path)
		var edge_tex_button: Button = UiKit.button("…", false, 36, 36)
		edge_tex_button.pressed.connect(_open_terrain_file_dialog.bind("edge", idx))
		edge_tex_row.add_child(edge_tex_button)
		# Порог нормали кромки
		var threshold_label: Label = UiKit.label("Порог кромки: %.2f" % float(poly.get("edge_normal_threshold", -0.35)), 12, GamePalette.TEXT_MUTED, true)
		_content.add_child(threshold_label)
		var threshold_slider: HSlider = HSlider.new()
		threshold_slider.min_value = -1.0
		threshold_slider.max_value = 1.0
		threshold_slider.step = 0.05
		threshold_slider.value = float(poly.get("edge_normal_threshold", -0.35))
		threshold_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		threshold_slider.value_changed.connect(_on_terrain_poly_threshold_changed.bind(threshold_label, idx))
		_content.add_child(threshold_slider)
		# collision_enabled
		var coll_check: CheckButton = CheckButton.new()
		coll_check.text = "Коллизия"
		coll_check.button_pressed = bool(poly.get("collision_enabled", true))
		coll_check.toggled.connect(_on_terrain_poly_collision_toggled.bind(idx))
		_content.add_child(coll_check)
		# is_one_way
		var one_way_check: CheckButton = CheckButton.new()
		one_way_check.text = "Односторонний"
		one_way_check.button_pressed = bool(poly.get("is_one_way", false))
		one_way_check.toggled.connect(_on_terrain_poly_oneway_toggled.bind(idx))
		_content.add_child(one_way_check)
	# Толщина реза (для terrain_cut)
	if controller.tool == "terrain_cut":
		var cut_label: Label = UiKit.label("Толщина реза: %.1f" % controller.terrain_cut_width, 12, GamePalette.TEXT_MUTED, true)
		_content.add_child(cut_label)
		var cut_slider: HSlider = HSlider.new()
		cut_slider.min_value = 2.0
		cut_slider.max_value = 32.0
		cut_slider.step = 1.0
		cut_slider.value = controller.terrain_cut_width
		cut_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cut_slider.value_changed.connect(_on_terrain_cut_width_changed.bind(cut_label))
		_content.add_child(cut_slider)

func _on_terrain_poly_tint_changed(value: String, idx: int) -> void:
	if controller == null or controller.room == null or idx < 0 or idx >= controller.room.terrain_polygons.size():
		return
	controller.room.terrain_polygons[idx]["fill_tint"] = value
	controller.data_changed.emit()

func _on_terrain_poly_scale_changed(value: float, label: Label, idx: int) -> void:
	if label != null and is_instance_valid(label):
		label.text = "Масштаб текстуры: %.2f" % value
	if controller == null or controller.room == null or idx < 0 or idx >= controller.room.terrain_polygons.size():
		return
	controller.room.terrain_polygons[idx]["fill_scale"] = value
	controller.data_changed.emit()

func _on_terrain_poly_edge_changed(value: float, label: Label, idx: int) -> void:
	if label != null and is_instance_valid(label):
		label.text = "Толщина кромки: %.1f" % value
	if controller == null or controller.room == null or idx < 0 or idx >= controller.room.terrain_polygons.size():
		return
	controller.room.terrain_polygons[idx]["edge_thickness"] = value
	controller.data_changed.emit()

func _on_terrain_poly_collision_toggled(enabled: bool, idx: int) -> void:
	if controller == null or controller.room == null or idx < 0 or idx >= controller.room.terrain_polygons.size():
		return
	controller.room.terrain_polygons[idx]["collision_enabled"] = enabled
	controller.data_changed.emit()

func _on_terrain_poly_oneway_toggled(enabled: bool, idx: int) -> void:
	if controller == null or controller.room == null or idx < 0 or idx >= controller.room.terrain_polygons.size():
		return
	controller.room.terrain_polygons[idx]["is_one_way"] = enabled
	controller.data_changed.emit()


func _on_terrain_poly_selected_changed(index: int) -> void:
	if controller == null:
		return
	controller.terrain_polygon_selected = index
	_rebuild()


func _on_terrain_poly_fill_path_changed(value: String, idx: int) -> void:
	if controller == null or controller.room == null or idx < 0 or idx >= controller.room.terrain_polygons.size():
		return
	controller.room.terrain_polygons[idx]["fill_texture_path"] = value.strip_edges()
	if _terrain_fill_preview != null and is_instance_valid(_terrain_fill_preview):
		_terrain_fill_preview.texture = SpriteLoader.load_texture(value.strip_edges())
	controller.data_changed.emit()
	controller.selection_changed.emit()


func _on_terrain_poly_edge_path_changed(value: String, idx: int) -> void:
	if controller == null or controller.room == null or idx < 0 or idx >= controller.room.terrain_polygons.size():
		return
	controller.room.terrain_polygons[idx]["edge_texture_path"] = value.strip_edges()
	if _terrain_edge_preview != null and is_instance_valid(_terrain_edge_preview):
		_terrain_edge_preview.texture = SpriteLoader.load_texture(value.strip_edges())
	controller.data_changed.emit()
	controller.selection_changed.emit()


func _on_terrain_poly_uv_toggled(enabled: bool, idx: int) -> void:
	if controller == null or controller.room == null or idx < 0 or idx >= controller.room.terrain_polygons.size():
		return
	controller.room.terrain_polygons[idx]["use_world_uv"] = enabled
	controller.data_changed.emit()


func _on_terrain_poly_threshold_changed(value: float, label: Label, idx: int) -> void:
	if label != null and is_instance_valid(label):
		label.text = "Порог кромки: %.2f" % value
	if controller == null or controller.room == null or idx < 0 or idx >= controller.room.terrain_polygons.size():
		return
	controller.room.terrain_polygons[idx]["edge_normal_threshold"] = value
	controller.data_changed.emit()


func _open_terrain_file_dialog(kind: String, poly_index: int) -> void:
	if controller == null:
		return
	_terrain_file_kind = kind
	_terrain_file_poly_index = poly_index
	if _terrain_file_dialog == null:
		_terrain_file_dialog = FileDialog.new()
		_terrain_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_terrain_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_terrain_file_dialog.filters = PackedStringArray(["*.png ; PNG", "*.webp ; WebP", "*.jpg, *.jpeg ; JPEG"])
		_terrain_file_dialog.use_native_dialog = false
		_terrain_file_dialog.file_selected.connect(_on_terrain_file_selected)
		add_child(_terrain_file_dialog)
	if kind == "edge":
		_terrain_file_dialog.title = "Текстура кромки полигона"
	else:
		_terrain_file_dialog.title = "Текстура заливки полигона"
	_terrain_file_dialog.current_dir = "user://"
	_terrain_file_dialog.popup_centered_ratio(0.7)


func _on_terrain_file_selected(path: String) -> void:
	var clean: String = path.strip_edges()
	if clean == "":
		return
	if controller == null or controller.room == null or _terrain_file_poly_index < 0 or _terrain_file_poly_index >= controller.room.terrain_polygons.size():
		return
	if _terrain_file_kind == "edge":
		controller.room.terrain_polygons[_terrain_file_poly_index]["edge_texture_path"] = clean
	else:
		controller.room.terrain_polygons[_terrain_file_poly_index]["fill_texture_path"] = clean
	controller.data_changed.emit()
	_rebuild()

func _on_terrain_cut_width_changed(value: float, label: Label) -> void:
	if label != null and is_instance_valid(label):
		label.text = "Толщина реза: %.1f" % value
	if controller != null:
		controller.terrain_cut_width = value

func _on_floor_carve_radius_drag_ended(_changed: bool) -> void:
	pass


func _on_floor_carve_edge_toggled(enabled: bool) -> void:
	if controller != null:
		controller.set_floor_carve_make_edge(enabled)


func _on_floor_carve_radius_changed(value: float, label: Label) -> void:
	if label != null and is_instance_valid(label):
		label.text = "Радиус кисти: %.1f клетки" % value
	if controller != null:
		controller.set_floor_carve_radius(value)


func _on_floor_piece_size_pressed(size: Vector2) -> void:
	if controller != null:
		controller.set_floor_piece_size(size)


func _on_floor_piece_rotate_pressed(delta: float) -> void:
	if controller != null:
		controller.rotate_floor_piece(delta)


func _on_floor_piece_set_angle(angle: float) -> void:
	if controller != null:
		controller.set_floor_piece_angle(angle)


func _on_floor_piece_set_angle_delta(delta: float) -> void:
	if controller != null:
		controller.set_floor_piece_angle(controller.active_floor_piece_angle() + delta)


func _on_floor_piece_angle_changed(value: float, label: Label) -> void:
	if label != null and is_instance_valid(label):
		label.text = "Угол поворота: %d°" % int(round(value))
	if controller != null:
		controller.preview_floor_piece_angle(value)


func _on_floor_piece_angle_drag_ended(_changed: bool) -> void:
	if controller != null:
		controller.commit_floor_piece_preview()


func _on_floor_piece_delete_pressed() -> void:
	if controller != null:
		controller.delete_selected_floor_piece()


func _on_floor_theme_selected(index: int) -> void:
	if controller == null or index < 0 or index >= FloorLayer.THEME_ORDER.size():
		return
	controller.set_floor_theme(str(FloorLayer.THEME_ORDER[index]))


func _on_floor_look_selected(index: int, look_ids: Array) -> void:
	if controller == null or index < 0 or index >= look_ids.size():
		return
	controller.set_floor_look(str(look_ids[index]))


func _on_floor_paint_selected(index: int, paint_ids: Array) -> void:
	if controller == null or index < 0 or index >= paint_ids.size():
		return
	controller.set_floor_paint_id(str(paint_ids[index]))


func _open_floor_file_dialog(kind: String) -> void:
	if controller == null:
		return
	_floor_file_kind = kind
	if _floor_file_dialog == null:
		_floor_file_dialog = FileDialog.new()
		_floor_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_floor_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_floor_file_dialog.filters = PackedStringArray(["*.png ; PNG", "*.webp ; WebP", "*.jpg, *.jpeg ; JPEG"])
		_floor_file_dialog.use_native_dialog = false
		_floor_file_dialog.file_selected.connect(_on_floor_file_selected)
		add_child(_floor_file_dialog)
	if kind == "edge":
		_floor_file_dialog.title = "Спрайт кромки — подгонка до 48×16 px"
	else:
		_floor_file_dialog.title = "Спрайт пола — подгонка до 48×48 px"
	_floor_file_dialog.current_dir = "user://"
	_floor_file_dialog.popup_centered_ratio(0.7)


func _on_floor_file_selected(path: String) -> void:
	var clean: String = path.strip_edges()
	if clean == "":
		return
	var check: Dictionary = FloorThemes.validate_sprite(clean, _floor_file_kind)
	if not bool(check.get("ok", false)):
		_set_floor_sprites_message(str(check.get("error", "Не удалось прочитать спрайт.")), true)
		return
	if _floor_file_kind == "edge":
		_floor_edge_source = clean
	else:
		_floor_floor_source = clean
	if bool(check.get("resized", false)):
		var target: Vector2i = FloorThemes.EDGE_SIZE if _floor_file_kind == "edge" else FloorThemes.FLOOR_SIZE
		var original: Vector2i = check.get("original_size", target)
		_set_floor_sprites_message("Спрайт подогнан: %d×%d → %d×%d px." % [original.x, original.y, target.x, target.y], false)
	else:
		_set_floor_sprites_message("")
	_update_floor_source_previews()


func _update_floor_source_previews() -> void:
	if _floor_floor_preview != null and is_instance_valid(_floor_floor_preview):
		_floor_floor_preview.texture = SpriteLoader.load_texture(_floor_floor_source)
	if _floor_edge_preview != null and is_instance_valid(_floor_edge_preview):
		_floor_edge_preview.texture = SpriteLoader.load_texture(_floor_edge_source)


func _set_floor_sprites_message(text: String, is_error: bool = true) -> void:
	if _floor_sprites_message != null and is_instance_valid(_floor_sprites_message):
		_floor_sprites_message.text = text
		_floor_sprites_message.visible = text != ""
		_floor_sprites_message.add_theme_color_override("font_color", GamePalette.DANGER if is_error else GamePalette.TEXT_MUTED)


func _on_floor_save_theme_pressed() -> void:
	if controller == null:
		return
	var title: String = _floor_title_edit.text if _floor_title_edit != null and is_instance_valid(_floor_title_edit) else ""
	var result: Dictionary = controller.save_floor_theme(title, _floor_floor_source, _floor_edge_source)
	if not bool(result.get("ok", false)):
		_set_floor_sprites_message(str(result.get("error", "Не удалось сохранить тему пола.")))
		return
	_set_floor_sprites_message("")
	_floor_floor_source = ""
	_floor_edge_source = ""
	_on_selection_changed()


func _on_floor_delete_theme_pressed() -> void:
	if controller == null or controller.room == null or controller.room.floor_layer == null:
		return
	var result: Dictionary = controller.delete_floor_theme(controller.room.floor_layer.floor_id)
	if not bool(result.get("ok", false)):
		_set_floor_sprites_message(str(result.get("error", "Не удалось удалить тему пола.")))
		return
	_set_floor_sprites_message("")
	_on_selection_changed()


func _on_floor_base_enabled_toggled(enabled: bool) -> void:
	if controller != null:
		controller.set_base_floor_enabled(enabled)


func _on_floor_base_step(direction: int) -> void:
	if controller == null or controller.room == null or controller.room.floor_layer == null:
		return
	controller.set_base_floor_y(controller.room.floor_layer.base_floor_y + direction)


func _on_floor_base_slider_value(raw_value: float, value_label: Label) -> void:
	## Во время перетаскивания меняем только подпись, команда — в конце жеста.
	if value_label != null and is_instance_valid(value_label):
		value_label.text = str(int(round(raw_value)))


func _on_floor_base_slider_drag_ended(_changed: bool, slider: HSlider) -> void:
	if controller == null or slider == null:
		return
	controller.set_base_floor_y(int(round(slider.value)))


func _on_floor_reset_pressed() -> void:
	if controller != null:
		controller.reset_flat_floor()


func _on_show_grid_toggled(enabled: bool) -> void:
	if controller != null:
		controller.set_show_grid(enabled)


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


# ---------------------------------------------------------------------------
# Инспектор врага: экземпляр + все секции пресета
# ---------------------------------------------------------------------------

func _section_header(text: String) -> void:
	_content.add_child(UiKit.separator())
	_content.add_child(UiKit.label(text, 13, GamePalette.TEXT_MUTED, true))


func _build_walker_inspector(item: Dictionary, entry: Dictionary) -> void:
	var values: Dictionary = entry.get("props", {})
	var schemas: Dictionary = item.get("props_by_key", {})

	_section_header("ЭКЗЕМПЛЯР НА КОМНАТЕ")
	# Пресет экземпляра: выбор из списка пресетов.
	_content.add_child(UiKit.label("Пресет экземпляра", 13, GamePalette.TEXT_MUTED, true))
	var preset_option: OptionButton = OptionButton.new()
	preset_option.custom_minimum_size = Vector2(0.0, 48.0)
	preset_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_option.focus_mode = Control.FOCUS_NONE
	var preset_ids: Array = []
	var current_preset: String = str(values.get("preset_id", EnemyPresets.BUILTIN_ID))
	var selected: int = 0
	for info in controller.list_enemy_presets():
		if not (info is Dictionary):
			continue
		preset_ids.append(str(info.get("id", "")))
		var label_text: String = str(info.get("display_name", info.get("id", "")))
		if bool(info.get("is_builtin", false)):
			label_text += " (встроенный)"
		preset_option.add_item(label_text)
		if str(info.get("id", "")) == current_preset:
			selected = preset_option.item_count - 1
	if preset_option.item_count > 0:
		preset_option.select(selected)
	preset_option.item_selected.connect(_on_instance_preset_selected.bind(preset_ids))
	_content.add_child(preset_option)

	for key in ["facing", "wave_index", "spawn_delay", "patrol_points", "override_stats", "drop_override"]:
		var schema: Dictionary = schemas.get(key, {})
		if schema.is_empty():
			continue
		_build_prop_row(schema, values.get(key, schema.get("default")))

	_section_header("ПРЕСЕТ: %s%s" % [
		controller.active_enemy_preset_name().to_upper(),
		" (ВСТРОЕННЫЙ)" if controller.is_active_enemy_preset_builtin() else "",
	])
	_build_walker_sprite_row()
	for section in ["visual", "physics", "combat", "ai", "resistances", "env_interactions", "spawn"]:
		var section_title: String = str(EnemyPresets.SECTION_TITLES.get(section, section))
		_content.add_child(UiKit.label(section_title.to_upper(), 12, GamePalette.TEXT_MUTED, true))
		for def in EnemyPresets.fields_for_section(section):
			var schema: Dictionary = _preset_schema(def)
			var path: String = "%s.%s" % [section, str(def.key)]
			var value: Variant = EnemyPresets.get_nested(controller.enemy_preset_draft.get(section, {}), str(def.key), null)
			_build_prop_row(schema, value, path)

	_content.add_child(UiKit.separator())
	var save_button: Button = UiKit.button("Сохранить как пресет", true, 48)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_open_save_preset_dialog)
	_content.add_child(save_button)


func _preset_schema(def: Dictionary) -> Dictionary:
	var type_name: String = str(def.get("type", "string"))
	var schema: Dictionary = {
		"key": str(def.key),
		"label": str(def.label),
		"type": type_name,
		"default": def.get("default"),
	}
	if type_name == "int" or type_name == "float":
		schema["min"] = def.get("min", 0)
		schema["max"] = def.get("max", 100)
		schema["step"] = def.get("step", 1)
	if type_name == "enum":
		var options: Array = []
		var raw_options: Array = def.get("options", [])
		var labels: Array = def.get("labels", [])
		for index in range(raw_options.size()):
			options.append({
				"value": raw_options[index],
				"label": labels[index] if index < labels.size() else raw_options[index],
			})
		schema["options"] = options
	return schema


func _on_instance_preset_selected(index: int, preset_ids: Array) -> void:
	if controller == null or index < 0 or index >= preset_ids.size():
		return
	var preset_id: String = str(preset_ids[index])
	# Сначала меняем пресет выбранного экземпляра, затем делаем его активным.
	controller.change_prop("preset_id", preset_id)
	controller.select_enemy_preset(preset_id)
	controller.selection_changed.emit()


func _build_walker_sprite_row() -> void:
	_content.add_child(UiKit.label("Спрайт", 13, GamePalette.TEXT_MUTED, true))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_content.add_child(row)
	_sprite_preview = TextureRect.new()
	_sprite_preview.custom_minimum_size = Vector2(72.0, 72.0)
	_sprite_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_sprite_preview)
	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 4)
	row.add_child(right)
	var current_path: String = str(controller.enemy_preset_draft.get("sprite_path", ""))
	_sprite_path_label = UiKit.label(current_path if current_path != "" else "Векторный фолбэк", 12, GamePalette.TEXT_MUTED, true)
	_sprite_path_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	right.add_child(_sprite_path_label)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	right.add_child(buttons)
	var pick_button: Button = UiKit.button("Выбрать…", false, 44)
	pick_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick_button.pressed.connect(_open_sprite_dialog)
	buttons.add_child(pick_button)
	var reset_button: Button = UiKit.button("Сброс", false, 44, 88)
	reset_button.pressed.connect(_on_sprite_reset_pressed)
	buttons.add_child(reset_button)
	var edit: LineEdit = LineEdit.new()
	edit.text = current_path
	edit.placeholder_text = "user://... или res://..."
	UiKit.input_height(edit, 44)
	UiKit.fill_width(edit)
	edit.text_submitted.connect(_on_sprite_path_submitted)
	edit.focus_exited.connect(_on_sprite_path_focus_exited.bind(edit))
	_content.add_child(edit)
	_content.add_child(UiKit.label("Генерация врага по запросу", 13, GamePalette.TEXT_MUTED, true))
	var prompt_row: HBoxContainer = HBoxContainer.new()
	prompt_row.add_theme_constant_override("separation", 6)
	_content.add_child(prompt_row)
	var prompt_edit: LineEdit = LineEdit.new()
	prompt_edit.placeholder_text = "Например: сгенерируй летучую мышь"
	prompt_edit.max_length = 96
	prompt_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.input_height(prompt_edit, 44)
	prompt_row.add_child(prompt_edit)
	var generate_button: Button = UiKit.button("Сгенерировать", true, 44, 130)
	generate_button.add_theme_font_size_override("font_size", 13)
	generate_button.pressed.connect(_on_generate_prompt_pressed.bind(prompt_edit))
	prompt_row.add_child(generate_button)
	prompt_edit.text_submitted.connect(func(_text: String) -> void: _on_generate_prompt_pressed(prompt_edit))
	_generate_message = UiKit.label("", 12, GamePalette.DANGER, true)
	_generate_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_generate_message.visible = false
	_content.add_child(_generate_message)
	var kit_manager: Button = UiKit.button("Менеджер заготовок", false, 44)
	kit_manager.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kit_manager.add_theme_font_size_override("font_size", 13)
	kit_manager.pressed.connect(_open_kit_manager_dialog)
	_content.add_child(kit_manager)
	_update_sprite_preview()


func _on_generate_prompt_pressed(edit: LineEdit) -> void:
	if controller == null or edit == null:
		return
	var text: String = edit.text.strip_edges()
	if text == "":
		_set_generate_message("Введите запрос, например: сгенерируй летучую мышь.")
		return
	var result: Dictionary = controller.generate_enemy_from_prompt(text, "")
	if not bool(result.get("ok", false)):
		_set_generate_message(str(result.get("error", "Не удалось сгенерировать врага.")))
		return
	_set_generate_message("")
	_update_sprite_preview()


func _set_generate_message(text: String) -> void:
	if _generate_message != null and is_instance_valid(_generate_message):
		_generate_message.text = text
		_generate_message.visible = text != ""
	if text != "":
		controller.status_message.emit(text)


# ---------------------------------------------------------------------------
# Менеджер заготовок
# ---------------------------------------------------------------------------

func _close_kit_dialog() -> void:
	if _kit_dialog != null and is_instance_valid(_kit_dialog):
		if _kit_dialog.get_parent() != null:
			_kit_dialog.get_parent().remove_child(_kit_dialog)
		_kit_dialog.queue_free()
	_kit_dialog = null
	_kit_slot_option = null
	_kit_list_label = null
	_kit_preview_row = null


func _open_kit_manager_dialog() -> void:
	if controller == null:
		return
	_close_kit_dialog()
	var overlay: Control = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 250
	_kit_dialog = overlay
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(360.0, 0.0)
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 14, GamePalette.STROKE, 1, 16, 16))
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(UiKit.label("Менеджер заготовок", 18, GamePalette.TEXT, true))
	var hint: Label = UiKit.label("PNG/WebP/JPG. Базовый холст 128×128, детали центрируются по якорям. Формат: user://enemy_kits/<slot>/; якоря можно задать в user://enemy_kits/manifest.json (anchors: anchor_body, anchor_head, anchor_visor, anchor_weapon, anchor_shield, anchor_cape).", 12, GamePalette.TEXT_MUTED, true)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	box.add_child(UiKit.label("Категория", 13, GamePalette.TEXT_MUTED, true))
	_kit_slot_option = OptionButton.new()
	_kit_slot_option.custom_minimum_size = Vector2(0.0, 48.0)
	_kit_slot_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kit_slot_option.focus_mode = Control.FOCUS_NONE
	for slot in EnemySpriteGenerator.KIT_SLOTS:
		var slot_id: String = str(slot)
		_kit_slot_option.add_item("%s (%s)" % [str(EnemySpriteGenerator.SLOT_TITLES.get(slot_id, slot_id)), slot_id])
	_kit_slot_option.select(maxi(EnemySpriteGenerator.KIT_SLOTS.find(_kit_selected_slot), 0))
	_kit_slot_option.item_selected.connect(_on_kit_slot_selected)
	box.add_child(_kit_slot_option)
	_kit_list_label = UiKit.label("", 13, GamePalette.TEXT, true)
	_kit_list_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_kit_list_label)
	_kit_preview_row = HBoxContainer.new()
	_kit_preview_row.add_theme_constant_override("separation", 6)
	box.add_child(_kit_preview_row)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	box.add_child(buttons)
	var load_button: Button = UiKit.button("Загрузить заготовки...", true, 48)
	load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_button.add_theme_font_size_override("font_size", 13)
	load_button.pressed.connect(_open_kit_file_dialog)
	buttons.add_child(load_button)
	var close_button: Button = UiKit.button("Закрыть", false, 48)
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button.pressed.connect(_close_kit_dialog)
	buttons.add_child(close_button)
	_root_control().add_child(overlay)
	_refresh_kit_manager()


func _on_kit_slot_selected(index: int) -> void:
	if index < 0 or index >= EnemySpriteGenerator.KIT_SLOTS.size():
		return
	_kit_selected_slot = str(EnemySpriteGenerator.KIT_SLOTS[index])
	_refresh_kit_manager()


func _refresh_kit_manager() -> void:
	if _kit_list_label == null or _kit_preview_row == null:
		return
	var all_parts: Dictionary = EnemySpriteGenerator.list_kit_parts()
	var parts: Array = all_parts.get(_kit_selected_slot, [])
	var names: Array = []
	for part in parts:
		if part is Dictionary:
			names.append(str(part.get("name", "")))
	if names.is_empty():
		_kit_list_label.text = "Категория «%s»: заготовок нет (user://enemy_kits/%s/)." % [str(EnemySpriteGenerator.SLOT_TITLES.get(_kit_selected_slot, _kit_selected_slot)), _kit_selected_slot]
	else:
		_kit_list_label.text = "Категория «%s»: %d шт. — %s" % [str(EnemySpriteGenerator.SLOT_TITLES.get(_kit_selected_slot, _kit_selected_slot)), parts.size(), ", ".join(names.slice(0, 6))]
	for child in _kit_preview_row.get_children():
		_kit_preview_row.remove_child(child)
		child.queue_free()
	for part in parts.slice(0, 4):
		if not (part is Dictionary):
			continue
		var thumb: TextureRect = TextureRect.new()
		thumb.custom_minimum_size = Vector2(48.0, 48.0)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.texture = SpriteLoader.load_texture(str(part.get("path", "")))
		_kit_preview_row.add_child(thumb)


func _open_kit_file_dialog() -> void:
	if _kit_file_dialog == null:
		_kit_file_dialog = FileDialog.new()
		_kit_file_dialog.title = "Загрузить заготовки"
		_kit_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
		_kit_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_kit_file_dialog.filters = PackedStringArray(["*.png ; PNG", "*.webp ; WebP", "*.jpg, *.jpeg ; JPEG"])
		_kit_file_dialog.use_native_dialog = false
		_kit_file_dialog.files_selected.connect(_on_kit_files_selected)
		add_child(_kit_file_dialog)
	_kit_file_dialog.current_dir = "user://"
	_kit_file_dialog.popup_centered_ratio(0.7)


func _on_kit_files_selected(paths: PackedStringArray) -> void:
	if controller == null:
		return
	var result: Dictionary = EnemySpriteGenerator.import_kit_files(_kit_selected_slot, Array(paths))
	var imported: Array = result.get("imported", [])
	var errors: Array = result.get("errors", [])
	if not imported.is_empty():
		var message: String = "Загружено заготовок: %d → user://enemy_kits/%s/" % [imported.size(), _kit_selected_slot]
		if not errors.is_empty():
			message += " (ошибок: %d)" % errors.size()
		controller.status_message.emit(message)
	elif not errors.is_empty():
		controller.status_message.emit("Не удалось загрузить заготовки: %s" % str(errors[0]))
	_refresh_kit_manager()


func _update_sprite_preview() -> void:
	if _sprite_preview == null or controller == null:
		return
	var path: String = str(controller.enemy_preset_draft.get("sprite_path", ""))
	_sprite_preview.texture = SpriteLoader.resolve_or_fallback(path)
	if _sprite_path_label != null:
		_sprite_path_label.text = path if path != "" else "Векторный фолбэк"


func _open_sprite_dialog() -> void:
	if controller == null:
		return
	if _sprite_dialog == null:
		_sprite_dialog = FileDialog.new()
		_sprite_dialog.title = "Спрайт врага"
		_sprite_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_sprite_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_sprite_dialog.filters = PackedStringArray(["*.png ; PNG", "*.webp ; WebP", "*.jpg, *.jpeg ; JPEG"])
		_sprite_dialog.use_native_dialog = false
		_sprite_dialog.file_selected.connect(_on_sprite_file_selected)
		add_child(_sprite_dialog)
	_sprite_dialog.current_dir = "user://"
	var path: String = str(controller.enemy_preset_draft.get("sprite_path", ""))
	if path.begins_with("user://"):
		_sprite_dialog.current_dir = path.get_base_dir()
	_sprite_dialog.popup_centered_ratio(0.7)


func _on_sprite_file_selected(path: String) -> void:
	_apply_sprite_path(path)


func _on_sprite_reset_pressed() -> void:
	_apply_sprite_path("")


func _on_sprite_path_submitted(text: String) -> void:
	_apply_sprite_path(text.strip_edges())


func _on_sprite_path_focus_exited(edit: LineEdit) -> void:
	if edit == null or controller == null:
		return
	var text: String = edit.text.strip_edges()
	if text != str(controller.enemy_preset_draft.get("sprite_path", "")):
		_apply_sprite_path(text)


func _apply_sprite_path(path: String) -> void:
	if controller == null:
		return
	controller.set_enemy_preset_field("sprite_path", path)
	_update_sprite_preview()
	controller.data_changed.emit()


# ---------------------------------------------------------------------------
# Модальное окно «Сохранить как пресет»
# ---------------------------------------------------------------------------

func _root_control() -> Control:
	var node: Node = self
	var root_control: Control = self
	while node.get_parent() is Control:
		node = node.get_parent()
		root_control = node
	return root_control


func _close_preset_dialog() -> void:
	if _preset_dialog != null and is_instance_valid(_preset_dialog):
		if _preset_dialog.get_parent() != null:
			_preset_dialog.get_parent().remove_child(_preset_dialog)
		_preset_dialog.queue_free()
	_preset_dialog = null


func _open_save_preset_dialog() -> void:
	if controller == null:
		return
	_close_preset_dialog()
	var overlay: Control = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 250
	_preset_dialog = overlay
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(320.0, 0.0)
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 14, GamePalette.STROKE, 1, 16, 16))
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(UiKit.label("Сохранить как пресет", 18, GamePalette.TEXT, true))
	box.add_child(UiKit.label("Имя пресета", 13, GamePalette.TEXT_MUTED, true))
	var name_edit: LineEdit = LineEdit.new()
	var default_name: String = controller.active_enemy_preset_name()
	if controller.is_active_enemy_preset_builtin():
		default_name = "Патрульный"
	name_edit.text = default_name
	UiKit.input_height(name_edit, 48)
	UiKit.fill_width(name_edit)
	box.add_child(name_edit)
	var error_label: Label = UiKit.label("", 13, GamePalette.DANGER, true)
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error_label.visible = false
	box.add_child(error_label)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	box.add_child(buttons)
	var save_button: Button = UiKit.button("Сохранить", true, 48)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(save_button)
	var overwrite_button: Button = UiKit.button("Перезаписать", false, 48)
	overwrite_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overwrite_button.visible = false
	buttons.add_child(overwrite_button)
	var copy_button: Button = UiKit.button("Создать копию", false, 48)
	copy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_button.visible = false
	buttons.add_child(copy_button)
	var cancel_button: Button = UiKit.button("Отмена", false, 48)
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(cancel_button)

	var show_error: Callable = func(text: String, offer_choice: bool) -> void:
		error_label.text = text
		error_label.visible = text != ""
		save_button.visible = not offer_choice
		overwrite_button.visible = offer_choice and not controller.is_active_enemy_preset_builtin()
		copy_button.visible = offer_choice

	var do_save: Callable = func(overwrite: bool, as_copy: bool) -> void:
		var result: Dictionary = controller.save_enemy_preset_as(name_edit.text, overwrite, as_copy)
		if bool(result.get("ok", false)):
			_close_preset_dialog()
			return
		var message: String = str(result.get("error", "Не удалось сохранить пресет."))
		var needs_choice: bool = bool(result.get("needs_choice", false))
		# Для дубликата проверяем, не встроенное ли имя (slug == patrol_default).
		if needs_choice and EnemyPresets.slugify(name_edit.text) == EnemyPresets.BUILTIN_ID:
			needs_choice = false
			message = "Это имя занято встроенным пресетом. Укажите другое имя."
		show_error.call(message, needs_choice)

	name_edit.text_changed.connect(func(_new_text: String) -> void: show_error.call("", false))
	save_button.pressed.connect(func() -> void: do_save.call(false, false))
	overwrite_button.pressed.connect(func() -> void: do_save.call(true, false))
	copy_button.pressed.connect(func() -> void: do_save.call(false, true))
	cancel_button.pressed.connect(_close_preset_dialog)
	overlay.set_meta("close_callable", _close_preset_dialog)
	_root_control().add_child(overlay)
	call_deferred("_focus_preset_name", name_edit)


func _focus_preset_name(name_edit: LineEdit) -> void:
	if name_edit != null and is_instance_valid(name_edit) and name_edit.is_inside_tree():
		name_edit.grab_focus()
		name_edit.select_all()


# ---------------------------------------------------------------------------
# Строки свойств
# ---------------------------------------------------------------------------

func _build_prop_row(schema: Dictionary, value: Variant, preset_path: String = "") -> void:
	var is_preset: bool = preset_path != ""
	var key: String = preset_path if is_preset else str(schema.get("key", ""))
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
		minus_button.pressed.connect(_on_step_pressed.bind(key, schema, slider, -1.0, is_preset))
		plus_button.pressed.connect(_on_step_pressed.bind(key, schema, slider, 1.0, is_preset))
		slider.drag_started.connect(_on_slider_drag_started.bind(key, is_preset))
		slider.value_changed.connect(_on_slider_value_changed.bind(key, schema, value_label, is_preset))
		slider.drag_ended.connect(_on_slider_drag_ended.bind(key, schema, value_label, is_preset))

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
		option.item_selected.connect(_on_enum_selected.bind(key, schema, is_preset))
		_content.add_child(option)

	elif type_name == "bool":
		var check: CheckButton = CheckButton.new()
		check.text = label_text
		check.button_pressed = bool(value)
		check.custom_minimum_size = Vector2(0.0, 44.0)
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(_on_bool_toggled.bind(key, is_preset))
		_content.add_child(check)

	elif type_name == "string":
		_content.add_child(UiKit.label(label_text, 13, GamePalette.TEXT_MUTED, true))
		var edit: LineEdit = LineEdit.new()
		edit.text = str(value)
		edit.max_length = int(schema.get("max_len", 0))
		UiKit.input_height(edit, 48)
		UiKit.fill_width(edit)
		edit.text_submitted.connect(_on_string_submitted.bind(key, is_preset))
		edit.focus_exited.connect(_on_string_focus_exited.bind(key, edit, is_preset))
		_content.add_child(edit)

	elif type_name == "array" or type_name == "dict":
		_content.add_child(UiKit.label(label_text, 13, GamePalette.TEXT_MUTED, true))
		var edit: LineEdit = LineEdit.new()
		edit.text = JSON.stringify(value if value != null else ([] if type_name == "array" else {}))
		UiKit.input_height(edit, 48)
		UiKit.fill_width(edit)
		edit.text_submitted.connect(_on_json_submitted.bind(key, type_name, edit, is_preset))
		edit.focus_exited.connect(_on_json_focus_exited.bind(key, type_name, edit, is_preset))
		_content.add_child(edit)


# ---------------------------------------------------------------------------
# Обработчики props
# ---------------------------------------------------------------------------

func _apply_value(key: String, value: Variant, is_preset: bool) -> void:
	if controller == null:
		return
	if is_preset:
		controller.set_enemy_preset_field(key, value)
	else:
		controller.change_prop(key, value)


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


func _on_slider_drag_started(key: String, is_preset: bool) -> void:
	if is_preset:
		# Поля пресета применяются сразу, без отдельной команды Undo.
		_drag_active = false
		_drag_key = ""
		return
	_drag_active = true
	_drag_key = key
	if controller != null:
		controller.begin_prop_preview(key)


func _on_slider_value_changed(raw_value: float, key: String, schema: Dictionary, value_label: Label, is_preset: bool) -> void:
	if controller == null:
		return
	var value: Variant = _normalize_number(schema, raw_value)
	value_label.text = _format_value(schema, value)
	if is_preset:
		controller.set_enemy_preset_field(key, value)
	elif _drag_active and _drag_key == key:
		# Живое применение: без записи в историю, одна команда — в конце жеста.
		controller.preview_prop(key, value)
	else:
		controller.change_prop(key, value)


func _on_slider_drag_ended(_value_changed: bool, key: String, _schema: Dictionary, _value_label: Label, is_preset: bool) -> void:
	if controller == null or is_preset:
		return
	if _drag_key == key:
		controller.commit_prop_preview()
	_drag_active = false
	_drag_key = ""


func _on_step_pressed(key: String, schema: Dictionary, slider: HSlider, direction: float, is_preset: bool) -> void:
	if controller == null or slider == null:
		return
	if not is_preset:
		_drag_active = false
		_drag_key = ""
	var step_v: float = absf(float(schema.get("step", 1.0)))
	if step_v < 0.00001:
		step_v = 1.0
	var target: Variant = _normalize_number(schema, slider.value + step_v * direction)
	# Установка value вызывает value_changed → применение значения.
	slider.value = float(target)


func _on_enum_selected(index: int, key: String, schema: Dictionary, is_preset: bool) -> void:
	if controller == null:
		return
	var options: Array = schema.get("options", [])
	if index < 0 or index >= options.size() or not (options[index] is Dictionary):
		return
	_apply_value(key, options[index].get("value"), is_preset)


func _on_bool_toggled(pressed: bool, key: String, is_preset: bool) -> void:
	_apply_value(key, pressed, is_preset)


func _on_string_submitted(text: String, key: String, is_preset: bool) -> void:
	_apply_value(key, text, is_preset)


func _on_string_focus_exited(key: String, edit: LineEdit, is_preset: bool) -> void:
	if controller != null and edit != null:
		_apply_value(key, edit.text, is_preset)


func _on_json_submitted(text: String, key: String, type_name: String, edit: LineEdit, is_preset: bool) -> void:
	_apply_json_text(text, key, type_name, edit, is_preset)


func _on_json_focus_exited(key: String, type_name: String, edit: LineEdit, is_preset: bool) -> void:
	if edit == null or controller == null:
		return
	# Не применяем, если текст не изменился (иначе лишняя команда).
	var current: Variant = _current_json_value(key, type_name, is_preset)
	if edit.text.strip_edges() != JSON.stringify(current):
		_apply_json_text(edit.text, key, type_name, edit, is_preset)


func _current_json_value(key: String, type_name: String, is_preset: bool) -> Variant:
	if is_preset:
		var parts: PackedStringArray = key.split(".", true, 1)
		if parts.size() == 2:
			return EnemyPresets.get_nested(controller.enemy_preset_draft.get(parts[0], {}), parts[1], [] if type_name == "array" else {})
		return [] if type_name == "array" else {}
	var entry: Variant = controller.get_selected_entry()
	if entry == null:
		return [] if type_name == "array" else {}
	return (entry.get("props", {}) as Dictionary).get(key, [] if type_name == "array" else {})


func _apply_json_text(text: String, key: String, type_name: String, edit: LineEdit, is_preset: bool) -> void:
	if controller == null:
		return
	var parsed: Variant = JSON.parse_string(text)
	var valid: bool = (type_name == "array" and parsed is Array) or (type_name == "dict" and parsed is Dictionary)
	if not valid:
		# Возвращаем корректный текст, чтобы не сломать данные.
		if edit != null:
			edit.text = JSON.stringify(_current_json_value(key, type_name, is_preset))
		return
	_apply_value(key, parsed, is_preset)
