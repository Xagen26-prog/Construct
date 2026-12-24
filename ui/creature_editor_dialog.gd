class_name CreatureEditorDialog
extends Control
## Простой редактор существ и боссов: список, JSON-представление, проверка и сохранение.

var _root: Control = null
var _list: OptionButton = null
var _text: TextEdit = null
var _status: Label = null
var _ids: Array = []
var _sprite_dialog: FileDialog = null
var _import_dialog: FileDialog = null
var _preview: TextureRect = null
var _size_info: Label = null
var _preview_overlay: Control = null
var _size_mult_slider: HSlider = null
var _size_mult_value: Label = null
var _feet_row_edit: LineEdit = null
var _preview_data: Dictionary = {}
var _syncing_controls: bool = false
var _phase_box: VBoxContainer = null
var _phase_list: OptionButton = null
var _selected_phase_id: String = ""
var _phase_id_edit: LineEdit = null
var _phase_name_edit: LineEdit = null
var _phase_hp_edit: LineEdit = null
var _phase_speed_edit: LineEdit = null
var _phase_telegraph_edit: LineEdit = null
var _phase_gap_edit: LineEdit = null
var _phase_transition_edit: LineEdit = null
var _phase_tint_edit: LineEdit = null
var _phase_summon_edit: LineEdit = null
var _phase_summon_count_edit: LineEdit = null
var _phase_attacks_box: HFlowContainer = null
var _phase_attack_buttons: Dictionary = {}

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
	panel.custom_minimum_size = Vector2(760.0, 0.0)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 14, GamePalette.STROKE, 1, 16, 16))
	center.add_child(panel)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var viewport_height: float = 600.0
	if is_inside_tree() and get_viewport() != null:
		viewport_height = get_viewport_rect().size.y
	scroll.custom_minimum_size = Vector2(0.0, clampf(viewport_height - 120.0, 320.0, 620.0))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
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
	_text.text_changed.connect(_refresh_phase_ui)

	var sprite_row: HBoxContainer = HBoxContainer.new()
	sprite_row.add_theme_constant_override("separation", 6)
	box.add_child(sprite_row)
	var sprite_button: Button = UiKit.button("Спрайт…", false, 44)
	sprite_button.pressed.connect(_open_sprite_dialog)
	sprite_row.add_child(sprite_button)
	var import_button: Button = UiKit.button("Импорт анимаций…", false, 44)
	import_button.pressed.connect(_open_import_dialog)
	sprite_row.add_child(import_button)
	var sprite_hint: Label = UiKit.label("Пример кадра: 96×96 px. Спрайт записывается в visual.sheet.", 12, GamePalette.TEXT_MUTED, true)
	sprite_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sprite_row.add_child(sprite_hint)

	var preview_row: HBoxContainer = HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 8)
	box.add_child(preview_row)
	var preview_label: Label = UiKit.label("Предпросмотр", 12, GamePalette.TEXT_MUTED, false)
	preview_row.add_child(preview_label)
	var preview_box: Control = Control.new()
	preview_box.custom_minimum_size = Vector2(96.0, 96.0)
	preview_row.add_child(preview_box)
	_preview = TextureRect.new()
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_box.add_child(_preview)
	_preview_overlay = Control.new()
	_preview_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_overlay.draw.connect(_draw_preview_overlay)
	preview_box.add_child(_preview_overlay)
	_size_info = UiKit.label("", 12, GamePalette.TEXT_MUTED, true)
	_size_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_row.add_child(_size_info)

	# Size controls.
	var size_controls: HBoxContainer = HBoxContainer.new()
	size_controls.add_theme_constant_override("separation", 8)
	box.add_child(size_controls)
	size_controls.add_child(UiKit.label("size_mult", 12, GamePalette.TEXT_MUTED, true))
	_size_mult_slider = HSlider.new()
	_size_mult_slider.min_value = 0.5
	_size_mult_slider.max_value = 6.0
	_size_mult_slider.step = 0.25
	_size_mult_slider.custom_minimum_size = Vector2(160.0, 24.0)
	_size_mult_slider.value_changed.connect(_on_size_mult_slider_changed)
	size_controls.add_child(_size_mult_slider)
	_size_mult_value = UiKit.label("1.00", 12, GamePalette.TEXT_MUTED, true)
	size_controls.add_child(_size_mult_value)
	size_controls.add_child(UiKit.label("feet_row", 12, GamePalette.TEXT_MUTED, true))
	_feet_row_edit = LineEdit.new()
	_feet_row_edit.custom_minimum_size = Vector2(70.0, 36.0)
	UiKit.input_height(_feet_row_edit, 36)
	_feet_row_edit.text_submitted.connect(_on_feet_row_submitted)
	_feet_row_edit.focus_exited.connect(_apply_feet_row)
	size_controls.add_child(_feet_row_edit)

	_phase_box = VBoxContainer.new()
	_phase_box.add_theme_constant_override("separation", 6)
	_phase_box.visible = false
	box.add_child(_phase_box)
	_phase_box.add_child(UiKit.label("Фазы босса", 14, GamePalette.TEXT, true))
	var prow: HBoxContainer = HBoxContainer.new()
	prow.add_theme_constant_override("separation", 6)
	_phase_box.add_child(prow)
	_phase_list = OptionButton.new()
	_phase_list.custom_minimum_size = Vector2(220.0, 40.0)
	_phase_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_phase_list.focus_mode = Control.FOCUS_NONE
	_phase_list.item_selected.connect(_on_phase_selected)
	prow.add_child(_phase_list)
	var add_phase: Button = UiKit.button("+ Фаза", false, 40)
	add_phase.pressed.connect(_add_phase)
	prow.add_child(add_phase)
	var del_phase: Button = UiKit.button("Удалить", false, 40)
	del_phase.pressed.connect(_delete_phase)
	prow.add_child(del_phase)
	# Fields.
	_phase_id_edit = _phase_field("ID фазы")
	_phase_name_edit = _phase_field("Название")
	_phase_hp_edit = _phase_field("Порог HP (0..1)")
	_phase_speed_edit = _phase_field("Множитель скорости")
	_phase_telegraph_edit = _phase_field("Множитель предупреждения")
	_phase_gap_edit = _phase_field("Множитель паузы")
	_phase_transition_edit = _phase_field("Время перехода, с")
	_phase_tint_edit = _phase_field("Цвет фазы (tint), например #ffb199")
	_phase_summon_edit = _phase_field("Призыв: существо")
	_phase_summon_count_edit = _phase_field("Призыв: количество")
	_phase_attacks_box = HFlowContainer.new()
	_phase_attacks_box.add_theme_constant_override("h_separation", 4)
	_phase_attacks_box.add_theme_constant_override("v_separation", 4)
	_phase_box.add_child(UiKit.label("Атаки фазы", 12, GamePalette.TEXT_MUTED, true))
	_phase_box.add_child(_phase_attacks_box)
	var apply_button: Button = UiKit.button("Применить фазу", true, 40)
	apply_button.pressed.connect(_apply_phase_fields)
	_phase_box.add_child(apply_button)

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


func _open_import_dialog() -> void:
	if _import_dialog == null:
		_import_dialog = FileDialog.new()
		_import_dialog.title = "Импорт анимаций"
		_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
		_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_import_dialog.filters = PackedStringArray(["*.png ; PNG", "*.webp ; WebP"])
		_import_dialog.use_native_dialog = false
		_import_dialog.files_selected.connect(_on_import_files_selected)
		add_child(_import_dialog)
	_import_dialog.current_dir = "user://"
	_import_dialog.popup_centered_ratio(0.7)


func _on_import_files_selected(paths: PackedStringArray) -> void:
	if paths.is_empty():
		return
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK:
		_status.text = "Ошибка JSON: %s" % parser.get_error_message()
		return
	if not (parser.data is Dictionary):
		_status.text = "JSON должен быть объектом."
		return
	var data: Dictionary = parser.data
	var creature_id: String = str(data.get("id", "")).strip_edges()
	if creature_id == "":
		_status.text = "Сначала задайте id существа."
		return
	var folder_id: String = creature_id.replace("\\", "_").replace("/", "_").replace(":", "_").replace("..", "_")
	var abs_dir: String = "user://sprites/%s" % folder_id
	var dir_error: int = DirAccess.make_dir_recursive_absolute(abs_dir)
	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		_status.text = "Не удалось создать папку %s (код %d)." % [abs_dir, dir_error]
		return
	if not data.has("visual") or not (data["visual"] is Dictionary):
		data["visual"] = {}
	var visual: Dictionary = data["visual"]
	var existing_anims: Dictionary = {}
	if visual.get("animations", {}) is Dictionary:
		existing_anims = visual.get("animations", {})
	var entries: Array = []
	var warnings: Array = []
	for raw_path in paths:
		var path: String = str(raw_path).strip_edges()
		if path == "":
			continue
		var file_name: String = path.get_file()
		var anim_name: String = CreatureSpriteImport.normalize_name(file_name)
		if anim_name == "":
			warnings.append("Файл без имени: %s" % path)
			continue
		var ext: String = path.get_extension().to_lower()
		if ext != "png" and ext != "webp":
			warnings.append("%s: поддерживаются только PNG и WebP." % file_name)
			continue
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():
			warnings.append("%s: не удалось прочитать файл." % file_name)
			continue
		var image: Image = Image.new()
		var decode_error: int = OK
		if ext == "png":
			decode_error = image.load_png_from_buffer(bytes)
		else:
			decode_error = image.load_webp_from_buffer(bytes)
		if decode_error != OK or image.is_empty():
			warnings.append("%s: не удалось декодировать изображение." % file_name)
			continue
		# В папке существа всегда храним PNG.
		var target_path: String = "%s/%s.png" % [abs_dir, anim_name]
		var target_file: FileAccess = FileAccess.open(target_path, FileAccess.WRITE)
		if target_file == null:
			warnings.append("%s: не удалось записать %s." % [file_name, target_path])
			continue
		target_file.store_buffer(bytes)
		target_file.close()
		var sheet_rel: String = "sprites/%s/%s.png" % [folder_id, anim_name]
		if ext == "webp":
			# Перезаписываем webp как PNG, чтобы расширение и содержимое совпадали.
			var save_error: int = image.save_png(target_path)
			if save_error != OK:
				warnings.append("%s: не удалось перекодировать WebP в PNG." % file_name)
				continue
		entries.append({
			"name": file_name,
			"sheet": sheet_rel,
			"width": image.get_width(),
			"height": image.get_height(),
		})
	var frame_value: Variant = visual.get("frame", null)
	var result: Dictionary = CreatureSpriteImport.build_animations(entries, frame_value, existing_anims)
	visual["animations"] = result.get("animations", existing_anims)
	data["visual"] = visual
	_text.text = JSON.stringify(data, "\t")
	SpriteLoader.clear_cache()
	_update_preview()
	_refresh_phase_ui()
	var all_warnings: Array = warnings.duplicate()
	all_warnings.append_array(result.get("warnings", []))
	var lines: Array = []
	var summary: String = str(result.get("summary", ""))
	if summary != "":
		lines.append("Импорт анимаций: %s" % summary)
	else:
		lines.append("Импорт анимаций: файлы не добавлены.")
	if not all_warnings.is_empty():
		lines.append("Предупреждения: %s" % "; ".join(all_warnings))
	_status.text = "\n".join(lines)


func _update_preview() -> void:
	if _preview == null:
		return
	var _pi_parser: JSON = JSON.new()
	var _pi_data: Dictionary = {}
	if _pi_parser.parse(_text.text) == OK and _pi_parser.data is Dictionary:
		_pi_data = _pi_parser.data
	_refresh_size_info(_pi_data)
	_preview_data = _pi_data.duplicate(true)
	_sync_controls_from_text(_pi_data)
	var data: Dictionary = {}
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) == OK and parser.data is Dictionary:
		data = parser.data
	var sheet: String = ""
	var frame: Vector2i = Vector2i.ZERO
	var fallback_color: Color = Color("#fb7185")
	var visual: Variant = data.get("visual", {})
	if visual is Dictionary:
		var vd: Dictionary = visual
		sheet = str(vd.get("sheet", ""))
		frame = CreatureSpriteImport.parse_frame(vd.get("frame", null))
		var fb: Variant = vd.get("fallback", {})
		if fb is Dictionary:
			fallback_color = Color(str((fb as Dictionary).get("color", "#fb7185")))
		if sheet == "":
			var anims: Variant = vd.get("animations", {})
			if anims is Dictionary:
				for key in (anims as Dictionary).keys():
					var entry: Variant = (anims as Dictionary)[key]
					if entry is Dictionary and str((entry as Dictionary).get("sheet", "")) != "":
						sheet = str((entry as Dictionary).get("sheet", ""))
						break
	if sheet == "":
		# Fallback preview for creatures without a sprite sheet.
		var img: Image = Image.create(96, 96, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var center: Vector2i = Vector2i(48, 48)
		for y in range(96):
			for x in range(96):
				if Vector2(x - center.x, y - center.y).length() <= 30.0:
					img.set_pixel(x, y, fallback_color)
		_preview.texture = ImageTexture.create_from_image(img)
		return
	var texture: Texture2D = SpriteLoader.load_texture(sheet)
	if texture == null:
		_preview.texture = null
		return
	if frame.x > 0 and frame.y > 0:
		var atlas: AtlasTexture = AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(0.0, 0.0, minf(float(frame.x), float(texture.get_width())), minf(float(frame.y), float(texture.get_height())))
		_preview.texture = atlas
	else:
		_preview.texture = texture
	if _preview_overlay != null:
		_preview_overlay.queue_redraw()

func _refresh_size_info(data: Dictionary) -> void:
	if _size_info == null:
		return
	var stats: Dictionary = data.get("stats", {}) if data.get("stats", {}) is Dictionary else {}
	var size_arr: Variant = stats.get("size", [30, 44])
	var base_w: float = 30.0
	var base_h: float = 44.0
	if size_arr is Array and size_arr.size() >= 2:
		base_w = float(size_arr[0])
		base_h = float(size_arr[1])
	var sm: float = float(stats.get("size_mult", 1.0))
	var hb_w: float = base_w * sm
	var hb_h: float = base_h * sm
	var visual: Dictionary = data.get("visual", {}) if data.get("visual", {}) is Dictionary else {}
	var frame: Vector2i = Vector2i(96, 96)
	var fs: Variant = visual.get("frame", [96, 96])
	if fs is Array and fs.size() >= 2:
		frame = Vector2i(int(fs[0]), int(fs[1]))
	var sc: float = float(visual.get("scale", 1.0))
	var visible_h: float = float(frame.y) * sc * sm
	_size_info.text = "Множитель размера: слайдер 0.5..6. Итог: хитбокс %dx%d, видимая высота ~%d px" % [int(round(hb_w)), int(round(hb_h)), int(round(visible_h))]

func _sync_controls_from_text(data: Dictionary) -> void:
	if _syncing_controls:
		return
	_syncing_controls = true
	var stats: Dictionary = data.get("stats", {}) if data.get("stats", {}) is Dictionary else {}
	var sm: float = float(stats.get("size_mult", 1.0))
	if _size_mult_slider != null:
		_size_mult_slider.set_value_no_signal(clampf(sm, 0.5, 6.0))
	if _size_mult_value != null:
		_size_mult_value.text = "%.2f" % sm
	var visual: Dictionary = data.get("visual", {}) if data.get("visual", {}) is Dictionary else {}
	var fr: int = int(visual.get("feet_row", 0))
	if _feet_row_edit != null and not _feet_row_edit.has_focus():
		_feet_row_edit.text = str(fr)
	_syncing_controls = false

func _on_size_mult_slider_changed(value: float) -> void:
	if _syncing_controls:
		return
	if _size_mult_value != null:
		_size_mult_value.text = "%.2f" % value
	_update_json_field("stats", "size_mult", value)

func _on_feet_row_submitted(text_value: String) -> void:
	_apply_feet_row_text(text_value)

func _apply_feet_row() -> void:
	if _feet_row_edit == null:
		return
	_apply_feet_row_text(_feet_row_edit.text)

func _apply_feet_row_text(text_value: String) -> void:
	if _syncing_controls:
		return
	var fr: int = 0
	if text_value.strip_edges().is_valid_int():
		fr = int(text_value)
	_update_json_field("visual", "feet_row", fr)

func _update_json_field(section: String, key: String, value: Variant) -> void:
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK or not (parser.data is Dictionary):
		return
	var data: Dictionary = parser.data
	if not data.has(section) or not (data[section] is Dictionary):
		data[section] = {}
	(data[section] as Dictionary)[key] = value
	_text.text = JSON.stringify(data, "\t")
	_update_preview()

func _draw_preview_overlay() -> void:
	if _preview_overlay == null:
		return
	var rect_size: Vector2 = _preview_overlay.size
	if rect_size.x <= 0.0 or rect_size.y <= 0.0:
		return
	var data: Dictionary = _preview_data
	var visual: Dictionary = data.get("visual", {}) if data.get("visual", {}) is Dictionary else {}
	var stats: Dictionary = data.get("stats", {}) if data.get("stats", {}) is Dictionary else {}
	var frame: Vector2i = Vector2i(96, 96)
	var fs: Variant = visual.get("frame", [96, 96])
	if fs is Array and fs.size() >= 2:
		frame = Vector2i(int(fs[0]), int(fs[1]))
	var visual_scale: float = float(visual.get("scale", 1.0))
	var size_mult: float = float(stats.get("size_mult", 1.0))
	var feet_row: int = int(visual.get("feet_row", 0))
	if feet_row <= 0:
		feet_row = frame.y
	var base_h: float = 44.0
	var size_arr: Variant = stats.get("size", [30, 44])
	if size_arr is Array and size_arr.size() >= 2:
		base_h = float(size_arr[1])
	var hitbox_h: float = base_h * size_mult
	var eff_scale: float = visual_scale * size_mult
	# scale frame to overlay rect (keep aspect)
	var fit: float = minf(rect_size.x / float(frame.x), rect_size.y / float(frame.y))
	var img_w: float = float(frame.x) * fit
	var img_h: float = float(frame.y) * fit
	var off_x: float = (rect_size.x - img_w) * 0.5
	var off_y: float = (rect_size.y - img_h) * 0.5
	# red line: feet_row
	var red_y: float = off_y + float(feet_row) * fit
	_preview_overlay.draw_line(Vector2(off_x, red_y), Vector2(off_x + img_w, red_y), Color(1, 0, 0, 0.9), 2.0)
	# green line: bottom of hitbox
	var green_y: float = off_y + (float(feet_row) - off_y / (visual_scale * size_mult)) * fit
	_preview_overlay.draw_line(Vector2(off_x, green_y), Vector2(off_x + img_w, green_y), Color(0, 1, 0, 0.9), 2.0)

func _phase_field(label_text: String) -> LineEdit:
	_phase_box.add_child(UiKit.label(label_text, 12, GamePalette.TEXT_MUTED, true))
	var edit: LineEdit = LineEdit.new()
	edit.custom_minimum_size = Vector2(0.0, 36.0)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.input_height(edit, 36)
	_phase_box.add_child(edit)
	return edit

func _refresh_phase_ui() -> void:
	if _phase_box == null or _text == null:
		return
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK or not (parser.data is Dictionary):
		_phase_box.visible = false
		return
	var data: Dictionary = parser.data
	if str(data.get("kind", "enemy")) != "boss":
		_phase_box.visible = false
		return
	_phase_box.visible = true
	# Preserve selected id.
	var phases: Array = []
	if data.get("phases", []) is Array:
		phases = data.get("phases", [])
	if phases.is_empty() and _status != null:
		_status.text = "Внимание: у босса нет фаз. Добавьте их кнопкой «+ Фаза»."
	if _selected_phase_id == "" and not phases.is_empty() and phases[0] is Dictionary:
		_selected_phase_id = str((phases[0] as Dictionary).get("id", ""))
	# Rebuild phase list.
	_phase_list.clear()
	var selected_index: int = 0
	for i in range(phases.size()):
		if not (phases[i] is Dictionary):
			continue
		var pid: String = str((phases[i] as Dictionary).get("id", ""))
		var pname: String = str((phases[i] as Dictionary).get("name", pid))
		_phase_list.add_item("%s — %s" % [pid, pname])
		if pid == _selected_phase_id:
			selected_index = _phase_list.item_count - 1
	if _phase_list.item_count > 0:
		_phase_list.select(selected_index)
	_load_phase_fields()

func _load_phase_fields() -> void:
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK or not (parser.data is Dictionary):
		return
	var data: Dictionary = parser.data
	var phases: Array = data.get("phases", []) if data.get("phases", []) is Array else []
	var phase: Dictionary = {}
	for p in phases:
		if p is Dictionary and str((p as Dictionary).get("id", "")) == _selected_phase_id:
			phase = p
			break
	if phase.is_empty() and not phases.is_empty() and phases[0] is Dictionary:
		phase = phases[0]
		_selected_phase_id = str(phase.get("id", ""))
	# attacks
	var attacks: Array = []
	if data.get("attacks", []) is Array:
		attacks = data.get("attacks", [])
	var attack_ids: Array = []
	for a in attacks:
		if a is Dictionary:
			attack_ids.append(str((a as Dictionary).get("id", "")))
	var enabled: Array = phase.get("attacks_enabled", [])
	if not (enabled is Array) and phase.has("set") and phase.get("set") is Dictionary:
		enabled = (phase.get("set") as Dictionary).get("attacks_enabled", [])
	if not (enabled is Array):
		enabled = []
	# Rebuild attack toggle buttons.
	for child in _phase_attacks_box.get_children():
		child.queue_free()
	_phase_attack_buttons.clear()
	for aid in attack_ids:
		var btn: Button = UiKit.button(str(aid), false, 32)
		btn.toggle_mode = true
		btn.button_pressed = enabled.has(aid)
		btn.pressed.connect(_on_phase_attack_toggled.bind(aid, btn))
		_phase_attacks_box.add_child(btn)
		_phase_attack_buttons[aid] = btn
	# Fields.
	_phase_id_edit.text = str(phase.get("id", ""))
	_phase_name_edit.text = str(phase.get("name", ""))
	_phase_hp_edit.text = str(phase.get("hp_below", 1.0))
	_phase_speed_edit.text = str(phase.get("speed_mult", 1.0))
	_phase_telegraph_edit.text = str(phase.get("telegraph_mult", 1.0))
	_phase_gap_edit.text = str(phase.get("gap_mult", 1.0))
	_phase_transition_edit.text = str(phase.get("transition_time", phase.get("invulnerable_time", 0.0)))
	_phase_tint_edit.text = str(phase.get("tint", ""))
	var summon: Variant = phase.get("summon_on_enter", phase.get("summon", null))
	if summon is Dictionary:
		_phase_summon_edit.text = str((summon as Dictionary).get("creature_id", ""))
		_phase_summon_count_edit.text = str((summon as Dictionary).get("count", 0))
	else:
		_phase_summon_edit.text = ""
		_phase_summon_count_edit.text = "0"

func _on_phase_selected(index: int) -> void:
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK or not (parser.data is Dictionary):
		return
	var phases: Array = (parser.data as Dictionary).get("phases", [])
	if not (phases is Array) or index < 0 or index >= phases.size():
		return
	if phases[index] is Dictionary:
		_selected_phase_id = str((phases[index] as Dictionary).get("id", ""))
	_load_phase_fields()

func _on_phase_attack_toggled(_aid: String, _btn: Button) -> void:
	pass

func _add_phase() -> void:
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK or not (parser.data is Dictionary):
		return
	var data: Dictionary = parser.data
	if not data.has("phases") or not (data["phases"] is Array):
		data["phases"] = []
	var phases: Array = data["phases"]
	var new_id: String = "phase_%d" % (phases.size() + 1)
	phases.append({
		"id": new_id,
		"name": new_id,
		"hp_below": 1.0,
		"attacks_enabled": [],
		"speed_mult": 1.0,
		"telegraph_mult": 1.0,
		"gap_mult": 1.0,
		"transition_time": 0.0,
	})
	data["phases"] = phases
	_text.text = JSON.stringify(data, "\t")
	_selected_phase_id = new_id
	_refresh_phase_ui()
	_update_preview()

func _delete_phase() -> void:
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK or not (parser.data is Dictionary):
		return
	var data: Dictionary = parser.data
	var phases: Array = data.get("phases", [])
	if not (phases is Array):
		return
	var new_phases: Array = []
	for p in phases:
		if p is Dictionary and str((p as Dictionary).get("id", "")) == _selected_phase_id:
			continue
		new_phases.append(p)
	data["phases"] = new_phases
	_text.text = JSON.stringify(data, "\t")
	_selected_phase_id = ""
	_refresh_phase_ui()
	_update_preview()

func _apply_phase_fields() -> void:
	var parser: JSON = JSON.new()
	if parser.parse(_text.text) != OK or not (parser.data is Dictionary):
		_status.text = "Ошибка JSON"
		return
	var data: Dictionary = parser.data
	var phases: Array = data.get("phases", [])
	if not (phases is Array):
		phases = []
		data["phases"] = phases
	# Find phase.
	var phase: Dictionary = {}
	var phase_index: int = -1
	for i in range(phases.size()):
		if phases[i] is Dictionary and str((phases[i] as Dictionary).get("id", "")) == _selected_phase_id:
			phase = phases[i]
			phase_index = i
			break
	if phase_index < 0:
		_status.text = "Фаза не найдена."
		return
	var new_id: String = _phase_id_edit.text.strip_edges()
	if new_id == "":
		new_id = str(phase.get("id", ""))
	phase["id"] = new_id
	phase["name"] = _phase_name_edit.text.strip_edges()
	phase["hp_below"] = float(_phase_hp_edit.text)
	phase["speed_mult"] = float(_phase_speed_edit.text)
	phase["telegraph_mult"] = float(_phase_telegraph_edit.text)
	phase["gap_mult"] = float(_phase_gap_edit.text)
	phase["transition_time"] = float(_phase_transition_edit.text)
	var tint_text: String = _phase_tint_edit.text.strip_edges()
	if tint_text != "":
		phase["tint"] = tint_text
	else:
		phase.erase("tint")
	# attacks
	var enabled: Array = []
	for aid in _phase_attack_buttons.keys():
		var btn: Button = _phase_attack_buttons[aid]
		if btn.button_pressed:
			enabled.append(aid)
	phase["attacks_enabled"] = enabled
	# summon
	var summon_id: String = _phase_summon_edit.text.strip_edges()
	if summon_id != "":
		phase["summon_on_enter"] = {
			"creature_id": summon_id,
			"count": int(_phase_summon_count_edit.text),
		}
	else:
		phase.erase("summon_on_enter")
	phases[phase_index] = phase
	data["phases"] = phases
	_text.text = JSON.stringify(data, "\t")
	_selected_phase_id = new_id
	_refresh_phase_ui()
	_update_preview()
	_status.text = "Фаза обновлена."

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
	_refresh_phase_ui()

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
	_refresh_phase_ui()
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
	if str(def.data.get("kind", "enemy")) == "boss":
		if def.data.get("balance", {}) is Dictionary:
			(def.data["balance"] as Dictionary)["elite_allowed"] = false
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