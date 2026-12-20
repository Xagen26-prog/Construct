class_name PalettePanel
extends PanelContainer
## Палитра деталей. Вкладки категорий и плитки строятся только из Registry:
## новая деталь появляется здесь автоматически, без правок этого файла.

var controller: EditorController = null

var _category: String = "platforms"
var _category_buttons: Dictionary = {}
var _item_buttons: Dictionary = {}
var _items_box: VBoxContainer
var _items_scroll: ScrollContainer
var _items_title: Label
var _icon_cache: Dictionary = {}
var _built: bool = false


func _ready() -> void:
	name = "PalettePanel"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 12, GamePalette.STROKE, 1, 10, 10))
	if not _built:
		_build()


func setup(p_controller: EditorController) -> void:
	controller = p_controller
	if controller == null:
		return
	# setup() может прийти до _ready() (панель ещё не в дереве) — строим узлы сразу.
	if not _built:
		_build()
	if not controller.active_item_changed.is_connected(_on_active_item_changed):
		controller.active_item_changed.connect(_on_active_item_changed)
	if not controller.room_replaced.is_connected(_on_room_replaced):
		controller.room_replaced.connect(_on_room_replaced)
	# Открываем вкладку активной детали.
	var start_id: String = controller.active_item_id
	if Registry.has_item(start_id):
		_category = Registry.category_of(start_id)
	_refresh_category_buttons()
	_rebuild_items()
	_highlight_active_item()


func _build() -> void:
	if _built:
		return
	_built = true
	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	var header: Label = UiKit.label("ДЕТАЛИ", 13, GamePalette.TEXT_MUTED)
	root.add_child(header)

	# Вкладки категорий: 2 колонки, каждая кнопка — крупная цель нажатия.
	var categories_grid: GridContainer = GridContainer.new()
	categories_grid.columns = 2
	categories_grid.add_theme_constant_override("h_separation", 6)
	categories_grid.add_theme_constant_override("v_separation", 6)
	root.add_child(categories_grid)
	for category in Registry.categories():
		var category_id: String = str(category.get("id", ""))
		var tab: Button = UiKit.button(str(category.get("title", category_id)), false, 42, 0)
		tab.add_theme_font_size_override("font_size", 13)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.clip_text = true
		tab.pressed.connect(_on_category_pressed.bind(category_id))
		categories_grid.add_child(tab)
		_category_buttons[category_id] = tab

	_items_title = UiKit.label("", 13, GamePalette.TEXT_MUTED)
	root.add_child(_items_title)

	_items_scroll = ScrollContainer.new()
	_items_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_items_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_items_scroll.custom_minimum_size = Vector2(0.0, 120.0)
	root.add_child(_items_scroll)

	_items_box = VBoxContainer.new()
	_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_box.add_theme_constant_override("separation", 6)
	_items_scroll.add_child(_items_box)


func _make_icon(item: Dictionary) -> Texture2D:
	var path: String = str(item.get("icon", ""))
	if path == "":
		return null
	if _icon_cache.has(path):
		return _icon_cache[path]
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is Texture2D:
			texture = loaded
	_icon_cache[path] = texture
	return texture


func _refresh_category_buttons() -> void:
	for category_id in _category_buttons.keys():
		var tab: Button = _category_buttons[category_id]
		UiKit.style_button(tab, category_id == _category, false, not (category_id == _category))
		if category_id == _category:
			tab.add_theme_color_override("font_color", Color("#1a1206"))
			tab.add_theme_color_override("font_hover_color", Color("#1a1206"))
			tab.add_theme_color_override("font_pressed_color", Color("#fff7e6"))


func _current_mode() -> String:
	if controller != null and controller.room != null:
		return str(controller.room.view_mode)
	return "side"


func _rebuild_items() -> void:
	if _items_box == null:
		return
	for child in _items_box.get_children():
		_items_box.remove_child(child)
		child.queue_free()
	_item_buttons.clear()
	if _items_scroll != null:
		_items_scroll.scroll_vertical = 0
	_items_title.text = Registry.category_title(_category).to_upper()
	var mode: String = _current_mode()
	for item in Registry.by_category(_category):
		if not Registry.supports_mode(str(item.get("id", "")), mode):
			continue
		var item_id: String = str(item.get("id", ""))
		var tile: Button = Button.new()
		tile.focus_mode = Control.FOCUS_NONE
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tile.custom_minimum_size = Vector2(0.0, 56.0)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.clip_contents = true
		tile.pressed.connect(_on_item_pressed.bind(item_id))
		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 10.0
		row.offset_right = -8.0
		row.offset_top = 4.0
		row.offset_bottom = -4.0
		row.add_theme_constant_override("separation", 10)
		row.alignment = BoxContainer.ALIGNMENT_BEGIN
		tile.add_child(row)

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(38.0, 38.0)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var texture: Texture2D = _make_icon(item)
		if texture != null:
			icon_rect.texture = texture
		else:
			# Запасная иконка, если SVG ещё не импортирована: цветной квадрат.
			var fallback: ColorRect = ColorRect.new()
			fallback.color = Registry.color_of(item_id)
			fallback.custom_minimum_size = Vector2(38.0, 38.0)
			fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(fallback)
		if texture != null:
			row.add_child(icon_rect)

		var text_box: VBoxContainer = VBoxContainer.new()
		text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.alignment = BoxContainer.ALIGNMENT_CENTER
		text_box.add_theme_constant_override("separation", 0)
		row.add_child(text_box)
		var name_label: Label = UiKit.label(str(item.get("name", item_id)), 15, GamePalette.TEXT)
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		text_box.add_child(name_label)
		var layer_label: Label = UiKit.label(GameConfig.LAYER_TITLES.get(str(item.get("layer", "")), ""), 11, GamePalette.TEXT_MUTED)
		text_box.add_child(layer_label)

		_items_box.add_child(tile)
		_item_buttons[item_id] = tile
	_highlight_active_item()


func _highlight_active_item() -> void:
	for item_id in _item_buttons.keys():
		var tile: Button = _item_buttons[item_id]
		var active: bool = controller != null and item_id == controller.active_item_id
		UiKit.style_button(tile, active, false, not active)
		if active:
			tile.add_theme_color_override("font_color", Color("#1a1206"))
			tile.add_theme_color_override("font_hover_color", Color("#1a1206"))


func _on_category_pressed(category_id: String) -> void:
	if category_id == _category:
		return
	_category = category_id
	_refresh_category_buttons()
	_rebuild_items()


func _on_item_pressed(item_id: String) -> void:
	if controller == null:
		return
	controller.choose_active_item(item_id)
	_highlight_active_item()


func _on_active_item_changed(item_id: String) -> void:
	if not Registry.has_item(item_id):
		return
	var category: String = Registry.category_of(item_id)
	if category != _category:
		_category = category
		_refresh_category_buttons()
		_rebuild_items()
	else:
		_highlight_active_item()


func _on_room_replaced() -> void:
	if controller != null and Registry.has_item(controller.active_item_id):
		var category: String = Registry.category_of(controller.active_item_id)
		if category != _category:
			_category = category
			_refresh_category_buttons()
			_rebuild_items()
	_highlight_active_item()
