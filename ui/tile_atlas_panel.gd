class_name TileAtlasPanel
extends Window
## Окно атласа тайлов: размер клетки при импорте и выбор тайла/штампа.
## Мобильный ввод первичный: цели нажатия не меньше 48 px, зум и прокрутка.

signal tile_chosen(path: String, tile: Vector2i, stamp_size: Vector2i, flip_h: bool, variants: Array, weights: Dictionary, terrain: bool)
## tile_options_changed — настройки кисти: углы автотайла, приоритет территории (1..9),
## отражение по вертикали, поворот тайла (0..3), транспонирование и слои тайла
## (физ. слой, навигация, окклюзия); разметка автотайла стрелками:
## terrain_marked — включена, terrain_name — имя территории, terrain_match — режим
## (0 — стороны и углы, 1 — стороны, 2 — углы).
signal tile_options_changed(corners: bool, prio: int, flip_v: bool, rot: int, transpose: bool, solid: bool, nav: bool, occluder: bool, terrain_marked: bool, terrain_name: String, terrain_match: int)
## variants — несколько тайлов, выбранных Shift+кликом (кисть чередует их случайно),
## weights — вес каждого тайла набора (как Probability в TileMap).

const CELL_MIN_PX: float = 48.0


class AtlasPreview extends Control:
	var panel: TileAtlasPanel = null

	func _draw() -> void:
		if panel != null:
			panel.draw_preview(self)

	func _gui_input(event: InputEvent) -> void:
		if panel != null:
			panel.handle_preview_input(event)


var _path: String = ""
var _import_mode: bool = false
var _tile_w: int = TileBrush.DEFAULT_TILE_SIZE
var _tile_h: int = TileBrush.DEFAULT_TILE_SIZE
var _zoom: float = 1.0
var _sel_start: Vector2i = Vector2i.ZERO
var _sel_end: Vector2i = Vector2i.ZERO
var _variants: Array = []  ## тайлы для случайного чередования: [{"path": String, "tile": Vector2i}], можно из разных наборов
var _variant_weights: Dictionary = {}  ## "путь|col,row" -> float, вес тайла набора (любого атласа)
var _weight_cell: Vector2i = Vector2i(-1, -1)  ## чей вес правит SpinBox
var _dragging: bool = false
var _built: bool = false

var _preview: AtlasPreview = null
var _scroll: ScrollContainer = null
var _toolbar_scroll: ScrollContainer = null
var _fitting: bool = false  ## защита от повторного входа при подгонке размера окна
var _sets_row: HFlowContainer = null
var _sets_option: OptionButton = null
var _atlas_list: Array = []  ## все атласы наборов: [{path, title}], как Atlas Source в TileSet
var _size_row: HFlowContainer = null
var _size_spin: SpinBox = null
var _weight_row: HFlowContainer = null
var _weight_spin: SpinBox = null
var _weight_edit_check: CheckButton = null  ## режим правки весов: тап выбирает любой тайл
var _flip_check: CheckButton = null
var _terrain_check: CheckButton = null
var _terrain_row: HFlowContainer = null
var _terrain_corners_check: CheckButton = null
var _terrain_prio_spin: SpinBox = null
var _terrain_kind_option: OptionButton = null  ## раскладка автотайла: 0 — сетка 4×4, 1 — разметка стрелками
var _peering_row: HFlowContainer = null
var _terrain_name_option: OptionButton = null
var _terrain_match_option: OptionButton = null
var _bits_row: HFlowContainer = null
var _bits_member_check: CheckButton = null
var _bit_checks: Array = []  ## 8 переключателей бит соседей (стороны и углы)
var _syncing_bits: bool = false  ## защита от сигналов при обновлении галочек
var _transform_row: HFlowContainer = null
var _flip_v_check: CheckButton = null
var _transpose_check: CheckButton = null
var _rotate_button: Button = null
var _rot: int = 0  ## поворот тайла ×90° по часовой (0..3)
var _layers_row: HFlowContainer = null
var _solid_check: CheckButton = null
var _nav_check: CheckButton = null
var _occluder_check: CheckButton = null
var _keep_open_check: CheckButton = null
var _ok_button: Button = null
var _info_label: Label = null


func set_atlases(atlases: Array) -> void:
	## Список всех атласов-наборов для переключения внутри палитры.
	_atlas_list = atlases.duplicate(true)
	_fill_sets_option()


func _fill_sets_option() -> void:
	## Заполняет выпадающий список наборов (вызывается и после постройки окна).
	if _sets_option == null:
		return
	_sets_option.clear()
	for atlas_asset in _atlas_list:
		var title_text: String = str((atlas_asset as Dictionary).get("title", "атлас"))
		var tile_px: int = TileBrush.tile_size_of(str((atlas_asset as Dictionary).get("path", ""))).x
		_sets_option.add_item("%s (%d px)" % [title_text, tile_px])
	_sync_sets_option()


func _sync_sets_option() -> void:
	## Отмечает в списке открытый сейчас атлас.
	if _sets_option == null:
		return
	_sets_option.select(-1)
	for i in range(_atlas_list.size()):
		if str((_atlas_list[i] as Dictionary).get("path", "")) == _path:
			if i < _sets_option.item_count:
				_sets_option.select(i)
			break


func _on_set_selected(index: int) -> void:
	## Переключение на другой атлас без закрытия окна палитры.
	if index < 0 or index >= _atlas_list.size():
		return
	var next_path: String = str((_atlas_list[index] as Dictionary).get("path", ""))
	if next_path == "" or next_path == _path:
		return
	open(next_path, false, true)


func _variant_key(path: String, cell: Vector2i) -> String:
	return "%s|%d,%d" % [path, cell.x, cell.y]


func _merge_atlas_weights(atlas_path: String) -> void:
	## Добавляет веса из JSON атласа в общий словарь (уже правленные значения не теряются).
	var loaded: Dictionary = TileBrush.tile_weights_of(atlas_path)
	for cell in loaded.keys():
		var key: String = _variant_key(atlas_path, cell as Vector2i)
		if not _variant_weights.has(key):
			_variant_weights[key] = clampf(float(loaded[cell]), 0.1, 100.0)


func _has_variant(path: String, cell: Vector2i) -> bool:
	## Есть ли этот тайл в наборе для чередования.
	for variant in _variants:
		if not (variant is Dictionary):
			continue
		if str((variant as Dictionary).get("path", "")) == path and (variant as Dictionary).get("tile", Vector2i(-1, -1)) == cell:
			return true
	return false


func _atlas_weights(atlas_path: String) -> Dictionary:
	## Веса одного набора для записи в JSON: {Vector2i: float}.
	var result: Dictionary = {}
	var prefix: String = atlas_path + "|"
	for key in _variant_weights.keys():
		var text: String = str(key)
		if not text.begins_with(prefix):
			continue
		var parts: PackedStringArray = text.substr(prefix.length()).split(",")
		if parts.size() == 2:
			result[Vector2i(int(parts[0]), int(parts[1]))] = clampf(float(_variant_weights[key]), 0.1, 100.0)
	return result


func _save_variant_weights() -> void:
	## Сохраняет веса в JSON каждого набора, чьи тайлы есть в наборе для чередования.
	var saved: Array = [_path]
	for variant in _variants:
		if variant is Dictionary:
			var variant_path: String = str((variant as Dictionary).get("path", ""))
			if variant_path != "" and not saved.has(variant_path):
				saved.append(variant_path)
	for atlas_path in saved:
		TileBrush.save_tile_weights(atlas_path, _atlas_weights(atlas_path))


func open(atlas_path: String, import_mode: bool, keep_variants: bool = false) -> void:
	## Открывает окно: import_mode — сначала размер клетки, потом выбор тайла.
	## keep_variants — переключение набора без сброса выбранных тайлов (можно смешивать наборы).
	_path = atlas_path
	_import_mode = import_mode
	var size: Vector2i = TileBrush.tile_size_of(atlas_path)
	_tile_w = size.x
	_tile_h = size.y
	_zoom = 1.0
	_sel_start = Vector2i.ZERO
	_sel_end = Vector2i.ZERO
	if not keep_variants:
		_variants = []
		_variant_weights = {}
	_merge_atlas_weights(atlas_path)
	_weight_cell = Vector2i(-1, -1)
	_dragging = false
	if not _built:
		_build()
		_fill_sets_option()
	if _size_spin != null:
		_size_spin.set_value_no_signal(float(_tile_w))
	_refresh_mode()
	_fit_to_screen()
	popup_centered()
	_fit_to_screen()


func _fit_to_screen() -> void:
	## Окно не больше экрана и не вылезает за его край при изменении формы окна.
	if _fitting or not is_inside_tree():
		return
	var root_window: Window = get_tree().root
	if root_window == null:
		return
	_fitting = true
	var screen_size: Vector2i = root_window.size
	var margin: int = 24
	var max_size: Vector2i = Vector2i(maxi(min_size.x, screen_size.x - margin), maxi(min_size.y, screen_size.y - margin))
	var new_size: Vector2i = Vector2i(clampi(size.x, min_size.x, max_size.x), clampi(size.y, min_size.y, max_size.y))
	if new_size != size:
		size = new_size
	var max_pos: Vector2i = Vector2i(maxi(0, screen_size.x - size.x), maxi(0, screen_size.y - size.y))
	var new_pos: Vector2i = Vector2i(clampi(position.x, 0, max_pos.x), clampi(position.y, 0, max_pos.y))
	if new_pos != position:
		position = new_pos
	_fitting = false


func _make_row() -> HFlowContainer:
	## Строка настроек с переносом: на узком окне кнопки уходят на следующую строку.
	var row: HFlowContainer = HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row


func _build() -> void:
	_built = true
	title = "Атлас тайлов"
	size = Vector2i(760, 600)
	min_size = Vector2i(320, 300)
	transient = true
	exclusive = false
	close_requested.connect(hide)
	size_changed.connect(_fit_to_screen)
	var root: VBoxContainer = VBoxContainer.new()
	root.name = "Root"
	root.add_theme_constant_override("separation", 8)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 10.0
	root.offset_top = 10.0
	root.offset_right = -10.0
	root.offset_bottom = -10.0
	add_child(root)

	_info_label = Label.new()
	_info_label.add_theme_font_size_override("font_size", 13)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_info_label)

	# Настройки — в прокручиваемой области: при маленьком окне они не пропадают.
	_toolbar_scroll = ScrollContainer.new()
	_toolbar_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toolbar_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_toolbar_scroll.size_flags_stretch_ratio = 0.7
	_toolbar_scroll.custom_minimum_size = Vector2(0.0, 112.0)
	_toolbar_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_toolbar_scroll.focus_mode = Control.FOCUS_NONE
	root.add_child(_toolbar_scroll)
	var toolbar: VBoxContainer = VBoxContainer.new()
	toolbar.name = "Toolbar"
	toolbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_theme_constant_override("separation", 6)
	_toolbar_scroll.add_child(toolbar)

	# Набор тайлов: переключение между всеми атласами (как TileSet с разными Atlas Source).
	_sets_row = _make_row()
	toolbar.add_child(_sets_row)
	var sets_label: Label = Label.new()
	sets_label.text = "Набор тайлов"
	sets_label.custom_minimum_size = Vector2(130.0, 48.0)
	sets_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sets_label.add_theme_font_size_override("font_size", 15)
	_sets_row.add_child(sets_label)
	_sets_option = OptionButton.new()
	_sets_option.custom_minimum_size = Vector2(240.0, 48.0)
	_sets_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sets_option.clip_text = true
	_sets_option.add_theme_font_size_override("font_size", 15)
	_sets_option.item_selected.connect(_on_set_selected)
	_sets_row.add_child(_sets_option)

	_size_row = _make_row()
	toolbar.add_child(_size_row)
	var size_label: Label = Label.new()
	size_label.text = "Размер клетки, px"
	size_label.custom_minimum_size = Vector2(160.0, 48.0)
	size_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	size_label.add_theme_font_size_override("font_size", 15)
	_size_row.add_child(size_label)
	_size_spin = SpinBox.new()
	_size_spin.min_value = TileBrush.MIN_TILE_SIZE
	_size_spin.max_value = TileBrush.MAX_TILE_SIZE
	_size_spin.step = 1
	_size_spin.value = TileBrush.DEFAULT_TILE_SIZE
	_size_spin.custom_minimum_size = Vector2(140.0, 48.0)
	_size_spin.value_changed.connect(_on_size_changed)
	_size_row.add_child(_size_spin)

	# Вес тайла набора: влияет на то, как часто он выпадает при рисовании.
	_weight_row = _make_row()
	toolbar.add_child(_weight_row)
	var weight_label: Label = Label.new()
	weight_label.text = "Вес тайла"
	weight_label.custom_minimum_size = Vector2(130.0, 48.0)
	weight_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	weight_label.add_theme_font_size_override("font_size", 15)
	_weight_row.add_child(weight_label)
	_weight_spin = SpinBox.new()
	_weight_spin.min_value = 0.1
	_weight_spin.max_value = 100.0
	_weight_spin.step = 0.1
	_weight_spin.value = 1.0
	_weight_spin.custom_minimum_size = Vector2(120.0, 48.0)
	_weight_spin.value_changed.connect(_on_weight_changed)
	_weight_row.add_child(_weight_spin)
	# Правка весов: тап по любому тайлу делает его активным для SpinBox «Вес тайла».
	_weight_edit_check = CheckButton.new()
	_weight_edit_check.text = "Правка весов"
	_weight_edit_check.custom_minimum_size = Vector2(150.0, 48.0)
	_weight_edit_check.add_theme_font_size_override("font_size", 15)
	_weight_edit_check.toggled.connect(func(_pressed: bool) -> void: _update_preview_size())
	_weight_row.add_child(_weight_edit_check)
	var weight_hint: Label = Label.new()
	weight_hint.text = "Shift+клик — в набор (можно из разных наборов)"
	weight_hint.add_theme_font_size_override("font_size", 13)
	weight_hint.modulate = Color(1.0, 1.0, 1.0, 0.7)
	weight_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	weight_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weight_row.add_child(weight_hint)

	# Настройки автотайла: внутренние углы (диагонали) и приоритет территории.
	_terrain_row = _make_row()
	toolbar.add_child(_terrain_row)
	_terrain_corners_check = CheckButton.new()
	_terrain_corners_check.text = "Внутренние углы"
	_terrain_corners_check.custom_minimum_size = Vector2(170.0, 48.0)
	_terrain_corners_check.add_theme_font_size_override("font_size", 15)
	_terrain_row.add_child(_terrain_corners_check)
	var prio_label: Label = Label.new()
	prio_label.text = "Приоритет территории"
	prio_label.custom_minimum_size = Vector2(160.0, 48.0)
	prio_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prio_label.add_theme_font_size_override("font_size", 15)
	_terrain_row.add_child(prio_label)
	_terrain_prio_spin = SpinBox.new()
	_terrain_prio_spin.min_value = 1
	_terrain_prio_spin.max_value = 9
	_terrain_prio_spin.step = 1
	_terrain_prio_spin.value = 1
	_terrain_prio_spin.custom_minimum_size = Vector2(90.0, 48.0)
	_terrain_row.add_child(_terrain_prio_spin)
	var prio_hint: Label = Label.new()
	prio_hint.text = "Старшая территория перекрывает младшую"
	prio_hint.add_theme_font_size_override("font_size", 13)
	prio_hint.modulate = Color(1.0, 1.0, 1.0, 0.7)
	prio_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prio_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_terrain_row.add_child(prio_hint)

	# Разметка автотайла стрелками (как Terrains в Godot): территория, режим и биты тайла.
	_peering_row = _make_row()
	toolbar.add_child(_peering_row)
	var terrain_label: Label = Label.new()
	terrain_label.text = "Территория"
	terrain_label.custom_minimum_size = Vector2(110.0, 48.0)
	terrain_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	terrain_label.add_theme_font_size_override("font_size", 15)
	_peering_row.add_child(terrain_label)
	_terrain_name_option = OptionButton.new()
	_terrain_name_option.custom_minimum_size = Vector2(190.0, 48.0)
	_terrain_name_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_terrain_name_option.clip_text = true
	_terrain_name_option.add_theme_font_size_override("font_size", 15)
	_terrain_name_option.item_selected.connect(_on_terrain_name_selected)
	_peering_row.add_child(_terrain_name_option)
	var new_terrain_button: Button = Button.new()
	new_terrain_button.text = "＋ Новая"
	new_terrain_button.custom_minimum_size = Vector2(120.0, 48.0)
	new_terrain_button.add_theme_font_size_override("font_size", 15)
	new_terrain_button.pressed.connect(_on_new_terrain_pressed)
	_peering_row.add_child(new_terrain_button)
	var match_label: Label = Label.new()
	match_label.text = "Режим"
	match_label.custom_minimum_size = Vector2(70.0, 48.0)
	match_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	match_label.add_theme_font_size_override("font_size", 15)
	_peering_row.add_child(match_label)
	_terrain_match_option = OptionButton.new()
	_terrain_match_option.custom_minimum_size = Vector2(190.0, 48.0)
	_terrain_match_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_terrain_match_option.clip_text = true
	_terrain_match_option.add_theme_font_size_override("font_size", 15)
	_terrain_match_option.add_item("Стороны и углы")
	_terrain_match_option.add_item("Только стороны")
	_terrain_match_option.add_item("Только углы")
	_terrain_match_option.item_selected.connect(func(_index: int) -> void: _update_preview_size())
	_peering_row.add_child(_terrain_match_option)

	# Биты соседей выбранного тайла: стороны (верх, право, низ, лево) и углы.
	_bits_row = _make_row()
	toolbar.add_child(_bits_row)
	_bits_member_check = CheckButton.new()
	_bits_member_check.text = "Тайл в территории"
	_bits_member_check.custom_minimum_size = Vector2(190.0, 48.0)
	_bits_member_check.add_theme_font_size_override("font_size", 15)
	_bits_member_check.toggled.connect(_on_member_toggled)
	_bits_row.add_child(_bits_member_check)
	var bit_labels: Array = ["Верх", "Право", "Низ", "Лево", "Угол ЛВ", "Угол ПВ", "Угол ПН", "Угол ЛН"]
	for k in range(bit_labels.size()):
		var bit_check: CheckButton = CheckButton.new()
		bit_check.text = str(bit_labels[k])
		bit_check.custom_minimum_size = Vector2(100.0 if k < 4 else 112.0, 48.0)
		bit_check.add_theme_font_size_override("font_size", 15)
		bit_check.toggled.connect(_on_bit_toggled.bind(k))
		_bits_row.add_child(bit_check)
		_bit_checks.append(bit_check)

	# Ориентация тайла на карте (как флаги тайла в TileMap Godot).
	_transform_row = _make_row()
	toolbar.add_child(_transform_row)
	_flip_v_check = CheckButton.new()
	_flip_v_check.text = "Отразить по вертикали"
	_flip_v_check.custom_minimum_size = Vector2(190.0, 48.0)
	_flip_v_check.add_theme_font_size_override("font_size", 15)
	_transform_row.add_child(_flip_v_check)
	_rotate_button = Button.new()
	_rotate_button.text = "⟳ 0°"
	_rotate_button.custom_minimum_size = Vector2(90.0, 48.0)
	_rotate_button.add_theme_font_size_override("font_size", 15)
	_rotate_button.pressed.connect(_on_rotate_pressed)
	_transform_row.add_child(_rotate_button)
	_transpose_check = CheckButton.new()
	_transpose_check.text = "Транспонировать"
	_transpose_check.custom_minimum_size = Vector2(170.0, 48.0)
	_transpose_check.add_theme_font_size_override("font_size", 15)
	_transform_row.add_child(_transpose_check)

	# Слои тайла (как слои TileSet в Godot): физ. слой, навигация, окклюзия.
	_layers_row = _make_row()
	toolbar.add_child(_layers_row)
	_solid_check = CheckButton.new()
	_solid_check.text = "Физ. слой (твёрдый)"
	_solid_check.custom_minimum_size = Vector2(180.0, 48.0)
	_solid_check.add_theme_font_size_override("font_size", 15)
	_layers_row.add_child(_solid_check)
	_nav_check = CheckButton.new()
	_nav_check.text = "Навигация"
	_nav_check.custom_minimum_size = Vector2(130.0, 48.0)
	_nav_check.add_theme_font_size_override("font_size", 15)
	_layers_row.add_child(_nav_check)
	_occluder_check = CheckButton.new()
	_occluder_check.text = "Окклюзия"
	_occluder_check.custom_minimum_size = Vector2(120.0, 48.0)
	_occluder_check.add_theme_font_size_override("font_size", 15)
	_layers_row.add_child(_occluder_check)

	var top_row: HFlowContainer = _make_row()
	toolbar.add_child(top_row)
	_flip_check = CheckButton.new()
	_flip_check.text = "Отразить по горизонтали"
	_flip_check.custom_minimum_size = Vector2(210.0, 48.0)
	_flip_check.add_theme_font_size_override("font_size", 15)
	top_row.add_child(_flip_check)
	_terrain_check = CheckButton.new()
	_terrain_check.text = "Автотайл"
	_terrain_check.custom_minimum_size = Vector2(120.0, 48.0)
	_terrain_check.add_theme_font_size_override("font_size", 15)
	_terrain_check.toggled.connect(func(_pressed: bool) -> void: _refresh_terrain_controls())
	top_row.add_child(_terrain_check)
	_terrain_kind_option = OptionButton.new()
	_terrain_kind_option.custom_minimum_size = Vector2(190.0, 48.0)
	_terrain_kind_option.clip_text = true
	_terrain_kind_option.add_theme_font_size_override("font_size", 15)
	_terrain_kind_option.add_item("Сетка 4×4")
	_terrain_kind_option.add_item("Разметка стрелками")
	_terrain_kind_option.item_selected.connect(func(_index: int) -> void: _refresh_terrain_controls())
	top_row.add_child(_terrain_kind_option)

	# Нижняя строка закреплена: кнопки выбора и закрытия видны всегда, даже на узком окне.
	var actions_row: HFlowContainer = _make_row()
	root.add_child(actions_row)
	# По умолчанию окно остаётся открытым: можно выбрать несколько тайлов подряд.
	_keep_open_check = CheckButton.new()
	_keep_open_check.text = "Не закрывать после выбора"
	_keep_open_check.button_pressed = true
	_keep_open_check.custom_minimum_size = Vector2(200.0, 48.0)
	_keep_open_check.add_theme_font_size_override("font_size", 15)
	actions_row.add_child(_keep_open_check)
	var zoom_out_button: Button = Button.new()
	zoom_out_button.text = "−"
	zoom_out_button.custom_minimum_size = Vector2(48.0, 48.0)
	zoom_out_button.add_theme_font_size_override("font_size", 22)
	zoom_out_button.pressed.connect(_on_zoom_pressed.bind(0.8))
	actions_row.add_child(zoom_out_button)
	var zoom_in_button: Button = Button.new()
	zoom_in_button.text = "+"
	zoom_in_button.custom_minimum_size = Vector2(48.0, 48.0)
	zoom_in_button.add_theme_font_size_override("font_size", 22)
	zoom_in_button.pressed.connect(_on_zoom_pressed.bind(1.25))
	actions_row.add_child(zoom_in_button)
	_ok_button = Button.new()
	_ok_button.custom_minimum_size = Vector2(110.0, 48.0)
	_ok_button.add_theme_font_size_override("font_size", 15)
	_ok_button.pressed.connect(_on_ok_pressed)
	actions_row.add_child(_ok_button)
	var close_button: Button = Button.new()
	close_button.text = "Закрыть"
	close_button.custom_minimum_size = Vector2(96.0, 48.0)
	close_button.add_theme_font_size_override("font_size", 15)
	close_button.pressed.connect(hide)
	actions_row.add_child(close_button)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_stretch_ratio = 1.0
	_scroll.custom_minimum_size = Vector2(0.0, 120.0)
	_scroll.focus_mode = Control.FOCUS_NONE
	root.add_child(_scroll)
	_preview = AtlasPreview.new()
	_preview.panel = self
	_preview.mouse_filter = Control.MOUSE_FILTER_STOP
	_scroll.add_child(_preview)


func _terrain_marked_mode() -> bool:
	## Включён ли автотайл разметкой стрелками (а не сеткой 4×4).
	return _terrain_check != null and _terrain_check.button_pressed and _terrain_kind_option != null and _terrain_kind_option.selected == 1


func _terrain_match_mode() -> int:
	return clampi(_terrain_match_option.selected, 0, 2) if _terrain_match_option != null else 0


func _current_terrain_name() -> String:
	## Имя выбранной территории из списка; "" — нет территории.
	if _terrain_name_option == null or _terrain_name_option.selected < 0 or _terrain_name_option.selected >= _terrain_name_option.item_count:
		return ""
	return str(_terrain_name_option.get_item_metadata(_terrain_name_option.selected))


func _fill_terrains() -> void:
	## Заполняет список территорий атласа; выбранное имя сохраняется, если оно есть.
	if _terrain_name_option == null:
		return
	var keep: String = _current_terrain_name()
	_terrain_name_option.clear()
	var names: Array = TileBrush.terrain_names_of(_path)
	for terrain_name in names:
		_terrain_name_option.add_item("%s (%d)" % [str(terrain_name), TileBrush.terrain_tiles_of(_path, str(terrain_name)).size()])
		_terrain_name_option.set_item_metadata(_terrain_name_option.item_count - 1, str(terrain_name))
	_terrain_name_option.select(-1)
	for i in range(names.size()):
		if str(names[i]) == keep:
			_terrain_name_option.select(i)
			break
	if _terrain_name_option.selected < 0 and _terrain_name_option.item_count > 0:
		_terrain_name_option.select(0)


func _sync_terrain_bits() -> void:
	## Показывает в галочках разметку выбранного тайла в текущей территории.
	if _bits_member_check == null:
		return
	_syncing_bits = true
	var single: bool = _sel_start == _sel_end
	var terrain_name: String = _current_terrain_name()
	var bits: int = 0
	var member: bool = false
	if single and terrain_name != "":
		var tiles: Dictionary = TileBrush.terrain_tiles_of(_path, terrain_name)
		if tiles.has(_sel_start):
			member = true
			bits = int(tiles[_sel_start])
	var allow: bool = single and terrain_name != ""
	_bits_member_check.set_pressed_no_signal(member)
	_bits_member_check.disabled = not allow
	for k in range(_bit_checks.size()):
		var bit_check: CheckButton = _bit_checks[k]
		bit_check.set_pressed_no_signal(member and (bits & (1 << k)) != 0)
		bit_check.disabled = not allow or not member
	_syncing_bits = false


func _apply_terrain_bits(member: bool, bits: int) -> void:
	## Записывает разметку выбранного тайла в JSON атласа; member = false убирает тайл из территории.
	var terrain_name: String = _current_terrain_name()
	if terrain_name == "" or _sel_start != _sel_end or _path == "":
		return
	var tiles: Dictionary = TileBrush.terrain_tiles_of(_path, terrain_name)
	if member:
		tiles[_sel_start] = bits & 255
	else:
		tiles.erase(_sel_start)
	TileBrush.save_terrain_tiles(_path, terrain_name, tiles)
	_fill_terrains()
	_sync_terrain_bits()
	_update_preview_size()


func _selected_terrain_bits() -> int:
	var terrain_name: String = _current_terrain_name()
	if terrain_name == "" or _sel_start != _sel_end:
		return 0
	return int(TileBrush.terrain_tiles_of(_path, terrain_name).get(_sel_start, 0))


func _on_member_toggled(pressed: bool) -> void:
	## Галочка «Тайл в территории»: включает тайл в территорию или убирает из неё.
	if _syncing_bits:
		return
	_apply_terrain_bits(pressed, _selected_terrain_bits())


func _on_bit_toggled(pressed: bool, bit: int) -> void:
	## Галочка бита соседа: верх, право, низ, лево (0..3), углы (4..7) у выбранного тайла.
	if _syncing_bits:
		return
	if _sel_start != _sel_end or _current_terrain_name() == "":
		return
	var bits: int = _selected_terrain_bits()
	if pressed:
		bits |= 1 << bit
	else:
		bits &= ~(1 << bit)
	_apply_terrain_bits(true, bits)


func _on_terrain_name_selected(_index: int) -> void:
	_sync_terrain_bits()
	_update_preview_size()


func _on_new_terrain_pressed() -> void:
	## Новая территория с пустым набором тайлов: имя вида «Территория 2».
	if _path == "":
		return
	var names: Array = TileBrush.terrain_names_of(_path)
	var num: int = names.size() + 1
	var new_name: String = "Территория %d" % num
	while names.has(new_name):
		num += 1
		new_name = "Территория %d" % num
	TileBrush.save_terrain_tiles(_path, new_name, {})
	_fill_terrains()
	for i in range(_terrain_name_option.item_count):
		if str(_terrain_name_option.get_item_metadata(i)) == new_name:
			_terrain_name_option.select(i)
			break
	_sync_terrain_bits()
	_update_preview_size()


func _refresh_terrain_controls() -> void:
	## Видимость настроек автотайла: сетка 4×4 (углы) или разметка стрелками (территория и биты).
	if _terrain_row == null:
		return
	var can_use: bool = not _import_mode
	var enabled: bool = can_use and _terrain_check != null and _terrain_check.button_pressed
	var marked: bool = enabled and _terrain_kind_option != null and _terrain_kind_option.selected == 1
	if _terrain_kind_option != null:
		_terrain_kind_option.visible = can_use
	_terrain_row.visible = enabled
	_terrain_corners_check.visible = not marked
	if _peering_row != null:
		_peering_row.visible = marked
	if _bits_row != null:
		_bits_row.visible = marked
	_sync_terrain_bits()
	_update_preview_size()


func _refresh_mode() -> void:
	_size_row.visible = _import_mode
	_sets_row.visible = not _import_mode and not _atlas_list.is_empty()
	_sync_sets_option()
	_weight_row.visible = not _import_mode
	if _weight_edit_check != null:
		_weight_edit_check.set_pressed_no_signal(false)
	_flip_check.visible = not _import_mode
	_terrain_check.visible = not _import_mode
	_terrain_check.set_pressed_no_signal(false)
	if _terrain_row != null:
		_terrain_corners_check.set_pressed_no_signal(false)
		_terrain_prio_spin.set_value_no_signal(1.0)
	if _terrain_kind_option != null:
		_terrain_kind_option.select(0)
	if _terrain_match_option != null:
		_terrain_match_option.select(0)
	_fill_terrains()
	_refresh_terrain_controls()
	if _transform_row != null:
		_transform_row.visible = not _import_mode
		_flip_v_check.set_pressed_no_signal(false)
		_transpose_check.set_pressed_no_signal(false)
		_rot = 0
		_rotate_button.text = "⟳ 0°"
	if _layers_row != null:
		_layers_row.visible = not _import_mode
		_solid_check.set_pressed_no_signal(false)
		_nav_check.set_pressed_no_signal(false)
		_occluder_check.set_pressed_no_signal(false)
	if _keep_open_check != null:
		_keep_open_check.visible = not _import_mode
	_sync_weight_spin()
	_ok_button.text = "Далее" if _import_mode else "Выбрать"
	title = "Атлас: размер клетки" if _import_mode else "Атлас: выбор тайла"
	_update_preview_size()


func _on_size_changed(value: float) -> void:
	_tile_w = clampi(int(round(value)), TileBrush.MIN_TILE_SIZE, TileBrush.MAX_TILE_SIZE)
	_tile_h = _tile_w
	_update_preview_size()


func _weight_edit_mode() -> bool:
	return _weight_edit_check != null and _weight_edit_check.button_pressed


func _on_weight_changed(value: float) -> void:
	## Меняет вес активного тайла: тайла набора или любого тайла в режиме «Правка весов».
	var allowed: bool = _weight_cell.x >= 0 and (_has_variant(_path, _weight_cell) or _weight_edit_mode())
	if not allowed:
		return
	_variant_weights[_variant_key(_path, _weight_cell)] = clampf(value, 0.1, 100.0)
	if _weight_edit_mode():
		# Вес любого тайла атласа сразу сохраняется в JSON рядом с атласом.
		TileBrush.save_tile_weights(_path, _atlas_weights(_path))
	_update_preview_size()


func _weight_of(path: String, cell: Vector2i) -> float:
	return clampf(float(_variant_weights.get(_variant_key(path, cell), 1.0)), 0.1, 100.0)


func _sync_weight_spin() -> void:
	## Показывает вес активного тайла набора в SpinBox.
	if _weight_spin == null:
		return
	var active: bool = _weight_cell.x >= 0 and (_has_variant(_path, _weight_cell) or _weight_edit_mode())
	_weight_spin.editable = active
	_weight_spin.set_value_no_signal(_weight_of(_path, _weight_cell) if active else 1.0)


func _on_rotate_pressed() -> void:
	## Поворот тайла на 90° по часовой: 0°, 90°, 180°, 270°.
	_rot = (_rot + 1) % 4
	_rotate_button.text = "⟳ %d°" % (_rot * 90)
	_update_preview_size()


func _on_zoom_pressed(factor: float) -> void:
	_zoom = clampf(_zoom * factor, 0.25, 8.0)
	_update_preview_size()


func _scale() -> float:
	## Масштаб превью: клетка на экране всегда не меньше 48 px.
	var min_side: float = float(maxi(mini(_tile_w, _tile_h), 1))
	return maxf(_zoom, CELL_MIN_PX / min_side)


func _cell_px() -> Vector2:
	var scale_value: float = _scale()
	return Vector2(float(_tile_w) * scale_value, float(_tile_h) * scale_value)


func _atlas_grid() -> Vector2i:
	var texture: Texture2D = BackgroundController._load_texture(_path)
	if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
		return Vector2i.ZERO
	return Vector2i(maxi(texture.get_width() / maxi(_tile_w, 1), 1), maxi(texture.get_height() / maxi(_tile_h, 1), 1))


func _update_preview_size() -> void:
	if _preview == null:
		return
	var grid: Vector2i = _atlas_grid()
	var total: Vector2 = Vector2(float(grid.x * _tile_w), float(grid.y * _tile_h)) * _scale()
	_preview.custom_minimum_size = Vector2(maxf(total.x, 48.0), maxf(total.y, 48.0))
	_preview.queue_redraw()
	if _info_label != null:
		if grid == Vector2i.ZERO:
			_info_label.text = "Файл атласа не найден: %s" % _path.get_file()
		else:
			_info_label.text = "%s · сетка %d×%d · клетка %d px" % [_path.get_file(), grid.x, grid.y, _tile_w]
			if _import_mode:
				_info_label.text += " · тап — один тайл, протяжка — штамп"
			elif _weight_edit_mode():
				_info_label.text += " · правка весов: тап — выбрать тайл, вес сразу пишется в JSON"
			elif not _variants.is_empty():
				_info_label.text += " · случайно из выбранных: %d (наборы можно смешивать)" % _variants.size()
			elif _terrain_check != null and _terrain_check.button_pressed:
				if _terrain_marked_mode():
					var match_names: Array = ["стороны и углы", "только стороны", "только углы"]
					var current_name: String = _current_terrain_name()
					_info_label.text += " · автотайл: разметка, территория «%s», %s" % [current_name if current_name != "" else "не выбрана", str(match_names[_terrain_match_mode()])]
				else:
					_info_label.text += " · автотайл: блок 4×4 от тайла, верх=1 право=2 низ=4 лево=8"
			else:
				_info_label.text += " · Shift+клик — несколько тайлов для чередования"
		_sync_weight_spin()


func draw_preview(canvas: Control) -> void:
	var texture: Texture2D = BackgroundController._load_texture(_path)
	if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
		return
	var grid: Vector2i = _atlas_grid()
	if grid == Vector2i.ZERO:
		return
	var cell_px: Vector2 = _cell_px()
	var total: Vector2 = Vector2(float(grid.x), float(grid.y)) * cell_px
	canvas.draw_texture_rect(texture, Rect2(Vector2.ZERO, total), false)
	for col in range(grid.x + 1):
		var x: float = float(col) * cell_px.x
		canvas.draw_line(Vector2(x, 0.0), Vector2(x, total.y), Color(1.0, 1.0, 1.0, 0.35), 1.0)
	for row in range(grid.y + 1):
		var y: float = float(row) * cell_px.y
		canvas.draw_line(Vector2(0.0, y), Vector2(total.x, y), Color(1.0, 1.0, 1.0, 0.35), 1.0)
	if _import_mode:
		return
	# Разметка автотайла: тайлы текущей территории — голубая рамка.
	if _terrain_marked_mode() and _current_terrain_name() != "":
		var marked_tiles: Dictionary = TileBrush.terrain_tiles_of(_path, _current_terrain_name())
		for marked_key in marked_tiles.keys():
			var marked_rect: Rect2 = Rect2(Vector2(marked_key as Vector2i) * cell_px, cell_px)
			canvas.draw_rect(marked_rect.grow(-2.0), Color(0.35, 0.75, 1.0, 0.95), false, 2.5)
	# Тайлы, выбранные Shift+кликом (в том числе из других наборов): зелёная рамка и вес.
	for variant in _variants:
		if not (variant is Dictionary):
			continue
		if str((variant as Dictionary).get("path", "")) != _path:
			continue
		var variant_cell: Vector2i = (variant as Dictionary).get("tile", Vector2i(-1, -1))
		if variant_cell.x < 0:
			continue
		var variant_rect: Rect2 = Rect2(Vector2(variant_cell) * cell_px, cell_px)
		canvas.draw_rect(variant_rect, Color(0.35, 0.9, 0.45, 0.3))
		canvas.draw_rect(variant_rect.grow(-1.0), Color(0.45, 1.0, 0.55, 0.95), false, 2.5)
		# Подпись веса в углу тайла (шрифт по умолчанию).
		var weight_text: String = String.num(_weight_of(_path, variant_cell), 1)
		canvas.draw_string(ThemeDB.fallback_font, variant_rect.position + Vector2(4.0, 15.0), weight_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.05, 0.05, 0.05, 0.95))
		canvas.draw_string(ThemeDB.fallback_font, variant_rect.position + Vector2(3.0, 14.0), weight_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 1.0, 1.0, 0.95))
	# Веса всех тайлов текущего атласа из JSON: подпись в углу тайла.
	var current_weights: Dictionary = _atlas_weights(_path)
	for weight_cell in current_weights.keys():
		var w_cell: Vector2i = weight_cell
		if _has_variant(_path, w_cell):
			continue
		if absf(_weight_of(_path, w_cell) - 1.0) < 0.05:
			continue
		var w_rect: Rect2 = Rect2(Vector2(w_cell) * cell_px, cell_px)
		if _weight_edit_mode() and w_cell == _weight_cell:
			canvas.draw_rect(w_rect, Color(1.0, 0.82, 0.3, 0.25))
			canvas.draw_rect(w_rect.grow(-1.0), Color(1.0, 0.82, 0.3, 0.95), false, 2.5)
		var w_text: String = String.num(_weight_of(_path, w_cell), 1)
		canvas.draw_string(ThemeDB.fallback_font, w_rect.position + Vector2(4.0, 15.0), w_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.05, 0.05, 0.05, 0.95))
		canvas.draw_string(ThemeDB.fallback_font, w_rect.position + Vector2(3.0, 14.0), w_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.85, 0.4, 0.95))
	var sel_min: Vector2i = Vector2i(mini(_sel_start.x, _sel_end.x), mini(_sel_start.y, _sel_end.y))
	var sel_max: Vector2i = Vector2i(maxi(_sel_start.x, _sel_end.x), maxi(_sel_start.y, _sel_end.y))
	var rect: Rect2 = Rect2(Vector2(sel_min) * cell_px, Vector2(sel_max - sel_min + Vector2i.ONE) * cell_px)
	canvas.draw_rect(rect, Color(1.0, 0.82, 0.3, 0.28))
	canvas.draw_rect(rect.grow(-1.0), Color(1.0, 0.82, 0.3, 0.95), false, 2.5)


func _cell_at(pos: Vector2) -> Vector2i:
	var grid: Vector2i = _atlas_grid()
	if grid == Vector2i.ZERO:
		return Vector2i(-1, -1)
	var cell_px: Vector2 = _cell_px()
	var col: int = clampi(int(floor(pos.x / maxf(cell_px.x, 1.0))), 0, grid.x - 1)
	var row: int = clampi(int(floor(pos.y / maxf(cell_px.y, 1.0))), 0, grid.y - 1)
	return Vector2i(col, row)


func handle_preview_input(event: InputEvent) -> void:
	## Тап выбирает один тайл, перетаскивание — прямоугольник (штамп).
	if _import_mode:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb: InputEventMouseButton = event
		_preview.accept_event()
		if mb.pressed:
			var cell: Vector2i = _cell_at(mb.position)
			if cell.x < 0:
				return
			if _weight_edit_mode() and not mb.shift_pressed:
				# Режим правки весов: тап выбирает любой тайл атласа для SpinBox «Вес тайла».
				_weight_cell = cell
				_dragging = false
				_update_preview_size()
				return
			if mb.shift_pressed:
				# Shift+клик добавляет или убирает тайл текущего набора из набора для чередования.
				if _has_variant(_path, cell):
					for i in range(_variants.size() - 1, -1, -1):
						var old_variant: Variant = _variants[i]
						if old_variant is Dictionary and str((old_variant as Dictionary).get("path", "")) == _path and (old_variant as Dictionary).get("tile", Vector2i(-1, -1)) == cell:
							_variants.remove_at(i)
					if _weight_cell == cell:
						_weight_cell = Vector2i(-1, -1)
						for i in range(_variants.size() - 1, -1, -1):
							var last_variant: Variant = _variants[i]
							if last_variant is Dictionary and str((last_variant as Dictionary).get("path", "")) == _path:
								_weight_cell = (last_variant as Dictionary).get("tile", Vector2i(-1, -1))
								break
				else:
					_variants.append({"path": _path, "tile": cell})
					_weight_cell = cell
					var weight_key: String = _variant_key(_path, cell)
					if not _variant_weights.has(weight_key):
						_variant_weights[weight_key] = 1.0
				_dragging = false
				_update_preview_size()
				return
			_variants.clear()
			_dragging = true
			_sel_start = cell
			_sel_end = cell
			_sync_terrain_bits()
			_update_preview_size()
		elif _dragging:
			_dragging = false
			var end_cell: Vector2i = _cell_at(mb.position)
			if end_cell.x >= 0:
				_sel_end = end_cell
			_sync_terrain_bits()
			_preview.queue_redraw()
		elif event is InputEventMouseMotion and _dragging:
			var motion: InputEventMouseMotion = event
			_preview.accept_event()
			var hover: Vector2i = _cell_at(motion.position)
			if hover.x >= 0 and hover != _sel_end:
				_sel_end = hover
				_preview.queue_redraw()


func _on_ok_pressed() -> void:
	if _import_mode:
		# Размер клетки сохраняется в JSON рядом с атласом, затем выбираем тайл.
		TileBrush.save_tile_size(_path, Vector2i(_tile_w, _tile_h))
		TileBrush.clear_caches()
		_import_mode = false
		_sel_start = Vector2i.ZERO
		_sel_end = Vector2i.ZERO
		_refresh_mode()
		if _scroll != null:
			_scroll.scroll_horizontal = 0
			_scroll.scroll_vertical = 0
		return
	var sel_min: Vector2i = Vector2i(mini(_sel_start.x, _sel_end.x), mini(_sel_start.y, _sel_end.y))
	var stamp_size: Vector2i = Vector2i(absi(_sel_end.x - _sel_start.x) + 1, absi(_sel_end.y - _sel_start.y) + 1)
	var flip_h: bool = _flip_check != null and _flip_check.button_pressed
	var marked: bool = _terrain_marked_mode()
	var terrain_name: String = _current_terrain_name() if marked else ""
	var terrain_match: int = _terrain_match_mode() if marked else 0
	if marked and (terrain_name == "" or TileBrush.terrain_tiles_of(_path, terrain_name).is_empty()):
		# Разметка без тайлов: подсказываем, что отметить, и не меняем кисть.
		if _info_label != null:
			_info_label.text = "Разметка: создайте территорию (＋ Новая) и отметьте тайлы: «Тайл в территории» и стрелки соседей"
		return
	# Настройки кисти передаю́тся до выбора тайла, чтобы контроллер их уже знал.
	tile_options_changed.emit(
		_terrain_corners_check != null and _terrain_corners_check.button_pressed,
		int(round(_terrain_prio_spin.value)) if _terrain_prio_spin != null else 1,
		_flip_v_check != null and _flip_v_check.button_pressed,
		_rot,
		_transpose_check != null and _transpose_check.button_pressed,
		_solid_check != null and _solid_check.button_pressed,
		_nav_check != null and _nav_check.button_pressed,
		_occluder_check != null and _occluder_check.button_pressed,
		marked,
		terrain_name,
		terrain_match
	)
	if _terrain_check != null and _terrain_check.button_pressed:
		# Автотайл: тайл выбирается по соседям (сетка 4×4 или разметка стрелками).
		tile_chosen.emit(_path, sel_min, Vector2i.ONE, flip_h, [], {}, true)
	elif not _variants.is_empty():
		# Набор для чередования: каждый тап ставит один случайный тайл из набора.
		# Веса сохраняются в JSON рядом с атласом.
		# Набор может содержать тайлы из разных атласов: путь хранится у каждого варианта.
		var weights: Dictionary = {}
		for variant in _variants:
			if not (variant is Dictionary):
				continue
			var variant_path: String = str((variant as Dictionary).get("path", ""))
			var variant_cell: Vector2i = (variant as Dictionary).get("tile", Vector2i.ZERO)
			weights[_variant_key(variant_path, variant_cell)] = _weight_of(variant_path, variant_cell)
		_save_variant_weights()
		var first_variant: Variant = _variants[0]
		var first_tile: Vector2i = (first_variant as Dictionary).get("tile", Vector2i.ZERO) if first_variant is Dictionary else Vector2i.ZERO
		tile_chosen.emit(_path, first_tile, Vector2i.ONE, flip_h, _variants.duplicate(true), weights, false)
	else:
		tile_chosen.emit(_path, sel_min, stamp_size, flip_h, [], {}, false)
	if _keep_open_check == null or not _keep_open_check.button_pressed:
		hide()
