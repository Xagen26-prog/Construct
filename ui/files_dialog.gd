class_name FilesDialog
extends Control
## Модальное окно сохранения/загрузки комнат.
## Сохранение: имя файла → user://rooms/<имя>.json либо явный путь user://… / res://….
## Загрузка: список встроенных шаблонов (res://data/rooms), сохранённых комнат
## (user://rooms) и автосейвов (user://backups). Ошибки показываются в отчёте.

signal save_requested(path: String)
signal load_requested(path: String)
signal delete_requested(path: String)
signal closed

var default_save_name: String = "room"

var _save_edit: LineEdit
var _list_box: VBoxContainer
var _report: Label
var _close_button: Button

const SOURCE_TITLES: Dictionary = {
	"res": "Встроенные комнаты · res://data/rooms",
	"user": "Сохранённые комнаты · user://rooms",
	"backup": "Автосейвы · user://backups",
}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	refresh_list()


func _build() -> void:
	var scrim: ColorRect = ColorRect.new()
	scrim.color = GamePalette.SCRIM
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scrim)

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 14, GamePalette.STROKE, 1, 16, 14))
	var viewport_size: Vector2 = get_viewport_rect().size
	panel.custom_minimum_size = Vector2(clampf(viewport_size.x - 28.0, 320.0, 640.0), 0.0)
	center.add_child(panel)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 9)
	panel.add_child(root)

	root.add_child(UiKit.label("Комнаты: сохранить и загрузить", 20, GamePalette.TEXT, true))

	# --- Сохранение ---
	root.add_child(UiKit.label("Сохранить текущую комнату", 14, GamePalette.TEXT))
	var save_row: HBoxContainer = HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 8)
	root.add_child(save_row)
	_save_edit = LineEdit.new()
	_save_edit.placeholder_text = "имя файла или user://… / res://…"
	_save_edit.text = default_save_name
	_save_edit.clear_button_enabled = true
	UiKit.input_height(_save_edit, 48)
	UiKit.fill_width(_save_edit)
	save_row.add_child(_save_edit)
	var save_button: Button = UiKit.button("Сохранить", true, 48, 128)
	save_row.add_child(save_button)
	save_button.pressed.connect(_on_save_pressed)
	_save_edit.text_submitted.connect(_on_save_submitted)
	root.add_child(UiKit.label("Имя файла → user://rooms/<имя>.json. Путь res://… доступен для записи в редакторе, но не в экспортированной игре.", 12, GamePalette.TEXT_MUTED, true))

	root.add_child(UiKit.separator())
	root.add_child(UiKit.label("Загрузить комнату", 14, GamePalette.TEXT))

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0.0, 200.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 5)
	scroll.add_child(_list_box)

	_report = UiKit.label("", 13, GamePalette.DANGER, true)
	_report.visible = false
	root.add_child(_report)

	var bottom: HBoxContainer = HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	root.add_child(bottom)
	bottom.add_child(UiKit.spacer())
	_close_button = UiKit.button("Закрыть", false, 48, 120)
	_close_button.pressed.connect(_on_close_pressed)
	bottom.add_child(_close_button)


func refresh_list() -> void:
	if _list_box == null:
		return
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	var entries: Array = SaveSystem.list_rooms()
	if entries.is_empty():
		_list_box.add_child(UiKit.label("Файлов пока нет. Сохраните комнату — она появится здесь.", 14, GamePalette.TEXT_MUTED, true))
		return
	var last_source: String = ""
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		var source: String = str(entry.get("source", ""))
		if source != last_source:
			last_source = source
			var heading: Label = UiKit.label(str(SOURCE_TITLES.get(source, source)), 12, GamePalette.TEXT_MUTED, true)
			_list_box.add_child(heading)
		var ok: bool = bool(entry.get("ok", false))
		var path: String = str(entry.get("path", ""))
		var summary: String = ""
		if ok:
			summary = "%s · %s · %dx%d" % [str(entry.get("name", "")), str(entry.get("type_title", "")), int(entry.get("width", 0)), int(entry.get("height", 0))]
		else:
			summary = "ошибка чтения — нажмите, чтобы увидеть отчёт"
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row_button: Button = UiKit.button("%s   [%s]" % [path, summary], false, 48, 0)
		row_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_button.clip_text = true
		row_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row_button.add_theme_font_size_override("font_size", 14)
		row_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_button.pressed.connect(_on_load_row_pressed.bind(path))
		row.add_child(row_button)
		var delete_button: Button = UiKit.button("Удалить", false, 48, 90, true)
		delete_button.disabled = source == "res"
		delete_button.pressed.connect(_on_delete_row_pressed.bind(path))
		row.add_child(delete_button)
		_list_box.add_child(row)


func show_report(ok: bool, text: String) -> void:
	if _report == null:
		return
	var lines: PackedStringArray = text.split("\n")
	if lines.size() > 8:
		var trimmed: Array = []
		for index in range(8):
			trimmed.append(lines[index])
		trimmed.append("… ещё %d строк(и)" % (lines.size() - 8))
		text = "\n".join(trimmed)
	_report.text = text
	_report.add_theme_color_override("font_color", GamePalette.SUCCESS if ok else GamePalette.DANGER)
	_report.visible = text.strip_edges() != ""


func focus_save_field() -> void:
	if _save_edit != null:
		_save_edit.grab_focus()
		_save_edit.caret_column = _save_edit.text.length()


func _on_save_pressed() -> void:
	save_requested.emit(_save_edit.text)


func _on_save_submitted(text: String) -> void:
	save_requested.emit(text)


func _on_load_row_pressed(path: String) -> void:
	load_requested.emit(path)


func _on_delete_row_pressed(path: String) -> void:
	delete_requested.emit(path)


func _on_close_pressed() -> void:
	closed.emit()
