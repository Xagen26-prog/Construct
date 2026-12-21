class_name CreatureEditorDialog
extends Control
## Простой редактор существ и боссов: список, JSON-представление, проверка и сохранение.

var _root: Control = null
var _list: OptionButton = null
var _text: TextEdit = null
var _status: Label = null
var _ids: Array = []
var _sprite_dialog: FileDialog = null
var _preview: TextureRect = null

func open(root: Control) -> void:
	_root = root
	_build()
	if root != null:
		root.add_child(self)

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 200
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(760.0, 520.0)
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 14, GamePalette.STROKE, 1, 16, 16))
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(UiKit.label("Редактор существ", 18, GamePalette.TEXT, true))

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	_list = OptionButton.new()
	_list.custom_minimum_size = Vector2(260.0, 44.0)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.focus_mode = Control.FOCUS_NONE
	_list.item_selected.connect(_on_selected)
	row.add_child(_list)
	var new_button: Button = UiKit.button("Новое", false, 44)
	new_button.pressed.connect(_new_def)
	row.add_child(new_button)
	var delete_button: Button = UiKit.button("Удалить", false, 44)
	delete_button.pressed.connect(_delete_def)
	row.add_child(delete_button)
	var migrate_button: Button = UiKit.button("Мигрировать", false, 44)
	migrate_button.pressed.connect(_migrate)
	row.add_child(migrate_button)

	_text = TextEdit.new()
	_text.custom_minimum_size = Vector2(0.0, 320.0)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_text)
	_text.text_changed.connect(_update_preview)

	var sprite_row: HBoxContainer = HBoxContainer.new()
	sprite_row.add_theme_constant_override("separation", 6)
	box.add_child(sprite_row)
	var sprite_button: Button = UiKit.button("Спрайт…", false, 44)
	sprite_button.pressed.connect(_open_sprite_dialog)
	sprite_row.add_child(sprite_button)
	var sprite_hint: Label = UiKit.label("Пример кадра: 96×96 px. Спрайт записывается в visual.sheet.", 12, GamePalette.TEXT_MUTED, true)
	sprite_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sprite_row.add_child(sprite_hint)

	var preview_row: HBoxContainer = HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 8)
	box.add_child(preview_row)
	var preview_label: Label = UiKit.label("Предпросмотр", 12, GamePalette.TEXT_MUTED, false)
	preview_row.add_child(preview_label)
	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(96.0, 96.0)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_row.add_child(_preview)

	_status = UiKit.label("", 13, GamePalette.TEXT_MUTED, true)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)

	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	box.add_child(buttons)
	var validate_button: Button = UiKit.button("Проверить", false, 44)
	validate_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	validate_button.pressed.connect(_validate)
	buttons.add_child(validate_button)
	var save_button: Button = UiKit.button("Сохранить", true, 44)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_save)
	buttons.add_child(save_button)
	var close_button: Button = UiKit.button("Закрыть", false, 44)
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button.pressed.connect(queue_free)
	buttons.add_child(close_button)

	_refresh_list()

func _open_sprite_dialog() -> void:
	if _sprite_dialog == null:
		_sprite_dialog = FileDialog.new()
		_sprite_dialog.title = "Спрайт существа"
		_sprite_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_sprite_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_sprite_dialog.filters = PackedStringArray(["*.png ; PNG", "*.webp ; WebP", "*.jpg, *.jpeg ; JPEG"])
		_sprite_dialog.use_native_dialog = false
		_sprite_dialog.file_selected.connect(_on_sprite_selected)
		add_child(_sprite_dialog)
	_sprite_dialog.current_dir = "user://"
	_sprite_dialog.popup_centered_ratio(0.7)


func _on_sprite_selected(path: String) -> void:
	var clean: String = path.strip_edges()
	if clean == "":
		return
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK:
		_status.text = "Ошибка JSON: %s" % parser.get_error_message()
		return
	if not (parser.data is Dictionary):
		_status.text = "JSON должен быть объектом."
		return
	var data: Dictionary = parser.data
	if not data.has("visual") or not (data["visual"] is Dictionary):
		data["visual"] = {}
	var visual: Dictionary = data["visual"]
	visual["sheet"] = clean
	if not visual.has("frame"):
		visual["frame"] = [96, 96]
	data["visual"] = visual
	_text.text = JSON.stringify(data, "\t")
	_update_preview()
	_status.text = "Спрайт выбран: %s" % clean


func _update_preview() -> void:
	if _preview == null:
		return
	var sheet: String = ""
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) == OK and parser.data is Dictionary:
		var visual: Variant = (parser.data as Dictionary).get("visual", {})
		if visual is Dictionary:
			sheet = str((visual as Dictionary).get("sheet", ""))
	if sheet == "":
		_preview.texture = null
		return
	var img: Image = Image.new()
	if img.load(sheet) != OK:
		_preview.texture = null
		return
	_preview.texture = ImageTexture.create_from_image(img)


func _refresh_list(select_id: String = "") -> void:
	_ids = CreatureLibrary.list_ids()
	_list.clear()
	var selected: int = 0
	for i in range(_ids.size()):
		_list.add_item(str(_ids[i]))
		if select_id != "" and str(_ids[i]) == select_id:
			selected = i
	if _list.item_count > 0:
		_list.select(selected)
		_load_selected()

func _on_selected(_index: int) -> void:
	_load_selected()

func _load_selected() -> void:
	if _list.selected < 0 or _list.selected >= _ids.size():
		return
	var id: String = str(_ids[_list.selected])
	var def: CreatureDef = CreatureLibrary.load_def(id)
	_text.text = JSON.stringify(def.to_dict(), "\t")
	_update_preview()

func _new_def() -> void:
	var base_id: String = "creature"
	var i: int = 1
	while CreatureLibrary.exists("%s_%d" % [base_id, i]):
		i += 1
	var id: String = "%s_%d" % [base_id, i]
	var def: CreatureDef = CreatureDef.from_dict(CreatureDef.default_data())
	def.data["id"] = id
	def.data["name"] = id
	_text.text = JSON.stringify(def.to_dict(), "\t")
	_update_preview()
	_status.text = "Новое существо: %s" % id

func _delete_def() -> void:
	if _list.selected < 0 or _list.selected >= _ids.size():
		return
	var id: String = str(_ids[_list.selected])
	var result: Dictionary = CreatureLibrary.delete_def(id)
	if bool(result.get("ok", false)):
		_status.text = "Удалено: %s" % id
	else:
		_status.text = str(result.get("error", "Не удалось удалить."))
	_refresh_list()

func _migrate() -> void:
	CreatureLibrary.migrate_enemy_presets()
	_status.text = "Миграция завершена."
	_refresh_list()

func _validate() -> void:
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK:
		_status.text = "Ошибка JSON: %s" % parser.get_error_message()
		return
	var def: CreatureDef = CreatureDef.from_dict(parser.data)
	var v: Dictionary = def.validate()
	var errors: Array = v.get("errors", [])
	var warnings: Array = v.get("warnings", [])
	if errors.is_empty() and warnings.is_empty():
		_status.text = "Проверка: OK"
	else:
		_status.text = "Ошибки: %s; Предупреждения: %s" % [", ".join(errors), ", ".join(warnings)]

func _save() -> void:
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK:
		_status.text = "Ошибка JSON: %s" % parser.get_error_message()
		return
	var def: CreatureDef = CreatureDef.from_dict(parser.data)
	var result: Dictionary = CreatureLibrary.save_def(def, true)
	if bool(result.get("ok", false)):
		_status.text = "Сохранено: %s" % str(def.data.get("id", ""))
		_refresh_list(str(def.data.get("id", "")))
	else:
		var errors: Array = result.get("errors", [])
		if errors.is_empty():
			_status.text = str(result.get("error", "Не удалось сохранить."))
		else:
			_status.text = "Ошибки: %s" % ", ".join(errors)