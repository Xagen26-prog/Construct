class_name BackgroundDialog
extends Control
## Окно настройки фона комнаты: три независимых блока — база, параллакс, пропы.
## Загрузка картинок с ПК (кнопка или drag-and-drop), проверка бесшовности,
## предпросмотр. Изменения применяются одной командой Undo/Redo.

signal background_config_applied(config: Dictionary)
signal closed

const MODE_IDS: Array = ["solid", "gradient", "shader", "image"]
const MODE_TITLES: Array = ["Заливка", "Градиент", "Шейдер", "Картинка с ПК"]
const DEPTH_TITLES: Array = ["Дальний (-2)", "Задний (-1)", "Обычный (0)", "Передний (+1)", "Ближний (+2)"]
const PREVIEW_SIZE: Vector2 = Vector2(560.0, 230.0)
const MAX_RANDOM_PROPS: int = 8
const RANDOM_PROP_COUNT: int = 6


class PreviewCanvas:
	extends Control
	## Мини-сцена комнаты: база + параллакс + пропы. Клик в блоке «Пропы»
	## ставит или выбирает проп, перетаскивание двигает его.

	var dialog_ref: Variant = null
	var _transform: Transform2D = Transform2D.IDENTITY
	var _world: Vector2 = Vector2(768.0, 480.0)
	var _dragging: bool = false

	func _ready() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = BackgroundDialog.PREVIEW_SIZE

	func _update_fit() -> void:
		var room: RoomData = dialog_ref._room if dialog_ref != null else null
		if room == null:
			return
		_world = Vector2(float(room.width * GameConfig.CELL_SIZE), float(room.height * GameConfig.CELL_SIZE))
		var scale_fit: float = minf((size.x - 8.0) / maxf(_world.x, 1.0), (size.y - 8.0) / maxf(_world.y, 1.0))
		var origin: Vector2 = (size - _world * scale_fit) * 0.5
		_transform = Transform2D(0.0, Vector2(scale_fit, scale_fit), 0.0, origin)

	func _draw() -> void:
		if dialog_ref == null:
			return
		_update_fit()
		draw_rect(Rect2(Vector2.ZERO, size), Color("#0a1424"))
		if dialog_ref._room == null:
			return
		BackgroundController.apply_shader(self, dialog_ref._config, _world)
		BackgroundController.draw(self, dialog_ref._room, dialog_ref._config, Vector2.ZERO, _transform)
		draw_rect(Rect2(-2.0, -2.0, _world.x + 4.0, _world.y + 4.0), Color(0.65, 0.78, 0.96, 0.35), false, 2.0)
		dialog_ref._draw_preview_overlay(self, _transform, _world)

	func _screen_to_norm(pos: Vector2) -> Vector2:
		_update_fit()
		var local: Vector2 = _transform.affine_inverse() * pos
		var world: Vector2 = Vector2(dialog_ref._room.width * GameConfig.CELL_SIZE, dialog_ref._room.height * GameConfig.CELL_SIZE)
		return Vector2(local.x / maxf(world.x, 1.0), local.y / maxf(world.y, 1.0))

	func _gui_input(event: InputEvent) -> void:
		if dialog_ref == null or dialog_ref._room == null:
			return
		_update_fit()
		if event is InputEventMouseButton:
			var mouse: InputEventMouseButton = event
			if mouse.button_index != MOUSE_BUTTON_LEFT:
				return
			if mouse.pressed:
				var norm: Vector2 = _screen_to_norm(mouse.position)
				dialog_ref._preview_pressed(norm, _transform, _world)
				_dragging = dialog_ref._dragging_prop
			else:
				if _dragging:
					_dragging = false
					dialog_ref._dragging_prop = false
			accept_event()
		elif event is InputEventMouseMotion and _dragging:
			var motion: InputEventMouseMotion = event
			var norm_move: Vector2 = _screen_to_norm(motion.position)
			dialog_ref._move_dragged_prop(norm_move)
			accept_event()

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		return dialog_ref != null and dialog_ref._can_drop_data(_at_position, data)

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		if dialog_ref != null:
			dialog_ref._drop_data(_at_position, data)


var _room: RoomData
var _config: Dictionary = {}
var _tab: String = "base"
var _preview: PreviewCanvas
var _preset_name_edit: LineEdit
var _preset_option: OptionButton
var _tab_buttons: Dictionary = {}
var _tab_host: VBoxContainer
var _message_label: Label
var _file_dialog: FileDialog
var _import_kind: String = ""
var _replace_layer_index: int = -1
var _selected_prop: int = -1
var _selected_layer: int = 0
var _drag_last_norm: Vector2 = Vector2.ZERO
var _place_path: String = ""
var _drag: bool = false
var _dragging_prop: bool = false
var _seed_text: String = "1"
var _seamless_cache: Dictionary = {}
var _asset_options: OptionButton
var _message: String = ""
var _message_is_error: bool = false


func _init(room: RoomData = null) -> void:
	_room = room
	if room != null:
		_config = BackgroundController.config_for_room(room).duplicate(true)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process_unhandled_key_input(true)
	build_ui()


# ---------------------------------------------------------------------------
# Построение интерфейса
# ---------------------------------------------------------------------------

func build_ui() -> void:
	for child in get_children():
		child.queue_free()
	_tab_buttons.clear()

	var scrim: ColorRect = ColorRect.new()
	scrim.color = GamePalette.SCRIM
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 14, GamePalette.STROKE, 1, 16, 12))
	panel.custom_minimum_size = Vector2(clampf(get_viewport_rect().size.x - 32.0, 320.0, 760.0), 0.0)
	center.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)

	content.add_child(UiKit.label("Фон комнаты", 20, GamePalette.TEXT))
	var hint: Label = UiKit.label("Три независимых слоя: база, параллакс и пропы. Загруженные картинки открываются в оригинальном размере, их можно двигать, менять им размер и включить бесшовный повтор по X. Собранный фон можно сохранить как пресет.", 12, GamePalette.TEXT_MUTED, true)
	content.add_child(hint)

	# Сохранение и загрузка собранного фона.
	var preset_row1: HBoxContainer = HBoxContainer.new()
	preset_row1.add_theme_constant_override("separation", 8)
	content.add_child(preset_row1)
	preset_row1.add_child(UiKit.label("Свой фон:", 14, GamePalette.TEXT))
	_preset_name_edit = LineEdit.new()
	_preset_name_edit.placeholder_text = "Имя фона"
	_preset_name_edit.custom_minimum_size = Vector2(200.0, 40.0)
	_preset_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.input_height(_preset_name_edit, 40)
	preset_row1.add_child(_preset_name_edit)
	var save_preset_button: Button = UiKit.button("Сохранить фон", true, 40, 150)
	save_preset_button.pressed.connect(_on_save_preset_pressed)
	preset_row1.add_child(save_preset_button)
	var preset_row2: HBoxContainer = HBoxContainer.new()
	preset_row2.add_theme_constant_override("separation", 8)
	content.add_child(preset_row2)
	preset_row2.add_child(UiKit.label("Сохранённые фоны:", 14, GamePalette.TEXT))
	_preset_option = OptionButton.new()
	_preset_option.custom_minimum_size = Vector2(240.0, 40.0)
	_preset_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_option.fit_to_longest_item = false
	_preset_option.clip_text = true
	UiKit.input_height(_preset_option, 40)
	_preset_option.item_selected.connect(func(index: int) -> void:
		if index >= 0 and _preset_name_edit != null:
			_preset_name_edit.text = str(_preset_option.get_item_metadata(index))
	)
	preset_row2.add_child(_preset_option)
	var load_preset_button: Button = UiKit.button("Загрузить", false, 40, 110)
	load_preset_button.pressed.connect(_on_load_preset_pressed)
	preset_row2.add_child(load_preset_button)
	var delete_preset_button: Button = UiKit.button("Удалить", false, 40, 100, true)
	delete_preset_button.pressed.connect(_on_delete_preset_pressed)
	preset_row2.add_child(delete_preset_button)
	_refresh_presets()

	# Предпросмотр.
	_preview = PreviewCanvas.new()
	_preview.dialog_ref = self

	# Вкладки.
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for tab_info in [["base", "База"], ["parallax", "Параллакс"], ["props", "Пропы"]]:
		var tab_id: String = str(tab_info[0])
		var tab_button: Button = UiKit.button(str(tab_info[1]), tab_id == _tab, 44)
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.pressed.connect(_on_tab_pressed.bind(tab_id))
		tabs.add_child(tab_button)
		_tab_buttons[tab_id] = tab_button

	# Прокручиваемая область: превью, вкладки и содержимое, чтобы окно не выходило за пределы рабочего окна.
	var middle_scroll: ScrollContainer = ScrollContainer.new()
	middle_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	middle_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	middle_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(middle_scroll)

	var middle: VBoxContainer = VBoxContainer.new()
	middle.add_theme_constant_override("separation", 8)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle_scroll.add_child(middle)

	middle.add_child(_preview)
	middle.add_child(tabs)

	_tab_host = VBoxContainer.new()
	_tab_host.add_theme_constant_override("separation", 8)
	_tab_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(_tab_host)

	_message_label = UiKit.label("", 12, GamePalette.TEXT_MUTED, true)
	_message_label.custom_minimum_size = Vector2(0.0, 20.0)
	middle.add_child(_message_label)

	# Ограничиваем размеры панели по рабочему окну.
	var _update_dialog_size: Callable = func() -> void:
		var vp: Vector2 = get_viewport_rect().size
		panel.custom_minimum_size = Vector2(clampf(vp.x - 32.0, 320.0, 760.0), panel.custom_minimum_size.y)
		middle_scroll.custom_minimum_size = Vector2(middle_scroll.custom_minimum_size.x, clampf(vp.y - 250.0, 200.0, 420.0))
	resized.connect(_update_dialog_size)
	get_viewport().size_changed.connect(_update_dialog_size)
	_update_dialog_size.call()

	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	content.add_child(footer)
	var cancel_button: Button = UiKit.button("Отмена", false, 48)
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.pressed.connect(func() -> void: closed.emit())
	footer.add_child(cancel_button)
	var apply_button: Button = UiKit.button("Применить", true, 48)
	apply_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_button.pressed.connect(_on_apply_pressed)
	footer.add_child(apply_button)

	if _file_dialog == null:
		_file_dialog = FileDialog.new()
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.filters = PackedStringArray(["*.png, *.webp, *.jpg, *.jpeg ; Изображения"])
		_file_dialog.title = "Выберите изображение"
		_file_dialog.file_selected.connect(_on_file_selected)
		add_child(_file_dialog)

	_rebuild_tab()
	_set_message(_message, _message_is_error)


func _ensure_config() -> void:
	if _config.is_empty():
		_config = {
			"base": BackgroundController.default_base(),
			"parallax": {"enabled": false, "layers": []},
			"props": [],
		}
	if not _config.has("base") or not (_config.base is Dictionary):
		_config["base"] = BackgroundController.default_base()
	if not _config.has("parallax") or not (_config.parallax is Dictionary):
		_config["parallax"] = {"enabled": false, "layers": []}
	if not _config.has("props") or not (_config.props is Array):
		_config["props"] = []


func _after_change(rebuild: bool = true) -> void:
	if _preview != null:
		_preview.queue_redraw()
	if rebuild:
		_rebuild_tab()
	else:
		_refresh_preview()


func _refresh_preview() -> void:
	if _preview != null:
		_preview.queue_redraw()


func _refresh_presets() -> void:
	if _preset_option == null:
		return
	_preset_option.clear()
	var presets: Array = BackgroundController.list_presets()
	if presets.is_empty():
		_preset_option.add_item("Пока нет сохранённых фонов")
		_preset_option.disabled = true
		return
	_preset_option.disabled = false
	for preset in presets:
		_preset_option.add_item(str(preset.name))
		_preset_option.set_item_metadata(_preset_option.item_count - 1, str(preset.name))
	_preset_option.select(0)


func _on_save_preset_pressed() -> void:
	_ensure_config()
	var preset_name: String = _preset_name_edit.text if _preset_name_edit != null else ""
	var result: Dictionary = BackgroundController.save_preset(preset_name, _config)
	_set_message(str(result.get("message", "")), not bool(result.get("ok", false)))
	if bool(result.get("ok", false)):
		_refresh_presets()
		if _preset_name_edit != null:
			_preset_name_edit.text = str(result.get("name", preset_name))


func _on_load_preset_pressed() -> void:
	if _preset_option == null or _preset_option.disabled or _preset_option.item_count == 0:
		return
	var preset_name: String = str(_preset_option.get_item_metadata(maxi(_preset_option.selected, 0)))
	var result: Dictionary = BackgroundController.load_preset(preset_name)
	if not bool(result.get("ok", false)):
		_set_message(str(result.get("message", "Не удалось загрузить пресет.")), true)
		return
	_config = (result.get("config", {}) as Dictionary).duplicate(true)
	if _config.is_empty():
		_config = {}
	_selected_prop = -1
	_selected_layer = 0
	_place_path = ""
	_set_message(str(result.get("message", "Фон загружен.")))
	_after_change(true)


func _on_delete_preset_pressed() -> void:
	if _preset_option == null or _preset_option.disabled or _preset_option.item_count == 0:
		return
	var preset_name: String = str(_preset_option.get_item_metadata(maxi(_preset_option.selected, 0)))
	var result: Dictionary = BackgroundController.delete_preset(preset_name)
	_set_message(str(result.get("message", "")), not bool(result.get("ok", false)))
	_refresh_presets()


func _set_message(text: String, is_error: bool = false) -> void:
	_message = text
	_message_is_error = is_error
	if _message_label != null:
		_message_label.text = text
		_message_label.add_theme_color_override("font_color", GamePalette.DANGER if is_error else GamePalette.TEXT_MUTED)


func _on_tab_pressed(tab_id: String) -> void:
	if _tab == tab_id:
		return
	_tab = tab_id
	for key in _tab_buttons.keys():
		(_tab_buttons[key] as Button).button_pressed = key == _tab
	_rebuild_tab()


func _rebuild_tab() -> void:
	if _tab_host == null:
		return
	for child in _tab_host.get_children():
		_tab_host.remove_child(child)
		child.queue_free()
	match _tab:
		"base":
			_build_base_tab()
		"parallax":
			_build_parallax_tab()
		_:
			_build_props_tab()


# ---------------------------------------------------------------------------
# Вкладка «База»
# ---------------------------------------------------------------------------

func _add_slider(parent: Control, caption: String, target: Dictionary, key: String, lo: float, hi: float, step: float, fallback: float = 0.0, decimals: int = 2) -> HSlider:
	## Ползунок, который пишет значение в словарь target[key] и обновляет превью.
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var cap: Label = UiKit.label(caption, 12, GamePalette.TEXT_MUTED)
	cap.custom_minimum_size = Vector2(200.0, 0.0)
	row.add_child(cap)
	var slider: HSlider = HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.value = clampf(float(target.get(key, fallback)), lo, hi)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(150.0, 28.0)
	row.add_child(slider)
	var value_label: Label = UiKit.label("%.*f" % [decimals, float(slider.value)], 12, GamePalette.TEXT)
	value_label.custom_minimum_size = Vector2(44.0, 0.0)
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void:
		target[key] = value
		value_label.text = "%.*f" % [decimals, value]
		_refresh_preview()
	)
	return slider


func _build_base_tab() -> void:
	_ensure_config()
	var base: Dictionary = _config.base
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_tab_host.add_child(row)
	row.add_child(UiKit.label("Тип базы:", 14, GamePalette.TEXT))
	var mode_option: OptionButton = OptionButton.new()
	for title in MODE_TITLES:
		mode_option.add_item(str(title))
	mode_option.select(maxi(MODE_IDS.find(str(base.get("mode", "solid"))), 0))
	mode_option.custom_minimum_size = Vector2(200.0, 44.0)
	UiKit.input_height(mode_option, 44)
	mode_option.item_selected.connect(func(index: int) -> void:
		_ensure_config()
		_config.base["mode"] = MODE_IDS[index]
		if MODE_IDS[index] == "image" and (str(_config.base.get("path", "")) == "" or not BackgroundController._path_readable(str(_config.base.path))):
			_set_message("Нажмите «Загрузить с ПК…», чтобы выбрать картинку базы.")
		else:
			_set_message("")
		_after_change(true)
	)
	row.add_child(mode_option)
	var mode_now: String = str(base.get("mode", "solid"))

	if mode_now == "solid" or mode_now == "gradient" or mode_now == "shader":
		var color_row: HBoxContainer = HBoxContainer.new()
		color_row.add_theme_constant_override("separation", 8)
		_tab_host.add_child(color_row)
		color_row.add_child(UiKit.label("Цвет" if mode_now == "solid" else "Цвет сверху:", 14, GamePalette.TEXT))
		var picker1: ColorPickerButton = ColorPickerButton.new()
		picker1.color = Color.html(str(base.get("color", "#16233a")))
		picker1.custom_minimum_size = Vector2(72.0, 40.0)
		picker1.color_changed.connect(func(color: Color) -> void:
			_ensure_config()
			_config.base["color"] = color.to_html(false)
			_refresh_preview()
		)
		color_row.add_child(picker1)
		if mode_now != "solid":
			color_row.add_child(UiKit.label("Цвет снизу:", 14, GamePalette.TEXT))
			var picker2: ColorPickerButton = ColorPickerButton.new()
			picker2.color = Color.html(str(base.get("color2", "#0b1322")))
			picker2.custom_minimum_size = Vector2(72.0, 40.0)
			picker2.color_changed.connect(func(color: Color) -> void:
				_ensure_config()
				_config.base["color2"] = color.to_html(false)
				_refresh_preview()
			)
			color_row.add_child(picker2)

	if mode_now == "shader":
		var shader_row: HBoxContainer = HBoxContainer.new()
		shader_row.add_theme_constant_override("separation", 8)
		_tab_host.add_child(shader_row)
		shader_row.add_child(UiKit.label("Шейдер:", 14, GamePalette.TEXT))
		var shader_option: OptionButton = OptionButton.new()
		for preset in BackgroundController.SHADER_PRESETS:
			shader_option.add_item(str(preset.title))
			shader_option.set_item_metadata(shader_option.item_count - 1, str(preset.id))
		shader_option.custom_minimum_size = Vector2(260.0, 44.0)
		UiKit.input_height(shader_option, 44)
		for i in range(shader_option.item_count):
			if str(shader_option.get_item_metadata(i)) == str(base.get("shader", "gradient_grain")):
				shader_option.select(i)
				break
		shader_option.item_selected.connect(func(index: int) -> void:
			_ensure_config()
			_config.base["shader"] = str(shader_option.get_item_metadata(index))
			_refresh_preview()
		)
		shader_row.add_child(shader_option)

	if mode_now == "image":
		_tab_host.add_child(UiKit.label("Файл базы:", 14, GamePalette.TEXT))
		var path_text: String = str(base.get("path", ""))
		var path_label: Label = UiKit.label(path_text if path_text != "" else "не выбран", 12, GamePalette.TEXT_MUTED, true)
		_tab_host.add_child(path_label)
		var image_row: HBoxContainer = HBoxContainer.new()
		image_row.add_theme_constant_override("separation", 8)
		_tab_host.add_child(image_row)
		var load_button: Button = UiKit.button("Загрузить с ПК…", true, 44)
		load_button.pressed.connect(func() -> void: _open_file_dialog("base"))
		image_row.add_child(load_button)
		var custom: Array = BackgroundController.list_custom_assets("base")
		if not custom.is_empty():
			var existing_option: OptionButton = OptionButton.new()
			existing_option.add_item("Из загруженных…")
			for asset in custom:
				existing_option.add_item("%s (%dx%d)" % [str(asset.title), int(asset.width), int(asset.height)])
				existing_option.set_item_metadata(existing_option.item_count - 1, str(asset.path))
			existing_option.custom_minimum_size = Vector2(220.0, 44.0)
			UiKit.input_height(existing_option, 44)
			existing_option.item_selected.connect(func(index: int) -> void:
				if index <= 0:
					return
				_ensure_config()
				_config.base["mode"] = "image"
				_config.base["path"] = str(existing_option.get_item_metadata(index))
				var picked_width: int = 0
				var picked_height: int = 0
				for asset in custom:
					if str(asset.path) == str(_config.base.path):
						picked_width = int(asset.width)
						picked_height = int(asset.height)
						break
				_set_base_original_size(_config.base, picked_width, picked_height)
				_set_message("База: %s" % str(existing_option.get_item_metadata(index)).get_file())
				_after_change(true)
			)
			image_row.add_child(existing_option)
		var clear_button: Button = UiKit.button("Убрать", false, 44, 0, true)
		clear_button.pressed.connect(func() -> void:
			_ensure_config()
			_config.base["path"] = ""
			_config.base["mode"] = "gradient"
			_after_change(true)
		)
		image_row.add_child(clear_button)
		var fill_button: Button = UiKit.button("На всю комнату", false, 44)
		fill_button.pressed.connect(func() -> void:
			_ensure_config()
			_config.base["x"] = 0.0
			_config.base["y"] = 0.0
			_config.base["w"] = 1.0
			_config.base["h"] = 1.0
			_set_message("База растянута на всю комнату.")
			_after_change(true)
		)
		_tab_host.add_child(fill_button)
		_tab_host.add_child(UiKit.label("Положение и размер картинки (доли комнаты). Можно также перетаскивать картинку прямо в превью.", 11, GamePalette.TEXT_MUTED, true))
		_add_slider(_tab_host, "Сдвиг X", base, "x", -2.0, 2.0, 0.01)
		_add_slider(_tab_host, "Сдвиг Y", base, "y", -2.0, 2.0, 0.01)
		_add_slider(_tab_host, "Ширина", base, "w", 0.05, 4.0, 0.01, 1.0)
		_add_slider(_tab_host, "Высота", base, "h", 0.05, 4.0, 0.01, 1.0)
		_add_slider(_tab_host, "Автоскролл X", base, "autoscroll_x", -2.0, 2.0, 0.0001, 0.0, 4)
		_add_slider(_tab_host, "Автоскролл Y", base, "autoscroll_y", -2.0, 2.0, 0.0001, 0.0, 4)
		_add_slider(_tab_host, "Реакция на движение X", base, "scroll_scale_x", 0.0, 1.5, 0.01, 0.0, 2)
		_add_slider(_tab_host, "Реакция на движение Y", base, "scroll_scale_y", 0.0, 1.5, 0.01, 0.0, 2)
		var base_tile_check: CheckBox = CheckBox.new()
		base_tile_check.text = "Бесшовный повтор по X (плитка сохраняет пропорции)"
		base_tile_check.button_pressed = bool(base.get("tile_x", false))
		base_tile_check.toggled.connect(func(pressed: bool) -> void:
			_ensure_config()
			_config.base["tile_x"] = pressed
			_set_message("База повторяется по X." if pressed else "Повтор базы по X выключен.")
			_refresh_preview()
		)
		_tab_host.add_child(base_tile_check)
		var base_tile_all: CheckBox = CheckBox.new()
		base_tile_all.text = "Плитка по всей комнате (X и Y) — для карты мира"
		base_tile_all.button_pressed = bool(base.get("tile", false))
		base_tile_all.toggled.connect(func(pressed: bool) -> void:
			_ensure_config()
			_config.base["tile"] = pressed
			_set_message("База повторяется плиткой по всей комнате." if pressed else "Плитка по всей комнате выключена.")
			_refresh_preview()
		)
		_tab_host.add_child(base_tile_all)
		_add_slider(_tab_host, "Размер плитки, px", base, "tile_size", 64.0, 2048.0, 32.0, 512.0, 0)
	else:
		_tab_host.add_child(UiKit.label("Заливка, градиент и шейдер всегда занимают всю комнату. Для картинки выберите тип «Картинка с ПК» или перетащите файл в окно. Картинка открывается в оригинальном размере, её можно двигать, менять размер и включить повтор по X.", 12, GamePalette.TEXT_MUTED, true))


# ---------------------------------------------------------------------------
# Вкладка «Параллакс»
# ---------------------------------------------------------------------------

func _seamless_text(path: String) -> Dictionary:
	if _seamless_cache.has(path):
		return _seamless_cache[path]
	var result: Dictionary = {"ok": false, "text": "не проверено"}
	var image: Image = Image.new()
	if image.load(path) == OK and not image.is_empty():
		result = BackgroundController.check_seamless_x(image)
	_seamless_cache[path] = result
	return result


func _build_parallax_tab() -> void:
	_ensure_config()
	var parallax: Dictionary = _config.parallax
	var layers: Array = parallax.get("layers", [])
	_selected_layer = clampi(_selected_layer, 0, maxi(layers.size() - 1, 0))
	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	_tab_host.add_child(top_row)
	var check: CheckBox = CheckBox.new()
	check.text = "Включить параллакс"
	check.button_pressed = bool(parallax.get("enabled", false))
	check.disabled = layers.is_empty()
	check.toggled.connect(func(pressed: bool) -> void:
		_ensure_config()
		_config.parallax["enabled"] = pressed
		_set_message("Параллакс включён." if pressed else "Параллакс выключен — слои скрыты.")
		_refresh_preview()
	)
	top_row.add_child(check)
	var add_button: Button = UiKit.button("Добавить слой с ПК…", true, 44)
	add_button.disabled = layers.size() >= BackgroundController.MAX_PARALLAX_LAYERS
	add_button.pressed.connect(func() -> void:
		_replace_layer_index = -1
		_open_file_dialog("parallax")
	)
	top_row.add_child(add_button)

	if layers.is_empty():
		_tab_host.add_child(UiKit.label("Слоёв нет. Нажмите «Добавить слой с ПК…» или перетащите PNG/WebP с прозрачностью в окно. Слои повторяются по X.", 12, GamePalette.TEXT_MUTED, true))
		return

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 190.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tab_host.add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

	for index in range(layers.size()):
		var layer: Dictionary = layers[index]
		var card: PanelContainer = PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL_ALT, 8, GamePalette.STROKE, 1, 8, 6))
		list.add_child(card)
		var card_box: VBoxContainer = VBoxContainer.new()
		card_box.add_theme_constant_override("separation", 4)
		card.add_child(card_box)

		var head: HBoxContainer = HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		card_box.add_child(head)
		var layer_id: String = str(layer.get("id", "far"))
		head.add_child(UiKit.label("Слой %d: %s" % [index + 1, "дальний" if layer_id == "far" else "средний"], 14, GamePalette.TEXT))
		var file_label: Label = UiKit.label(str(layer.get("path", "")).get_file(), 12, GamePalette.TEXT_MUTED)
		file_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		file_label.clip_text = true
		head.add_child(file_label)
		var replace_button: Button = UiKit.button("Заменить…", false, 36)
		replace_button.pressed.connect(func() -> void:
			_replace_layer_index = index
			_open_file_dialog("parallax")
		)
		head.add_child(replace_button)
		var remove_button: Button = UiKit.button("Убрать", false, 36, 0, true)
		remove_button.pressed.connect(func() -> void:
			_ensure_config()
			if index < _config.parallax.layers.size():
				_config.parallax.layers.remove_at(index)
			if _config.parallax.layers.is_empty():
				_config.parallax["enabled"] = false
			_set_message("Слой параллакса удалён.")
			_after_change(true)
		)
		head.add_child(remove_button)

		var seamless: Dictionary = _seamless_text(str(layer.get("path", "")))
		var seam_text: String = str(seamless.get("text", "не проверено"))
		var seam_label: Label = UiKit.label("Повтор по X: %s" % seam_text, 11, GamePalette.SUCCESS if bool(seamless.get("ok", false)) else GamePalette.GOLD)
		card_box.add_child(seam_label)

		var layer_ref: Dictionary = _config.parallax.layers[index]
		_add_slider(card_box, "Скорость X (от камеры)", layer_ref, "scroll_x", 0.0, 1.5, 0.01, Backgrounds.DEFAULT_FAR_SCROLL_X)
		_add_slider(card_box, "Скорость Y", layer_ref, "scroll_y", 0.0, 0.5, 0.01, Backgrounds.DEFAULT_FAR_SCROLL_Y)
		_add_slider(card_box, "Автоскролл X", layer_ref, "autoscroll_x", -2.0, 2.0, 0.0001, 0.02, 4)
		_add_slider(card_box, "Автоскролл Y", layer_ref, "autoscroll_y", -2.0, 2.0, 0.0001, 0.0, 4)
		_add_slider(card_box, "Сдвиг X (доля комнаты)", layer_ref, "x", -1.0, 1.0, 0.01)
		_add_slider(card_box, "Сдвиг Y (доля комнаты)", layer_ref, "y", -1.0, 1.0, 0.01)
		_add_slider(card_box, "Ширина (доля комнаты)", layer_ref, "w", 0.1, 3.0, 0.01, 1.0)
		_add_slider(card_box, "Высота (доля комнаты)", layer_ref, "h", 0.1, 3.0, 0.01, 1.0)
		var tile_check: CheckBox = CheckBox.new()
		tile_check.text = "Бесшовный повтор по X (плитка сохраняет пропорции)"
		tile_check.button_pressed = bool(layer_ref.get("tile_x", false))
		tile_check.toggled.connect(func(pressed: bool) -> void:
			layer_ref["tile_x"] = pressed
			_refresh_preview()
		)
		card_box.add_child(tile_check)

	_tab_host.add_child(UiKit.label("Слой открывается в оригинальном размере. Перетаскивайте слой в превью, чтобы двигать его; размер меняйте ползунками. Слои идут от дальнего к ближнему. Пропы в параллакс не входят.", 12, GamePalette.TEXT_MUTED, true))


# ---------------------------------------------------------------------------
# Вкладка «Пропы»
# ---------------------------------------------------------------------------

func _build_props_tab() -> void:
	_ensure_config()
	var props: Array = _config.props
	if _selected_prop >= props.size():
		_selected_prop = -1

	# Загрузка и выбор ассета для постановки.
	var asset_row: HBoxContainer = HBoxContainer.new()
	asset_row.add_theme_constant_override("separation", 8)
	_tab_host.add_child(asset_row)
	var load_button: Button = UiKit.button("Загрузить проп с ПК…", true, 44)
	load_button.pressed.connect(func() -> void: _open_file_dialog("prop"))
	asset_row.add_child(load_button)
	var custom: Array = BackgroundController.list_custom_assets("prop")
	_asset_options = OptionButton.new()
	_asset_options.add_item("Выберите загруженный проп…")
	for asset in custom:
		_asset_options.add_item("%s (%dx%d)" % [str(asset.title), int(asset.width), int(asset.height)])
		_asset_options.set_item_metadata(_asset_options.item_count - 1, str(asset.path))
	_asset_options.custom_minimum_size = Vector2(260.0, 44.0)
	UiKit.input_height(_asset_options, 44)
	for i in range(_asset_options.item_count):
		if str(_asset_options.get_item_metadata(i)) == _place_path:
			_asset_options.select(i)
			break
	_asset_options.item_selected.connect(func(index: int) -> void:
		if index <= 0:
			_place_path = ""
			_set_message("Выберите проп или загрузите новый.")
		else:
			_place_path = str(_asset_options.get_item_metadata(index))
			_set_message("Кликните по превью, чтобы поставить проп «%s»." % _place_path.get_file())
		_refresh_preview()
	)
	asset_row.add_child(_asset_options)
	if _place_path != "":
		var stop_button: Button = UiKit.button("Стоп", false, 44)
		stop_button.pressed.connect(func() -> void:
			_place_path = ""
			_set_message("Постановка пропов выключена. Клик по пропу выбирает его.")
			_rebuild_tab()
		)
		asset_row.add_child(stop_button)

	_tab_host.add_child(UiKit.label("Клик по превью ставит выбранный проп или выбирает существующий. Перетаскивание двигает проп. Координаты хранятся в долях комнаты и пересчитываются при изменении её размера.", 11, GamePalette.TEXT_MUTED, true))

	# Список пропов.
	var list_row: HBoxContainer = HBoxContainer.new()
	list_row.add_theme_constant_override("separation", 8)
	_tab_host.add_child(list_row)
	var prop_option: OptionButton = OptionButton.new()
	prop_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prop_option.custom_minimum_size = Vector2(0.0, 44.0)
	UiKit.input_height(prop_option, 44)
	if props.is_empty():
		prop_option.add_item("Пропов нет")
		prop_option.disabled = true
	else:
		for i in range(props.size()):
			var prop: Dictionary = props[i]
			prop_option.add_item("#%d %s  (%.2f, %.2f)" % [i + 1, str(prop.get("path", "")).get_file(), float(prop.get("x", 0.5)), float(prop.get("y", 0.5))])
		if _selected_prop >= 0:
			prop_option.select(clampi(_selected_prop, 0, props.size() - 1))
	prop_option.item_selected.connect(func(index: int) -> void:
		_selected_prop = index
		_place_path = ""
		_rebuild_tab()
		_refresh_preview()
	)
	list_row.add_child(prop_option)

	# Свойства выбранного пропа.
	if _selected_prop >= 0 and _selected_prop < props.size():
		var prop: Dictionary = props[_selected_prop]
		var action_row: HBoxContainer = HBoxContainer.new()
		action_row.add_theme_constant_override("separation", 6)
		_tab_host.add_child(action_row)
		var flip_button: Button = UiKit.button("Отразить", false, 40)
		flip_button.pressed.connect(func() -> void:
			prop["flip"] = not bool(prop.get("flip", false))
			_rebuild_tab()
			_refresh_preview()
		)
		action_row.add_child(flip_button)
		var rotate_button: Button = UiKit.button("Поворот 90°", false, 40)
		rotate_button.pressed.connect(func() -> void:
			prop["rotation"] = fposmod(float(prop.get("rotation", 0.0)) + PI * 0.5, TAU)
			_rebuild_tab()
			_refresh_preview()
		)
		action_row.add_child(rotate_button)
		var depth_option: OptionButton = OptionButton.new()
		for title in DEPTH_TITLES:
			depth_option.add_item(str(title))
		depth_option.select(clampi(int(prop.get("depth", 0)) + 2, 0, 4))
		depth_option.custom_minimum_size = Vector2(150.0, 40.0)
		UiKit.input_height(depth_option, 40)
		depth_option.item_selected.connect(func(index: int) -> void:
			prop["depth"] = index - 2
			_refresh_preview()
		)
		action_row.add_child(depth_option)
		var delete_button: Button = UiKit.button("Удалить", false, 40, 0, true)
		delete_button.pressed.connect(func() -> void:
			if _selected_prop >= 0 and _selected_prop < _config.props.size():
				_config.props.remove_at(_selected_prop)
			_selected_prop = clampi(_selected_prop - 1, -1, _config.props.size() - 1)
			_set_message("Проп удалён.")
			_after_change(true)
		)
		action_row.add_child(delete_button)

		var scale_row: HBoxContainer = HBoxContainer.new()
		scale_row.add_theme_constant_override("separation", 6)
		_tab_host.add_child(scale_row)
		var scale_caption: Label = UiKit.label("Масштаб", 12, GamePalette.TEXT_MUTED)
		scale_caption.custom_minimum_size = Vector2(80.0, 0.0)
		scale_row.add_child(scale_caption)
		var scale_slider: HSlider = HSlider.new()
		scale_slider.min_value = 0.2
		scale_slider.max_value = 3.0
		scale_slider.step = 0.05
		scale_slider.value = float(prop.get("scale", 1.0))
		scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scale_slider.custom_minimum_size = Vector2(160.0, 28.0)
		scale_row.add_child(scale_slider)
		var scale_value: Label = UiKit.label("%.2f" % float(scale_slider.value), 12, GamePalette.TEXT)
		scale_value.custom_minimum_size = Vector2(44.0, 0.0)
		scale_row.add_child(scale_value)
		scale_slider.value_changed.connect(func(value: float) -> void:
			prop["scale"] = value
			scale_value.text = "%.2f" % value
			_refresh_preview()
		)
		var auto_x_row: HBoxContainer = HBoxContainer.new()
		auto_x_row.add_theme_constant_override("separation", 6)
		_tab_host.add_child(auto_x_row)
		auto_x_row.add_child(UiKit.label("Автоскролл X", 12, GamePalette.TEXT_MUTED))
		var auto_x_slider: HSlider = HSlider.new()
		auto_x_slider.min_value = -2.0
		auto_x_slider.max_value = 2.0
		auto_x_slider.step = 0.0001
		auto_x_slider.value = float(prop.get("autoscroll_x", 0.01))
		auto_x_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		auto_x_slider.custom_minimum_size = Vector2(160.0, 28.0)
		auto_x_row.add_child(auto_x_slider)
		auto_x_slider.value_changed.connect(func(value: float) -> void:
			prop["autoscroll_x"] = value
			_refresh_preview()
		)
		var auto_y_row: HBoxContainer = HBoxContainer.new()
		auto_y_row.add_theme_constant_override("separation", 6)
		_tab_host.add_child(auto_y_row)
		auto_y_row.add_child(UiKit.label("Автоскролл Y", 12, GamePalette.TEXT_MUTED))
		var auto_y_slider: HSlider = HSlider.new()
		auto_y_slider.min_value = -2.0
		auto_y_slider.max_value = 2.0
		auto_y_slider.step = 0.0001
		auto_y_slider.value = float(prop.get("autoscroll_y", 0.0))
		auto_y_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		auto_y_slider.custom_minimum_size = Vector2(160.0, 28.0)
		auto_y_row.add_child(auto_y_slider)
		auto_y_slider.value_changed.connect(func(value: float) -> void:
			prop["autoscroll_y"] = value
			_refresh_preview()
		)

	# Авторазброс, очистка, сброс.
	var auto_row: HBoxContainer = HBoxContainer.new()
	auto_row.add_theme_constant_override("separation", 6)
	_tab_host.add_child(auto_row)
	auto_row.add_child(UiKit.label("Seed:", 12, GamePalette.TEXT_MUTED))
	var seed_edit: LineEdit = LineEdit.new()
	seed_edit.text = _seed_text
	seed_edit.custom_minimum_size = Vector2(70.0, 40.0)
	UiKit.input_height(seed_edit, 40)
	seed_edit.text_changed.connect(func(text: String) -> void: _seed_text = text)
	auto_row.add_child(seed_edit)
	var scatter_button: Button = UiKit.button("Разбросать", false, 40)
	scatter_button.disabled = _place_path == "" and (props.is_empty() or _selected_prop < 0)
	scatter_button.pressed.connect(func() -> void: _scatter_props())
	auto_row.add_child(scatter_button)
	var clear_button: Button = UiKit.button("Очистить", false, 40, 0, true)
	clear_button.pressed.connect(func() -> void:
		_ensure_config()
		_config["props"] = []
		_selected_prop = -1
		_set_message("Все пропы удалены.")
		_after_change(true)
	)
	auto_row.add_child(clear_button)
	var reset_button: Button = UiKit.button("Сбросить всё", false, 40)
	reset_button.pressed.connect(func() -> void:
		_config = {}
		_selected_prop = -1
		_selected_layer = 0
		_place_path = ""
		_set_message("Фон сброшен: «Без фона».")
		_after_change(true)
	)
	auto_row.add_child(reset_button)


func _scatter_props() -> void:
	_ensure_config()
	var asset_path: String = _place_path
	if asset_path == "" and _selected_prop >= 0 and _selected_prop < _config.props.size():
		asset_path = str(_config.props[_selected_prop].get("path", ""))
	if asset_path == "":
		_set_message("Сначала загрузите или выберите проп.", true)
		return
	var seed_value: int = int(_seed_text.strip_edges()) if _seed_text.strip_edges().is_valid_int() else 1
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var added: int = 0
	for i in range(RANDOM_PROP_COUNT):
		if _config.props.size() >= BackgroundController.MAX_PROPS:
			break
		var depth: int = rng.randi_range(-1, 0)
		_config.props.append({
			"path": asset_path,
			"x": snappedf(rng.randf_range(0.06, 0.94), 0.01),
			"y": snappedf(rng.randf_range(0.55, 0.94), 0.01),
			"scale": snappedf(rng.randf_range(0.7, 1.25), 0.05),
					"flip": rng.randf() < 0.5,
		"rotation": 0.0,
		"depth": depth,
		"autoscroll_x": 0.01,
		"autoscroll_y": 0.0,
		})
		added += 1
	_set_message("Разбросано пропов: %d (seed %d)." % [added, seed_value])
	_after_change(true)


# ---------------------------------------------------------------------------
# Предпросмотр: выбор, постановка, перетаскивание, подсветка
# ---------------------------------------------------------------------------

func _prop_world_rect(prop: Dictionary, world: Vector2) -> Rect2:
	var path: String = str(prop.get("path", ""))
	var texture: Texture2D = BackgroundController._load_texture(path)
	var aspect: float = 1.0
	if texture != null and texture.get_height() > 0:
		aspect = float(texture.get_width()) / float(texture.get_height())
	var h: float = world.y * BackgroundController.PROP_BASE_HEIGHT * clampf(float(prop.get("scale", 1.0)), 0.1, 4.0)
	var w: float = h * aspect
	var center: Vector2 = Vector2(float(prop.get("x", 0.5)) * world.x, float(prop.get("y", 0.5)) * world.y)
	return Rect2(center - Vector2(w * 0.5, h * 0.5), Vector2(w, h))

func _draw_preview_overlay(canvas: CanvasItem, view_transform: Transform2D, world: Vector2) -> void:
	var highlight: Color = Color(1.0, 0.82, 0.3, 0.85)
	if _tab == "base":
		var base: Dictionary = _config.get("base", {})
		if str(base.get("mode", "")) != "image":
			return
		var base_rect: Rect2 = BackgroundController.base_rect(base, world)
		if bool(base.get("tile_x", false)):
			base_rect = Rect2(0.0, base_rect.position.y, world.x, base_rect.size.y)
		canvas.draw_set_transform_matrix(view_transform)
		canvas.draw_rect(base_rect.grow(2.0), highlight, false, 2.0)
		return
	if _tab == "parallax":
		var parallax: Dictionary = _config.get("parallax", {})
		var layers: Array = parallax.get("layers", [])
		if not bool(parallax.get("enabled", false)) or layers.is_empty():
			return
		var layer: Dictionary = layers[clampi(_selected_layer, 0, layers.size() - 1)]
		var layer_rect: Rect2 = BackgroundController.layer_rect(layer, world)
		canvas.draw_set_transform_matrix(view_transform)
		canvas.draw_rect(layer_rect.grow(2.0), highlight, false, 2.0)
		return
	if _tab != "props" or _selected_prop < 0 or _selected_prop >= _config.get("props", []).size():
		return
	var prop: Dictionary = _config.props[_selected_prop]
	var rect: Rect2 = _prop_world_rect(prop, world)
	canvas.draw_set_transform_matrix(view_transform)
	canvas.draw_rect(rect.grow(4.0), highlight, false, 2.0)


func _preview_pressed(norm: Vector2, _view_transform: Transform2D, world: Vector2) -> void:
	_ensure_config()
	if _tab == "base":
		var base: Dictionary = _config.base
		if str(base.get("mode", "")) == "image":
			_dragging_prop = true
			_drag_last_norm = norm
			_set_message("Перетаскивайте картинку базы, чтобы двигать её.")
		else:
			_dragging_prop = false
		return
	if _tab == "parallax":
		var parallax: Dictionary = _config.parallax
		var layers: Array = parallax.get("layers", [])
		if bool(parallax.get("enabled", false)) and not layers.is_empty():
			var world_pos: Vector2 = Vector2(norm.x * world.x, norm.y * world.y)
			var hit: int = -1
			for i in range(layers.size() - 1, -1, -1):
				if BackgroundController.layer_rect(layers[i], world).has_point(world_pos):
					hit = i
					break
			if hit < 0:
				hit = clampi(_selected_layer, 0, layers.size() - 1)
			_selected_layer = hit
			_dragging_prop = true
			_drag_last_norm = norm
			_set_message("Слой %d выбран. Перетаскивайте, чтобы двигать его." % (hit + 1))
			_rebuild_tab()
			_refresh_preview()
		else:
			_dragging_prop = false
		return
	if _place_path != "":
		var x: float = clampf(norm.x, 0.0, 1.0)
		var y: float = clampf(norm.y, 0.0, 1.0)
		_config.props.append({
			"path": _place_path,
			"x": snappedf(x, 0.01),
			"y": snappedf(y, 0.01),
			"scale": 1.0,
			"flip": false,
					"rotation": 0.0,
		"depth": 0,
		"autoscroll_x": 0.01,
		"autoscroll_y": 0.0,
		})
		_selected_prop = _config.props.size() - 1
		_drag = true
		_dragging_prop = true
		_set_message("Проп поставлен (#%d). Перетащите, чтобы подвинуть." % _config.props.size())
		_after_change(true)
		return
	# Выбор ближайшего пропа под курсором (сверху вниз по списку).
	var world_pos: Vector2 = Vector2(norm.x * world.x, norm.y * world.y)
	var hit: int = -1
	for i in range(_config.props.size() - 1, -1, -1):
		var rect: Rect2 = _prop_world_rect(_config.props[i], world)
		if rect.grow(6.0).has_point(world_pos):
			hit = i
			break
	if hit >= 0:
		_selected_prop = hit
		_drag = true
		_dragging_prop = true
		_set_message("Выбран проп #%d. Перетаскивайте, чтобы двигать, или используйте кнопки ниже." % (hit + 1))
		_rebuild_tab()
	else:
		_selected_prop = -1
		_drag = false
		_dragging_prop = false
		_set_message("Проп не выбран.")
		_rebuild_tab()
	_refresh_preview()


func _move_dragged_prop(norm: Vector2) -> void:
	if _tab == "base":
		var base: Dictionary = _config.get("base", {})
		if base.is_empty():
			return
		var delta: Vector2 = norm - _drag_last_norm
		_drag_last_norm = norm
		base["x"] = clampf(snappedf(float(base.get("x", 0.0)) + delta.x, 0.01), -2.0, 2.0)
		base["y"] = clampf(snappedf(float(base.get("y", 0.0)) + delta.y, 0.01), -2.0, 2.0)
		_refresh_preview()
		return
	if _tab == "parallax":
		var layers: Array = _config.get("parallax", {}).get("layers", [])
		if _selected_layer < 0 or _selected_layer >= layers.size():
			return
		var layer: Dictionary = layers[_selected_layer]
		var delta: Vector2 = norm - _drag_last_norm
		_drag_last_norm = norm
		layer["x"] = clampf(snappedf(float(layer.get("x", 0.0)) + delta.x, 0.01), -1.0, 1.0)
		layer["y"] = clampf(snappedf(float(layer.get("y", 0.0)) + delta.y, 0.01), -1.0, 1.0)
		_refresh_preview()
		return
	if _selected_prop < 0 or _selected_prop >= _config.get("props", []).size():
		return
	var prop: Dictionary = _config.props[_selected_prop]
	prop["x"] = snappedf(clampf(norm.x, 0.0, 1.0), 0.01)
	prop["y"] = snappedf(clampf(norm.y, 0.0, 1.0), 0.01)
	_refresh_preview()


# ---------------------------------------------------------------------------
# Загрузка файлов (кнопка и drag-and-drop)
# ---------------------------------------------------------------------------

func _set_base_original_size(target: Dictionary, image_width: int, image_height: int) -> void:
	## Ставит картинку базы или слоя в оригинальном размере по центру комнаты.
	if target == null or image_width <= 0 or image_height <= 0 or _room == null:
		return
	var room_size: Vector2 = Vector2(float(_room.width * GameConfig.CELL_SIZE), float(_room.height * GameConfig.CELL_SIZE))
	var w: float = clampf(float(image_width) / maxf(room_size.x, 1.0), 0.05, 4.0)
	var h: float = clampf(float(image_height) / maxf(room_size.y, 1.0), 0.05, 4.0)
	target["w"] = snappedf(w, 0.001)
	target["h"] = snappedf(h, 0.001)
	target["x"] = snappedf(clampf(0.5 - w * 0.5, -2.0, 2.0), 0.001)
	target["y"] = snappedf(clampf(0.5 - h * 0.5, -2.0, 2.0), 0.001)


func _open_file_dialog(kind: String) -> void:
	_import_kind = kind
	if _file_dialog == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	_file_dialog.popup_centered(Vector2i(mini(760, int(vp.x) - 40), mini(480, int(vp.y) - 40)))


func _on_file_selected(path: String) -> void:
	_import_file(path, _import_kind)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var files: Variant = (data as Dictionary).get("files", [])
	if not (files is Array) or (files as Array).is_empty():
		return false
	for raw in files:
		if BackgroundController.is_supported_image(str(raw)):
			return true
	return false


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not _can_drop_data(_at_position, data):
		return
	var kind: String = "base"
	if _tab == "parallax":
		kind = "parallax"
	elif _tab == "props":
		kind = "prop"
	for raw in (data as Dictionary).get("files", []):
		if BackgroundController.is_supported_image(str(raw)):
			_import_file(str(raw), kind)


func _import_file(path: String, kind: String) -> void:
	var result: Dictionary = BackgroundController.import_image(path, kind)
	if not bool(result.get("ok", false)):
		_set_message(str(result.get("message", "Не удалось загрузить файл.")), true)
		return
	_ensure_config()
	var asset_path: String = str(result.get("path", ""))
	_message_is_error = false
	match kind:
		"base":
			_config.base["mode"] = "image"
			_config.base["path"] = asset_path
			_config.base["tile_x"] = false
			_set_base_original_size(_config.base, int(result.get("width", 0)), int(result.get("height", 0)))
			_set_message("База загружена: %s" % str(result.get("message", "")))
			_tab = "base"
		"parallax":
			var layers: Array = _config.parallax.get("layers", [])
			var layer: Dictionary = BackgroundController.default_layer(asset_path, "mid" if layers.size() >= 1 else "far")
			_set_base_original_size(layer, int(result.get("width", 0)), int(result.get("height", 0)))
			if layers.size() >= 1:
				layer.scroll_x = 0.2
				layer.scroll_y = 0.02
			if _replace_layer_index >= 0 and _replace_layer_index < layers.size():
				layer.id = str(layers[_replace_layer_index].get("id", layer.id))
				layer.scroll_x = float(layers[_replace_layer_index].get("scroll_x", layer.scroll_x))
				layer.scroll_y = float(layers[_replace_layer_index].get("scroll_y", layer.scroll_y))
				layer.x = float(layers[_replace_layer_index].get("x", 0.0))
				layer.y = float(layers[_replace_layer_index].get("y", 0.0))
				layer.w = float(layers[_replace_layer_index].get("w", 1.0))
				layer.h = float(layers[_replace_layer_index].get("h", 1.0))
				layer.tile_x = bool(layers[_replace_layer_index].get("tile_x", false))
				layer.autoscroll_x = float(layers[_replace_layer_index].get("autoscroll_x", layer.autoscroll_x))
				layer.autoscroll_y = float(layers[_replace_layer_index].get("autoscroll_y", layer.autoscroll_y))
				layers[_replace_layer_index] = layer
				_selected_layer = _replace_layer_index
			elif layers.size() < BackgroundController.MAX_PARALLAX_LAYERS:
				layers.append(layer)
				_selected_layer = layers.size() - 1
			else:
				_set_message("Достигнут лимит слоёв параллакса (%d)." % BackgroundController.MAX_PARALLAX_LAYERS, true)
				return
			_replace_layer_index = -1
			_config.parallax["enabled"] = true
			_set_message("%s Слой открыт в оригинальном размере: двигайте его в превью или ползунками." % str(result.get("message", "Слой загружен.")))
			_tab = "parallax"
		"prop":
			_place_path = asset_path
			_selected_prop = -1
			_set_message("%s Кликните по превью, чтобы поставить проп." % str(result.get("message", "Проп загружен.")))
			_tab = "props"
	if _tab != "base" or kind == "base":
		for key in _tab_buttons.keys():
			(_tab_buttons[key] as Button).button_pressed = key == _tab
	_after_change(true)


func _on_apply_pressed() -> void:
	var clean: Dictionary = BackgroundController.normalize_config(_config)
	background_config_applied.emit(clean)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
		closed.emit()
		get_viewport().set_input_as_handled()
