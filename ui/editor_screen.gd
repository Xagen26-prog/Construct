class_name EditorScreen
extends Control
## Экран конструктора: верхняя панель, палитра, canvas, инспектор,
## модальные окна файлов и генератора, запуск теста и возврат в редактор.
## Широкий режим — три колонки; узкий (портрет) — canvas сверху и панель
## с вкладками «Детали» / «Свойства» снизу, без наложения на рабочее поле.

const NARROW_BREAKPOINT: float = 900.0
const NARROW_MIN_HEIGHT: float = 540.0
const TOOL_TITLES: Dictionary = {
	"brush": "Кисть",
	"eraser": "Ластик",
	"rect": "Заливка",
	"picker": "Пипетка",
	"select": "Выделение",
	"hand": "Ладонь",
}
const TOOL_BUTTONS: Array = [
	{"id": "brush", "width": 68},
	{"id": "eraser", "width": 82},
	{"id": "rect", "width": 86},
	{"id": "picker", "width": 90},
	{"id": "select", "width": 104},
	{"id": "hand", "width": 92},
]

var controller: EditorController
var canvas: EditorCanvas
var palette: PalettePanel
var inspector: InspectorPanel

var test_button: Button
var save_button: Button
var load_button: Button
var undo_button: Button
var redo_button: Button
var grid_button: Button
var fx_button: Button
var generator_button: Button
var room_size_button: Button
var room_type_option: OptionButton
var zoom_label: Label
var hand_button: Button
var info_label: Label
var modal_layer: Control

var _root_vbox: VBoxContainer
var _wide_margin: MarginContainer
var _narrow_margin: MarginContainer
var _wide_body: HBoxContainer
var _narrow_body: VBoxContainer
var _canvas_col: PanelContainer
var _narrow_panel: PanelContainer
var _narrow_host: Control
var _narrow_tab_buttons: Array = []
var _narrow_tab: int = 0
var _narrow: bool = false
var _layout_applied: bool = false
var _layout_queued: bool = false

var _hover_cell: Vector2i = Vector2i(-1, -1)
var _tool_buttons: Dictionary = {}
var _status_text: String = ""
var _pending_plan: Dictionary = {}
var _used_plan_on_test: bool = false
var _templates_cache: Dictionary = {}
var _run_screen: RunScreen = null

# Режим редактирования забега: список комнат, переключение, добавление и удаление.
var run_bar: HBoxContainer
var run_room_option: OptionButton
var run_prev_button: Button
var run_next_button: Button
var run_add_button: Button
var run_delete_button: Button
var run_exit_button: Button
var _run_room_index: int = 0
var _room_before_run: RoomData = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controller = EditorController.new()
	_build_ui()
	_connect_signals()
	_load_initial_room()
	if not resized.is_connected(_schedule_layout):
		resized.connect(_schedule_layout)
	call_deferred("_apply_layout", true)


# ---------------------------------------------------------------------------
# Построение интерфейса
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_root_vbox = VBoxContainer.new()
	_root_vbox.name = "RootVBox"
	_root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_vbox.add_theme_constant_override("separation", 0)
	add_child(_root_vbox)

	_build_topbar()

	_wide_margin = MarginContainer.new()
	_wide_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wide_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wide_margin.add_theme_constant_override("margin_left", 8)
	_wide_margin.add_theme_constant_override("margin_right", 8)
	_wide_margin.add_theme_constant_override("margin_bottom", 8)
	_wide_margin.add_theme_constant_override("margin_top", 0)
	_root_vbox.add_child(_wide_margin)
	_wide_body = HBoxContainer.new()
	_wide_body.add_theme_constant_override("separation", 8)
	_wide_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wide_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wide_margin.add_child(_wide_body)

	_narrow_margin = MarginContainer.new()
	_narrow_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_narrow_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_narrow_margin.add_theme_constant_override("margin_left", 6)
	_narrow_margin.add_theme_constant_override("margin_right", 6)
	_narrow_margin.add_theme_constant_override("margin_bottom", 6)
	_narrow_margin.add_theme_constant_override("margin_top", 0)
	_narrow_margin.visible = false
	_root_vbox.add_child(_narrow_margin)
	_narrow_body = VBoxContainer.new()
	_narrow_body.add_theme_constant_override("separation", 6)
	_narrow_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_narrow_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_narrow_margin.add_child(_narrow_body)

	# --- Палитра и инспектор ---
	palette = PalettePanel.new()
	palette.custom_minimum_size = Vector2(236.0, 0.0)
	palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
	palette.setup(controller)

	inspector = InspectorPanel.new()
	inspector.custom_minimum_size = Vector2(280.0, 0.0)
	inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspector.setup(controller)

	# --- Центральная колонка: canvas + строка состояния ---
	_canvas_col = PanelContainer.new()
	_canvas_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_col.add_theme_stylebox_override("panel", UiKit.panel_style(Color("#0b1322"), 12, GamePalette.STROKE, 1, 8, 8))
	var canvas_column: VBoxContainer = VBoxContainer.new()
	canvas_column.add_theme_constant_override("separation", 5)
	canvas_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_col.add_child(canvas_column)

	canvas = EditorCanvas.new()
	canvas.name = "EditorCanvas"
	canvas.setup(controller)
	canvas_column.add_child(canvas)

	var info_panel: PanelContainer = PanelContainer.new()
	info_panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 8, Color(0, 0, 0, 0), 0, 10, 5))
	info_panel.custom_minimum_size = Vector2(0.0, 32.0)
	canvas_column.add_child(info_panel)
	info_label = UiKit.label("", 13, GamePalette.TEXT_MUTED)
	info_label.clip_text = true
	info_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_panel.add_child(info_label)

	# --- Нижняя панель для узкого режима ---
	_narrow_panel = PanelContainer.new()
	_narrow_panel.custom_minimum_size = Vector2(0.0, 240.0)
	_narrow_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_narrow_panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 12, GamePalette.STROKE, 1, 8, 8))
	_narrow_body.add_child(_narrow_panel)
	var narrow_vbox: VBoxContainer = VBoxContainer.new()
	narrow_vbox.add_theme_constant_override("separation", 6)
	_narrow_panel.add_child(narrow_vbox)
	var tabs_row: HBoxContainer = HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 6)
	narrow_vbox.add_child(tabs_row)
	for index in range(2):
		var tab_button: Button = UiKit.button("Детали" if index == 0 else "Свойства", false, 44)
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.pressed.connect(_on_narrow_tab_pressed.bind(index))
		tabs_row.add_child(tab_button)
		_narrow_tab_buttons.append(tab_button)
	_narrow_host = Control.new()
	_narrow_host.name = "NarrowHost"
	_narrow_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_narrow_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_narrow_host.clip_contents = true
	narrow_vbox.add_child(_narrow_host)

	# --- Широкая раскладка (стартовая) ---
	_wide_body.add_child(palette)
	_wide_body.add_child(_canvas_col)
	_wide_body.add_child(inspector)

	# --- Слой модальных окон: перекрывает всю верхнюю панель и рабочее поле ---
	modal_layer = Control.new()
	modal_layer.name = "ModalLayer"
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.visible = false
	modal_layer.z_index = 100
	add_child(modal_layer)


func _make_scroll_row(parent: VBoxContainer) -> HBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0.0, 52.0)
	parent.add_child(scroll)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(row)
	return row


func _build_topbar() -> void:
	var top_panel: PanelContainer = PanelContainer.new()
	top_panel.name = "TopBar"
	top_panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 0, GamePalette.STROKE, 0, 8, 6))
	_root_vbox.add_child(top_panel)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	top_panel.add_child(rows)

	# ----- Строка 1: тест, файлы, история, сетка, генератор -----
	var row1: HBoxContainer = _make_scroll_row(rows)
	test_button = UiKit.button("Тест", true, 48, 92)
	test_button.pressed.connect(_on_test_pressed)
	row1.add_child(test_button)
	save_button = UiKit.button("Сохранить", false, 48, 108)
	save_button.pressed.connect(_open_files_dialog)
	row1.add_child(save_button)
	load_button = UiKit.button("Загрузить", false, 48, 104)
	load_button.pressed.connect(_open_files_dialog)
	row1.add_child(load_button)
	undo_button = UiKit.button("Отмена", false, 48, 92)
	undo_button.disabled = true
	undo_button.pressed.connect(_on_undo_pressed)
	row1.add_child(undo_button)
	redo_button = UiKit.button("Повтор", false, 48, 92)
	redo_button.disabled = true
	redo_button.pressed.connect(_on_redo_pressed)
	row1.add_child(redo_button)
	grid_button = UiKit.button("Сетка: вкл", false, 48, 122)
	grid_button.toggle_mode = true
	grid_button.button_pressed = true
	grid_button.toggled.connect(_set_grid_enabled)
	row1.add_child(grid_button)
	fx_button = UiKit.button("Эффекты: вкл", false, 48, 142)
	fx_button.toggle_mode = true
	fx_button.button_pressed = true
	fx_button.toggled.connect(_set_fx_preview_enabled)
	row1.add_child(fx_button)
	generator_button = UiKit.button("Забег", false, 48, 96, false, true)
	generator_button.pressed.connect(_open_generator_dialog)
	row1.add_child(generator_button)

	# ----- Строка 2: инструменты (крупные кнопки для мыши и касаний), тип комнаты, зум -----
	var row2: HBoxContainer = _make_scroll_row(rows)
	for entry in TOOL_BUTTONS:
		var tool_id: String = str(entry.id)
		var tool_button: Button = UiKit.button(str(TOOL_TITLES.get(tool_id, tool_id)), false, 48, int(entry.width))
		tool_button.pressed.connect(_on_tool_button_pressed.bind(tool_id))
		row2.add_child(tool_button)
		_tool_buttons[tool_id] = tool_button
	hand_button = _tool_buttons.get("hand", null) as Button
	row2.add_child(UiKit.label("Комната:", 14, GamePalette.TEXT_MUTED))
	room_type_option = OptionButton.new()
	room_type_option.custom_minimum_size = Vector2(150.0, 48.0)
	room_type_option.focus_mode = Control.FOCUS_NONE
	room_type_option.fit_to_longest_item = false
	for room_type in GameConfig.ROOM_TYPES:
		room_type_option.add_item(GameConfig.room_type_title(str(room_type)))
	room_type_option.select(0)
	room_type_option.item_selected.connect(_on_room_type_selected)
	row2.add_child(room_type_option)
	room_size_button = UiKit.button("Размер…", false, 48, 118)
	room_size_button.pressed.connect(_open_room_size_dialog)
	row2.add_child(room_size_button)

	var zoom_out_button: Button = UiKit.button("−", false, 48, 48)
	zoom_out_button.add_theme_font_size_override("font_size", 22)
	zoom_out_button.pressed.connect(_on_zoom_out_pressed)
	row2.add_child(zoom_out_button)
	zoom_label = UiKit.label("100%", 14, GamePalette.TEXT)
	zoom_label.custom_minimum_size = Vector2(50.0, 0.0)
	zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row2.add_child(zoom_label)
	var zoom_in_button: Button = UiKit.button("+", false, 48, 48)
	zoom_in_button.add_theme_font_size_override("font_size", 22)
	zoom_in_button.pressed.connect(_on_zoom_in_pressed)
	row2.add_child(zoom_in_button)
	var fit_button: Button = UiKit.button("Показать всё", false, 48, 116)
	fit_button.pressed.connect(_on_fit_pressed)
	row2.add_child(fit_button)
	_sync_tool_buttons()

	# ----- Строка 3: комнаты забега (видна, когда собран забег) -----
	run_bar = _make_scroll_row(rows)
	run_bar.visible = false
	run_bar.get_parent().visible = false
	run_bar.get_parent().name = "RunBarScroll"
	run_bar.add_child(UiKit.label("Комнаты забега:", 14, GamePalette.TEXT_MUTED))
	run_prev_button = UiKit.button("◀", false, 48, 48)
	run_prev_button.add_theme_font_size_override("font_size", 20)
	run_prev_button.pressed.connect(_on_run_prev_pressed)
	run_bar.add_child(run_prev_button)
	run_room_option = OptionButton.new()
	run_room_option.custom_minimum_size = Vector2(230.0, 48.0)
	run_room_option.focus_mode = Control.FOCUS_NONE
	run_room_option.fit_to_longest_item = false
	run_room_option.clip_text = true
	run_room_option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	run_room_option.item_selected.connect(_on_run_room_selected)
	run_bar.add_child(run_room_option)
	run_next_button = UiKit.button("▶", false, 48, 48)
	run_next_button.add_theme_font_size_override("font_size", 20)
	run_next_button.pressed.connect(_on_run_next_pressed)
	run_bar.add_child(run_next_button)
	run_add_button = UiKit.button("+ Комната", false, 48, 130)
	run_add_button.pressed.connect(_on_run_add_room_pressed)
	run_bar.add_child(run_add_button)
	run_delete_button = UiKit.button("Удалить комнату", false, 48, 164)
	run_delete_button.pressed.connect(_on_run_delete_room_pressed)
	run_bar.add_child(run_delete_button)
	run_exit_button = UiKit.button("Выйти из забега", false, 48, 160)
	run_exit_button.pressed.connect(_on_run_exit_pressed)
	run_bar.add_child(run_exit_button)


func _connect_signals() -> void:
	controller.history_changed.connect(_on_history_changed)
	controller.status_message.connect(_on_status_message)
	controller.active_item_changed.connect(_on_active_item_changed)
	controller.tool_changed.connect(_on_tool_changed)
	controller.data_changed.connect(_on_data_changed)
	controller.room_replaced.connect(_on_room_replaced)
	controller.room_type_changed.connect(_sync_room_type_option)
	canvas.hover_changed.connect(_on_hover_changed)
	canvas.view_changed.connect(_on_view_changed)


func _load_initial_room() -> void:
	var result: Dictionary = SaveSystem.load_room("res://data/rooms/start.json")
	var room: Variant = result.get("room", null)
	if bool(result.get("ok", false)) and room is RoomData:
		controller.replace_room(room)
		_status_text = ""
	else:
		var blank: RoomData = RoomData.new(GameConfig.DEFAULT_ROOM_SIZE.x, GameConfig.DEFAULT_ROOM_SIZE.y, "start", GamePalette.DEFAULT_BIOME)
		controller.replace_room(blank)
		var messages: Array = result.get("errors", [])
		_status_text = "Стартовый шаблон не загружен: %s" % ("; ".join(messages) if not messages.is_empty() else "неизвестная ошибка")
	_update_test_button()
	_refresh_info()


# ---------------------------------------------------------------------------
# Адаптивная раскладка
# ---------------------------------------------------------------------------

func _schedule_layout() -> void:
	if _layout_queued:
		return
	_layout_queued = true
	call_deferred("_apply_layout", false)


func _apply_layout(force: bool = false) -> void:
	_layout_queued = false
	if _wide_body == null:
		return
	var narrow_now: bool = size.x < NARROW_BREAKPOINT or size.y < NARROW_MIN_HEIGHT
	if not force and _layout_applied and narrow_now == _narrow:
		return
	_narrow = narrow_now
	_layout_applied = true
	if _narrow:
		_wide_margin.visible = false
		_narrow_margin.visible = true
		if _canvas_col.get_parent() != _narrow_body:
			_canvas_col.reparent(_narrow_body, false)
		_narrow_body.move_child(_canvas_col, 0)
		_canvas_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_canvas_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		palette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
		inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
		palette.custom_minimum_size.x = 0.0
		inspector.custom_minimum_size.x = 0.0
		_narrow_panel.custom_minimum_size.y = clampf(size.y * 0.30, 224.0, 300.0)
		_show_narrow_tab(_narrow_tab)
	else:
		_narrow_margin.visible = false
		_wide_margin.visible = true
		if palette.get_parent() != _wide_body:
			palette.reparent(_wide_body, false)
		if inspector.get_parent() != _wide_body:
			inspector.reparent(_wide_body, false)
		if _canvas_col.get_parent() != _wide_body:
			_canvas_col.reparent(_wide_body, false)
		_wide_body.move_child(palette, 0)
		_wide_body.move_child(_canvas_col, 1)
		_wide_body.move_child(inspector, 2)
		palette.visible = true
		inspector.visible = true
		palette.custom_minimum_size.x = 236.0
		inspector.custom_minimum_size.x = 280.0
		_canvas_col.custom_minimum_size.y = 0.0
		_narrow_panel.custom_minimum_size.y = 0.0
	call_deferred("_fit_canvas_after_layout")


func _fit_canvas_after_layout() -> void:
	if canvas != null and canvas.is_inside_tree():
		canvas.fit_view()


func _show_narrow_tab(tab_index: int) -> void:
	_narrow_tab = clampi(tab_index, 0, 1)
	if _narrow_host == null:
		return
	var show_panel: Control = palette if _narrow_tab == 0 else inspector
	var hide_panel: Control = inspector if _narrow_tab == 0 else palette
	if show_panel.get_parent() != _narrow_host:
		show_panel.reparent(_narrow_host, false)
	show_panel.visible = true
	hide_panel.visible = false
	for index in range(_narrow_tab_buttons.size()):
		var tab_button: Button = _narrow_tab_buttons[index]
		UiKit.style_button(tab_button, index == _narrow_tab, false, false)
		if index == _narrow_tab:
			tab_button.add_theme_color_override("font_color", Color("#1a1206"))
			tab_button.add_theme_color_override("font_hover_color", Color("#1a1206"))


func _on_narrow_tab_pressed(index: int) -> void:
	if not _narrow or index == _narrow_tab:
		return
	_show_narrow_tab(index)


# ---------------------------------------------------------------------------
# Верхняя панель и действия
# ---------------------------------------------------------------------------

func _on_test_pressed() -> void:
	if modal_layer.visible or _run_screen != null or controller.room == null:
		return
	# Резервный автосейв перед тестом: текущая комната всегда восстановима.
	var autosave_result: Dictionary = SaveSystem.autosave(controller.room)
	if not bool(autosave_result.get("ok", false)):
		var autosave_errors: Array = autosave_result.get("errors", [])
		_status_text = "Автосейв не удался: %s" % ("; ".join(autosave_errors) if not autosave_errors.is_empty() else "ошибка")
		_refresh_info()

	_used_plan_on_test = not _pending_plan.is_empty()
	var payload: Dictionary = {}
	if _used_plan_on_test:
		payload = {"plan": _pending_plan, "room": null}
	else:
		payload = {"plan": null, "room": controller.room.clone()}

	var run: RunScreen = RunScreen.new()
	run.name = "RunScreen"
	run.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_run_screen = run
	if get_parent() != null:
		get_parent().add_child(run)
	else:
		add_child(run)
	visible = false
	run.closed.connect(_on_run_closed.bind(run))
	run.setup(payload)


func _on_run_closed(run: RunScreen) -> void:
	if run != null and is_instance_valid(run):
		run.queue_free()
	_run_screen = null
	visible = true
	_set_modal_layer_visible(false)
	if _used_plan_on_test:
		_used_plan_on_test = false
		_status_text = "Забег завершён. Комнаты забега остались в редакторе."
	else:
		_status_text = "Возврат в редактор. Правки на месте."
	_update_test_button()
	_update_run_bar()
	_refresh_info()
	if canvas != null and canvas.is_inside_tree():
		canvas.grab_focus()


func _on_undo_pressed() -> void:
	controller.undo()


func _on_redo_pressed() -> void:
	controller.redo()


func _set_grid_enabled(enabled: bool) -> void:
	if canvas == null:
		return
	canvas.set_show_grid(enabled)
	if grid_button != null:
		grid_button.set_pressed_no_signal(enabled)
		grid_button.text = "Сетка: вкл" if enabled else "Сетка: выкл"


func _set_fx_preview_enabled(enabled: bool) -> void:
	if canvas == null:
		return
	canvas.set_fx_preview_enabled(enabled)
	if fx_button != null:
		fx_button.set_pressed_no_signal(enabled)
		fx_button.text = "Эффекты: вкл" if enabled else "Эффекты: выкл"


func _on_tool_button_pressed(tool_id: String) -> void:
	if controller == null:
		return
	# Повторное нажатие на активную «Ладонь» возвращает кисть.
	if tool_id == "hand" and controller.tool == "hand":
		controller.set_tool("brush")
	else:
		controller.set_tool(tool_id)


func _sync_tool_buttons() -> void:
	if controller == null:
		return
	for tool_id in _tool_buttons.keys():
		var tool_button: Button = _tool_buttons[tool_id]
		var active: bool = str(tool_id) == controller.tool
		UiKit.style_button(tool_button, active, false, false)


func _on_room_type_selected(index: int) -> void:
	if controller == null or index < 0 or index >= GameConfig.ROOM_TYPES.size():
		return
	controller.set_room_type(str(GameConfig.ROOM_TYPES[index]))


func _sync_room_type_option(room_type: String) -> void:
	if room_type_option == null:
		return
	var index: int = GameConfig.ROOM_TYPES.find(room_type)
	if index >= 0 and room_type_option.selected != index:
		room_type_option.select(index)


func _on_zoom_in_pressed() -> void:
	canvas.zoom_by(1.2)


func _on_zoom_out_pressed() -> void:
	canvas.zoom_by(1.0 / 1.2)


func _on_fit_pressed() -> void:
	canvas.fit_view()


func _on_view_changed(zoom_value: float) -> void:
	if zoom_label != null:
		zoom_label.text = "%d%%" % int(round(zoom_value * 100.0))


func _on_history_changed() -> void:
	if undo_button != null:
		undo_button.disabled = not controller.can_undo()
		undo_button.tooltip_text = "Отменить: %s (Ctrl+Z)" % controller.undo_label() if controller.can_undo() else "Нечего отменять"
	if redo_button != null:
		redo_button.disabled = not controller.can_redo()
		redo_button.tooltip_text = "Повторить: %s (Ctrl+Y)" % controller.redo_label() if controller.can_redo() else "Нечего повторять"


func _on_status_message(text: String) -> void:
	_status_text = text
	_refresh_info()


func _on_active_item_changed(_item_id: String) -> void:
	_status_text = ""
	_refresh_info()


func _on_tool_changed(_tool_id: String) -> void:
	_sync_tool_buttons()
	_refresh_info()


func _on_data_changed() -> void:
	_refresh_info()


func _on_room_replaced() -> void:
	_status_text = ""
	_refresh_info()


func _on_hover_changed(cell: Vector2i) -> void:
	_hover_cell = cell
	_refresh_info()


func _update_test_button() -> void:
	if test_button == null:
		return
	test_button.text = "Тест забега" if not _pending_plan.is_empty() else "Тест"
	test_button.custom_minimum_size.x = 118.0 if not _pending_plan.is_empty() else 92.0


func _refresh_info() -> void:
	if info_label == null or controller == null or controller.room == null:
		return
	var parts: Array = []
	var room: RoomData = controller.room
	if not _pending_plan.is_empty():
		var plan_options: Dictionary = _pending_plan.get("options", {})
		var plan_rooms: Array = _pending_plan.get("rooms", [])
		parts.append("Забег: seed %s, %d %s, %s" % [
			str(plan_options.get("seed", "?")),
			plan_rooms.size(),
			_rooms_word(plan_rooms.size()),
			str(RunGenerator.DIFFICULTY_TITLES.get(str(plan_options.get("difficulty", "normal")), "Обычная")),
		])
		parts.append("Комната %d/%d: %s, %dx%d" % [
			_run_room_index + 1, maxi(plan_rooms.size(), 1),
			GameConfig.room_type_title(room.room_type), room.width, room.height,
		])
		parts.append("нажмите «Тест забега»")
		if _status_text != "":
			parts.append(_status_text)
	else:
		parts.append(str(TOOL_TITLES.get(controller.tool, controller.tool)))
		parts.append(Registry.title_of(controller.active_item_id))
		parts.append("%s, %dx%d, %s" % [
			GameConfig.room_type_title(room.room_type), room.width, room.height, GamePalette.biome_title(room.biome),
		])
		if _status_text != "":
			parts.append(_status_text)
	if _hover_cell.x >= 0 and room.in_bounds(_hover_cell):
		parts.append("клетка (%d, %d)" % [_hover_cell.x, _hover_cell.y])
	var joined: String = ""
	for part in parts:
		if joined != "":
			joined += " · "
		joined += str(part)
	info_label.text = joined
	info_label.tooltip_text = joined


# ---------------------------------------------------------------------------
# Модальные окна
# ---------------------------------------------------------------------------

func _open_modal(dialog: Control) -> void:
	if modal_layer.get_child_count() > 0:
		return
	modal_layer.add_child(dialog)
	dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.visible = true


func _close_modal(dialog: Control) -> void:
	if dialog != null and is_instance_valid(dialog):
		if dialog.get_parent() != null:
			dialog.get_parent().remove_child(dialog)
		dialog.queue_free()
	_set_modal_layer_visible(false)


func _set_modal_layer_visible(show_modal: bool) -> void:
	if modal_layer != null:
		modal_layer.visible = show_modal
		if not show_modal:
			for child in modal_layer.get_children():
				modal_layer.remove_child(child)
				child.queue_free()


func _on_modal_closed(dialog: Control) -> void:
	_close_modal(dialog)


func _open_room_size_dialog() -> void:
	if modal_layer.visible or _run_screen != null or controller.room == null:
		return
	var dialog: RoomSizeDialog = RoomSizeDialog.new()
	dialog.initial_width = controller.room.width
	dialog.initial_height = controller.room.height
	dialog.resize_requested.connect(_on_resize_requested.bind(dialog))
	dialog.closed.connect(_on_modal_closed.bind(dialog))
	_open_modal(dialog)


func _on_resize_requested(new_width: int, new_height: int, dialog: RoomSizeDialog) -> void:
	if controller.room == null or not controller.set_room_size(new_width, new_height):
		if dialog != null and is_instance_valid(dialog):
			dialog.show_error("Не удалось изменить размер комнаты.")
		return
	_status_text = "Размер комнаты: %d×%d" % [controller.room.width, controller.room.height]
	_refresh_info()
	_close_modal(dialog)
	if canvas != null and canvas.is_inside_tree():
		canvas.fit_view()


func _open_files_dialog() -> void:
	if modal_layer.visible or _run_screen != null:
		return
	var dialog: FilesDialog = FilesDialog.new()
	if controller != null and controller.room != null:
		dialog.default_save_name = "room_%s" % controller.room.room_type
	dialog.save_requested.connect(_on_save_requested.bind(dialog))
	dialog.load_requested.connect(_on_load_requested.bind(dialog))
	dialog.closed.connect(_on_modal_closed.bind(dialog))
	_open_modal(dialog)


func _on_save_requested(path: String, dialog: FilesDialog) -> void:
	var result: Dictionary = SaveSystem.save_room(controller.room, path)
	if bool(result.get("ok", false)):
		_status_text = "Сохранено: %s" % str(result.get("path", path))
		_refresh_info()
		_close_modal(dialog)
		return
	var errors: Array = result.get("errors", [])
	dialog.show_report(false, "Ошибка сохранения:\n%s" % ("\n".join(errors) if not errors.is_empty() else "неизвестная ошибка"))


func _on_load_requested(path: String, dialog: FilesDialog) -> void:
	var result: Dictionary = SaveSystem.load_room(path)
	var room: Variant = result.get("room", null)
	if not bool(result.get("ok", false)) or not (room is RoomData):
		var load_errors: Array = result.get("errors", [])
		dialog.show_report(false, "Не удалось загрузить:\n%s" % ("\n".join(load_errors) if not load_errors.is_empty() else "неизвестная ошибка"))
		return
	var messages: Array = []
	for message in result.get("errors", []):
		messages.append("Ошибка: %s" % str(message))
	for message in result.get("warnings", []):
		messages.append("Замечание: %s" % str(message))
	_clear_run_editing()
	controller.replace_room(room)
	_status_text = "Загружено: %s" % path
	_refresh_info()
	if messages.is_empty():
		_close_modal(dialog)
	else:
		dialog.show_report(false, "Комната загружена с замечаниями:\n%s" % "\n".join(messages))
		dialog.refresh_list()


func _load_templates() -> Dictionary:
	if not _templates_cache.is_empty():
		return _templates_cache
	for room_type in GameConfig.ROOM_TYPES:
		_templates_cache[str(room_type)] = []
	for room_type in GameConfig.ROOM_TYPES:
		var path: String = "res://data/rooms/%s.json" % str(room_type)
		var result: Dictionary = SaveSystem.load_room(path)
		var room: Variant = result.get("room", null)
		if bool(result.get("ok", false)) and room is RoomData:
			_templates_cache[str(room_type)].append(room)
	return _templates_cache


func _open_generator_dialog() -> void:
	if modal_layer.visible or _run_screen != null:
		return
	var dialog: GeneratorDialog = GeneratorDialog.new()
	dialog.generate_requested.connect(_on_generate_requested.bind(dialog))
	dialog.closed.connect(_on_modal_closed.bind(dialog))
	_open_modal(dialog)


func _on_generate_requested(options: Dictionary, dialog: GeneratorDialog) -> void:
	var plan: Dictionary = RunGenerator.generate(options, _load_templates())
	if not bool(plan.get("ok", false)):
		var errors: Array = plan.get("errors", [])
		if dialog != null and is_instance_valid(dialog):
			dialog.show_error("\n".join(errors) if not errors.is_empty() else "Генератор не смог собрать забег.")
		return
	var plan_rooms: Array = plan.get("rooms", [])
	if plan_rooms.is_empty():
		if dialog != null and is_instance_valid(dialog):
			dialog.show_error("Генератор вернул пустой список комнат.")
		return
	if _pending_plan.is_empty():
		_room_before_run = controller.room
	_pending_plan = plan
	_used_plan_on_test = false
	_run_room_index = 0
	_status_text = "Забег собран. Редактируйте комнаты и переключайтесь между ними."
	controller.replace_room(plan_rooms[0])
	_update_test_button()
	_update_run_bar()
	_refresh_info()
	_close_modal(dialog)
	if canvas != null and canvas.is_inside_tree():
		canvas.fit_view()


# ---------------------------------------------------------------------------
# Редактирование комнат забега
# ---------------------------------------------------------------------------

func _rooms_word(count: int) -> String:
	if count % 10 == 1 and count % 100 != 11:
		return "комната"
	if count % 10 >= 2 and count % 10 <= 4 and (count % 100 < 10 or count % 100 >= 20):
		return "комнаты"
	return "комнат"


func _run_bar_scroll() -> Control:
	return run_bar.get_parent() as Control if run_bar != null else null


func _update_run_bar() -> void:
	var scroll: Control = _run_bar_scroll()
	if scroll == null:
		return
	var active: bool = not _pending_plan.is_empty()
	scroll.visible = active
	run_bar.visible = active
	if not active:
		return
	var plan_rooms: Array = _pending_plan.get("rooms", [])
	_run_room_index = clampi(_run_room_index, 0, maxi(plan_rooms.size() - 1, 0))
	run_room_option.clear()
	for index in range(plan_rooms.size()):
		var room: RoomData = plan_rooms[index]
		run_room_option.add_item("%d. %s (%dx%d)" % [index + 1, GameConfig.room_type_title(room.room_type), room.width, room.height])
	if run_room_option.item_count > 0:
		run_room_option.select(_run_room_index)
	run_prev_button.disabled = _run_room_index <= 0
	run_next_button.disabled = _run_room_index >= plan_rooms.size() - 1
	run_delete_button.disabled = plan_rooms.size() <= 1


func _switch_run_room(index: int) -> void:
	var plan_rooms: Array = _pending_plan.get("rooms", [])
	if plan_rooms.is_empty():
		return
	var target: int = clampi(index, 0, plan_rooms.size() - 1)
	_run_room_index = target
	var room: RoomData = plan_rooms[target]
	if room != null:
		controller.replace_room(room)
		_status_text = ""
	_update_run_bar()
	_refresh_info()
	if canvas != null and canvas.is_inside_tree():
		canvas.fit_view()


func _on_run_room_selected(index: int) -> void:
	if _pending_plan.is_empty() or index == _run_room_index:
		return
	_switch_run_room(index)


func _on_run_prev_pressed() -> void:
	if _pending_plan.is_empty():
		return
	_switch_run_room(_run_room_index - 1)


func _on_run_next_pressed() -> void:
	if _pending_plan.is_empty():
		return
	_switch_run_room(_run_room_index + 1)


func _make_blank_run_room(room_type: String = "combat") -> RoomData:
	## Новая пустая комната без деталей. Размер берётся из настроек забега.
	var plan_options: Dictionary = _pending_plan.get("options", {})
	var biome: String = str(plan_options.get("biome", GamePalette.DEFAULT_BIOME))
	var width: int = clampi(int(plan_options.get("room_width", GameConfig.DEFAULT_ROOM_SIZE.x)), GameConfig.MIN_ROOM_SIZE.x, GameConfig.MAX_ROOM_SIZE.x)
	var height: int = clampi(int(plan_options.get("room_height", GameConfig.DEFAULT_ROOM_SIZE.y)), GameConfig.MIN_ROOM_SIZE.y, GameConfig.MAX_ROOM_SIZE.y)
	var room: RoomData = RoomData.new(width, height, room_type, biome)
	room.name = GameConfig.room_type_title(room_type)
	return room


func _rebuild_run_links() -> void:
	var plan_rooms: Array = _pending_plan.get("rooms", [])
	var links: Array = []
	for index in range(plan_rooms.size() - 1):
		var from_room: RoomData = plan_rooms[index]
		var to_room: RoomData = plan_rooms[index + 1]
		links.append({
			"from_room": index,
			"from_side": "right",
			"from_cell": from_room.get_connector_cell("right"),
			"to_room": index + 1,
			"to_side": "left",
			"to_cell": to_room.get_connector_cell("left"),
		})
	_pending_plan["links"] = links
	var sequence: Array = []
	for room in plan_rooms:
		sequence.append((room as RoomData).room_type)
	_pending_plan["sequence"] = sequence
	var raw_options: Dictionary = _pending_plan.get("options", {}).duplicate(true)
	raw_options["length"] = plan_rooms.size()
	_pending_plan["options"] = raw_options


func _on_run_add_room_pressed() -> void:
	if _pending_plan.is_empty():
		return
	var plan_rooms: Array = _pending_plan.get("rooms", [])
	var room: RoomData = _make_blank_run_room()
	var insert_at: int = clampi(_run_room_index + 1, 0, plan_rooms.size())
	plan_rooms.insert(insert_at, room)
	_rebuild_run_links()
	_run_room_index = insert_at
	_switch_run_room(insert_at)
	_status_text = "Комната добавлена после %d." % insert_at
	_refresh_info()


func _on_run_delete_room_pressed() -> void:
	if _pending_plan.is_empty():
		return
	var plan_rooms: Array = _pending_plan.get("rooms", [])
	if plan_rooms.size() <= 1:
		_status_text = "Нельзя удалить единственную комнату забега."
		_refresh_info()
		return
	var removed_index: int = _run_room_index
	plan_rooms.remove_at(removed_index)
	_rebuild_run_links()
	_run_room_index = clampi(removed_index, 0, plan_rooms.size() - 1)
	_switch_run_room(_run_room_index)
	_status_text = "Комната %d удалена." % (removed_index + 1)
	_refresh_info()


func _on_run_exit_pressed() -> void:
	if _pending_plan.is_empty():
		return
	var restore: RoomData = _room_before_run
	_clear_run_editing()
	if restore != null:
		controller.replace_room(restore)
	_status_text = "Выход из забега."
	_refresh_info()
	if canvas != null and canvas.is_inside_tree():
		canvas.fit_view()


func _clear_run_editing() -> void:
	_pending_plan = {}
	_room_before_run = null
	_run_room_index = 0
	_used_plan_on_test = false
	_update_test_button()
	_update_run_bar()


# ---------------------------------------------------------------------------
# Горячие клавиши рабочего стола (на мобильном не нужны)
# ---------------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if modal_layer == null or modal_layer.visible or _run_screen != null:
		return
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return
	var key: int = key_event.keycode
	var ctrl: bool = key_event.ctrl_pressed or key_event.meta_pressed
	if ctrl and key == KEY_Z:
		if key_event.shift_pressed:
			controller.redo()
		else:
			controller.undo()
		get_viewport().set_input_as_handled()
		return
	if ctrl and key == KEY_Y:
		controller.redo()
		get_viewport().set_input_as_handled()
		return
	if ctrl:
		return
	match key:
		KEY_DELETE, KEY_BACKSPACE:
			if controller.delete_selected():
				get_viewport().set_input_as_handled()
		KEY_G:
			_set_grid_enabled(not canvas.show_grid)
			get_viewport().set_input_as_handled()
		KEY_T:
			_on_test_pressed()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			controller.clear_selection()
			if controller.tool == "hand":
				controller.set_tool("brush")
		KEY_1:
			controller.set_tool("brush")
		KEY_2:
			controller.set_tool("eraser")
		KEY_3:
			controller.set_tool("rect")
		KEY_4:
			controller.set_tool("picker")
		KEY_5:
			controller.set_tool("select")
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			canvas.zoom_by(1.2)
		KEY_MINUS, KEY_KP_SUBTRACT:
			canvas.zoom_by(1.0 / 1.2)
		KEY_F:
			canvas.fit_view()
