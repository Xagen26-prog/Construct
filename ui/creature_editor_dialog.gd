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
		# Fallback preview for creatures without a sprite sheet.
		var img: Image = Image.create(96, 96, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var color: Color = Color("#fb7185")
		var visual: Variant = parser.data.get("visual", {}) if parser.parse(_text.text) == OK and parser.data is Dictionary else {}
		if visual is Dictionary:
			var fb: Variant = (visual as Dictionary).get("fallback", {})
			if fb is Dictionary:
				color = Color(str((fb as Dictionary).get("color", "#fb7185")))
		var center: Vector2i = Vector2i(48, 48)
		for y in range(96):
			for x in range(96):
				if Vector2(x - center.x, y - center.y).length() <= 30.0:
					img.set_pixel(x, y, color)
		_preview.texture = ImageTexture.create_from_image(img)
		return
	var img: Image = Image.new()
	if img.load(sheet) != OK:
		_preview.texture = null
		return
	_preview.texture = ImageTexture.create_from_image(img)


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