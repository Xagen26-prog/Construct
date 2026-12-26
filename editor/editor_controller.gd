class_name EditorController
extends RefCounted
## Вся логика редактирования комнаты без UI-нод.
##
## EditorCanvas передаёт сюда клетки и жесты; палитра задаёт активную деталь;
## инспектор читает/меняет props выбранной детали. Любое изменение комнаты
## проходит через EditorCommand и попадает в стек Undo/Redo.

signal data_changed
## Комната или выбранная деталь изменилась — canvas и инспектор обновляются.
signal selection_changed
## Изменилось выделение или его содержимое (после Undo/Redo, перемещения).
signal history_changed
## Изменилась доступность Undo/Redo или подписи команд.
signal tool_changed(tool_id: String)
signal active_item_changed(item_id: String)
signal room_replaced
## В комнату загружена другая модель (загрузка JSON, шаблон, новая комната).
signal room_type_changed(room_type: String)
signal status_message(text: String)
## Изменился черновик формы края (новая точка, курсор, отмена).
## Активный пресет врага или его черновик изменился.
signal enemy_preset_changed(preset_id: String)
## Список пресетов врагов изменился (сохранение, удаление, загрузка).
signal enemy_presets_changed
## Переключение показа сетки в редакторе (верхняя панель и инспектор).
signal grid_changed(enabled: bool)

const TOOLS: Array = ["brush", "eraser", "rect", "picker", "select", "hand", "floor", "floor_eraser", "floor_carve", "bridge", "floor_piece"]
const FLOOR_TOOLS: Array = ["floor", "floor_eraser", "floor_carve", "bridge", "floor_piece"]
const HISTORY_LIMIT: int = 100
const OBJECT_LAYER: String = "objects"

var room: RoomData
var tool: String = "brush"
var active_item_id: String = "stone"
var ground_texture: String = ""  ## текстура для «Покрытия карты» (путь из библиотеки)
var ground_tint: String = "#ffffff"
var ground_set: String = ""  ## набор переходов (автотайл 4x3); если задан — вместо текстуры
var ground_layer: int = 1  ## слой покрытия: верхний рисуется поверх нижнего
var ground_soft: float = 1.0  ## глубина плавного перехода на стыке покрытий (в клетках, 0 — резкая граница)
var ground_rot: int = 0  ## поворот покрытия, ×90° по часовой
var ground_flip_x: bool = false
var ground_flip_y: bool = false
var ground_tile_cells: int = 1  ## сколько клеток занимает одна картинка покрытия
## Кисть тайлов из атласа: путь, левый верхний тайл штампа, размер штампа и отражение.
var tile_atlas_path: String = ""
var tile_atlas_tile: Vector2i = Vector2i.ZERO
var tile_atlas_size: Vector2i = Vector2i.ONE
var tile_atlas_flip_h: bool = false
var tile_atlas_flip_v: bool = false  ## отразить тайл по вертикали
var tile_atlas_rot: int = 0  ## поворот тайла ×90° по часовой (0..3)
var tile_atlas_transpose: bool = false  ## поменять оси тайла (как Transpose в TileMap Godot)
var tile_atlas_solid: bool = false  ## физ. слой: клетка тайла становится твёрдой
var tile_atlas_nav: bool = false  ## навигация: клетка тайла проходима
var tile_atlas_occluder: bool = false  ## окклюзия: тайл закрывает обзор
var tile_atlas_variants: Array = []  ## тайлы для случайного чередования при рисовании
var tile_atlas_weights: Dictionary = {}  ## Vector2i -> float, вес тайла набора
var tile_atlas_terrain: bool = false  ## кисть-автотайл: тайл по соседям (сетка 4×4 или разметка)
var tile_atlas_terrain_corners: bool = false  ## сетка 4×4: учитывать внутренние углы (диагонали)
var tile_atlas_terrain_prio: int = 1  ## приоритет территории 1..9 (старшая важнее)
var tile_atlas_terrain_marked: bool = false  ## разметка стрелками (как Terrains в Godot)
var tile_atlas_terrain_name: String = ""  ## имя размеченной территории в JSON атласа
var tile_atlas_terrain_match: int = 0  ## режим разметки: 0 — стороны и углы, 1 — стороны, 2 — углы
## Штамп-паттерн с карты: клетки {"dx", "dy", "entry"} и его размер в клетках.
var pattern_cells: Array = []
var pattern_size: Vector2i = Vector2i.ZERO
var pattern_capture_mode: bool = false  ## ждём выделения области на карте
var selected_cell: Variant = null
## Vector2i или null.
var selected_layer: String = ""
## Показывать ли сетку в рабочем поле.
var show_grid: bool = true
## Стиль односторонних настилов инструмента «Мост».
var floor_bridge_style: String = "wood"
## Делать ли кромку на месте выреза инструментом «Обрезать пол».
var floor_carve_make_edge: bool = true
var floor_carve_radius: float = 0.6
## Пол для рисования кистью: "" — как общий пол комнаты, иначе отдельный пол.
var floor_paint_id: String = ""
## Плита пола: размер (в клетках) и угол для новой плиты.
var floor_piece_size: Vector2 = Vector2(1.0, 1.0)
var floor_piece_angle: float = 0.0
## Выбранная плита пола (индекс в floor.pieces), -1 — нет.
var selected_piece: int = -1
var _piece_preview_before: FloorLayer = null
## Активный пресет врага для спавна и его редактируемый черновик.
var active_enemy_preset_id: String = EnemyPresets.BUILTIN_ID
var enemy_preset_draft: Dictionary = {}

var _undo_stack: Array = []
var _redo_stack: Array = []
## Во время перетаскивания слайдера: {"layer", "cell", "entry", "key"}.
var _preview_before: Variant = null
## Штрих пола: снимок до начала, чтобы получить одну команду Undo на весь жест.
var _floor_stroke_active: bool = false
var _floor_stroke_before: FloorLayer = null
var _floor_stroke_dirty: bool = false
var _floor_stroke_tool: String = ""
var _floor_stroke_label: String = "Пол"
var _tile_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(p_room: RoomData = null) -> void:
	room = p_room if p_room != null else RoomData.new()
	if not Registry.has_item(active_item_id):
		var all_ids: Array = Registry.ids()
		active_item_id = str(all_ids[0]) if not all_ids.is_empty() else ""
	enemy_preset_draft = EnemyPresets.load_preset(active_enemy_preset_id)
	_tile_rng.randomize()


# ---------------------------------------------------------------------------
# Состояние и история
# ---------------------------------------------------------------------------

func can_undo() -> bool:
	return not _undo_stack.is_empty()


func can_redo() -> bool:
	return not _redo_stack.is_empty()


func undo_label() -> String:
	if _undo_stack.is_empty():
		return ""
	return str(_undo_stack.back().label)


func redo_label() -> String:
	if _redo_stack.is_empty():
		return ""
	return str(_redo_stack.back().label)


func replace_room(new_room: RoomData, clear_history: bool = true) -> void:
	## Заменяет модель комнаты (загрузка, генерация, новая комната).
	if new_room == null:
		return
	_preview_before = null
	_floor_stroke_active = false
	_floor_stroke_before = null
	_floor_stroke_dirty = false
	room = new_room
	floor_paint_id = ""
	selected_piece = -1
	_piece_preview_before = null
	selected_cell = null
	selected_layer = ""
	if clear_history:
		_undo_stack.clear()
		_redo_stack.clear()
	room_type_changed.emit(room.room_type)
	room_replaced.emit()
	data_changed.emit()
	selection_changed.emit()
	history_changed.emit()


func undo() -> bool:
	_flush_preview()
	_piece_preview_before = null
	if _undo_stack.is_empty():
		return false
	var command: EditorCommand = _undo_stack.pop_back()
	command.undo()
	_redo_stack.append(command)
	_ensure_selection_valid()
	data_changed.emit()
	history_changed.emit()
	room_type_changed.emit(room.room_type)
	selection_changed.emit()
	return true


func redo() -> bool:
	_flush_preview()
	_piece_preview_before = null
	if _redo_stack.is_empty():
		return false
	var command: EditorCommand = _redo_stack.pop_back()
	command.execute()
	_undo_stack.append(command)
	_ensure_selection_valid()
	data_changed.emit()
	history_changed.emit()
	room_type_changed.emit(room.room_type)
	selection_changed.emit()
	return true


# ---------------------------------------------------------------------------
# Инструменты и активная деталь
# ---------------------------------------------------------------------------

func set_tool(tool_id: String) -> void:
	if not TOOLS.has(tool_id) or tool_id == tool:
		return
	_flush_preview()
	tool = tool_id
	tool_changed.emit(tool)


func set_active_item(item_id: String) -> void:
	if not Registry.has_item(item_id) or item_id == active_item_id:
		return
	active_item_id = item_id
	active_item_changed.emit(active_item_id)


func choose_active_item(item_id: String) -> void:
	## Выбор плитки в палитре: делает её активной и включает кисть.
	if not Registry.has_item(item_id):
		return
	_flush_preview()
	if item_id != active_item_id:
		active_item_id = item_id
		active_item_changed.emit(active_item_id)
	if tool != "brush":
		tool = "brush"
		tool_changed.emit(tool)


# ---------------------------------------------------------------------------
# Пресеты врагов
# ---------------------------------------------------------------------------

func list_enemy_presets() -> Array:
	return EnemyPresets.list_presets()


func select_enemy_preset(preset_id: String) -> bool:
	## Делает пресет активным для спавна и подставляет его свойства.
	if not Registry.has_item("walker"):
		return false
	_flush_preview()
	var loaded: Dictionary = EnemyPresets.load_preset(preset_id)
	active_enemy_preset_id = str(loaded.get("id", EnemyPresets.BUILTIN_ID))
	enemy_preset_draft = loaded
	enemy_preset_changed.emit(active_enemy_preset_id)
	if _selected_is_walker():
		selection_changed.emit()
	if active_item_id != "walker":
		active_item_id = "walker"
		active_item_changed.emit(active_item_id)
	if tool != "brush":
		tool = "brush"
		tool_changed.emit(tool)
	return true


func active_enemy_preset_name() -> String:
	return str(enemy_preset_draft.get("display_name", active_enemy_preset_id))


func is_active_enemy_preset_builtin() -> bool:
	return active_enemy_preset_id == EnemyPresets.BUILTIN_ID or bool(enemy_preset_draft.get("is_builtin", false))


func set_enemy_preset_field(path: String, raw_value: Variant, apply_instance_override: bool = true) -> bool:
	## Меняет поле черновика активного пресета. Если выбран враг, значение
	## сразу пишется точечным оверрайдом экземпляра (Undo + мгновенная перерисовка).
	if EnemyPresets.field_def(path).is_empty() and path != "sprite_path":
		return false
	var clean: Variant = raw_value if path == "sprite_path" else EnemyPresets.coerce_field(path, raw_value)
	if clean == null:
		return false
	var changed: bool = false
	if path == "sprite_path":
		changed = str(enemy_preset_draft.get("sprite_path", "")) != str(clean)
	else:
		changed = EnemyPresets.get_nested(enemy_preset_draft, path, null) != clean
	if path == "sprite_path":
		enemy_preset_draft["sprite_path"] = str(clean)
	else:
		var parts: PackedStringArray = path.split(".", true, 1)
		var section: Dictionary = enemy_preset_draft.get(parts[0], {})
		EnemyPresets.set_nested(section, parts[1], clean)
		enemy_preset_draft[parts[0]] = section
	if changed:
		enemy_preset_changed.emit(active_enemy_preset_id)
	if apply_instance_override and _selected_is_walker():
		var entry: Variant = get_selected_entry()
		if entry != null:
			var overrides: Dictionary = entry.props.get("override_stats", {}).duplicate(true)
			var override_key: String = "sprite_path" if path == "sprite_path" else path
			if overrides.get(override_key, null) != clean:
				overrides[override_key] = clean
				change_prop("override_stats", overrides)
		data_changed.emit()
	return changed


func save_enemy_preset_as(display_name: String, overwrite: bool = false, as_copy: bool = false) -> Dictionary:
	## Сохраняет черновик в user://enemy_presets/. Возвращает результат EnemyPresets.
	var name_text: String = display_name.strip_edges()
	if name_text == "":
		return {"ok": false, "id": "", "path": "", "error": "Введите имя пресета.", "needs_choice": false}
	var draft: Dictionary = enemy_preset_draft.duplicate(true)
	draft["display_name"] = name_text
	var result: Dictionary = {}
	if as_copy:
		result = EnemyPresets.save_as_copy(draft, name_text)
	else:
		var slug: String = EnemyPresets.slugify(name_text)
		if slug == EnemyPresets.BUILTIN_ID:
			return {"ok": false, "id": "", "path": "", "error": "Встроенный пресет нельзя перезаписать. Укажите другое имя.", "needs_choice": false}
		result = EnemyPresets.save_preset(draft, slug, overwrite)
	if bool(result.get("ok", false)):
		active_enemy_preset_id = str(result.id)
		enemy_preset_draft = EnemyPresets.load_preset(active_enemy_preset_id)
		status_message.emit("Пресет сохранён: %s" % str(enemy_preset_draft.get("display_name", active_enemy_preset_id)))
		enemy_presets_changed.emit()
		enemy_preset_changed.emit(active_enemy_preset_id)
		selection_changed.emit()
		data_changed.emit()
	return result


func generate_enemy_from_prompt(prompt_word: String, mode: String = "") -> Dictionary:
	## Генерирует спрайт по запросу («сгенерируй летучую мышь»), создаёт/обновляет
	## пользовательский пресет в user://enemy_presets/ и сразу делает его активным.
	## Пустой mode = авто: из заготовок, если они есть, иначе быстрый код.
	var word: String = EnemySpriteGenerator.extract_prompt_subject(prompt_word)
	if word == "":
		return {"ok": false, "error": "Введите запрос, например: сгенерируй летучую мышь."}
	if mode != EnemySpriteGenerator.MODE_CODE_FAST and mode != EnemySpriteGenerator.MODE_KIT_COMPOSITE:
		mode = EnemySpriteGenerator.MODE_KIT_COMPOSITE if EnemySpriteGenerator.has_kits() else EnemySpriteGenerator.MODE_CODE_FAST
	var slug: String = EnemyPresets.slugify(word)
	if slug == EnemyPresets.BUILTIN_ID:
		return {"ok": false, "error": "Встроенный пресет patrol_default перезаписать нельзя. Укажите другое название."}
	var generated: Dictionary = EnemySpriteGenerator.generate(word, slug, mode)
	if not bool(generated.get("ok", false)):
		return generated
	var preset: Dictionary = EnemyPresets.load_preset(slug) if EnemyPresets.exists(slug) and slug != EnemyPresets.BUILTIN_ID else EnemyPresets.builtin_preset()
	preset["id"] = slug
	preset["display_name"] = word
	preset["is_builtin"] = false
	preset["sprite_path"] = str(generated.path)
	preset["generation"] = {
		"mode": str(generated.mode),
		"prompt_word": word,
		"seed": int(generated.seed),
		"kit_version": str(generated.kit_version),
	}
	var saved: Dictionary = EnemyPresets.save_preset(preset, slug, true)
	if not bool(saved.get("ok", false)):
		return saved
	_flush_preview()
	active_enemy_preset_id = slug
	enemy_preset_draft = EnemyPresets.load_preset(slug)
	# Выбранному врагу сразу подставляем новый пресет и путь спрайта в комнату.
	if _selected_is_walker():
		var entry: Variant = get_selected_entry()
		if entry != null:
			var props: Dictionary = entry.props.duplicate(true)
			props["preset_id"] = slug
			var overrides: Dictionary = props.get("override_stats", {}).duplicate(true) if props.get("override_stats", {}) is Dictionary else {}
			overrides["sprite_path"] = str(generated.path)
			props["override_stats"] = overrides
			var after_entry: Dictionary = {"id": "walker", "props": Registry.sanitize_props("walker", props).get("props", {})}
			var change: Dictionary = _make_change(selected_layer, selected_cell, entry, after_entry)
			var command: BatchCommand = BatchCommand.new(room, [change], "Враг: %s" % word)
			command.execute()
			_undo_stack.append(command)
			_trim_history()
			_redo_stack.clear()
			history_changed.emit()
	if active_item_id != "walker":
		active_item_id = "walker"
		active_item_changed.emit(active_item_id)
	var fallback_note: String = " (заготовок нет — использован быстрый код)" if bool(generated.get("fallback", false)) else ""
	status_message.emit("Пресет создан: %s%s" % [word, fallback_note])
	enemy_presets_changed.emit()
	enemy_preset_changed.emit(active_enemy_preset_id)
	selection_changed.emit()
	data_changed.emit()
	return {"ok": true, "id": slug, "path": str(generated.path), "mode": str(generated.mode), "fallback": bool(generated.get("fallback", false)), "error": ""}


func regenerate_enemy_sprite(mode: String = EnemySpriteGenerator.MODE_CODE_FAST) -> Dictionary:
	## Перегенерирует спрайт активного пресета по сохранённому слову (или имени).
	if is_active_enemy_preset_builtin():
		return {"ok": false, "error": "Встроенный пресет patrol_default перезаписать нельзя. Сначала сохраните его под другим именем."}
	var generation: Dictionary = enemy_preset_draft.get("generation", {})
	var word: String = str(generation.get("prompt_word", "")).strip_edges()
	if word == "":
		word = str(enemy_preset_draft.get("display_name", "")).strip_edges()
	if word == "":
		return {"ok": false, "error": "У пресета нет слова для генерации. Укажите имя пресета."}
	var slug: String = active_enemy_preset_id
	if slug == "" or slug == EnemyPresets.BUILTIN_ID:
		return {"ok": false, "error": "Встроенный пресет patrol_default перезаписать нельзя."}
	var generated: Dictionary = EnemySpriteGenerator.generate(word, slug, mode)
	if not bool(generated.get("ok", false)):
		return generated
	enemy_preset_draft["sprite_path"] = str(generated.path)
	enemy_preset_draft["generation"] = {
		"mode": str(generated.mode),
		"prompt_word": word,
		"seed": int(generated.seed),
		"kit_version": str(generated.kit_version),
	}
	var saved: Dictionary = EnemyPresets.save_preset(enemy_preset_draft, slug, true)
	if not bool(saved.get("ok", false)):
		return saved
	enemy_preset_draft = EnemyPresets.load_preset(slug)
	if _selected_is_walker():
		var entry: Variant = get_selected_entry()
		if entry != null:
			var overrides: Dictionary = entry.props.get("override_stats", {}).duplicate(true)
			overrides["sprite_path"] = str(generated.path)
			change_prop("override_stats", overrides)
	var fallback_note: String = " (заготовок нет — использован быстрый код)" if bool(generated.get("fallback", false)) else ""
	status_message.emit("Спрайт перегенерирован: %s%s" % [word, fallback_note])
	enemy_presets_changed.emit()
	enemy_preset_changed.emit(active_enemy_preset_id)
	selection_changed.emit()
	data_changed.emit()
	return {"ok": true, "id": slug, "path": str(generated.path), "mode": str(generated.mode), "fallback": bool(generated.get("fallback", false)), "error": ""}


func delete_active_enemy_preset() -> Dictionary:
	if is_active_enemy_preset_builtin():
		return {"ok": false, "error": "Встроенный пресет удалить нельзя."}
	var removed_id: String = active_enemy_preset_id
	var result: Dictionary = EnemyPresets.delete_preset(removed_id)
	if bool(result.get("ok", false)):
		active_enemy_preset_id = EnemyPresets.BUILTIN_ID
		enemy_preset_draft = EnemyPresets.load_preset(active_enemy_preset_id)
		status_message.emit("Пресет удалён: %s" % removed_id)
		enemy_presets_changed.emit()
		enemy_preset_changed.emit(active_enemy_preset_id)
		selection_changed.emit()
		data_changed.emit()
	return result


func _sync_active_enemy_preset(preset_id: String) -> void:
	var clean_id: String = preset_id if preset_id != "" else EnemyPresets.BUILTIN_ID
	if clean_id == active_enemy_preset_id and not enemy_preset_draft.is_empty():
		return
	active_enemy_preset_id = clean_id
	enemy_preset_draft = EnemyPresets.load_preset(clean_id)
	active_enemy_preset_id = str(enemy_preset_draft.get("id", EnemyPresets.BUILTIN_ID))
	enemy_preset_changed.emit(active_enemy_preset_id)


func _selected_is_walker() -> bool:
	if selected_cell == null:
		return false
	var entry: Variant = get_selected_entry()
	return entry != null and str(entry.id) == "walker"


func _make_entry_with_preset(item_id: String) -> Dictionary:
	var entry: Dictionary = Registry.make_entry(item_id)
	if entry.is_empty():
		return entry
	if item_id == "walker":
		var props: Dictionary = entry.get("props", {})
		props["preset_id"] = active_enemy_preset_id
		entry["props"] = props
	elif item_id == "map_ground":
		var ground_props: Dictionary = entry.get("props", {})
		if tile_atlas_path != "":
			ground_props["texture"] = ""
			ground_props["autotile"] = ""
			ground_props["tile_atlas"] = tile_atlas_path
			ground_props["tile"] = [tile_atlas_tile.x, tile_atlas_tile.y]
			ground_props["flip_h"] = tile_atlas_flip_h
			ground_props["terrain"] = _tile_terrain_key() if tile_atlas_terrain else ""
			ground_props["terrain_marked"] = tile_atlas_terrain and tile_atlas_terrain_marked
			ground_props["terrain_match"] = tile_atlas_terrain_match if (tile_atlas_terrain and tile_atlas_terrain_marked) else 0
		else:
			ground_props["texture"] = "" if ground_set != "" else ground_texture
			ground_props["autotile"] = ground_set
			ground_props["tile_atlas"] = ""
			ground_props["tile"] = []
			ground_props["flip_h"] = false
			ground_props["terrain"] = ""
		ground_props["tint"] = ground_tint
		ground_props["rot"] = ground_rot
		ground_props["soft"] = ground_soft
		ground_props["layer"] = ground_layer
		ground_props["flip_x"] = ground_flip_x
		ground_props["flip_y"] = ground_flip_y
		ground_props["tile_size"] = maxi(ground_tile_cells, 1) * GameConfig.CELL_SIZE
		entry["props"] = ground_props
	return entry


func set_view_mode(view_mode: String) -> bool:
	if room == null:
		return false
	if view_mode != "side" and view_mode != "map":
		return false
	if room.view_mode == view_mode:
		return false
	_flush_preview()
	var command: MetaCommand = MetaCommand.new(room, "view_mode", room.view_mode, view_mode, "Режим комнаты")
	return _execute(command, true)


func set_room_type(room_type: String) -> bool:
	if not GameConfig.is_valid_room_type(room_type) or room.room_type == room_type:
		return false
	_flush_preview()
	var command: MetaCommand = MetaCommand.new(room, "room_type", room.room_type, room_type, "Тип комнаты")
	return _execute(command, false)



func set_background(background_id: String) -> bool:
	## Меняет фон комнаты на встроенную тему ("" — простой фон).
	if not Backgrounds.is_valid_background(background_id):
		return false
	return set_background_config(Backgrounds.theme_config(background_id), "Фон")


func set_background_config(new_config: Dictionary, label: String = "Фон") -> bool:
	## Меняет весь конфиг фона (база, параллакс, пропы) одной командой Undo.
	var clean: Dictionary = BackgroundController.normalize_config(new_config)
	if room == null or clean == room.background_config:
		return false
	_flush_preview()
	var command: MetaCommand = MetaCommand.new(room, "background_config", room.get_meta_value("background_config"), clean, label)
	return _execute(command, true)


func set_room_size(new_width: int, new_height: int) -> bool:
	## Меняет ширину и высоту комнаты одной командой (Undo возвращает клетки).
	## Размер вне пределов GameConfig или совпадающий с текущим — false.
	if room == null:
		return false
	if new_width < GameConfig.MIN_ROOM_SIZE.x or new_height < GameConfig.MIN_ROOM_SIZE.y:
		return false
	var max_size: int = GameConfig.MAX_ROOM_SIZE.x
	if room != null and room.view_mode == "map":
		max_size = GameConfig.MAX_MAP_SIZE
	if new_width > max_size or new_height > max_size:
		return false
	if new_width == room.width and new_height == room.height:
		return false
	_flush_preview()
	var command: ResizeCommand = ResizeCommand.new(room, new_width, new_height)
	return _execute(command, true)


# ---------------------------------------------------------------------------
# Сетка и пол в стиле Mario Maker
# ---------------------------------------------------------------------------

func set_show_grid(enabled: bool) -> void:
	if show_grid == enabled:
		return
	show_grid = enabled
	grid_changed.emit(enabled)


func is_floor_tool(tool_id: String = "") -> bool:
	var current: String = tool_id if tool_id != "" else tool
	return FLOOR_TOOLS.has(current)


func begin_floor_stroke(tool_id: String = "") -> bool:
	## Начало штриха пола: живое изменение с одной командой Undo в конце.
	if room == null or room.floor_layer == null:
		return false
	var mode: String = tool_id if tool_id != "" else tool
	if not FLOOR_TOOLS.has(mode):
		return false
	_flush_preview()
	_floor_stroke_active = true
	_floor_stroke_before = room.floor_layer.clone()
	_floor_stroke_dirty = false
	_floor_stroke_tool = mode
	match mode:
		"floor_eraser":
			_floor_stroke_label = "Ластик пола"
		"floor_carve":
			_floor_stroke_label = "Обрезка пола"
		"bridge":
			_floor_stroke_label = "Мост"
		"floor_piece":
			_floor_stroke_label = "Плита пола"
		_:
			_floor_stroke_label = "Пол"
	return true


func stroke_floor_line(from_cell: Vector2i, to_cell: Vector2i, tool_id: String = "") -> bool:
	## Непрерывная полоса клеток между двумя точками (шаг по Брезенхэму).
	if room == null or room.floor_layer == null:
		return false
	var mode: String = tool_id if tool_id != "" else tool
	if not FLOOR_TOOLS.has(mode) or mode == "floor_piece":
		return false
	if not _floor_stroke_active:
		if not begin_floor_stroke(mode):
			return false
	var changed: bool = false
	var x0: int = from_cell.x
	var y0: int = from_cell.y
	var x1: int = to_cell.x
	var y1: int = to_cell.y
	var dx: int = absi(x1 - x0)
	var dy: int = absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx - dy
	while true:
		if _apply_floor_cell(Vector2i(x0, y0), mode):
			changed = true
		if x0 == x1 and y0 == y1:
			break
		var e2: int = err * 2
		if e2 > -dy:
			err -= dy
			x0 += sx
		if e2 < dx:
			err += dx
			y0 += sy
	if changed:
		_floor_stroke_dirty = true
		data_changed.emit()
	return changed


func stroke_floor_cells(cells: Array, tool_id: String = "") -> bool:
	## Штрих по готовому списку клеток (используется тестами и заливкой).
	if room == null or room.floor_layer == null:
		return false
	if (tool_id if tool_id != "" else tool) == "floor_piece":
		return false
	if not begin_floor_stroke(tool_id):
		return false
	var changed: bool = false
	for raw_cell in cells:
		if raw_cell is Vector2i and _apply_floor_cell(raw_cell, _floor_stroke_tool):
			changed = true
	if changed:
		_floor_stroke_dirty = true
		data_changed.emit()
	end_floor_stroke()
	return changed


func _apply_floor_cell(cell: Vector2i, mode: String) -> bool:
	var floor: FloorLayer = room.floor_layer
	if floor == null:
		return false
	match mode:
		"floor_eraser":
			floor.edgeless_holes.erase(cell)
			if floor.set_solid(cell, false):
				return true
			return floor.remove_one_way_cell(cell)
		"floor_carve":
			var changed_carve: bool = floor.set_solid(cell, false)
			if floor_carve_make_edge:
				floor.edgeless_holes.erase(cell)
			else:
				floor.edgeless_holes[cell] = true
				changed_carve = true
			if floor.remove_one_way_cell(cell):
				changed_carve = true
			return changed_carve
		"bridge":
			return floor.add_one_way_cell(cell, floor_bridge_style)
		"floor_piece":
			return false
		_:
			floor.edgeless_holes.erase(cell)
			var changed: bool = floor.set_solid(cell, true)
			if floor.set_cell_floor(cell, floor_paint_id):
				changed = true
			return changed


func end_floor_stroke() -> bool:
	## Конец штриха: все изменения за жест становятся одной командой Undo.
	if not _floor_stroke_active:
		return false
	var before: FloorLayer = _floor_stroke_before
	var dirty: bool = _floor_stroke_dirty
	var label: String = _floor_stroke_label
	_floor_stroke_active = false
	_floor_stroke_before = null
	_floor_stroke_dirty = false
	if not dirty or before == null or room == null or room.floor_layer == null:
		return false
	var after: FloorLayer = room.floor_layer.clone()
	if before.to_dict() == after.to_dict():
		return false
	var command: FloorCommand = FloorCommand.new(room, before, after, label)
	return _execute(command, false)


func cancel_floor_stroke() -> void:
	## Отмена незавершённого штриха (например, при пинч-зуме) без записи в историю.
	_piece_preview_before = null
	if not _floor_stroke_active:
		return
	if _floor_stroke_before != null and room != null:
		room.floor_layer = _floor_stroke_before.clone()
	_floor_stroke_active = false
	_floor_stroke_before = null
	_floor_stroke_dirty = false
	data_changed.emit()


func _commit_floor_change(before: FloorLayer, label: String) -> bool:
	if room == null or room.floor_layer == null or before == null:
		return false
	var after: FloorLayer = room.floor_layer.clone()
	if before.to_dict() == after.to_dict():
		return false
	var command: FloorCommand = FloorCommand.new(room, before, after, label)
	return _execute(command, false)


func set_floor_theme(theme_id: String) -> bool:
	if room == null or room.floor_layer == null:
		return false
	var before: FloorLayer = room.floor_layer.clone()
	if not room.floor_layer.set_theme(theme_id):
		return false
	return _commit_floor_change(before, "Тема пола")


func set_base_floor_y(y: int) -> bool:
	if room == null or room.floor_layer == null:
		return false
	var before: FloorLayer = room.floor_layer.clone()
	if not room.floor_layer.set_base_floor_y(y):
		return false
	return _commit_floor_change(before, "Базовый пол")


func set_base_floor_enabled(enabled: bool) -> bool:
	if room == null or room.floor_layer == null:
		return false
	var before: FloorLayer = room.floor_layer.clone()
	if not room.floor_layer.set_base_floor_enabled(enabled):
		return false
	return _commit_floor_change(before, "Базовый пол")


func reset_flat_floor() -> bool:
	## Сбрасывает нарисованные клетки и ямы, оставляя ровный базовый пол.
	if room == null or room.floor_layer == null:
		return false
	var before: FloorLayer = room.floor_layer.clone()
	if not room.floor_layer.reset_flat():
		return false
	return _commit_floor_change(before, "Сброс пола")


func list_floor_looks() -> Array:
	## Все варианты пола: встроенные темы и пользовательские темы пола.
	return FloorThemes.list_all()


func set_floor_look(floor_id: String) -> bool:
	## Выбирает общий пол комнаты отдельно от темы ("" — как у темы).
	if room == null or room.floor_layer == null:
		return false
	var before: FloorLayer = room.floor_layer.clone()
	if not room.floor_layer.set_floor_id(floor_id):
		return false
	return _commit_floor_change(before, "Стиль пола")


func set_floor_paint_id(floor_id: String) -> bool:
	## Выбирает отдельный пол для рисования кистью. Тема и общий пол не меняются.
	var clean: String = floor_id.strip_edges()
	if clean == floor_paint_id:
		return false
	if clean != "" and not FloorLayer.is_known_floor_id(clean):
		return false
	floor_paint_id = clean
	return true


func active_floor_paint_title() -> String:
	return FloorThemes.look_title(floor_paint_id)


func set_floor_carve_make_edge(enabled: bool) -> bool:
	if floor_carve_make_edge == enabled:
		return false
	floor_carve_make_edge = enabled
	data_changed.emit()
	return true


func floor_carve_make_edge_enabled() -> bool:
	return floor_carve_make_edge


func set_floor_carve_radius(radius: float) -> bool:
	var clean: float = clampf(radius, 0.2, 3.0)
	if is_equal_approx(floor_carve_radius, clean):
		return false
	floor_carve_radius = clean
	data_changed.emit()
	return true


func floor_carve_radius_value() -> float:
	return floor_carve_radius


func carve_floor_polyline(points: Array) -> bool:
	## Режет пол по ломаной линии из точек (мировые пиксели).
	if room == null or room.floor_layer == null or points.size() < 2:
		return false
	var floor: FloorLayer = room.floor_layer
	var tile: float = float(floor.tile_size)
	var changed: bool = false
	for i in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var dist: float = a.distance_to(b)
		var steps: int = maxi(1, int(dist / (tile * 0.25)))
		for s in range(steps + 1):
			var t: float = float(s) / float(steps)
			var pt: Vector2 = a.lerp(b, t)
			var cell: Vector2i = floor.pixel_to_cell(pt)
			if not floor.in_grid(cell):
				continue
			if floor_carve_make_edge:
				floor.edgeless_holes.erase(cell)
			else:
				floor.edgeless_holes[cell] = true
			if floor.set_solid(cell, false):
				changed = true
			if floor.remove_one_way_cell(cell):
				changed = true
	if changed:
		if _floor_stroke_active:
			_floor_stroke_dirty = true
		else:
			data_changed.emit()
	return changed

func carve_floor_at(world_pos: Vector2) -> bool:
	## Свободная кисть: стирает пол в клетках, попадающих в радиус вокруг точки.
	if room == null or room.floor_layer == null:
		return false
	var floor: FloorLayer = room.floor_layer
	var tile: float = float(floor.tile_size)
	var radius_px: float = floor_carve_radius * tile
	var center_cell: Vector2i = floor.pixel_to_cell(world_pos)
	var r_cells: int = int(ceil(floor_carve_radius)) + 1
	var changed: bool = false
	for dy in range(-r_cells, r_cells + 1):
		for dx in range(-r_cells, r_cells + 1):
			var cell: Vector2i = center_cell + Vector2i(dx, dy)
			if not floor.in_grid(cell):
				continue
			var cell_center: Vector2 = floor.cell_origin(cell) + Vector2(tile * 0.5, tile * 0.5)
			if cell_center.distance_to(world_pos) > radius_px:
				continue
			if floor_carve_make_edge:
				floor.edgeless_holes.erase(cell)
			else:
				floor.edgeless_holes[cell] = true
			if floor.set_solid(cell, false):
				changed = true
			if floor.remove_one_way_cell(cell):
				changed = true
	if changed:
		if _floor_stroke_active:
			_floor_stroke_dirty = true
		else:
			data_changed.emit()
	return changed


# --- Плиты пола: свободное положение, размер, угол ---

func selected_piece_valid() -> bool:
	return room != null and room.floor_layer != null and selected_piece >= 0 and selected_piece < room.floor_layer.pieces.size()


func get_selected_piece() -> Dictionary:
	if not selected_piece_valid():
		return {}
	return (room.floor_layer.pieces[selected_piece] as Dictionary).duplicate(true)


func active_floor_piece_size() -> Vector2:
	if selected_piece_valid():
		var piece: Dictionary = room.floor_layer.pieces[selected_piece]
		return Vector2(float(piece.get("w", 1.0)), float(piece.get("h", 1.0)))
	return floor_piece_size


func active_floor_piece_angle() -> float:
	if selected_piece_valid():
		return float((room.floor_layer.pieces[selected_piece] as Dictionary).get("angle", 0.0))
	return floor_piece_angle


func select_floor_piece(index: int) -> bool:
	if room == null or room.floor_layer == null:
		return false
	if index < -1 or index >= room.floor_layer.pieces.size():
		return false
	if selected_piece == index:
		return false
	_piece_preview_before = null
	selected_piece = index
	if index >= 0:
		var piece: Dictionary = room.floor_layer.pieces[index]
		floor_piece_size = Vector2(float(piece.get("w", 1.0)), float(piece.get("h", 1.0)))
		floor_piece_angle = float(piece.get("angle", 0.0))
	selection_changed.emit()
	return true


func place_floor_piece(center: Vector2, select_piece: bool = true) -> int:
	## Ставит плиту в текущем штрихе (без отдельной команды — её создаст end_floor_stroke).
	## select_piece=false — для непрерывного ведения (Shift): плиту не выбираем,
	## чтобы не прыгать инспектором.
	if room == null or room.floor_layer == null:
		return -1
	var floor: FloorLayer = room.floor_layer
	# Не ставим дубликат, если рядом уже есть плита — иначе при ведении
	# на одной клетке скапливается множество перекрывающихся плит.
	var threshold: float = maxf(0.05, minf(floor_piece_size.x, floor_piece_size.y) * 0.4)
	for i in range(floor.pieces.size()):
		if floor.pieces[i] is Dictionary:
			if floor.piece_center(i).distance_to(center) < threshold:
				return -1
	var index: int = floor.add_piece(center, floor_piece_size, floor_piece_angle, floor_paint_id)
	if index < 0:
		return -1
	if select_piece:
		selected_piece = index
	if _floor_stroke_active:
		_floor_stroke_dirty = true
	if select_piece:
		data_changed.emit()
		selection_changed.emit()
	return index


func move_floor_piece(index: int, center: Vector2) -> bool:
	if room == null or room.floor_layer == null:
		return false
	if not room.floor_layer.move_piece(index, center):
		return false
	if _floor_stroke_active:
		_floor_stroke_dirty = true
	if not _floor_stroke_active:
		data_changed.emit()
	return true


func remove_floor_piece_at(point: Vector2) -> bool:
	## Убирает плиту под точкой (в координатах клеток пола) в текущем штрихе.
	if room == null or room.floor_layer == null:
		return false
	var index: int = room.floor_layer.piece_at(point)
	if index < 0:
		return false
	return _remove_floor_piece_index(index)


func _remove_floor_piece_index(index: int) -> bool:
	if room == null or room.floor_layer == null:
		return false
	if not room.floor_layer.remove_piece(index):
		return false
	if selected_piece == index:
		selected_piece = -1
	elif selected_piece > index:
		selected_piece -= 1
	if _floor_stroke_active:
		_floor_stroke_dirty = true
	if not _floor_stroke_active:
		data_changed.emit()
		selection_changed.emit()
	return true


func delete_selected_floor_piece() -> bool:
	if not selected_piece_valid():
		return false
	_commit_floor_piece_preview()
	var before: FloorLayer = room.floor_layer.clone()
	var index: int = selected_piece
	if not _remove_floor_piece_index(index):
		return false
	return _commit_floor_change(before, "Удалить плиту")


func set_floor_piece_size(size: Vector2) -> bool:
	## Размер новой плиты; если плита выбрана — меняет и её.
	var clean: Vector2 = Vector2(clampf(size.x, FloorLayer.PIECE_MIN_SIZE, FloorLayer.PIECE_MAX_SIZE), clampf(size.y, FloorLayer.PIECE_MIN_SIZE, FloorLayer.PIECE_MAX_SIZE))
	floor_piece_size = clean
	if selected_piece_valid():
		_commit_floor_piece_preview()
		var before: FloorLayer = room.floor_layer.clone()
		if room.floor_layer.set_piece_size(selected_piece, clean):
			_commit_floor_change(before, "Размер плиты")
	selection_changed.emit()
	return true


func set_floor_piece_angle(angle: float) -> bool:
	## Угол новой плиты; если плита выбрана — поворачивает и её одной командой.
	var clean_angle: float = wrapf(angle, -180.0, 180.0)
	floor_piece_angle = clean_angle
	if selected_piece_valid():
		_commit_floor_piece_preview()
		var before: FloorLayer = room.floor_layer.clone()
		if room.floor_layer.set_piece_angle(selected_piece, clean_angle):
			_commit_floor_change(before, "Поворот плиты")
	selection_changed.emit()
	return true


func rotate_floor_piece(delta: float) -> bool:
	return set_floor_piece_angle(active_floor_piece_angle() + delta)


func preview_floor_piece_angle(angle: float) -> void:
	## Живой поворот при перетаскивании слайдера (без команды до commit).
	var clean_angle: float = wrapf(angle, -180.0, 180.0)
	floor_piece_angle = clean_angle
	if not selected_piece_valid():
		return
	if _piece_preview_before == null:
		_piece_preview_before = room.floor_layer.clone()
	if room.floor_layer.set_piece_angle(selected_piece, clean_angle):
		data_changed.emit()


func commit_floor_piece_preview() -> void:
	_commit_floor_piece_preview()


func _commit_floor_piece_preview() -> void:
	if _piece_preview_before == null:
		return
	var before: FloorLayer = _piece_preview_before
	_piece_preview_before = null
	if room == null or room.floor_layer == null:
		return
	if before.to_dict() != room.floor_layer.to_dict():
		_commit_floor_change(before, "Поворот плиты")
	else:
		selection_changed.emit()


func save_floor_theme(title: String, floor_source: String, edge_source: String) -> Dictionary:
	## Сохраняет спрайт пола и кромку в тему и делает её полом для рисования.
	if room == null or room.floor_layer == null:
		return {"ok": false, "id": "", "look": {}, "error": "Нет комнаты."}
	var result: Dictionary = FloorThemes.save_theme(title, room.floor_layer.theme_id, floor_source, edge_source)
	if not bool(result.get("ok", false)):
		return result
	floor_paint_id = str(result.get("id", ""))
	status_message.emit("Тема пола сохранена: %s (выбрана для рисования)" % title.strip_edges())
	data_changed.emit()
	selection_changed.emit()
	return result


func delete_floor_theme(floor_id: String) -> Dictionary:
	## Удаляет пользовательскую тему пола; комнаты с ней возвращаются к теме.
	if room == null or room.floor_layer == null:
		return {"ok": false, "error": "Нет комнаты."}
	var result: Dictionary = FloorThemes.delete_user(floor_id)
	if not bool(result.get("ok", false)):
		return result
	if floor_paint_id == floor_id:
		floor_paint_id = ""
	var floor: FloorLayer = room.floor_layer
	var touched: bool = false
	var before: FloorLayer = floor.clone()
	if floor.floor_id == floor_id:
		floor.floor_id = ""
		touched = true
	for cell in floor.cell_floors.keys():
		if str(floor.cell_floors[cell]) == floor_id:
			floor.cell_floors.erase(cell)
			touched = true
	if touched:
		_commit_floor_change(before, "Удаление темы пола")
	status_message.emit("Тема пола удалена: %s" % floor_id)
	data_changed.emit()
	selection_changed.emit()
	return result


# ---------------------------------------------------------------------------
# Кисть, ластик, заливка
# ---------------------------------------------------------------------------

func _tile_weight_key(atlas_path: String, tile: Vector2i) -> String:
	## Ключ веса тайла для набора из нескольких атласов: "путь|col,row".
	return "%s|%d,%d" % [atlas_path, tile.x, tile.y]


func _has_tile_variant(atlas_path: String, tile: Vector2i) -> bool:
	## Есть ли уже такой тайл (атлас + индекс) в наборе для чередования.
	for variant in tile_atlas_variants:
		if not (variant is Dictionary):
			continue
		if str((variant as Dictionary).get("path", "")) == atlas_path and (variant as Dictionary).get("tile", Vector2i(-1, -1)) == tile:
			return true
	return false


func _tile_terrain_key() -> String:
	## Ключ территории клетки: имя размеченной территории или база блока 4×4 "col,row".
	if tile_atlas_terrain_marked:
		return tile_atlas_terrain_name
	return "%d,%d" % [tile_atlas_tile.x, tile_atlas_tile.y]


func _tile_entry(tile_pos: Vector2i, terrain_mode: bool = false, atlas_override: String = "") -> Dictionary:
	## Запись клетки кисти тайлов: путь атласа, индекс тайла и метка автотайла.
	var marked: bool = terrain_mode and tile_atlas_terrain_marked
	var terrain_text: String = _tile_terrain_key() if terrain_mode else ""
	return Registry.make_entry("map_ground", {
		"tile_atlas": atlas_override if atlas_override != "" else tile_atlas_path,
		"tile": [tile_pos.x, tile_pos.y],
		"flip_h": tile_atlas_flip_h,
		"flip_v": tile_atlas_flip_v,
		"rot": tile_atlas_rot,
		"transpose": tile_atlas_transpose,
		"tile_solid": tile_atlas_solid,
		"tile_nav": tile_atlas_nav,
		"tile_occluder": tile_atlas_occluder,
		"terrain": terrain_text,
		"terrain_corners": tile_atlas_terrain_corners and terrain_mode and not marked,
		"terrain_marked": marked,
		"terrain_match": tile_atlas_terrain_match if marked else 0,
		"terrain_prio": tile_atlas_terrain_prio if terrain_mode else 1,
		"layer": ground_layer,
		"tint": ground_tint,
	})


func set_tile_terrain_options(corners: bool, prio: int, marked: bool = false, terrain_name: String = "", match_mode: int = 0) -> void:
	## Настройки автотайла: внутренние углы и приоритет территории (1..9);
	## marked — разметка стрелками: имя территории и режим (0 — стороны и углы, 1 — стороны, 2 — углы).
	tile_atlas_terrain_corners = corners
	tile_atlas_terrain_prio = clampi(prio, 1, 9)
	tile_atlas_terrain_marked = marked
	tile_atlas_terrain_name = terrain_name
	tile_atlas_terrain_match = clampi(match_mode, 0, 2)


func set_tile_transform(flip_v: bool, rot: int, transpose: bool) -> void:
	## Ориентация тайла на карте: отражение по вертикали, поворот ×90° и транспонирование.
	tile_atlas_flip_v = flip_v
	tile_atlas_rot = posmod(rot, 4)
	tile_atlas_transpose = transpose


func set_tile_layers(solid: bool, nav: bool, occluder: bool) -> void:
	## Слои тайла: физ. слой (твёрдая клетка), навигация (проходимая клетка), окклюзия.
	tile_atlas_solid = solid
	tile_atlas_nav = nav
	tile_atlas_occluder = occluder


func _terrain_blocked(before: Variant) -> bool:
	## Территория с большим приоритетом не перекрашивается кистью с меньшим приоритетом.
	if not tile_atlas_terrain or not (before is Dictionary):
		return false
	if str((before as Dictionary).get("id", "")) != "map_ground":
		return false
	var props: Dictionary = (before as Dictionary).get("props", {})
	var old_terrain: String = str(props.get("terrain", ""))
	if old_terrain == "":
		return false
	if str(props.get("tile_atlas", "")) == tile_atlas_path and old_terrain == _tile_terrain_key() and bool(props.get("terrain_marked", false)) == tile_atlas_terrain_marked:
		return false
	return TileBrush._terrain_prio(props.get("terrain_prio", 1)) > tile_atlas_terrain_prio


func set_tile_atlas(atlas_path: String, tile: Vector2i, stamp_size: Vector2i, flip_h: bool, variants: Array = [], weights: Dictionary = {}, terrain: bool = false) -> void:
	## Выбирает атлас, тайл и размер штампа для кисти тайлов.
	## variants — набор тайлов для случайного чередования (как Probability в TileMap),
	## weights — вес каждого тайла набора (больше вес — чаще выпадает),
	## terrain — автотайл: тайл выбирается по соседям из блока 4×4 (как Terrains в Godot).
	tile_atlas_path = atlas_path
	tile_atlas_tile = Vector2i(maxi(tile.x, 0), maxi(tile.y, 0))
	tile_atlas_size = Vector2i(maxi(stamp_size.x, 1), maxi(stamp_size.y, 1))
	tile_atlas_flip_h = flip_h
	tile_atlas_terrain = terrain and atlas_path != "" and not (tile_atlas_size.x > 1 or tile_atlas_size.y > 1) and (not tile_atlas_terrain_marked or tile_atlas_terrain_name != "")
	tile_atlas_variants = []
	tile_atlas_weights = {}
	for raw in variants:
		# Вариант — Vector2i (тайл текущего атласа) или {path, tile} (тайл любого набора).
		var variant_path: String = ""
		var variant_tile: Vector2i = Vector2i(-1, -1)
		if raw is Vector2i:
			variant_path = atlas_path
			variant_tile = raw
		elif raw is Dictionary:
			variant_path = str((raw as Dictionary).get("path", atlas_path))
			var raw_tile: Variant = (raw as Dictionary).get("tile", null)
			if raw_tile is Vector2i:
				variant_tile = raw_tile
		if variant_path == "" or variant_tile.x < 0 or variant_tile.y < 0:
			continue
		if _has_tile_variant(variant_path, variant_tile):
			continue
		var weight_key: String = _tile_weight_key(variant_path, variant_tile)
		tile_atlas_variants.append({"path": variant_path, "tile": variant_tile})
		var raw_weight: Variant = weights.get(weight_key, weights.get(variant_tile, 1.0))
		tile_atlas_weights[weight_key] = clampf(float(raw_weight), 0.1, 100.0)


func clear_tile_atlas() -> void:
	tile_atlas_path = ""
	tile_atlas_tile = Vector2i.ZERO
	tile_atlas_size = Vector2i.ONE
	tile_atlas_flip_h = false
	tile_atlas_flip_v = false
	tile_atlas_rot = 0
	tile_atlas_transpose = false
	tile_atlas_solid = false
	tile_atlas_nav = false
	tile_atlas_occluder = false
	tile_atlas_terrain = false
	tile_atlas_terrain_corners = false
	tile_atlas_terrain_prio = 1
	tile_atlas_terrain_marked = false
	tile_atlas_terrain_name = ""
	tile_atlas_terrain_match = 0
	tile_atlas_variants = []
	tile_atlas_weights = {}


func _pick_tile_variant() -> Dictionary:
	## Случайный тайл из набора с учётом весов: {"path", "tile"}. Если набор пуст — обычный тайл.
	# Тайлы набора могут быть из разных атласов: путь хранится у каждого варианта.
	var fallback: Dictionary = {"path": tile_atlas_path, "tile": tile_atlas_tile}
	if tile_atlas_variants.is_empty():
		return fallback
	var total: float = 0.0
	for variant in tile_atlas_variants:
		var data: Dictionary = variant
		total += float(tile_atlas_weights.get(_tile_weight_key(str(data.get("path", "")), data.get("tile", Vector2i.ZERO)), 1.0))
	var picked: Dictionary = fallback
	if total <= 0.0:
		picked = tile_atlas_variants[_tile_rng.randi_range(0, tile_atlas_variants.size() - 1)]
	else:
		var roll: float = _tile_rng.randf() * total
		for variant in tile_atlas_variants:
			var data: Dictionary = variant
			roll -= float(tile_atlas_weights.get(_tile_weight_key(str(data.get("path", "")), data.get("tile", Vector2i.ZERO)), 1.0))
			picked = data
			if roll <= 0.0:
				break
	var picked_path: String = str(picked.get("path", ""))
	var picked_tile: Variant = picked.get("tile", tile_atlas_tile)
	return {
		"path": picked_path if picked_path != "" else tile_atlas_path,
		"tile": picked_tile if picked_tile is Vector2i else tile_atlas_tile,
	}


func is_tile_brush() -> bool:
	return tile_atlas_path != ""


func is_tile_stamp() -> bool:
	## Штамп больше одного тайла ставится одним тапом целиком.
	return tile_atlas_path != "" and (tile_atlas_size.x > 1 or tile_atlas_size.y > 1)


func is_tile_pattern() -> bool:
	## Есть готовый штамп-паттерн, снятый с карты (как Pattern в TileMap Godot).
	return not pattern_cells.is_empty()


func clear_tile_pattern() -> void:
	pattern_cells = []
	pattern_size = Vector2i.ZERO


func copy_tile_pattern(start_cell: Vector2i, end_cell: Vector2i) -> int:
	## Копирует кусок карты с тайлами атласа в штамп-паттерн. Возвращает число клеток.
	if room == null:
		return 0
	var layer_name: String = Registry.layer_for("map_ground")
	var min_x: int = clampi(mini(start_cell.x, end_cell.x), 0, room.width - 1)
	var max_x: int = clampi(maxi(start_cell.x, end_cell.x), 0, room.width - 1)
	var min_y: int = clampi(mini(start_cell.y, end_cell.y), 0, room.height - 1)
	var max_y: int = clampi(maxi(start_cell.y, end_cell.y), 0, room.height - 1)
	var copied: Array = []
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var entry: Variant = room.get_entry(layer_name, Vector2i(x, y))
			if not (entry is Dictionary) or str((entry as Dictionary).get("id", "")) != "map_ground":
				continue
			var props: Dictionary = (entry as Dictionary).get("props", {})
			if str(props.get("tile_atlas", "")) == "":
				continue
			copied.append({"dx": x - min_x, "dy": y - min_y, "entry": (entry as Dictionary).duplicate(true)})
	pattern_capture_mode = false
	if copied.is_empty():
		clear_tile_pattern()
		return 0
	pattern_cells = copied
	pattern_size = Vector2i(max_x - min_x + 1, max_y - min_y + 1)
	return copied.size()


func _tile_axes(rot: int, transpose: bool, flip_h: bool, flip_v: bool) -> Array:
	## Оси тайла [X, Y] в том же порядке, как рисует TileBrush: флаги → транспонирование → поворот.
	var a: Vector2 = Vector2(-1.0 if flip_h else 1.0, 0.0)
	var b: Vector2 = Vector2(0.0, -1.0 if flip_v else 1.0)
	if transpose:
		var swap: Vector2 = a
		a = b
		b = swap
	for i in range(posmod(rot, 4)):
		# Поворот по часовой: (x, y) -> (-y, x).
		a = Vector2(-a.y, a.x)
		b = Vector2(-b.y, b.x)
	return [a, b]


func _remap_tile_orientation(props: Dictionary, mode: String) -> void:
	## Меняет ориентацию тайла штампа: rotate — поворот на 90° по часовой,
	## flip_h — отражение по горизонтали. Флаги подбираются заново под новую матрицу.
	var old_axes: Array = _tile_axes(
		posmod(int(round(float(props.get("rot", 0)))), 4),
		bool(props.get("transpose", false)),
		bool(props.get("flip_h", false)),
		bool(props.get("flip_v", false))
	)
	var a: Vector2 = old_axes[0]
	var b: Vector2 = old_axes[1]
	if mode == "rotate":
		a = Vector2(-a.y, a.x)
		b = Vector2(-b.y, b.x)
	else:
		a = Vector2(-a.x, a.y)
		b = Vector2(-b.x, b.y)
	for tr in range(2):
		for fh in range(2):
			for fv in range(2):
				for rot in range(4):
					var check: Array = _tile_axes(rot, tr == 1, fh == 1, fv == 1)
					if check[0] == a and check[1] == b:
						props["rot"] = rot
						props["transpose"] = tr == 1
						props["flip_h"] = fh == 1
						props["flip_v"] = fv == 1
						return


func rotate_tile_pattern_cw() -> bool:
	## Поворот штампа-паттерна на 90° по часовой: клетки, их тайлы и ориентация тайлов.
	if pattern_cells.is_empty():
		return false
	var old_size: Vector2i = pattern_size
	var rotated: Array = []
	for item in pattern_cells:
		if not (item is Dictionary):
			continue
		var data: Dictionary = (item as Dictionary).duplicate(true)
		var dx: int = int(data.get("dx", 0))
		var dy: int = int(data.get("dy", 0))
		data["dx"] = (old_size.y - 1) - dy
		data["dy"] = dx
		var entry: Dictionary = data.get("entry", {})
		var props: Dictionary = entry.get("props", {})
		_remap_tile_orientation(props, "rotate")
		entry["props"] = props
		data["entry"] = entry
		rotated.append(data)
	pattern_cells = rotated
	pattern_size = Vector2i(old_size.y, old_size.x)
	return true


func flip_tile_pattern_h() -> bool:
	## Отражение штампа-паттерна по горизонтали: клетки и сами тайлы.
	if pattern_cells.is_empty():
		return false
	var width: int = pattern_size.x
	var flipped: Array = []
	for item in pattern_cells:
		if not (item is Dictionary):
			continue
		var data: Dictionary = (item as Dictionary).duplicate(true)
		data["dx"] = (width - 1) - int(data.get("dx", 0))
		var entry: Dictionary = data.get("entry", {})
		var props: Dictionary = entry.get("props", {})
		_remap_tile_orientation(props, "flip_h")
		entry["props"] = props
		data["entry"] = entry
		flipped.append(data)
	pattern_cells = flipped
	return true


func stamp_tile_pattern(cell: Vector2i) -> bool:
	## Ставит штамп-паттерн: его левый верхний угол в тапнутой клетке, одна команда Undo.
	if room == null or pattern_cells.is_empty() or not room.in_bounds(cell):
		return false
	_flush_preview()
	var layer_name: String = Registry.layer_for("map_ground")
	var changes: Array = []
	for item in pattern_cells:
		if not (item is Dictionary):
			continue
		var data: Dictionary = item
		var target: Vector2i = cell + Vector2i(int(data.get("dx", 0)), int(data.get("dy", 0)))
		if not room.in_bounds(target):
			continue
		var after_entry: Dictionary = (data.get("entry", {}) as Dictionary).duplicate(true)
		if after_entry.is_empty():
			continue
		var before: Variant = room.get_entry(layer_name, target)
		if before != null and _entries_equal(before, after_entry):
			continue
		changes.append(_make_change(layer_name, target, before, after_entry))
	if changes.is_empty():
		return false
	return _commit(changes, "Штамп с карты (%d)" % changes.size())


func stamp_tile_atlas(cell: Vector2i) -> bool:
	## Ставит весь блок штампа: левый верхний тайл в тапнутой клетке, одна команда Undo.
	if room == null or tile_atlas_path == "" or not is_tile_stamp() or not room.in_bounds(cell):
		return false
	_flush_preview()
	var layer_name: String = Registry.layer_for("map_ground")
	var changes: Array = []
	for dy in range(tile_atlas_size.y):
		for dx in range(tile_atlas_size.x):
			var target: Vector2i = cell + Vector2i(dx, dy)
			if not room.in_bounds(target):
				continue
			var col: int = tile_atlas_tile.x + ((tile_atlas_size.x - 1 - dx) if tile_atlas_flip_h else dx)
			var row: int = tile_atlas_tile.y + dy
			var before: Variant = room.get_entry(layer_name, target)
			var after_entry: Dictionary = _tile_entry(Vector2i(col, row))
			if before != null and _entries_equal(before, after_entry):
				continue
			changes.append(_make_change(layer_name, target, before, after_entry))
	if changes.is_empty():
		return false
	return _commit(changes, "Штамп: %s" % tile_atlas_path.get_file().get_basename())


func _ground_over(before: Variant, after: Dictionary) -> Dictionary:
	## Покрытие поверх покрытия: нижние слои клетки запоминаются в props.under, чтобы края
	## верхнего слоя плавно переходили в нижний, а ластик возвращал нижний слой.
	var result: Dictionary = after.duplicate(true)
	var props: Dictionary = (result.get("props", {}) as Dictionary).duplicate(true)
	props["under"] = ""
	if before is Dictionary and str(before.get("id", "")) == "map_ground":
		var new_layer: int = GroundBlend.layer_of(props)
		var kept: Array = []
		for old_layer_props in GroundBlend.stack_of(before.get("props", {})):
			if GroundBlend.layer_of(old_layer_props) < new_layer:
				kept.append(old_layer_props)
		props["under"] = GroundBlend.encode_under(kept)
	result["props"] = props
	return result


func paint_at(cell: Vector2i, item_id_override: String = "") -> bool:
	## Кладёт деталь в клетку (слой определяется реестром).
	## Маркеры single переносятся: старый экземпляр удаляется.
	## Повторное попадание той же деталью по клетке команду не создаёт.
	if not room.in_bounds(cell):
		return false
	var item_id: String = item_id_override if item_id_override != "" else active_item_id
	if not Registry.has_item(item_id):
		return false
	_flush_preview()
	var layer_name: String = Registry.layer_for(item_id)
	var before_here: Variant = room.get_entry(layer_name, cell)
	var after_entry: Dictionary = _make_entry_with_preset(item_id)
	if after_entry.is_empty():
		return false
	if item_id == "map_ground":
		if tile_atlas_path != "":
			if is_tile_stamp():
				return false
			if _terrain_blocked(before_here):
				return false
			var picked: Dictionary = _pick_tile_variant()
			after_entry = _tile_entry(picked.get("tile", tile_atlas_tile), tile_atlas_terrain, str(picked.get("path", tile_atlas_path)))
		else:
			after_entry = _ground_over(before_here, after_entry)
	if before_here != null and str(before_here.id) == item_id:
		# Покрытие можно перекрашивать другой текстурой; остальные детали — нет.
		if item_id != "map_ground" or _entries_equal(before_here, after_entry):
			return false
	var changes: Array = []
	if Registry.is_single(item_id):
		for row in room.get_ordered_entries(layer_name):
			if str(row.entry.id) == item_id and row.cell != cell:
				changes.append(_make_change(layer_name, row.cell, row.entry, null))
	if before_here == null or not _entries_equal(before_here, after_entry):
		changes.append(_make_change(layer_name, cell, before_here, after_entry))
	return _commit(changes, "Кисть: %s" % Registry.title_of(item_id))


func erase_at(cell: Vector2i) -> bool:
	## Удаляет верхнюю видимую деталь клетки (objects → terrain → back).
	if not room.in_bounds(cell):
		return false
	_flush_preview()
	var top: Dictionary = room.get_top_entry(cell)
	if top.is_empty():
		return false
	var layer_name: String = str(top.layer)
	var entry: Dictionary = top.entry
	var after_erase: Variant = null
	if str(entry.id) == "map_ground":
		# Верхний слой покрытия снимается, под ним остаётся нижний.
		var stack: Array = GroundBlend.stack_of(entry.get("props", {}))
		if stack.size() > 1:
			var rest: Array = stack.slice(0, stack.size() - 1)
			var new_top: Dictionary = (rest[rest.size() - 1] as Dictionary).duplicate(true)
			new_top["under"] = GroundBlend.encode_under(rest.slice(0, rest.size() - 1))
			after_erase = {"id": "map_ground", "props": new_top}
	var changes: Array = [_make_change(layer_name, cell, entry, after_erase)]
	return _commit(changes, "Ластик: %s" % Registry.title_of(str(entry.id)))


func fill_rect(start_cell: Vector2i, end_cell: Vector2i, item_id_override: String = "") -> bool:
	## Прямоугольная заливка платформами/односторонними платформами.
	## Границы прямоугольника обрезаются по комнате; пустая заливка — false.
	var item_id: String = item_id_override if item_id_override != "" else active_item_id
	if not Registry.has_item(item_id):
		return false
	if not Registry.is_fillable(item_id):
		status_message.emit("Заливка доступна только для платформ и односторонних платформ.")
		return false
	_flush_preview()
	var layer_name: String = Registry.layer_for(item_id)
	var after_entry: Dictionary = _make_entry_with_preset(item_id)
	var min_x: int = clampi(mini(start_cell.x, end_cell.x), 0, room.width - 1)
	var max_x: int = clampi(maxi(start_cell.x, end_cell.x), 0, room.width - 1)
	var min_y: int = clampi(mini(start_cell.y, end_cell.y), 0, room.height - 1)
	var max_y: int = clampi(maxi(start_cell.y, end_cell.y), 0, room.height - 1)
	var changes: Array = []
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var cell: Vector2i = Vector2i(x, y)
			var before: Variant = room.get_entry(layer_name, cell)
			var cell_after: Dictionary = _ground_over(before, after_entry) if item_id == "map_ground" else after_entry
			if before != null and _entries_equal(before, cell_after):
				continue
			changes.append(_make_change(layer_name, cell, before, cell_after))
	if changes.is_empty():
		return false
	return _commit(changes, "Заливка: %s (%d)" % [Registry.title_of(item_id), changes.size()])


# ---------------------------------------------------------------------------
# Пипетка и выделение
# ---------------------------------------------------------------------------

func pick_at(cell: Vector2i) -> String:
	## Берёт верхнюю деталь клетки, делает её активной и возвращает кисть.
	if not room.in_bounds(cell):
		return ""
	_flush_preview()
	var top: Dictionary = room.get_top_entry(cell)
	if top.is_empty():
		status_message.emit("В клетке нет детали для пипетки.")
		return ""
	var picked_id: String = str(top.entry.id)
	if picked_id != active_item_id:
		active_item_id = picked_id
		active_item_changed.emit(active_item_id)
	if tool != "brush":
		tool = "brush"
		tool_changed.emit(tool)
	status_message.emit("Пипетка: %s" % Registry.title_of(picked_id))
	return picked_id


func select_at(cell: Vector2i) -> bool:
	## Выбирает верхнюю деталь. Повторное нажатие по той же клетке перебирает
	## слои под ней (objects → terrain → back), чтобы добраться до платформы.
	if not room.in_bounds(cell):
		clear_selection()
		return false
	_flush_preview()
	var present: Array = []
	for layer_name in RoomData.LAYER_TOP_ORDER:
		if room.has_entry(layer_name, cell):
			present.append(layer_name)
	if present.is_empty():
		clear_selection()
		return false
	var next_layer: String = str(present[0])
	if selected_cell != null and selected_cell == cell and present.has(selected_layer):
		var index: int = present.find(selected_layer)
		next_layer = str(present[(index + 1) % present.size()])
	selected_cell = cell
	selected_layer = next_layer
	var selected_entry: Variant = get_selected_entry()
	if selected_entry != null and str(selected_entry.id) == "walker":
		_sync_active_enemy_preset(str(selected_entry.props.get("preset_id", EnemyPresets.BUILTIN_ID)))
	selection_changed.emit()
	return true


func set_accent_fx(cell: Vector2i, fx_id: String) -> bool:
	## Акцентный эффект-эмиттер в клетке (метаданные комнаты, не клетка слоя).
	## Жёсткий лимит на комнату; неизвестный fx_id игнорируется с сообщением.
	if room == null or not room.in_bounds(cell):
		return false
	var before: String = str(room.fx_markers.get(cell, ""))
	if fx_id == "":
		if before == "":
			return false
	else:
		if not FxRegistry.is_valid_accent(fx_id):
			status_message.emit("Неизвестный акцентный эффект: %s." % fx_id)
			return false
		if before == fx_id:
			return false
		if before == "" and room.fx_markers.size() >= FxRegistry.MAX_ACCENTS_PER_ROOM:
			status_message.emit("Лимит акцентных эффектов: %d на комнату." % FxRegistry.MAX_ACCENTS_PER_ROOM)
			return false
	_flush_preview()
	var command: FxAccentCommand = FxAccentCommand.new(room, cell, before, fx_id)
	return _execute(command, false)


func clear_selection() -> void:
	if selected_cell == null and selected_layer == "":
		return
	_flush_preview()
	selected_cell = null
	selected_layer = ""
	selection_changed.emit()


func get_selected_entry() -> Variant:
	## Ссылка на запись выбранной детали или null.
	if selected_cell == null or selected_layer == "":
		return null
	return room.get_entry(selected_layer, selected_cell)


func get_selected_item_id() -> String:
	var entry: Variant = get_selected_entry()
	if entry == null:
		return ""
	return str(entry.id)


func move_selected(to_cell: Vector2i) -> bool:
	## Переносит выбранную деталь в другую клетку того же слоя.
	## Деталь в целевой клетке заменяется; Undo возвращает обе клетки.
	if selected_cell == null or not room.in_bounds(to_cell):
		return false
	var from_cell: Vector2i = selected_cell
	if from_cell == to_cell:
		return false
	_flush_preview()
	var layer_name: String = selected_layer
	var entry: Variant = room.get_entry(layer_name, from_cell)
	if entry == null:
		_ensure_selection_valid()
		selection_changed.emit()
		return false
	var target_before: Variant = room.get_entry(layer_name, to_cell)
	var changes: Array = [
		_make_change(layer_name, from_cell, entry, null),
		_make_change(layer_name, to_cell, target_before, entry),
	]
	selected_cell = to_cell
	var ok: bool = _commit(changes, "Перемещение: %s" % Registry.title_of(str(entry.id)))
	if not ok:
		selected_cell = from_cell
	return ok


func delete_selected() -> bool:
	if selected_cell == null:
		return false
	_flush_preview()
	var cell: Vector2i = selected_cell
	var layer_name: String = selected_layer
	var entry: Variant = room.get_entry(layer_name, cell)
	if entry == null:
		_ensure_selection_valid()
		selection_changed.emit()
		return false
	var changes: Array = [_make_change(layer_name, cell, entry, null)]
	selected_cell = null
	selected_layer = ""
	return _commit(changes, "Удалить: %s" % Registry.title_of(str(entry.id)))


# ---------------------------------------------------------------------------
# Свойства выбранной детали
# ---------------------------------------------------------------------------

func change_prop(key: String, value: Variant) -> bool:
	## Дискретное изменение props (кнопки ±, список, переключатель).
	## Сразу создаёт команду; инспектор не перестраивается (selection_changed не шлём).
	_flush_preview()
	var entry: Variant = get_selected_entry()
	if entry == null:
		return false
	if Registry.prop_schema(str(entry.id), key).is_empty():
		return false
	var raw: Dictionary = entry.props.duplicate(true)
	raw[key] = value
	var clean: Dictionary = Registry.sanitize_props(str(entry.id), raw).get("props", {})
	if clean == entry.props:
		return false
	var after_entry: Dictionary = {"id": str(entry.id), "props": clean}
	var change: Dictionary = _make_change(selected_layer, selected_cell, entry, after_entry)
	return _commit([change], "Свойство: %s" % key, false)


func begin_prop_preview(key: String) -> void:
	## Начало перетаскивания слайдера: запоминаем состояние до перетаскивания.
	if _preview_before != null:
		_flush_preview()
	var entry: Variant = get_selected_entry()
	if entry == null:
		return
	if Registry.prop_schema(str(entry.id), key).is_empty():
		return
	_preview_before = {
		"layer": selected_layer,
		"cell": selected_cell,
		"entry": _copy_entry(entry),
		"key": key,
	}


func preview_prop(key: String, value: Variant) -> void:
	## Живое применение значения без записи в историю.
	## Вызывается на каждый сдвиг слайдера; canvas перерисовывается.
	if _preview_before == null:
		begin_prop_preview(key)
	if _preview_before == null or str(_preview_before.key) != key:
		return
	var layer_name: String = str(_preview_before.layer)
	var cell: Vector2i = _preview_before.cell
	var entry: Variant = room.get_entry(layer_name, cell)
	if entry == null:
		_preview_before = null
		return
	var raw: Dictionary = entry.props.duplicate(true)
	raw[key] = value
	var clean: Dictionary = Registry.sanitize_props(str(entry.id), raw).get("props", {})
	if clean == entry.props:
		return
	entry["props"] = clean
	data_changed.emit()


func commit_prop_preview() -> bool:
	## Конец перетаскивания: одна команда на всё перетаскивание.
	if _preview_before == null:
		return false
	var layer_name: String = str(_preview_before.layer)
	var cell: Vector2i = _preview_before.cell
	var key: String = str(_preview_before.key)
	var before_entry: Dictionary = _preview_before.entry
	_preview_before = null
	var current: Variant = room.get_entry(layer_name, cell)
	if current == null or _entries_equal(before_entry, current):
		return false
	var change: Dictionary = _make_change(layer_name, cell, before_entry, current)
	var command: BatchCommand = BatchCommand.new(room, [change], "Свойство: %s" % key)
	command.execute()
	_undo_stack.append(command)
	_trim_history()
	_redo_stack.clear()
	history_changed.emit()
	data_changed.emit()
	return true


func cancel_prop_preview() -> void:
	## Откат живого предпросмотра (например, при отмене жеста).
	if _preview_before == null:
		return
	var layer_name: String = str(_preview_before.layer)
	var cell: Vector2i = _preview_before.cell
	var before_entry: Dictionary = _preview_before.entry
	_preview_before = null
	var current: Variant = room.get_entry(layer_name, cell)
	if current != null and str(current.id) == str(before_entry.id):
		room.set_entry(layer_name, cell, before_entry)
		data_changed.emit()


# ---------------------------------------------------------------------------
# Внутреннее
# ---------------------------------------------------------------------------

func _flush_preview() -> void:
	if _preview_before != null:
		commit_prop_preview()


func _execute(command: EditorCommand, notify_selection: bool = true) -> bool:
	command.execute()
	_undo_stack.append(command)
	_trim_history()
	_redo_stack.clear()
	_ensure_selection_valid()
	data_changed.emit()
	history_changed.emit()
	room_type_changed.emit(room.room_type)
	if notify_selection:
		selection_changed.emit()
	return true


func _commit(changes: Array, label: String, notify_selection: bool = true) -> bool:
	var effective: Array = []
	for change in changes:
		if not _entries_equal(change.get("before", null), change.get("after", null)):
			effective.append(change)
	if effective.is_empty():
		return false
	var command: BatchCommand = BatchCommand.new(room, effective, label)
	return _execute(command, notify_selection)


func _trim_history() -> void:
	while _undo_stack.size() > HISTORY_LIMIT:
		_undo_stack.pop_front()


func _ensure_selection_valid() -> void:
	if room == null or room.floor_layer == null or selected_piece < 0 or selected_piece >= room.floor_layer.pieces.size():
		selected_piece = -1
	if selected_cell == null:
		return
	if not room.in_bounds(selected_cell) or selected_layer == "":
		selected_cell = null
		selected_layer = ""
		return
	if room.get_entry(selected_layer, selected_cell) == null:
		selected_cell = null
		selected_layer = ""


func _make_change(layer_name: String, cell: Vector2i, before: Variant, after: Variant) -> Dictionary:
	return {
		"layer": layer_name,
		"cell": cell,
		"before": _copy_entry(before),
		"after": _copy_entry(after),
	}


func _copy_entry(entry: Variant) -> Variant:
	if entry == null or not (entry is Dictionary):
		return null
	return {"id": str(entry.get("id", "")), "props": entry.get("props", {}).duplicate(true)}


func _entries_equal(a: Variant, b: Variant) -> bool:
	if a == null and b == null:
		return true
	if a == null or b == null:
		return false
	if not (a is Dictionary) or not (b is Dictionary):
		return false
	return str(a.get("id", "")) == str(b.get("id", "")) and a.get("props", {}) == b.get("props", {})
