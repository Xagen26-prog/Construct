class_name PalettePanel
extends PanelContainer
## Палитра деталей, как док «Сцена» в Godot: список с иконками и именами.
## Категории — компактный выпадающий список, плитки строятся только из Registry:
## новая деталь появляется здесь автоматически, без правок этого файла.

const ROW_HEIGHT: float = 30.0
const ICON_SIZE: float = 22.0

var controller: EditorController = null

var _category: String = "platforms"
var _category_option: OptionButton = null
var _item_buttons: Dictionary = {}
var _items_box: VBoxContainer
var _items_scroll: ScrollContainer
var _items_title: Label
var _icon_cache: Dictionary = {}
var _built: bool = false


func _ready() -> void:
	name = "PalettePanel"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 6, GamePalette.STROKE, 1, 6, 6))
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
	root.add_theme_constant_override("separation", 5)
	add_child(root)

	root.add_child(UiKit.label("ДЕТАЛИ", 11, GamePalette.TEXT_MUTED))

	# Категории одним компактным списком (как выпадающий список в доке Godot).
	_category_option = OptionButton.new()
	UiKit.field(_category_option)
	_category_option.focus_mode = Control.FOCUS_NONE
	_category_option.clip_text = true
	_category_option.item_selected.connect(_on_category_selected)
	for category in Registry.categories():
		_category_option.add_item(str(category.get("title", category.get("id", ""))))
		_category_option.set_item_metadata(_category_option.item_count - 1, str(category.get("id", "")))
	root.add_child(_category_option)

	_items_title = UiKit.label("", 10, GamePalette.TEXT_MUTED)
	root.add_child(_items_title)

	_items_scroll = ScrollContainer.new()
	_items_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_items_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_items_scroll.custom_minimum_size = Vector2(0.0, 80.0)
	root.add_child(_items_scroll)

	_items_box = VBoxContainer.new()
	_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_box.add_theme_constant_override("separation", 2)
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
	## Отмечает в списке категорий открытую сейчас категорию.
	if _category_option == null:
		return
	_category_option.select(-1)
	for i in range(_category_option.item_count):
		if str(_category_option.get_item_metadata(i)) == _category:
			_category_option.select(i)
			break


func _current_mode() -> String:
	if controller != null and controller.room != null:
		return str(controller.room.view_mode)
	return "side"


func _style_tile(tile: Button, active: bool) -> void:
	## Активная деталь — акцентная плашка, остальные — плоские строки без рамки.
	if active:
		UiKit.style_button(tile, true)
		tile.add_theme_stylebox_override("normal", UiKit.panel_style(GamePalette.ACCENT, 4, GamePalette.ACCENT.lightened(0.25), 1, 6, 2))
		tile.add_theme_stylebox_override("hover", UiKit.panel_style(GamePalette.ACCENT.lightened(0.14), 4, GamePalette.ACCENT.lightened(0.25), 1, 6, 2))
		tile.add_theme_color_override("font_color", Color("#1a1206"))
		tile.add_theme_color_override("font_hover_color", Color("#1a1206"))
	else:
		UiKit.style_button(tile, false, false, false)
		tile.add_theme_stylebox_override("normal", UiKit.panel_style(Color(0.0, 0.0, 0.0, 0.0), 4, Color(0.0, 0.0, 0.0, 0.0), 0, 6, 2))
		tile.add_theme_stylebox_override("hover", UiKit.panel_style(GamePalette.PANEL_HOVER, 4, GamePalette.STROKE, 1, 6, 2))
		tile.add_theme_stylebox_override("pressed", UiKit.panel_style(GamePalette.STROKE, 4, GamePalette.ACCENT, 1, 6, 2))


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
		tile.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.clip_contents = true
		tile.pressed.connect(_on_item_pressed.bind(item_id))
		var layer_title: String = str(GameConfig.LAYER_TITLES.get(str(item.get("layer", "")), ""))
		tile.tooltip_text = "%s · %s" % [str(item.get("name", item_id)), layer_title]
		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 6.0
		row.offset_right = -4.0
		row.offset_top = 2.0
		row.offset_bottom = -2.0
		row.add_theme_constant_override("separation", 6)
		row.alignment = BoxContainer.ALIGNMENT_BEGIN
		tile.add_child(row)

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var texture: Texture2D = _make_icon(item)
		if texture != null:
			icon_rect.texture = texture
			row.add_child(icon_rect)
		else:
			# Запасная иконка, если SVG ещё не импортирована: цветной квадрат.
			var fallback: ColorRect = ColorRect.new()
			fallback.color = Registry.color_of(item_id)
			fallback.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
			fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(fallback)

		var name_label: Label = UiKit.label(str(item.get("name", item_id)), 12, GamePalette.TEXT)
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name_label)

		_items_box.add_child(tile)
		_item_buttons[item_id] = tile
	_highlight_active_item()


func _highlight_active_item() -> void:
	for item_id in _item_buttons.keys():
		var tile: Button = _item_buttons[item_id]
		var active: bool = controller != null and item_id == controller.active_item_id
		_style_tile(tile, active)


func _on_category_selected(index: int) -> void:
	if index < 0 or index >= _category_option.item_count:
		return
	var category_id: String = str(_category_option.get_item_metadata(index))
	if category_id == _category:
		return
	_category = category_id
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
