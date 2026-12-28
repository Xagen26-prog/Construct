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
	"floor": "Пол",
	"floor_eraser": "Ластик пола",
	"floor_carve": "Обрезать пол",
	"bridge": "Мост",
	"floor_piece": "Плита пола",
}
const SIDE_ONLY_TOOLS: Array = ["floor", "floor_eraser", "floor_carve", "bridge", "floor_piece"]
const TOOL_BUTTONS: Array = [
	{"id": "brush", "width": 68},
	{"id": "eraser", "width": 82},
	{"id": "rect", "width": 86},
	{"id": "picker", "width": 90},
	{"id": "select", "width": 104},
	{"id": "hand", "width": 92},
	{"id": "floor", "width": 74},
	{"id": "floor_eraser", "width": 124},
	{"id": "floor_carve", "width": 112},
	{"id": "bridge", "width": 86},
	{"id": "floor_piece", "width": 104},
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
var background_button: Button
var room_size_button: Button
var room_type_option: OptionButton
var view_mode_option: OptionButton
var zoom_label: Label
var hand_button: Button
var enemy_preset_button: MenuButton
var ground_menu_button: MenuButton
var ground_tint_picker: ColorPickerButton
var ground_rot_button: Button
var ground_flip_x_button: Button
var ground_flip_y_button: Button
var _ground_file_dialog: FileDialog
var _ground_assets: Array = []
var enemy_preset_menu: PopupMenu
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
var _toolbar_scroll: ScrollContainer = null  ## прокручиваемая панель инструментов над холстом
var _narrow_tab_buttons: Array = []
var _narrow_tab: int = 0
var _narrow: bool = false
var _layout_applied: bool = false
var _layout_queued: bool = false

var _hover_cell: Vector2i = Vector2i(-1, -1)
var _tool_buttons: Dictionary = {}
var _enemy_preset_ids: Array = []
var _delete_preset_dialog: Control = null
var _delete_preset_id: String = ""
var _gen_dialog: Control = null
var _gen_prompt_edit: LineEdit = null
var _gen_mode_option: OptionButton = null
var _gen_error_label: Label = null
var _gen_tool_before: String = ""
var _status_text: String = ""
var _run_screen: RunScreen = null
var _world_map_screen = null
## Если комната открыта с карты мира: {"room": RoomData, "pos": Vector2, "location_id": String}.
## Нужен, чтобы после комнаты вернуться на ту же карту в то же место.
var _map_return: Dictionary = {}
const _WorldMapScreenScript = preload("res://ui/world_map_screen.gd")
var _run_start_weapon: String = "none"
var _run_weapon_drop_chance: float = 1.0
var _run_bag_capacity: int = Bag.DEFAULT_CAPACITY
var _run_auto_equip: bool = true
var _run_start_gear: Dictionary = {}
var _run_dialog: Control = null

# Список комнат редактора: переключение, добавление и удаление.
var _rooms: Array = []
var _room_index: int = 0
var room_bar: HBoxContainer
var room_option: OptionButton
var room_prev_button: Button
var room_next_button: Button
var room_add_button: Button
var game_menu_button: MenuButton
var params_button: Button
var params_popup: PopupPanel
var room_delete_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Плотная тема конструктора, как у редактора Godot.
	theme = UiTheme.build_editor()
	controller = EditorController.new()
	_build_ui()
	_connect_signals()
	CreatureLibrary.migrate_enemy_presets()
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
	_wide_margin.add_theme_constant_override("margin_left", 4)
	_wide_margin.add_theme_constant_override("margin_right", 4)
	_wide_margin.add_theme_constant_override("margin_bottom", 4)
	_wide_margin.add_theme_constant_override("margin_top", 4)
	_root_vbox.add_child(_wide_margin)
	_wide_body = HBoxContainer.new()
	_wide_body.add_theme_constant_override("separation", 4)
	_wide_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wide_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wide_margin.add_child(_wide_body)

	_narrow_margin = MarginContainer.new()
	_narrow_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_narrow_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_narrow_margin.add_theme_constant_override("margin_left", 4)
	_narrow_margin.add_theme_constant_override("margin_right", 4)
	_narrow_margin.add_theme_constant_override("margin_bottom", 4)
	_narrow_margin.add_theme_constant_override("margin_top", 4)
	_narrow_margin.visible = false
	_root_vbox.add_child(_narrow_margin)
	_narrow_body = VBoxContainer.new()
	_narrow_body.add_theme_constant_override("separation", 4)
	_narrow_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_narrow_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_narrow_margin.add_child(_narrow_body)

	# --- Левая панель (детали) и правая панель (свойства), как доки Godot ---
	palette = PalettePanel.new()
	# Ширина доков фиксированная, вся лишняя ширина уходит вьюпорту, как в Godot.
	palette.custom_minimum_size = Vector2(204.0, 0.0)
	palette.size_flags_horizontal = Control.SIZE_FILL
	palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
	palette.setup(controller)

	inspector = InspectorPanel.new()
	inspector.custom_minimum_size = Vector2(236.0, 0.0)
	inspector.size_flags_horizontal = Control.SIZE_FILL
	inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspector.setup(controller)

	# --- Центральная колонка: панель инструментов и холст, как вьюпорт Godot ---
	_canvas_col = PanelContainer.new()
	_canvas_col.custom_minimum_size = Vector2(240.0, 200.0)
	_canvas_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_col.add_theme_stylebox_override("panel", UiKit.panel_style(Color("#0b1322"), 6, GamePalette.STROKE, 1, 2, 2))
	var canvas_column: VBoxContainer = VBoxContainer.new()
	canvas_column.name = "CanvasColumn"
	canvas_column.add_theme_constant_override("separation", 2)
	canvas_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_col.add_child(canvas_column)
	# Панель инструментов строится в _build_topbar(), сюда её кладём над холстом.
	if _toolbar_scroll != null:
		canvas_column.add_child(_toolbar_scroll)

	canvas = EditorCanvas.new()
	canvas.name = "EditorCanvas"
	canvas.setup(controller)
	canvas_column.add_child(canvas)

	# --- Нижняя панель для узкого режима ---
	_narrow_panel = PanelContainer.new()
	_narrow_panel.custom_minimum_size = Vector2(0.0, 200.0)
	_narrow_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_narrow_panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 6, GamePalette.STROKE, 1, 6, 6))
	_narrow_body.add_child(_narrow_panel)
	var narrow_vbox: VBoxContainer = VBoxContainer.new()
	narrow_vbox.add_theme_constant_override("separation", 4)
	_narrow_panel.add_child(narrow_vbox)
	var tabs_row: HBoxContainer = HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 4)
	narrow_vbox.add_child(tabs_row)
	for index in range(2):
		var tab_button: Button = UiKit.button("Детали" if index == 0 else "Свойства", false, 48)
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

	# --- Статусная строка внизу окна, как нижняя панель редактора Godot ---
	var status_panel: PanelContainer = PanelContainer.new()
	status_panel.name = "StatusBar"
	status_panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 0, GamePalette.STROKE, 0, 6, 2))
	_root_vbox.add_child(status_panel)
	info_label = UiKit.label("", 11, GamePalette.TEXT_MUTED)
	info_label.clip_text = true
	info_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_panel.add_child(info_label)

	# --- Слой модальных окон: перекрывает всю верхнюю панель и рабочее поле ---
	modal_layer = Control.new()
	modal_layer.name = "ModalLayer"
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.visible = false
	modal_layer.z_index = 100
	add_child(modal_layer)


func _bar_button(text: String, accent: bool = false, min_width: float = 0.0, font_size: int = 12) -> Button:
	## Плотная кнопка панели (как кнопки редактора Godot).
	var node: Button = UiKit.button(text, accent, 48, 0)
	node.text = text
	node.custom_minimum_size = Vector2(min_width, 26.0)
	node.add_theme_font_size_override("font_size", font_size)
	return node


func _bar_menu(text: String, min_width: float = 0.0, font_size: int = 12) -> MenuButton:
	## Плотная кнопка с выпадающим меню.
	var node: MenuButton = MenuButton.new()
	node.text = text
	node.custom_minimum_size = Vector2(min_width, 26.0)
	node.focus_mode = Control.FOCUS_NONE
	node.add_theme_font_size_override("font_size", font_size)
	var popup: PopupMenu = node.get_popup()
	popup.add_theme_font_size_override("font_size", 13)
	return node


func _make_scroll_row(parent: Control, min_height: float = 28.0) -> HBoxContainer:
	## Горизонтальная прокручиваемая строка кнопок: на узком окне она прокручивается.
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0.0, min_height)
	scroll.focus_mode = Control.FOCUS_NONE
	parent.add_child(scroll)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(row)
	return row


func _build_topbar() -> void:
	## Одна плотная строка сверху, как главное меню редактора Godot:
	## меню, документ, история, файлы и «Тест».
	var top_panel: PanelContainer = PanelContainer.new()
	top_panel.name = "TopBar"
	top_panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 0, GamePalette.STROKE, 0, 4, 3))
	_root_vbox.add_child(top_panel)
	var row1: HBoxContainer = _make_scroll_row(top_panel, 30.0)
	row1.get_parent().name = "TopBarScroll"

	# Меню «Игра»: забег, герой, существо.
	game_menu_button = _bar_menu("Игра ▾", 62.0)
	game_menu_button.name = "GameMenuButton"
	var game_popup: PopupMenu = game_menu_button.get_popup()
	game_popup.add_item("Забег…", 0)
	game_popup.add_item("Герой…", 1)
	game_popup.add_item("Существо…", 2)
	game_popup.id_pressed.connect(_on_game_menu_id_pressed)
	row1.add_child(game_menu_button)

	# Документ: комната или карта мира.
	room_bar = HBoxContainer.new()
	room_bar.name = "RoomBar"
	room_bar.add_theme_constant_override("separation", 3)
	row1.add_child(room_bar)
	room_prev_button = _bar_button("◀", false, 24.0, 10)
	room_prev_button.tooltip_text = "Предыдущий документ"
	room_prev_button.pressed.connect(_on_room_prev_pressed)
	room_bar.add_child(room_prev_button)
	room_option = OptionButton.new()
	room_option.custom_minimum_size = Vector2(220.0, 26.0)
	room_option.focus_mode = Control.FOCUS_NONE
	room_option.fit_to_longest_item = false
	room_option.clip_text = true
	room_option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	room_option.add_theme_font_size_override("font_size", 12)
	room_option.item_selected.connect(_on_room_selected)
	room_bar.add_child(room_option)
	room_next_button = _bar_button("▶", false, 24.0, 10)
	room_next_button.tooltip_text = "Следующий документ"
	room_next_button.pressed.connect(_on_room_next_pressed)
	room_bar.add_child(room_next_button)
	var add_menu: MenuButton = _bar_menu("+ ▾", 34.0)
	add_menu.name = "AddDocumentButton"
	add_menu.tooltip_text = "Добавить комнату или карту"
	var add_popup: PopupMenu = add_menu.get_popup()
	add_popup.add_item("Комната (вид сбоку)", 0)
	add_popup.add_item("Карта мира (вид сверху)", 1)
	add_popup.id_pressed.connect(_on_add_menu_id_pressed)
	room_add_button = add_menu
	room_bar.add_child(add_menu)
	room_delete_button = _bar_button("Удалить", false, 56.0)
	room_delete_button.pressed.connect(_on_room_delete_pressed)
	room_bar.add_child(room_delete_button)
	params_button = _bar_button("Параметры ▾", false, 104.0)
	params_button.pressed.connect(_toggle_params_popup)
	room_bar.add_child(params_button)
	_build_params_popup()

	row1.add_child(VSeparator.new())
	undo_button = _bar_button("↶", false, 24.0)
	undo_button.tooltip_text = "Отменить"
	undo_button.disabled = true
	undo_button.pressed.connect(_on_undo_pressed)
	row1.add_child(undo_button)
	redo_button = _bar_button("↷", false, 24.0)
	redo_button.tooltip_text = "Повторить"
	redo_button.disabled = true
	redo_button.pressed.connect(_on_redo_pressed)
	row1.add_child(redo_button)
	row1.add_child(VSeparator.new())
	save_button = _bar_button("Сохранить", false, 68.0)
	save_button.pressed.connect(_open_files_dialog)
	row1.add_child(save_button)
	load_button = _bar_button("Загрузить", false, 66.0)
	load_button.pressed.connect(_open_files_dialog)
	row1.add_child(load_button)
	row1.add_child(UiKit.spacer())
	test_button = _bar_button("▶ Тест", true, 64.0)
	test_button.pressed.connect(_on_test_pressed)
	row1.add_child(test_button)

	# Панель инструментов над холстом (как верхняя панель вьюпорта в Godot):
	# инструменты, настройки покрытия/пресета и масштаб.
	_toolbar_scroll = ScrollContainer.new()
	_toolbar_scroll.name = "ViewportToolbarScroll"
	_toolbar_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_toolbar_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_toolbar_scroll.custom_minimum_size = Vector2(0.0, 30.0)
	_toolbar_scroll.focus_mode = Control.FOCUS_NONE
	_toolbar_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row3: HBoxContainer = HBoxContainer.new()
	row3.name = "ViewportToolbar"
	row3.add_theme_constant_override("separation", 3)
	row3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toolbar_scroll.add_child(row3)
	for entry in TOOL_BUTTONS:
		var tool_id: String = str(entry.id)
		var tool_button: Button = _bar_button(str(TOOL_TITLES.get(tool_id, tool_id)), false, 0.0, 11)
		tool_button.pressed.connect(_on_tool_button_pressed.bind(tool_id))
		row3.add_child(tool_button)
		_tool_buttons[tool_id] = tool_button
	hand_button = _tool_buttons.get("hand", null) as Button

	# Динамическое меню «Патрульный»: встроенный и пользовательские пресеты.
	enemy_preset_button = _bar_menu("Патрульный", 120.0, 11)
	enemy_preset_button.name = "EnemyPresetButton"
	enemy_preset_button.clip_text = true
	enemy_preset_menu = enemy_preset_button.get_popup()
	enemy_preset_menu.about_to_popup.connect(_refresh_enemy_preset_menu)
	enemy_preset_menu.id_pressed.connect(_on_enemy_preset_menu_id_pressed)
	row3.add_child(enemy_preset_button)
	_refresh_enemy_preset_menu()

	# Покрытие карты мира: текстура из библиотеки + оттенок; красится кистью/рамкой.
	ground_menu_button = _bar_menu("Покрытие: цвет ▾", 150.0, 11)
	ground_menu_button.name = "GroundMenuButton"
	ground_menu_button.clip_text = true
	var ground_popup: PopupMenu = ground_menu_button.get_popup()
	ground_popup.about_to_popup.connect(_refresh_ground_menu)
	ground_popup.id_pressed.connect(_on_ground_menu_id_pressed)
	row3.add_child(ground_menu_button)
	ground_tint_picker = ColorPickerButton.new()
	ground_tint_picker.name = "GroundTintPicker"
	ground_tint_picker.edit_alpha = false
	ground_tint_picker.color = Color.WHITE
	ground_tint_picker.custom_minimum_size = Vector2(32.0, 26.0)
	ground_tint_picker.focus_mode = Control.FOCUS_NONE
	ground_tint_picker.color_changed.connect(_on_ground_tint_changed)
	row3.add_child(ground_tint_picker)
	ground_rot_button = _bar_button("⟳ 0°", false, 38.0, 11)
	ground_rot_button.pressed.connect(_on_ground_rotate_pressed)
	row3.add_child(ground_rot_button)
	ground_flip_x_button = _bar_button("↔", false, 24.0, 11)
	ground_flip_x_button.toggle_mode = true
	ground_flip_x_button.toggled.connect(_on_ground_flip_x_toggled)
	row3.add_child(ground_flip_x_button)
	ground_flip_y_button = _bar_button("↕", false, 24.0, 11)
	ground_flip_y_button.toggle_mode = true
	ground_flip_y_button.toggled.connect(_on_ground_flip_y_toggled)
	row3.add_child(ground_flip_y_button)

	row3.add_child(VSeparator.new())
	var zoom_out_button: Button = _bar_button("−", false, 24.0, 14)
	zoom_out_button.pressed.connect(_on_zoom_out_pressed)
	row3.add_child(zoom_out_button)
	zoom_label = UiKit.label("100%", 11, GamePalette.TEXT)
	zoom_label.custom_minimum_size = Vector2(38.0, 0.0)
	zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row3.add_child(zoom_label)
	var zoom_in_button: Button = _bar_button("+", false, 24.0, 14)
	zoom_in_button.pressed.connect(_on_zoom_in_pressed)
	row3.add_child(zoom_in_button)
	var fit_button: Button = _bar_button("Показать всё", false, 0.0, 11)
	fit_button.pressed.connect(_on_fit_pressed)
	row3.add_child(fit_button)
	_sync_tool_buttons()
	_sync_mode_ui()


func _build_params_popup() -> void:
	## Параметры документа: вид, назначение, размер, фон, сетка, эффекты.
	params_popup = PopupPanel.new()
	params_popup.name = "ParamsPopup"
	params_popup.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 6, GamePalette.STROKE, 1, 8, 8))
	add_child(params_popup)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	box.custom_minimum_size = Vector2(260.0, 0.0)
	params_popup.add_child(box)

	box.add_child(UiKit.label("Тип документа", 11, GamePalette.TEXT_MUTED))
	view_mode_option = OptionButton.new()
	UiKit.field(view_mode_option)
	view_mode_option.focus_mode = Control.FOCUS_NONE
	view_mode_option.add_item("Комната (вид сбоку)")
	view_mode_option.add_item("Карта мира (вид сверху)")
	view_mode_option.item_selected.connect(_on_view_mode_selected)
	box.add_child(view_mode_option)

	box.add_child(UiKit.label("Назначение комнаты", 11, GamePalette.TEXT_MUTED))
	room_type_option = OptionButton.new()
	UiKit.field(room_type_option)
	room_type_option.focus_mode = Control.FOCUS_NONE
	room_type_option.fit_to_longest_item = false
	for room_type in GameConfig.ROOM_TYPES:
		room_type_option.add_item(GameConfig.room_type_title(str(room_type)))
	room_type_option.select(0)
	room_type_option.item_selected.connect(_on_room_type_selected)
	box.add_child(room_type_option)

	room_size_button = _bar_button("Размер…")
	room_size_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_size_button.pressed.connect(_open_room_size_dialog)
	box.add_child(room_size_button)
	background_button = _bar_button("Фон…")
	background_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	background_button.pressed.connect(_open_background_dialog)
	box.add_child(background_button)
	grid_button = _bar_button("Сетка: вкл")
	grid_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_button.toggle_mode = true
	grid_button.button_pressed = true
	grid_button.toggled.connect(_set_grid_enabled)
	box.add_child(grid_button)
	fx_button = _bar_button("Эффекты: вкл")
	fx_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fx_button.toggle_mode = true
	fx_button.button_pressed = true
	fx_button.toggled.connect(_set_fx_preview_enabled)
	box.add_child(fx_button)


func _toggle_params_popup() -> void:
	if params_popup == null or params_button == null:
		return
	if params_popup.visible:
		params_popup.hide()
		return
	var origin: Vector2 = params_button.get_screen_position() + Vector2(0.0, params_button.size.y + 2.0)
	params_popup.reset_size()
	params_popup.popup(Rect2i(Vector2i(origin), Vector2i(280, 0)))


func _refresh_ground_menu() -> void:
	if ground_menu_button == null:
		return
	var popup: PopupMenu = ground_menu_button.get_popup()
	popup.clear()
	for old_child in popup.get_children():
		if old_child is PopupMenu:
			old_child.queue_free()
			popup.remove_child(old_child)
	popup.add_item("Просто цвет (без текстуры)", 0)
	_ground_assets = []
	for asset_item in BackgroundController.list_custom_assets():
		if not str(asset_item.kind).begins_with("tileset"):
			_ground_assets.append(asset_item)
	_ground_sets = BackgroundController.list_custom_assets("tileset") + BackgroundController.list_custom_assets("tileset47")
	_ground_atlases = BackgroundController.list_custom_assets(TileBrush.ASSET_KIND)
	for index in range(_ground_assets.size()):
		var asset: Dictionary = _ground_assets[index]
		var label: String = "%s (%dx%d)" % [str(asset.title), int(asset.width), int(asset.height)]
		var thumb: Texture2D = _ground_thumbnail(str(asset.path))
		if thumb != null:
			popup.add_icon_item(thumb, label, index + 1)
		else:
			popup.add_item(label, index + 1)
	if _ground_assets.is_empty():
		popup.add_separator("Нет картинок: добавь в «Параметры → Фон…»")
	popup.add_separator()
	popup.add_item("+ Добавить картинку…", 2000)
	popup.add_separator("Наборы переходов (автотайл 4×3)")
	for set_index in range(_ground_sets.size()):
		var set_asset: Dictionary = _ground_sets[set_index]
		var set_label: String = "%s %s" % ["✓" if controller != null and controller.ground_set == str(set_asset.path) else "  ", str(set_asset.title)]
		var set_thumb: Texture2D = _ground_thumbnail(str(set_asset.path))
		if set_thumb != null:
			popup.add_icon_item(set_thumb, set_label, 5000 + set_index)
		else:
			popup.add_item(set_label, 5000 + set_index)
	popup.add_item("+ Добавить набор 4×3 (10 тайлов)…", 2001)
	popup.add_item("+ Добавить набор 47 тайлов (8×6)…", 2002)
	popup.add_separator("Атласы тайлов (кисть)")
	for atlas_index in range(_ground_atlases.size()):
		var atlas_asset: Dictionary = _ground_atlases[atlas_index]
		var atlas_size: Vector2i = TileBrush.tile_size_of(str(atlas_asset.path))
		var atlas_mark: String = "✓" if controller != null and controller.tile_atlas_path == str(atlas_asset.path) else "  "
		popup.add_item("%s %s (%d px)" % [atlas_mark, str(atlas_asset.title), atlas_size.x], 6000 + atlas_index)
	popup.add_item("+ Добавить атлас тайлов…", 2003)
	popup.add_item("Палитра тайлов (все наборы)…", 2006)
	popup.add_separator("Штамп с карты (паттерн)")
	if controller != null and controller.is_tile_pattern():
		popup.add_item("✓ Штамп с карты (%d×%d)" % [controller.pattern_size.x, controller.pattern_size.y], 2005)
	else:
		popup.add_item("Снять штамп с карты", 2005)
	popup.add_item("Взять штамп с карты (выделить область)", 2004)
	if controller != null and controller.is_tile_pattern():
		popup.add_item("Повернуть штамп на 90° по часовой", 2007)
		popup.add_item("Отразить штамп по горизонтали", 2008)
	if not _ground_assets.is_empty():
		var delete_popup: PopupMenu = PopupMenu.new()
		delete_popup.name = "GroundDeleteMenu"
		delete_popup.add_theme_font_size_override("font_size", 13)
		for index in range(_ground_assets.size()):
			var del_asset: Dictionary = _ground_assets[index]
			var del_thumb: Texture2D = _ground_thumbnail(str(del_asset.path))
			if del_thumb != null:
				delete_popup.add_icon_item(del_thumb, str(del_asset.title), index)
			else:
				delete_popup.add_item(str(del_asset.title), index)
		delete_popup.id_pressed.connect(_on_ground_delete_chosen)
		popup.add_child(delete_popup)
		popup.add_submenu_node_item("Удалить картинку…", delete_popup)
	if not _ground_sets.is_empty() or not _ground_atlases.is_empty():
		var delete_sets_popup: PopupMenu = PopupMenu.new()
		delete_sets_popup.name = "GroundDeleteSetMenu"
		delete_sets_popup.add_theme_font_size_override("font_size", 13)
		for set_index in range(_ground_sets.size()):
			delete_sets_popup.add_item(str((_ground_sets[set_index] as Dictionary).title), 500 + set_index)
		for atlas_index in range(_ground_atlases.size()):
			delete_sets_popup.add_item("Атлас: %s" % str((_ground_atlases[atlas_index] as Dictionary).title), 700 + atlas_index)
		delete_sets_popup.id_pressed.connect(_on_ground_delete_chosen)
		popup.add_child(delete_sets_popup)
		popup.add_submenu_node_item("Удалить набор…", delete_sets_popup)
	popup.add_separator("Слой (верхний поверх нижнего)")
	for layer_number in range(1, 5):
		var layer_title: String = "%s Слой %d%s" % ["✓" if controller != null and controller.ground_layer == layer_number else "  ", layer_number, " (основа)" if layer_number == 1 else ""]
		popup.add_item(layer_title, 4000 + layer_number)
	popup.add_separator("Граница между покрытиями")
	for pair in [[0.0, "Острая"], [0.5, "Средняя"], [1.0, "Плавная"]]:
		var soft_title: String = "%s %s" % ["✓" if controller != null and is_equal_approx(controller.ground_soft, float(pair[0])) else "  ", str(pair[1])]
		popup.add_item(soft_title, 3000 + int(float(pair[0]) * 100.0))
	popup.add_separator("Размер картинки")
	for cells in [1, 2, 4, 8]:
		var title: String = "%s %d × %d клеток" % ["✓" if controller != null and controller.ground_tile_cells == cells else "  ", cells, cells]
		popup.add_item(title, 1000 + cells)


var _ground_thumbs: Dictionary = {}
var _ground_sets: Array = []
var _ground_atlases: Array = []
var _ground_import_kind: String = "base"
var _tile_panel: TileAtlasPanel = null


func _ground_thumbnail(path: String) -> Texture2D:
	## Маленькое превью картинки для меню и кнопки (48×48, кэшируется).
	if _ground_thumbs.has(path):
		return _ground_thumbs[path]
	var thumb: Texture2D = null
	var image: Image = Image.new()
	if image.load(path) == OK and not image.is_empty():
		image.resize(48, 48, Image.INTERPOLATE_BILINEAR)
		thumb = ImageTexture.create_from_image(image)
	_ground_thumbs[path] = thumb
	return thumb


var _ground_title: String = "цвет"


func _update_ground_button_text() -> void:
	var layer_number: int = controller.ground_layer if controller != null else 1
	ground_menu_button.text = "Покрытие: %s · слой %d ▾" % [_ground_title, layer_number]


func _set_ground_button(path: String, title: String) -> void:
	_ground_title = title
	_update_ground_button_text()
	ground_menu_button.icon = _ground_thumbnail(path) if path != "" else null


func _on_ground_delete_chosen(index: int) -> void:
	var asset: Dictionary = {}
	if index >= 700:
		if index - 700 >= _ground_atlases.size():
			return
		asset = _ground_atlases[index - 700]
	elif index >= 500:
		if index - 500 >= _ground_sets.size():
			return
		asset = _ground_sets[index - 500]
	elif index >= 0 and index < _ground_assets.size():
		asset = _ground_assets[index]
	else:
		return
	var path: String = str(asset.path)
	var result: Dictionary = BackgroundController.delete_custom_asset(path)
	_status_text = str(result.get("message", ""))
	if bool(result.get("ok", false)):
		GroundBlend.clear_caches()
		TileBrush.clear_caches()
		_ground_thumbs.erase(path)
		if controller != null and controller.tile_atlas_path == path:
			controller.clear_tile_atlas()
			_set_ground_button("", "цвет")
		if controller != null and (controller.ground_texture == path or controller.ground_set == path):
			controller.ground_texture = ""
			controller.ground_set = ""
			_set_ground_button("", "цвет")
		_status_text = "Картинка «%s» удалена. Клетки, где она была, станут тёмными: перекрась их." % str(asset.title)
	_refresh_info()


func _on_ground_menu_id_pressed(id: int) -> void:
	if controller == null:
		return
	if id == 2000 or id == 2001 or id == 2002 or id == 2003:
		_ground_import_kind = "atlas" if id == 2003 else ("tileset47" if id == 2002 else ("tileset" if id == 2001 else "base"))
		_open_ground_file_dialog()
		return
	if id == 2006:
		# Единая палитра: все атласы-наборы в одном окне с переключателем.
		_refresh_ground_menu()
		if _ground_atlases.is_empty():
			_status_text = "Сначала добавьте атлас тайлов: меню «Земля» → «+ Добавить атлас тайлов…»."
			_refresh_info()
			return
		var palette_path: String = str((_ground_atlases[0] as Dictionary).path)
		if controller.tile_atlas_path != "":
			palette_path = controller.tile_atlas_path
		controller.clear_tile_pattern()
		_open_tile_atlas_panel(palette_path, false)
		return
	if id == 2004:
		# Выделение области на карте: протяните прямоугольник по тайлам атласа.
		controller.clear_tile_atlas()
		controller.pattern_capture_mode = true
		_status_text = "Протяните по карте прямоугольник с тайлами атласа — он станет штампом."
		_activate_ground_brush()
		_refresh_info()
		return
	if id == 2005:
		controller.clear_tile_pattern()
		controller.pattern_capture_mode = false
		_status_text = "Штамп с карты снят."
		_refresh_info()
		return
	if id == 2007:
		if controller.rotate_tile_pattern_cw():
			_status_text = "Штамп повёрнут на 90° по часовой."
		_refresh_info()
		return
	if id == 2008:
		if controller.flip_tile_pattern_h():
			_status_text = "Штамп отражён по горизонтали."
		_refresh_info()
		return
	if id >= 6000:
		var atlas_index: int = id - 6000
		if atlas_index < _ground_atlases.size():
			controller.clear_tile_pattern()
			_open_tile_atlas_panel(str((_ground_atlases[atlas_index] as Dictionary).path), false)
		return
	if id >= 5000:
		var set_index: int = id - 5000
		if set_index < _ground_sets.size():
			var chosen_set: Dictionary = _ground_sets[set_index]
			controller.clear_tile_atlas()
			controller.clear_tile_pattern()
			controller.ground_set = str(chosen_set.path)
			_set_ground_button(str(chosen_set.path), "набор «%s»" % str(chosen_set.title))
			_activate_ground_brush()
		return
	if id >= 4000:
		controller.ground_layer = id - 4000
		_update_ground_button_text()
		_activate_ground_brush()
		return
	if id >= 3000:
		controller.ground_soft = float(id - 3000) / 100.0
		_activate_ground_brush()
		return
	if id >= 1000:
		controller.ground_tile_cells = id - 1000
		_activate_ground_brush()
		return
	controller.clear_tile_atlas()
	controller.clear_tile_pattern()
	controller.ground_set = ""
	if id <= 0 or id > _ground_assets.size():
		controller.ground_texture = ""
		_set_ground_button("", "цвет")
	else:
		var asset: Dictionary = _ground_assets[id - 1]
		controller.ground_texture = str(asset.path)
		_set_ground_button(str(asset.path), str(asset.title))
	_activate_ground_brush()


func _open_ground_file_dialog() -> void:
	if _ground_file_dialog == null:
		_ground_file_dialog = FileDialog.new()
		_ground_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_ground_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_ground_file_dialog.filters = PackedStringArray(["*.png, *.webp, *.jpg, *.jpeg ; Изображения"])
		_ground_file_dialog.title = "Картинка для покрытия"
		_ground_file_dialog.file_selected.connect(_on_ground_file_selected)
		add_child(_ground_file_dialog)
	if _ground_import_kind == TileBrush.ASSET_KIND:
		_ground_file_dialog.title = "Атлас тайлов (PNG или WebP)"
		_ground_file_dialog.filters = PackedStringArray(["*.png, *.webp ; Изображения"])
	else:
		_ground_file_dialog.title = "Картинка для покрытия"
		_ground_file_dialog.filters = PackedStringArray(["*.png, *.webp, *.jpg, *.jpeg ; Изображения"])
	_ground_file_dialog.popup_centered_ratio(0.8)


func _on_ground_file_selected(path: String) -> void:
	var result: Dictionary = BackgroundController.import_image(path, _ground_import_kind)
	if not bool(result.get("ok", false)):
		_status_text = str(result.get("message", "Не удалось добавить картинку."))
		_refresh_info()
		return
	var imported: String = str(result.get("path", ""))
	if _ground_import_kind == TileBrush.ASSET_KIND:
		# Сначала размер клетки и предпросмотр сетки, потом выбор тайла.
		_open_tile_atlas_panel(imported, true)
		return
	if _ground_import_kind.begins_with("tileset"):
		controller.ground_set = imported
		_set_ground_button(imported, "набор «%s»" % imported.get_file().get_basename())
	else:
		controller.ground_set = ""
		controller.ground_texture = imported
		_set_ground_button(imported, imported.get_file().get_basename())
	_activate_ground_brush()


func _open_tile_atlas_panel(atlas_path: String, import_mode: bool) -> void:
	if _tile_panel == null:
		_tile_panel = TileAtlasPanel.new()
		_tile_panel.name = "TileAtlasPanel"
		# Та же плотная тема конструктора, что и у главного экрана.
		_tile_panel.theme = theme
		_tile_panel.tile_chosen.connect(_on_tile_atlas_chosen)
		_tile_panel.tile_options_changed.connect(_on_tile_options_changed)
		add_child(_tile_panel)
	# Список наборов обновляется при каждом открытии (могли добавить или удалить атлас).
	_ground_atlases = BackgroundController.list_custom_assets(TileBrush.ASSET_KIND)
	_tile_panel.set_atlases(_ground_atlases)
	_tile_panel.open(atlas_path, import_mode)


func _on_tile_options_changed(corners: bool, prio: int, flip_v: bool = false, rot: int = 0, transpose: bool = false, solid: bool = false, nav: bool = false, occluder: bool = false, terrain_marked: bool = false, terrain_name: String = "", terrain_match: int = 0) -> void:
	## Настройки кисти из палитры: углы и приоритет автотайла (или разметка стрелками),
	## ориентация и слои тайла.
	if controller != null:
		controller.set_tile_terrain_options(corners, prio, terrain_marked, terrain_name, terrain_match)
		controller.set_tile_transform(flip_v, rot, transpose)
		controller.set_tile_layers(solid, nav, occluder)


func _on_tile_atlas_chosen(atlas_path: String, tile: Vector2i, stamp_size: Vector2i, flip_h: bool, variants: Array = [], weights: Dictionary = {}, terrain: bool = false) -> void:
	if controller == null:
		return
	controller.clear_tile_pattern()
	controller.set_tile_atlas(atlas_path, tile, stamp_size, flip_h, variants, weights, terrain)
	_set_ground_button(atlas_path, "атлас «%s»" % atlas_path.get_file().get_basename())
	_activate_ground_brush()


func _on_ground_rotate_pressed() -> void:
	controller.ground_rot = (controller.ground_rot + 1) % 4
	ground_rot_button.text = "⟳ %d°" % (controller.ground_rot * 90)
	_activate_ground_brush()


func _on_ground_flip_x_toggled(pressed: bool) -> void:
	controller.ground_flip_x = pressed
	_activate_ground_brush()


func _on_ground_flip_y_toggled(pressed: bool) -> void:
	controller.ground_flip_y = pressed
	_activate_ground_brush()


func _on_ground_tint_changed(color: Color) -> void:
	if controller == null:
		return
	controller.ground_tint = "#" + color.to_html(false)
	_activate_ground_brush()


func _activate_ground_brush() -> void:
	controller.set_active_item("map_ground")
	if controller.tool != "brush" and controller.tool != "rect":
		controller.set_tool("brush")
	_status_text = "Покрытие выбрано: красить кистью или рамкой, стирать ластиком."
	_refresh_info()


func _on_game_menu_id_pressed(id: int) -> void:
	match id:
		0:
			_open_run_settings_dialog()
		1:
			_open_hero_dialog()
		2:
			_open_creature_dialog()


func _on_add_menu_id_pressed(id: int) -> void:
	_add_document("map" if id == 1 else "side")


func _is_map_mode() -> bool:
	return controller != null and controller.room != null and controller.room.view_mode == "map"


func _sync_mode_ui() -> void:
	## Показывает только то, что нужно текущему типу документа (комната / карта мира).
	var map_mode: bool = _is_map_mode()
	for tool_id in SIDE_ONLY_TOOLS:
		var tool_button: Button = _tool_buttons.get(tool_id, null) as Button
		if tool_button != null:
			tool_button.visible = not map_mode
	if enemy_preset_button != null:
		enemy_preset_button.visible = not map_mode
	if ground_menu_button != null:
		ground_menu_button.visible = map_mode
	if ground_tint_picker != null:
		ground_tint_picker.visible = map_mode
	for ground_control in [ground_rot_button, ground_flip_x_button, ground_flip_y_button]:
		if ground_control != null:
			(ground_control as Control).visible = map_mode
	if room_type_option != null:
		room_type_option.disabled = map_mode
	if params_button != null:
		params_button.text = "Параметры: карта ▾" if map_mode else "Параметры: комната ▾"
	if map_mode and controller != null and SIDE_ONLY_TOOLS.has(controller.tool):
		controller.set_tool("brush")


func _connect_signals() -> void:
	controller.history_changed.connect(_on_history_changed)
	controller.status_message.connect(_on_status_message)
	controller.active_item_changed.connect(_on_active_item_changed)
	controller.tool_changed.connect(_on_tool_changed)
	controller.enemy_presets_changed.connect(_on_enemy_presets_changed)
	controller.enemy_preset_changed.connect(_on_enemy_preset_changed)
	controller.data_changed.connect(_on_data_changed)
	controller.room_replaced.connect(_on_room_replaced)
	controller.room_type_changed.connect(_sync_room_type_option)
	controller.grid_changed.connect(_on_grid_changed)
	canvas.hover_changed.connect(_on_hover_changed)
	canvas.view_changed.connect(_on_view_changed)


func _load_initial_room() -> void:
	var blank: RoomData = RoomData.new(GameConfig.DEFAULT_ROOM_SIZE.x, GameConfig.DEFAULT_ROOM_SIZE.y, "start")
	blank.name = GameConfig.room_type_title("start")
	_rooms = [blank]
	_room_index = 0
	controller.replace_room(blank)
	_status_text = ""
	_update_test_button()
	_update_room_bar()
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
		_narrow_panel.custom_minimum_size.y = clampf(size.y * 0.32, 200.0, 320.0)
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
		palette.custom_minimum_size.x = 204.0
		inspector.custom_minimum_size.x = 236.0
		palette.size_flags_horizontal = Control.SIZE_FILL
		inspector.size_flags_horizontal = Control.SIZE_FILL
		_canvas_col.custom_minimum_size = Vector2(240.0, 200.0)
		_canvas_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_canvas_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	if modal_layer.visible or _run_screen != null or _world_map_screen != null or controller.room == null:
		return
	# Резервный автосейв перед тестом: текущая комната всегда восстановима.
	var autosave_result: Dictionary = SaveSystem.autosave(controller.room)
	if not bool(autosave_result.get("ok", false)):
		var autosave_errors: Array = autosave_result.get("errors", [])
		_status_text = "Автосейв не удался: %s" % ("; ".join(autosave_errors) if not autosave_errors.is_empty() else "ошибка")
		_refresh_info()

	var payload: Dictionary = {
		"room": controller.room.clone(),
		"options": {
			"start_weapon": _run_start_weapon,
			"weapon_drop_chance": _run_weapon_drop_chance,
			"gear_drop_chance": _run_weapon_drop_chance,
			"bag_capacity": _run_bag_capacity,
			"auto_equip": _run_auto_equip,
			"starting_gear": _run_start_gear.duplicate(true),
		},
	}

	if controller.room.view_mode == "map":
		var world_map = _WorldMapScreenScript.new()
		world_map.name = "WorldMapScreen"
		world_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_world_map_screen = world_map
		if get_parent() != null:
			get_parent().add_child(world_map)
		else:
			add_child(world_map)
		visible = false
		world_map.closed.connect(_on_world_map_closed.bind(world_map))
		world_map.setup({"room": controller.room.clone()})
		return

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
	var transition: Dictionary = {}
	if run != null and is_instance_valid(run):
		transition = run.pending_transition.duplicate(true) if ("pending_transition" in run) else {}
		run.queue_free()
	_run_screen = null
	visible = true
	_set_modal_layer_visible(false)
	if transition.is_empty():
		# Комнату закрыли без перехода: если её открыли с карты, возвращаемся на карту.
		_return_to_map_or_editor()
		return
	_handle_transition(transition)


func _make_run_options() -> Dictionary:
	return {
		"start_weapon": _run_start_weapon,
		"weapon_drop_chance": _run_weapon_drop_chance,
		"gear_drop_chance": _run_weapon_drop_chance,
		"bag_capacity": _run_bag_capacity,
		"auto_equip": _run_auto_equip,
		"starting_gear": _run_start_gear.duplicate(true),
	}


func _open_world_map(room: RoomData, extra: Dictionary = {}) -> void:
	var world_map = _WorldMapScreenScript.new()
	world_map.name = "WorldMapScreen"
	world_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_world_map_screen = world_map
	if get_parent() != null:
		get_parent().add_child(world_map)
	else:
		add_child(world_map)
	visible = false
	world_map.closed.connect(_on_world_map_closed.bind(world_map))
	var payload: Dictionary = {"room": room}
	payload.merge(extra, true)
	world_map.setup(payload)


func _return_to_map_or_editor() -> void:
	## Возврат на карту, с которой открыли комнату, иначе остаёмся в редакторе.
	var state: Dictionary = _map_return
	_map_return = {}
	if state.is_empty() or not (state.get("room") is RoomData):
		return
	_open_world_map(state.get("room") as RoomData, {"start_pos": state.get("pos", Vector2.ZERO)})


func _resolve_target_room(target: String) -> RoomData:
	## «#2» — документ №2 из списка редактора (без сохранения), иначе имя файла.
	var clean: String = target.strip_edges()
	if clean.begins_with("#"):
		var number: String = clean.substr(1)
		if not number.is_valid_int():
			return null
		var index: int = int(number) - 1
		if index < 0 or index >= _rooms.size() or _rooms[index] == null:
			return null
		return (_rooms[index] as RoomData).clone()
	var result: Dictionary = SaveSystem.load_room(clean)
	if bool(result.get("ok", false)) and result.get("room") is RoomData:
		return result.get("room") as RoomData
	return null


func _handle_transition(transition: Dictionary) -> void:
	if transition.is_empty():
		return
	var target_type: String = str(transition.get("target_type", ""))
	var target_file: String = str(transition.get("target_file", ""))
	var entry_point: String = str(transition.get("entry_point", ""))
	if target_type == "map":
		var room: RoomData = null
		var extra: Dictionary = {"entry_point": entry_point}
		if target_file != "":
			room = _resolve_target_room(target_file)
		elif not _map_return.is_empty() and _map_return.get("room") is RoomData:
			# Файл не задан: возвращаемся на карту, с которой пришли.
			room = _map_return.get("room") as RoomData
			if entry_point == "":
				extra["start_pos"] = _map_return.get("pos", Vector2.ZERO)
		if room == null and target_file == "" and controller != null and controller.room != null and controller.room.view_mode == "map":
			room = controller.room.clone()
		if room == null:
			_status_text = "Не удалось открыть карту: %s" % target_file
			_refresh_info()
			_return_to_map_or_editor()
			return
		_map_return = {}
		_open_world_map(room, extra)
	elif target_type == "room":
		var room2: RoomData = _resolve_target_room(target_file) if target_file != "" else null
		if room2 != null:
			var payload: Dictionary = {"room": room2.clone(), "options": _make_run_options()}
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
		else:
			_status_text = "Не удалось открыть комнату: %s" % target_file
			_refresh_info()
			_return_to_map_or_editor()


func _on_world_map_closed(map_screen: Node = null) -> void:
	var screen: Node = map_screen if map_screen != null else _world_map_screen
	var transition: Dictionary = {}
	var state: Dictionary = {}
	if screen != null and is_instance_valid(screen):
		if "pending_transition" in screen:
			transition = (screen.pending_transition as Dictionary).duplicate(true)
		if screen.has_method("get_return_state"):
			state = screen.get_return_state()
		screen.queue_free()
	_world_map_screen = null
	visible = true
	_set_modal_layer_visible(false)
	if not transition.is_empty():
		# Выход в локацию: запоминаем, куда вернуться, и открываем цель.
		_map_return = state
		_handle_transition(transition)
		return
	_map_return = {}
	_status_text = "Возврат в редактор. Правки на месте."
	_update_test_button()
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
	if controller != null:
		controller.set_show_grid(enabled)
	if grid_button != null:
		grid_button.set_pressed_no_signal(enabled)
		grid_button.text = "Сетка: вкл" if enabled else "Сетка: выкл"


func _on_grid_changed(enabled: bool) -> void:
	if grid_button != null:
		grid_button.set_pressed_no_signal(enabled)
		grid_button.text = "Сетка: вкл" if enabled else "Сетка: выкл"
	if canvas != null and canvas.show_grid != enabled:
		canvas.show_grid = enabled
		canvas.queue_redraw()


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


func _on_view_mode_selected(index: int) -> void:
	if controller == null:
		return
	var mode: String = "side" if index == 0 else "map"
	controller.set_view_mode(mode)


func _sync_view_mode_option(mode: String) -> void:
	if view_mode_option == null:
		return
	var target: int = 0 if mode == "side" else 1
	if view_mode_option.selected != target:
		view_mode_option.select(target)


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
	_refresh_enemy_preset_button()
	_refresh_info()


func _on_enemy_presets_changed() -> void:
	_refresh_enemy_preset_menu()
	_refresh_info()


func _on_enemy_preset_changed(_preset_id: String) -> void:
	_refresh_enemy_preset_menu()
	_refresh_info()


func _on_data_changed() -> void:
	if controller != null and controller.room != null:
		_sync_view_mode_option(controller.room.view_mode)
		_sync_mode_ui()
		_update_room_bar()
	_refresh_info()


func _on_room_replaced() -> void:
	_status_text = ""
	_refresh_enemy_preset_menu()
	if controller != null and controller.room != null:
		_sync_view_mode_option(controller.room.view_mode)
		_sync_mode_ui()
	_refresh_info()


func _refresh_enemy_preset_button() -> void:
	if enemy_preset_button == null or controller == null:
		return
	var preset_name: String = controller.active_enemy_preset_name()
	enemy_preset_button.text = preset_name
	enemy_preset_button.tooltip_text = "Пресет врага: %s (встроенный)" % preset_name if controller.is_active_enemy_preset_builtin() else "Пресет врага: %s" % preset_name
	var walker_active: bool = controller.active_item_id == "walker" and controller.tool == "brush"
	enemy_preset_button.modulate = Color(1.0, 1.0, 1.0) if walker_active else Color(0.86, 0.88, 0.92)


func _refresh_enemy_preset_menu() -> void:
	_refresh_enemy_preset_button()
	if enemy_preset_menu == null or controller == null:
		return
	enemy_preset_menu.clear()
	_enemy_preset_ids.clear()
	var active_id: String = controller.active_enemy_preset_id
	for info in controller.list_enemy_presets():
		if not (info is Dictionary):
			continue
		var preset_id: String = str(info.get("id", ""))
		var title: String = str(info.get("display_name", preset_id))
		if bool(info.get("is_builtin", false)):
			title += "  ·  базовый"
		var index: int = _enemy_preset_ids.size()
		_enemy_preset_ids.append(preset_id)
		enemy_preset_menu.add_item(title, index)
		if preset_id == active_id:
			enemy_preset_menu.set_item_checked(index, true)
	if not controller.is_active_enemy_preset_builtin():
		enemy_preset_menu.add_separator()
		var delete_index: int = _enemy_preset_ids.size() + 1
		enemy_preset_menu.add_item("Удалить активный пресет...", 9001)
		enemy_preset_menu.set_item_metadata(delete_index, "delete")
	enemy_preset_menu.add_separator()
	enemy_preset_menu.add_item("Сгенерировать (быстрый код)", 9101)
	enemy_preset_menu.add_item("Сгенерировать из заготовок", 9102)


func _on_enemy_preset_menu_id_pressed(id: int) -> void:
	if controller == null:
		return
	if id == 9001:
		_open_delete_preset_dialog()
		return
	if id == 9101:
		_open_generate_dialog(EnemySpriteGenerator.MODE_CODE_FAST)
		return
	if id == 9102:
		_open_generate_dialog(EnemySpriteGenerator.MODE_KIT_COMPOSITE)
		return
	if id < 0 or id >= _enemy_preset_ids.size():
		return
	var preset_id: String = str(_enemy_preset_ids[id])
	controller.select_enemy_preset(preset_id)
	_status_text = "Пресет врага: %s" % controller.active_enemy_preset_name()
	_refresh_info()


func _open_generate_dialog(mode: String) -> void:
	## Компактный модал генерации спрайта по слову. После закрытия
	## возвращает инструмент, который был активен до открытия.
	if controller == null or modal_layer.visible or _run_screen != null:
		return
	_gen_tool_before = controller.tool
	var overlay: Control = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_gen_dialog = overlay
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(340.0, 0.0)
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 8, GamePalette.STROKE, 1, 10, 10))
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(UiKit.label("Генерация спрайта врага", 15, GamePalette.TEXT, true))
	box.add_child(UiKit.label("Запрос: кого сгенерировать", 13, GamePalette.TEXT_MUTED, true))
	_gen_prompt_edit = LineEdit.new()
	_gen_prompt_edit.placeholder_text = "Например: сгенерируй летучую мышь"
	_gen_prompt_edit.max_length = 96
	UiKit.input_height(_gen_prompt_edit, 48)
	UiKit.fill_width(_gen_prompt_edit)
	box.add_child(_gen_prompt_edit)
	box.add_child(UiKit.label("Режим генерации", 13, GamePalette.TEXT_MUTED, true))
	_gen_mode_option = OptionButton.new()
	_gen_mode_option.custom_minimum_size = Vector2(0.0, 26.0)
	_gen_mode_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gen_mode_option.focus_mode = Control.FOCUS_NONE
	_gen_mode_option.add_item("Быстрый код (без заготовок)")
	_gen_mode_option.add_item("Из заготовок (гибрид)")
	_gen_mode_option.select(1 if mode == EnemySpriteGenerator.MODE_KIT_COMPOSITE else 0)
	box.add_child(_gen_mode_option)
	_gen_error_label = UiKit.label("", 13, GamePalette.DANGER, true)
	_gen_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gen_error_label.visible = false
	box.add_child(_gen_error_label)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	box.add_child(buttons)
	var generate_button: Button = UiKit.button("Сгенерировать", true, 48)
	generate_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(generate_button)
	var cancel_button: Button = UiKit.button("Отмена", false, 48)
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(cancel_button)
	generate_button.pressed.connect(_confirm_generate_dialog)
	cancel_button.pressed.connect(func() -> void: _close_generate_dialog(true))
	_gen_prompt_edit.text_submitted.connect(func(_text: String) -> void: _confirm_generate_dialog())
	_open_modal(overlay)


func _show_generate_error(text: String) -> void:
	if _gen_error_label != null and is_instance_valid(_gen_error_label):
		_gen_error_label.text = text
		_gen_error_label.visible = text != ""


func _confirm_generate_dialog() -> void:
	if controller == null or _gen_prompt_edit == null:
		return
	var word: String = _gen_prompt_edit.text.strip_edges()
	if word == "":
		_show_generate_error("Введите запрос, например: сгенерируй летучую мышь.")
		if _gen_prompt_edit.is_inside_tree():
			_gen_prompt_edit.grab_focus()
		return
	var mode: String = EnemySpriteGenerator.MODE_CODE_FAST
	if _gen_mode_option != null and _gen_mode_option.selected == 1:
		mode = EnemySpriteGenerator.MODE_KIT_COMPOSITE
	var result: Dictionary = controller.generate_enemy_from_prompt(word, mode)
	if not bool(result.get("ok", false)):
		_show_generate_error(str(result.get("error", "Не удалось сгенерировать спрайт.")))
		return
	_close_generate_dialog(true)


func _close_generate_dialog(restore_tool: bool = true) -> void:
	var previous_tool: String = _gen_tool_before
	_gen_tool_before = ""
	_gen_prompt_edit = null
	_gen_mode_option = null
	_gen_error_label = null
	if _gen_dialog != null and is_instance_valid(_gen_dialog):
		_close_modal(_gen_dialog)
	_gen_dialog = null
	if restore_tool and controller != null and previous_tool != "" and EditorController.TOOLS.has(previous_tool):
		controller.set_tool(previous_tool)


func _open_delete_preset_dialog() -> void:
	if controller == null or controller.is_active_enemy_preset_builtin():
		return
	if modal_layer.visible:
		return
	var preset_id: String = controller.active_enemy_preset_id
	_delete_preset_id = preset_id
	var overlay: Control = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_delete_preset_dialog = overlay
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(320.0, 0.0)
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 8, GamePalette.STROKE, 1, 10, 10))
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(UiKit.label("Удалить пресет?", 15, GamePalette.TEXT, true))
	var text_label: Label = UiKit.label("Пресет «%s» будет удалён из user://enemy_presets/. Враги в комнате останутся, но без пресета получат базового «Патрульного»." % controller.active_enemy_preset_name(), 12, GamePalette.TEXT_MUTED, true)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text_label)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	box.add_child(buttons)
	var delete_button: Button = UiKit.button("Удалить", true, 48)
	delete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(delete_button)
	var cancel_button: Button = UiKit.button("Отмена", false, 48)
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(cancel_button)
	delete_button.pressed.connect(_confirm_delete_preset)
	cancel_button.pressed.connect(_close_delete_preset_dialog)
	_open_modal(overlay)


func _confirm_delete_preset() -> void:
	if controller != null:
		var result: Dictionary = controller.delete_active_enemy_preset()
		if not bool(result.get("ok", false)):
			_status_text = str(result.get("error", "Не удалось удалить пресет."))
	_close_delete_preset_dialog()
	_refresh_enemy_preset_menu()
	_refresh_info()


func _close_delete_preset_dialog() -> void:
	if _delete_preset_dialog != null and is_instance_valid(_delete_preset_dialog):
		_close_modal(_delete_preset_dialog)
	_delete_preset_dialog = null
	_delete_preset_id = ""


func _on_hover_changed(cell: Vector2i) -> void:
	_hover_cell = cell
	_refresh_info()


func _update_test_button() -> void:
	if test_button == null:
		return
	test_button.text = "▶ Тест"
	test_button.custom_minimum_size.x = 64.0


func _refresh_info() -> void:
	if info_label == null or controller == null or controller.room == null:
		return
	var parts: Array = []
	var room: RoomData = controller.room
	parts.append(str(TOOL_TITLES.get(controller.tool, controller.tool)))
	if controller.is_floor_tool() and room.floor_layer != null:
		var floor_look_title: String = str(FloorLayer.THEME_TITLES.get(room.floor_layer.theme_id, room.floor_layer.theme_id))
		if room.floor_layer.floor_id != "":
			floor_look_title = FloorThemes.look_title(room.floor_layer.floor_id)
		parts.append("пол: %s" % floor_look_title)
		if controller.floor_paint_id != "":
			parts.append("кисть пола: %s" % FloorThemes.look_title(controller.floor_paint_id))
	if controller.active_item_id == "walker":
		parts.append("пресет: %s" % controller.active_enemy_preset_name())
	parts.append(Registry.title_of(controller.active_item_id))
	parts.append("%s, %dx%d" % [
		GameConfig.room_type_title(room.room_type), room.width, room.height,
	])
	parts.append("комната %d/%d" % [_room_index + 1, maxi(_rooms.size(), 1)])
	var bg_config: Dictionary = BackgroundController.config_for_room(room)
	if not bg_config.is_empty():
		var bg_label: String = "фон: %s" % BackgroundController.title_of_config(bg_config)
		var prop_count: int = (bg_config.get("props", []) as Array).size()
		if prop_count > 0:
			bg_label += ", пропов: %d" % prop_count
		parts.append(bg_label)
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


func _run_start_gear_options(slot: String) -> Array:
	if slot == "melee":
		return [["none", "Нет"], ["sword", "Меч"], ["spear", "Копьё"]]
	if slot == "ranged":
		return [["none", "Нет"], ["bow", "Лук"]]
	var slot_type: String = "ring" if (slot == "ring1" or slot == "ring2") else slot
	return [["none", "Нет"], [slot_type, GearDefs.slot_title(slot_type)]]


func _open_run_settings_dialog() -> void:
	if modal_layer.visible or _run_screen != null:
		return
	var overlay: Control = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_run_dialog = overlay
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(390.0, 0.0)
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 8, GamePalette.STROKE, 1, 10, 10))
	center.add_child(panel)
	var outer: VBoxContainer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)
	outer.add_child(UiKit.label("Настройки забега", 15, GamePalette.TEXT, true))

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var viewport_height: float = get_viewport_rect().size.y
	scroll.custom_minimum_size = Vector2(0.0, clampf(viewport_height - 190.0, 220.0, 420.0))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)

	# Вместимость сумки и автоэкипировка.
	var cap_label: Label = UiKit.label("Вместимость сумки: %d" % _run_bag_capacity, 13, GamePalette.TEXT_MUTED, true)
	box.add_child(cap_label)
	var cap_slider: HSlider = HSlider.new()
	cap_slider.min_value = float(Bag.MIN_CAPACITY)
	cap_slider.max_value = float(Bag.MAX_CAPACITY)
	cap_slider.step = 1.0
	cap_slider.value = float(_run_bag_capacity)
	cap_slider.custom_minimum_size = Vector2(0.0, 24.0)
	cap_slider.value_changed.connect(func(value: float) -> void:
		_run_bag_capacity = clampi(int(round(value)), Bag.MIN_CAPACITY, Bag.MAX_CAPACITY)
		cap_label.text = "Вместимость сумки: %d" % _run_bag_capacity
	)
	box.add_child(cap_slider)
	var auto_check: CheckButton = CheckButton.new()
	auto_check.text = "Автоэкипировка в пустой слот"
	auto_check.button_pressed = _run_auto_equip
	auto_check.custom_minimum_size = Vector2(0.0, 26.0)
	auto_check.focus_mode = Control.FOCUS_NONE
	auto_check.toggled.connect(func(pressed: bool) -> void:
		_run_auto_equip = pressed
	)
	box.add_child(auto_check)

	box.add_child(UiKit.separator())
	box.add_child(UiKit.label("Стартовая экипировка", 13, GamePalette.TEXT_MUTED, true))
	for raw_slot in Equipment.SLOTS:
		var slot: String = str(raw_slot)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		var slot_label: Label = UiKit.label(GearDefs.slot_title(slot), 13, GamePalette.TEXT)
		slot_label.custom_minimum_size = Vector2(150.0, 0.0)
		row.add_child(slot_label)
		var option: OptionButton = OptionButton.new()
		option.custom_minimum_size = Vector2(0.0, 26.0)
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.focus_mode = Control.FOCUS_NONE
		var choices: Array = _run_start_gear_options(slot)
		var current: String = str(_run_start_gear.get(slot, "none"))
		if current == "":
			current = "none"
		var selected_index: int = 0
		for index in range(choices.size()):
			var pair: Array = choices[index]
			option.add_item(str(pair[1]))
			if str(pair[0]) == current:
				selected_index = index
		option.select(selected_index)
		option.item_selected.connect(func(index: int) -> void:
			if index >= 0 and index < choices.size():
				_run_start_gear[slot] = str((choices[index] as Array)[0])
		)
		row.add_child(option)

	box.add_child(UiKit.separator())
	var chance_label: Label = UiKit.label("Множитель шанса выпадения предметов: x%.1f" % _run_weapon_drop_chance, 13, GamePalette.TEXT_MUTED, true)
	box.add_child(chance_label)
	var chance_slider: HSlider = HSlider.new()
	chance_slider.min_value = 0.0
	chance_slider.max_value = 3.0
	chance_slider.step = 0.1
	chance_slider.value = _run_weapon_drop_chance
	chance_slider.custom_minimum_size = Vector2(0.0, 24.0)
	chance_slider.value_changed.connect(func(value: float) -> void:
		_run_weapon_drop_chance = value
		chance_label.text = "Множитель шанса выпадения предметов: x%.1f" % value
	)
	box.add_child(chance_slider)

	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	outer.add_child(buttons)
	var close_button: Button = UiKit.button("Готово", true, 48)
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button.pressed.connect(func() -> void:
		var dialog_ref: Control = _run_dialog
		_run_dialog = null
		_close_modal(dialog_ref)
	)
	buttons.add_child(close_button)
	_open_modal(overlay)


func _open_creature_dialog() -> void:
	if modal_layer.visible or _run_screen != null or _world_map_screen != null:
		return
	var dialog: Control = load("res://ui/creature_editor_dialog.gd").new()
	dialog.open(self)


func _open_hero_dialog() -> void:
	if modal_layer.visible or _run_screen != null:
		return
	var overlay: Control = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(420.0, 0.0)
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 8, GamePalette.STROKE, 1, 10, 10))
	center.add_child(panel)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 420.0)
	panel.add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	box.add_child(UiKit.label("Герой", 15, GamePalette.TEXT, true))
	var draft: Dictionary = HeroConfig.load_config()
	# Лист тела
	box.add_child(UiKit.label("Лист тела (res:// или user://)", 13, GamePalette.TEXT_MUTED, true))
	var sheet_row: HBoxContainer = HBoxContainer.new(); box.add_child(sheet_row)
	var sheet_edit: LineEdit = LineEdit.new()
	sheet_edit.text = str(draft.get("body_sheet", ""))
	UiKit.input_height(sheet_edit, 44)
	sheet_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_row.add_child(sheet_edit)
	var sheet_pick: Button = UiKit.button("Загрузить", false, 44)
	sheet_pick.pressed.connect(func() -> void:
		var fd: FileDialog = FileDialog.new()
		fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		fd.access = FileDialog.ACCESS_FILESYSTEM
		fd.filters = PackedStringArray(["*.png ; PNG", "*.jpg ; JPG", "*.webp ; WebP"])
		fd.file_selected.connect(func(path: String) -> void:
			sheet_edit.text = path
			fd.queue_free()
		)
		fd.canceled.connect(func() -> void: fd.queue_free())
		add_child(fd)
		fd.popup_centered(Vector2i(900, 600))
	)
	sheet_row.add_child(sheet_pick)
	# Размер кадра
	box.add_child(UiKit.label("Размер кадра (px)", 13, GamePalette.TEXT_MUTED, true))
	var frame_row: HBoxContainer = HBoxContainer.new()
	box.add_child(frame_row)
	var frame_x: LineEdit = LineEdit.new(); frame_x.text = str((draft.get("frame_size", [96, 96]) as Array)[0]); UiKit.input_height(frame_x, 44); frame_x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; frame_row.add_child(frame_x)
	var frame_y: LineEdit = LineEdit.new(); frame_y.text = str((draft.get("frame_size", [96, 96]) as Array)[1]); UiKit.input_height(frame_y, 44); frame_y.size_flags_horizontal = Control.SIZE_EXPAND_FILL; frame_row.add_child(frame_y)
	# Кадры анимаций листа: номер первого кадра (с 0, слева направо и сверху вниз), число кадров, fps
	box.add_child(UiKit.label("Кадры анимаций: первый · кадров · fps (нумерация с 0 по строкам листа)", 13, GamePalette.TEXT_MUTED, true))
	var anim_edits: Dictionary = {}
	var anim_titles: Dictionary = {"idle": "Стойка", "run": "Бег", "jump": "Прыжок", "fall": "Падение", "dash": "Рывок", "hurt": "Урон", "death": "Смерть"}
	for anim_name in ["idle", "run", "jump", "fall", "dash", "hurt", "death"]:
		var anim_data: Dictionary = {}
		for existing_anim in draft.get("animations", []):
			if existing_anim is Dictionary and str((existing_anim as Dictionary).get("name", "")) == anim_name:
				anim_data = existing_anim
				break
		if anim_data.is_empty():
			continue
		var anim_row: HBoxContainer = HBoxContainer.new(); box.add_child(anim_row)
		var anim_label: Label = UiKit.label(str(anim_titles[anim_name]), 13, GamePalette.TEXT)
		anim_label.custom_minimum_size = Vector2(90.0, 0.0)
		anim_row.add_child(anim_label)
		var edit_list: Array = []
		for field in [["first", 0], ["count", 1], ["fps", 8]]:
			var field_edit: LineEdit = LineEdit.new()
			field_edit.text = str(int(round(float(anim_data.get(str(field[0]), field[1])))))
			UiKit.input_height(field_edit, 44)
			field_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			anim_row.add_child(field_edit)
			edit_list.append(field_edit)
		var sheet_line: HBoxContainer = HBoxContainer.new(); box.add_child(sheet_line)
		var anim_path_edit: LineEdit = LineEdit.new()
		anim_path_edit.text = str(anim_data.get("sheet", ""))
		anim_path_edit.placeholder_text = "свой лист (пусто = общий лист)"
		UiKit.input_height(anim_path_edit, 44)
		anim_path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sheet_line.add_child(anim_path_edit)
		var anim_pick: Button = UiKit.button("Загрузить", false, 44)
		anim_pick.pressed.connect(func() -> void:
			var anim_fd: FileDialog = FileDialog.new()
			anim_fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			anim_fd.access = FileDialog.ACCESS_FILESYSTEM
			anim_fd.filters = PackedStringArray(["*.png ; PNG", "*.jpg ; JPG", "*.webp ; WebP"])
			anim_fd.file_selected.connect(func(path: String) -> void:
				anim_path_edit.text = path
				anim_fd.queue_free()
			)
			anim_fd.canceled.connect(func() -> void: anim_fd.queue_free())
			add_child(anim_fd)
			anim_fd.popup_centered(Vector2i(900, 600))
		)
		sheet_line.add_child(anim_pick)
		edit_list.append(anim_path_edit)
		anim_edits[anim_name] = edit_list
	# Размер коллизии
	box.add_child(UiKit.label("Размер коллизии (px)", 13, GamePalette.TEXT_MUTED, true))
	var col_row: HBoxContainer = HBoxContainer.new(); box.add_child(col_row)
	var col_x: LineEdit = LineEdit.new(); col_x.text = str((draft.get("collision_size", [28, 60]) as Array)[0]); UiKit.input_height(col_x, 44); col_x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; col_row.add_child(col_x)
	var col_y: LineEdit = LineEdit.new(); col_y.text = str((draft.get("collision_size", [28, 60]) as Array)[1]); UiKit.input_height(col_y, 44); col_y.size_flags_horizontal = Control.SIZE_EXPAND_FILL; col_row.add_child(col_y)
	# Масштаб спрайта
	box.add_child(UiKit.label("Масштаб спрайта", 13, GamePalette.TEXT_MUTED, true))
	var scale_slider: HSlider = HSlider.new()
	scale_slider.min_value = 0.1; scale_slider.max_value = 4.0; scale_slider.step = 0.01; scale_slider.value = float(draft.get("sprite_scale", 1.0)); scale_slider.custom_minimum_size = Vector2(0.0, 24.0)
	box.add_child(scale_slider)
	# Смещение спрайта
	box.add_child(UiKit.label("Смещение спрайта (px)", 13, GamePalette.TEXT_MUTED, true))
	var off_row: HBoxContainer = HBoxContainer.new(); box.add_child(off_row)
	var off_x: LineEdit = LineEdit.new(); off_x.text = str((draft.get("sprite_offset", [0, 0]) as Array)[0]); UiKit.input_height(off_x, 44); off_x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; off_row.add_child(off_x)
	var off_y: LineEdit = LineEdit.new(); off_y.text = str((draft.get("sprite_offset", [0, 0]) as Array)[1]); UiKit.input_height(off_y, 44); off_y.size_flags_horizontal = Control.SIZE_EXPAND_FILL; off_row.add_child(off_y)
	# Точка вылета стрелы
	box.add_child(UiKit.label("Точка вылета стрелы X / Y (px от героя, 0 0 = по умолчанию)", 13, GamePalette.TEXT_MUTED, true))
	var muz_row: HBoxContainer = HBoxContainer.new(); box.add_child(muz_row)
	var muz_src: Array = draft.get("muzzle", [0, 0]) as Array
	var muz_x: LineEdit = LineEdit.new(); muz_x.text = str(muz_src[0] if muz_src.size() > 0 else 0); UiKit.input_height(muz_x, 44); muz_x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; muz_row.add_child(muz_x)
	var muz_y: LineEdit = LineEdit.new(); muz_y.text = str(muz_src[1] if muz_src.size() > 1 else 0); UiKit.input_height(muz_y, 44); muz_y.size_flags_horizontal = Control.SIZE_EXPAND_FILL; muz_row.add_child(muz_y)
	# Сглаживание
	var smooth_check: CheckButton = CheckButton.new(); smooth_check.text = "Сглаживание (linear)"; smooth_check.button_pressed = bool(draft.get("smoothing_linear", false)); smooth_check.custom_minimum_size = Vector2(0.0, 26.0); box.add_child(smooth_check)
	var range_check: CheckButton = CheckButton.new(); range_check.text = "Масштабировать дальность атаки"; range_check.button_pressed = bool(draft.get("attack_range_scale", true)); range_check.custom_minimum_size = Vector2(0.0, 26.0); box.add_child(range_check)
	# Цвета
	box.add_child(UiKit.label("Цвета запасного героя", 13, GamePalette.TEXT_MUTED, true))
	var colors: Dictionary = draft.get("fallback_colors", {})
	var color_edits: Dictionary = {}
	for key in ["body", "body_dark", "skin", "accent"]:
		var row: HBoxContainer = HBoxContainer.new(); box.add_child(row)
		row.add_child(UiKit.label(key, 13, GamePalette.TEXT))
		var edit: LineEdit = LineEdit.new(); edit.text = str(colors.get(key, "")); UiKit.input_height(edit, 44); edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(edit)
		color_edits[key] = edit
	# Анимации атаки по оружию: кнопки загрузки спрайтов.
	box.add_child(UiKit.label("Анимации атаки по оружию: лист · кадров · fps · кадр выстрела/удара (0 = по умолчанию)", 13, GamePalette.TEXT_MUTED, true))
	var attack_sheet_edits: Dictionary = {}
	var attack_fps_edits: Dictionary = {}
	var attack_release_edits: Dictionary = {}
	var attack_frame_edits: Dictionary = {}
	var existing_anims: Array = draft.get("animations", [])
	var existing_by_name: Dictionary = {}
	for a in existing_anims:
		if a is Dictionary:
			existing_by_name[str((a as Dictionary).get("name", ""))] = a
	for type_id in WeaponDefs.TYPES:
		var type_name: String = WeaponDefs.type_title(str(type_id))
		var row: HBoxContainer = HBoxContainer.new(); box.add_child(row)
		row.add_child(UiKit.label(type_name, 13, GamePalette.TEXT))
		var path_edit: LineEdit = LineEdit.new()
		var prev_anim: Variant = existing_by_name.get("attack_" + str(type_id), {})
		var prev_sheet: String = ""
		var prev_count: int = 3
		if prev_anim is Dictionary:
			prev_sheet = str((prev_anim as Dictionary).get("sheet", ""))
			prev_count = int((prev_anim as Dictionary).get("count", 3))
		path_edit.text = prev_sheet
		UiKit.input_height(path_edit, 44)
		path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(path_edit)
		attack_sheet_edits[str(type_id)] = path_edit
		var count_edit: LineEdit = LineEdit.new()
		count_edit.text = str(prev_count)
		count_edit.custom_minimum_size = Vector2(50.0, 0.0)
		UiKit.input_height(count_edit, 44)
		row.add_child(count_edit)
		attack_frame_edits[str(type_id)] = count_edit
		var fps_edit: LineEdit = LineEdit.new()
		var prev_play_fps: int = 0
		if prev_anim is Dictionary:
			prev_play_fps = int(float((prev_anim as Dictionary).get("play_fps", 0)))
		fps_edit.text = str(prev_play_fps)
		fps_edit.placeholder_text = "fps"
		fps_edit.tooltip_text = "Скорость кадров (fps). 0 = кадры идут по фазам удара оружия"
		fps_edit.custom_minimum_size = Vector2(56.0, 0.0)
		UiKit.input_height(fps_edit, 44)
		row.add_child(fps_edit)
		attack_fps_edits[str(type_id)] = fps_edit
		var release_edit: LineEdit = LineEdit.new()
		var prev_release: int = 0
		if prev_anim is Dictionary:
			prev_release = int(float((prev_anim as Dictionary).get("release_frame", 0)))
		release_edit.text = str(prev_release)
		release_edit.placeholder_text = "кадр"
		release_edit.tooltip_text = "Номер кадра выстрела/удара (с 0). 0 = по умолчанию. Работает, если fps больше 0"
		release_edit.custom_minimum_size = Vector2(56.0, 0.0)
		UiKit.input_height(release_edit, 44)
		row.add_child(release_edit)
		attack_release_edits[str(type_id)] = release_edit
		var pick_btn: Button = UiKit.button("Загрузить", false, 44)
		pick_btn.pressed.connect(func() -> void:
			var fd: FileDialog = FileDialog.new()
			fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			fd.access = FileDialog.ACCESS_FILESYSTEM
			fd.filters = PackedStringArray(["*.png ; PNG", "*.jpg ; JPG", "*.webp ; WebP"])
			fd.file_selected.connect(func(path: String) -> void:
				path_edit.text = path
				fd.queue_free()
			)
			fd.canceled.connect(func() -> void: fd.queue_free())
			add_child(fd)
			fd.popup_centered(Vector2i(900, 600))
		)
		row.add_child(pick_btn)
	# Текстуры оружия (JSON)
	box.add_child(UiKit.label("Текстуры оружия (JSON)", 13, GamePalette.TEXT_MUTED, true))
	var wt_edit: TextEdit = TextEdit.new()
	wt_edit.text = JSON.stringify(draft.get("weapon_textures", {}), "\t")
	wt_edit.custom_minimum_size = Vector2(0.0, 90.0)
	wt_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(wt_edit)
	# Стили атаки (JSON)
	box.add_child(UiKit.label("Стили атаки (JSON)", 13, GamePalette.TEXT_MUTED, true))
	var styles_edit: TextEdit = TextEdit.new()
	styles_edit.text = JSON.stringify(draft.get("attack_styles", []), "\t")
	styles_edit.custom_minimum_size = Vector2(0.0, 140.0)
	styles_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(styles_edit)
	# Назначение стилей по типам оружия (JSON)
	box.add_child(UiKit.label("Назначение стилей по типам оружия (JSON)", 13, GamePalette.TEXT_MUTED, true))
	var ws_edit: TextEdit = TextEdit.new()
	ws_edit.text = JSON.stringify(draft.get("weapon_styles", {}), "\t")
	ws_edit.custom_minimum_size = Vector2(0.0, 90.0)
	ws_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(ws_edit)
	# Кнопка сброса цветов
	var reset_colors: Button = UiKit.button("Сбросить к стандартным цветам", false, 44)
	reset_colors.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_colors.pressed.connect(func() -> void:
		for key in color_edits.keys():
			var e: LineEdit = color_edits[key]
			match str(key):
				"body": e.text = "#2dd4bf"
				"body_dark": e.text = "#0f766e"
				"skin": e.text = "#f4c9a8"
				"accent": e.text = "#f59e0b"
	)
	box.add_child(reset_colors)
	# Сборка draft из полей
	var gather: Callable = func() -> Dictionary:
		var c: Dictionary = {}
		c["body_sheet"] = sheet_edit.text.strip_edges()
		c["frame_size"] = [int(frame_x.text), int(frame_y.text)]
		c["collision_size"] = [float(col_x.text), float(col_y.text)]
		c["sprite_scale"] = scale_slider.value
		c["sprite_offset"] = [float(off_x.text), float(off_y.text)]
		c["muzzle"] = [float(muz_x.text), float(muz_y.text)]
		c["smoothing_linear"] = smooth_check.button_pressed
		c["attack_range_scale"] = range_check.button_pressed
		# Анимации: базовые из настроек + атаки по оружию из кнопок загрузки.
		var anims: Array = []
		for a in draft.get("animations", []):
			if a is Dictionary and not str((a as Dictionary).get("name", "")).begins_with("attack_"):
				var kept: Dictionary = (a as Dictionary).duplicate(true)
				var kept_edits: Array = anim_edits.get(str(kept.get("name", "")), [])
				if kept_edits.size() == 4:
					var own_sheet: String = (kept_edits[3] as LineEdit).text.strip_edges()
					if own_sheet != "":
						kept["sheet"] = own_sheet
					else:
						kept.erase("sheet")
				if kept_edits.size() >= 3:
					kept["first"] = maxi(0, int((kept_edits[0] as LineEdit).text))
					kept["count"] = maxi(1, int((kept_edits[1] as LineEdit).text))
					kept["fps"] = clampf(float((kept_edits[2] as LineEdit).text), 1.0, 60.0)
				anims.append(kept)
		for type_id in WeaponDefs.TYPES:
			var tid: String = str(type_id)
			var path_edit: LineEdit = attack_sheet_edits.get(tid, null)
			if path_edit == null:
				continue
			var sheet_path: String = path_edit.text.strip_edges()
			if sheet_path == "":
				continue
			var count_edit: LineEdit = attack_frame_edits.get(tid, null)
			var frame_count: int = 3
			if count_edit != null:
				frame_count = maxi(1, int(count_edit.text))
			var fps_field: LineEdit = attack_fps_edits.get(tid, null)
			var play_fps: float = 0.0
			if fps_field != null:
				play_fps = clampf(float(fps_field.text), 0.0, 60.0)
			var release_field: LineEdit = attack_release_edits.get(tid, null)
			var release_frame: int = 0
			if release_field != null:
				release_frame = maxi(0, int(release_field.text))
			anims.append({"name": "attack_" + tid, "sheet": sheet_path, "first": 0, "count": frame_count, "fps": 12.0, "play_fps": play_fps, "release_frame": release_frame, "loop": false})
		c["animations"] = anims
		# Текстуры оружия
		var parsed_wt: Variant = JSON.parse_string(wt_edit.text)
		if parsed_wt is Dictionary:
			c["weapon_textures"] = parsed_wt
		var parsed_styles: Variant = JSON.parse_string(styles_edit.text)
		if parsed_styles is Array:
			c["attack_styles"] = parsed_styles
		var parsed_ws: Variant = JSON.parse_string(ws_edit.text)
		if parsed_ws is Dictionary:
			c["weapon_styles"] = parsed_ws
		var cols: Dictionary = {}
		for key in color_edits.keys():
			cols[str(key)] = str((color_edits[key] as LineEdit).text)
		c["fallback_colors"] = cols
		return HeroConfig.validate(HeroConfig._merge(HeroConfig.defaults(), c)).get("config", c)
	# Кнопки сохранения
	var buttons: HBoxContainer = HBoxContainer.new(); box.add_child(buttons)
	var save_user_btn: Button = UiKit.button("Сохранить", true, 44); save_user_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; buttons.add_child(save_user_btn)
	var save_proj_btn: Button = UiKit.button("Сохранить как стандартного", false, 44); save_proj_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; buttons.add_child(save_proj_btn)
	save_user_btn.pressed.connect(func() -> void:
		var result: Dictionary = HeroConfig.save_user(gather.call())
		_status_text = "Герой сохранён" if bool(result.get("ok", false)) else "Ошибка сохранения героя"
		_refresh_info()
	)
	save_proj_btn.pressed.connect(func() -> void:
		var result: Dictionary = HeroConfig.save_project(gather.call())
		_status_text = "Герой сохранён как стандартный" if bool(result.get("ok", false)) else "Ошибка сохранения героя"
		_refresh_info()
	)
	# Экспорт/импорт
	var ex_row: HBoxContainer = HBoxContainer.new(); box.add_child(ex_row)
	var export_btn: Button = UiKit.button("Экспорт", false, 44); export_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ex_row.add_child(export_btn)
	var import_btn: Button = UiKit.button("Импорт", false, 44); import_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ex_row.add_child(import_btn)
	export_btn.pressed.connect(func() -> void:
		HeroConfig.export_to(gather.call(), "user://hero_export.json")
		_status_text = "Герой экспортирован в user://hero_export.json"
		_refresh_info()
	)
	import_btn.pressed.connect(func() -> void:
		var imp: Dictionary = HeroConfig.import_from("user://hero_export.json")
		if bool(imp.get("ok", false)):
			_status_text = "Герой импортирован"
		else:
			_status_text = "Ошибка импорта героя"
		_refresh_info()
	)
	box.add_child(UiKit.label("Для игры, которую вы будете собирать, храните картинки в проекте (res://) и сохраняйте героя как стандартного.", 12, GamePalette.TEXT_MUTED, true))
	var close_btn: Button = UiKit.button("Закрыть", false, 44); close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; box.add_child(close_btn)
	close_btn.pressed.connect(func() -> void:
		var dialog_ref: Control = overlay
		_close_modal(dialog_ref)
	)
	_open_modal(overlay)


func _open_room_size_dialog() -> void:
	if modal_layer.visible or _run_screen != null or _world_map_screen != null or controller.room == null:
		return
	var dialog: RoomSizeDialog = RoomSizeDialog.new()
	dialog.initial_width = controller.room.width
	dialog.initial_height = controller.room.height
	dialog.max_size = GameConfig.MAX_MAP_SIZE if controller.room.view_mode == "map" else GameConfig.MAX_ROOM_SIZE.x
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
	dialog.delete_requested.connect(_on_delete_requested.bind(dialog))
	dialog.closed.connect(_on_modal_closed.bind(dialog))
	_open_modal(dialog)


func _on_save_requested(path: String, dialog: FilesDialog) -> void:
	var rooms_to_save: Array = _rooms if not _rooms.is_empty() else ([controller.room] if controller != null and controller.room != null else [])
	var result: Dictionary = SaveSystem.save_project(rooms_to_save, path)
	if bool(result.get("ok", false)):
		_status_text = "Сохранено: %s" % str(result.get("path", path))
		_refresh_info()
		_close_modal(dialog)
		return
	var errors: Array = result.get("errors", [])
	dialog.show_report(false, "Ошибка сохранения:\n%s" % ("\n".join(errors) if not errors.is_empty() else "неизвестная ошибка"))


func _on_load_requested(path: String, dialog: FilesDialog) -> void:
	var result: Dictionary = SaveSystem.load_project(path)
	var rooms: Array = result.get("rooms", [])
	if not bool(result.get("ok", false)) or rooms.is_empty():
		var load_errors: Array = result.get("errors", [])
		dialog.show_report(false, "Не удалось загрузить:\n%s" % ("\n".join(load_errors) if not load_errors.is_empty() else "неизвестная ошибка"))
		return
	var messages: Array = []
	for message in result.get("errors", []):
		messages.append("Ошибка: %s" % str(message))
	for message in result.get("warnings", []):
		messages.append("Замечание: %s" % str(message))
	_rooms = []
	for raw_room in rooms:
		if raw_room is RoomData:
			_rooms.append((raw_room as RoomData).clone())
	if _rooms.is_empty():
		_rooms.append(controller.room)
	_room_index = 0
	if controller != null and not _rooms.is_empty():
		controller.replace_room(_rooms[0])
	_update_room_bar()
	_status_text = "Загружено: %s" % path
	_refresh_info()
	if messages.is_empty():
		_close_modal(dialog)
	else:
		dialog.show_report(false, "Проект загружен с замечаниями:\n%s" % "\n".join(messages))
		dialog.refresh_list()


func _on_delete_requested(path: String, dialog: FilesDialog) -> void:
	var result: Dictionary = SaveSystem.delete_room(path)
	if bool(result.get("ok", false)):
		_status_text = "Удалено: %s" % path
		_refresh_info()
		dialog.refresh_list()
		return
	var errors: Array = result.get("errors", [])
	dialog.show_report(false, "Не удалось удалить:\n%s" % ("\n".join(errors) if not errors.is_empty() else "неизвестная ошибка"))
# ---------------------------------------------------------------------------

func _update_room_bar() -> void:
	if room_option == null:
		return
	_room_index = clampi(_room_index, 0, maxi(_rooms.size() - 1, 0))
	room_option.clear()
	for index in range(_rooms.size()):
		var room: RoomData = _rooms[index]
		var kind: String = "Карта" if room.view_mode == "map" else "Комната"
		room_option.add_item("%d. %s · %s (%dx%d)" % [index + 1, kind, GameConfig.room_type_title(room.room_type), room.width, room.height])
	if room_option.item_count > 0:
		room_option.select(_room_index)
	room_prev_button.disabled = _room_index <= 0
	room_next_button.disabled = _room_index >= _rooms.size() - 1
	room_delete_button.disabled = _rooms.size() <= 1


func _switch_room(index: int) -> void:
	if _rooms.is_empty():
		return
	var target: int = clampi(index, 0, _rooms.size() - 1)
	_room_index = target
	var room: RoomData = _rooms[target]
	if room != null:
		controller.replace_room(room)
		_status_text = ""
	_update_room_bar()
	_refresh_info()
	if canvas != null and canvas.is_inside_tree():
		canvas.fit_view()


func _on_room_selected(index: int) -> void:
	if index == _room_index:
		return
	_switch_room(index)


func _on_room_prev_pressed() -> void:
	_switch_room(_room_index - 1)


func _on_room_next_pressed() -> void:
	_switch_room(_room_index + 1)


func _make_blank_room(forced_mode: String = "") -> RoomData:
	## Новая пустая комната того же размера и режима, что и текущая.
	var width: int = GameConfig.DEFAULT_ROOM_SIZE.x
	var height: int = GameConfig.DEFAULT_ROOM_SIZE.y
	var room_type: String = "combat"
	var view_mode: String = "side"
	if controller != null and controller.room != null:
		width = controller.room.width
		height = controller.room.height
		room_type = controller.room.room_type
		view_mode = controller.room.view_mode
	var room: RoomData = RoomData.new(width, height, room_type)
	if forced_mode != "" and forced_mode != view_mode:
		view_mode = forced_mode
		width = GameConfig.DEFAULT_ROOM_SIZE.x
		height = GameConfig.DEFAULT_ROOM_SIZE.y
		room_type = "combat" if view_mode == "side" else "start"
		room = RoomData.new(width, height, room_type)
	room.view_mode = view_mode
	room.name = GameConfig.room_type_title(room_type)
	return room


func _on_room_add_pressed() -> void:
	_add_document("")


func _add_document(view_mode: String) -> void:
	## view_mode: "side" — комната, "map" — карта мира, "" — как у текущего документа.
	var fresh: RoomData = _make_blank_room(view_mode)
	if _rooms.is_empty():
		_rooms.append(fresh)
		_room_index = 0
	else:
		var insert_at: int = clampi(_room_index + 1, 0, _rooms.size())
		_rooms.insert(insert_at, fresh)
		_room_index = insert_at
	_switch_room(_room_index)
	_status_text = "%s %d добавлена." % ["Карта мира" if fresh.view_mode == "map" else "Комната", _room_index + 1]
	_refresh_info()


func _on_room_delete_pressed() -> void:
	if _rooms.size() <= 1:
		_status_text = "Нельзя удалить единственную комнату."
		_refresh_info()
		return
	var removed_index: int = clampi(_room_index, 0, _rooms.size() - 1)
	_rooms.remove_at(removed_index)
	_room_index = clampi(removed_index, 0, _rooms.size() - 1)
	_switch_room(_room_index)
	_status_text = "Комната %d удалена." % (removed_index + 1)
	_refresh_info()


# ---------------------------------------------------------------------------
# Фон комнаты
# ---------------------------------------------------------------------------

func _open_background_dialog() -> void:
	if modal_layer.visible or _run_screen != null or _world_map_screen != null or controller.room == null:
		return
	var dialog: BackgroundDialog = BackgroundDialog.new(controller.room)
	dialog.background_config_applied.connect(_on_background_config_applied.bind(dialog))
	dialog.closed.connect(_on_modal_closed.bind(dialog))
	_open_modal(dialog)


func _on_background_config_applied(config: Dictionary, dialog: BackgroundDialog) -> void:
	if controller.set_background_config(config, "Фон"):
		_status_text = "Фон: %s" % BackgroundController.title_of_config(controller.room.background_config)
	else:
		_status_text = ""
	_refresh_info()
	_close_modal(dialog)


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
	if controller != null and controller.tool == "floor_carve" and canvas != null and canvas.is_carve_active():
		if key == KEY_ENTER or key == KEY_KP_ENTER:
			canvas.finish_carve_line()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_BACKSPACE:
			canvas.undo_carve_point()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_ESCAPE:
			canvas.cancel_carve_line()
			get_viewport().set_input_as_handled()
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
		KEY_6:
			controller.set_tool("floor")
		KEY_7:
			controller.set_tool("floor_eraser")
		KEY_8:
			controller.set_tool("bridge")
		KEY_9:
			controller.set_tool("floor_piece")
		KEY_0:
			controller.set_tool("floor_carve")
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			canvas.zoom_by(1.2)
		KEY_MINUS, KEY_KP_SUBTRACT:
			canvas.zoom_by(1.0 / 1.2)
		KEY_F:
			canvas.fit_view()
