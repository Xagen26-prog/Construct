class_name RunScreen
extends Control
## Игровой экран: одиночный тест комнаты или собранный генератором забег.
## Рисует фон и платформы в _draw(), держит RoomRuntime, игрока, пул частиц,
## HUD, экранные кнопки, паузу и финальное окно. Возврат в редактор — сигнал closed.
##
## ctx-протокол для сущностей: is_below_room, on_player_fell, on_player_hit,
## on_player_died, on_pickup, try_transition, on_checkpoint, try_buy,
## on_exit_reached, on_enemy_killed, on_breakable_broken, fx_burst, notify.

signal closed

const HUD_HEIGHT: float = 58.0
const TOUCH_BOTTOM_RESERVE: float = 116.0
const TRANSITION_COOLDOWN: float = 0.35
const FALL_DAMAGE: int = 1
const TOAST_TIME: float = 1.7
## Скорость плавного слежения камеры за игроком (доля на секунду).
const VIEW_FOLLOW_SPEED: float = 9.0

var _plan: Dictionary = {}
var _rooms: Array = []
var _single_mode: bool = true
var _options: Dictionary = {}
var _room_index: int = 0
var _room: RoomData = null
var _origin: Vector2 = Vector2.ZERO
var _view_area: Rect2 = Rect2()
var _view_ready: bool = false
var _single_source: RoomData = null

var _runtime: RoomRuntime
var _actors: Node2D
var _fx: FxPool
var _player: Player
var _touch_controls: TouchControls

var _hud: PanelContainer
var _hp_label: Label
var _coins_label: Label
var _relics_label: Label
var _room_label: Label
var _pause_button: Button
var _restart_button: Button
var _toast_label: Label

var _overlay: Control
var _overlay_title: Label
var _overlay_stats: Label
var _overlay_continue_button: Button
var _overlay_retry_button: Button
var _overlay_new_seed_button: Button
var _overlay_editor_button: Button
var _overlay_touch_button: Button
var _overlay_mode: String = ""

var _stats: Dictionary = {"coins": 0, "relics": 0, "kills": 0, "time": 0.0}
var _respawn_pos: Vector2 = Vector2.ZERO
var _transition_lock: float = 0.0
var _finished: bool = false
var _paused_game: bool = false
var _toast_left: float = 0.0
var _touch_enabled: bool = false
var _touch_available: bool = false
var _configured: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_runtime = RoomRuntime.new()
	_runtime.name = "Runtime"
	_runtime.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_runtime)

	_actors = Node2D.new()
	_actors.name = "Actors"
	_actors.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_actors)
	_player = Player.new()
	_player.name = "Player"
	_actors.add_child(_player)
	_player.bind_context(self)
	_player.hp_changed.connect(_on_hp_changed)

	_fx = FxPool.new()
	_fx.name = "Fx"
	_fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_fx)

	_build_hud()

	_toast_label = UiKit.label("", 17, GamePalette.TEXT)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_constant_override("outline_size", 6)
	_toast_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.92))
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.offset_left = -280.0
	_toast_label.offset_right = 280.0
	_toast_label.offset_top = 64.0
	_toast_label.offset_bottom = 98.0
	_toast_label.visible = false
	_toast_label.z_index = 40
	add_child(_toast_label)

	_touch_controls = TouchControls.new()
	_touch_controls.name = "TouchControls"
	_touch_controls.process_mode = Node.PROCESS_MODE_PAUSABLE
	_touch_controls.z_index = 30
	add_child(_touch_controls)
	_touch_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_overlay()

	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)


func setup(payload: Dictionary) -> void:
	if _configured:
		return
	_configured = true
	_touch_available = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	_touch_enabled = _touch_available

	var plan_raw: Variant = payload.get("plan", null)
	var has_plan: bool = false
	if plan_raw is Dictionary:
		var plan_dict: Dictionary = plan_raw
		if not plan_dict.is_empty() and bool(plan_dict.get("ok", false)) and plan_dict.get("rooms", []) is Array:
			has_plan = true
	if has_plan:
		var plan: Dictionary = plan_raw
		_plan = plan
		_single_mode = false
		_rooms = []
		for room_raw in plan.get("rooms", []):
			if room_raw is RoomData:
				_rooms.append((room_raw as RoomData).clone())
		if _rooms.is_empty():
			_single_mode = true
		var raw_options: Variant = plan.get("options", {})
		_options = raw_options.duplicate(true) if raw_options is Dictionary else {}
		_options = RunGenerator.normalize_options(_options)
	if _single_mode:
		_plan = {}
		_rooms = []
		_single_source = null
		var room_raw: Variant = payload.get("room", null)
		if room_raw is RoomData:
			_single_source = (room_raw as RoomData).clone()
		else:
			_single_source = RoomData.new()
		_rooms = [_single_source.clone()]
		_options = {
			"seed": "",
			"biome": _single_source.biome,
			"difficulty": "normal",
			"length": 1,
			"double_jump": true,
			"dash": true,
		}
	_reset_and_start()


# ---------------------------------------------------------------------------
# Построение HUD и оверлеев
# ---------------------------------------------------------------------------

func _hud_label(text: String, size: int, color: Color) -> Label:
	var node: Label = UiKit.label(text, size, color)
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return node


func _build_hud() -> void:
	_hud = PanelContainer.new()
	_hud.name = "HUD"
	_hud.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.05, 0.08, 0.14, 0.94), 0, GamePalette.STROKE, 0, 12, 4))
	_hud.custom_minimum_size = Vector2(0.0, HUD_HEIGHT)
	add_child(_hud)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hud.offset_left = 0.0
	_hud.offset_right = 0.0
	_hud.offset_top = 0.0
	_hud.offset_bottom = HUD_HEIGHT

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_hud.add_child(row)

	var stats_scroll: ScrollContainer = ScrollContainer.new()
	stats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	stats_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stats_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_scroll.custom_minimum_size = Vector2(0.0, 46.0)
	row.add_child(stats_scroll)
	var stats_row: HBoxContainer = HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 18)
	stats_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_scroll.add_child(stats_row)

	_hp_label = _hud_label("HP 5/5", 17, GamePalette.TEXT)
	stats_row.add_child(_hp_label)
	_coins_label = _hud_label("Монеты: 0", 15, GamePalette.GOLD)
	stats_row.add_child(_coins_label)
	_relics_label = _hud_label("Реликвии: 0", 15, GamePalette.RELIC)
	stats_row.add_child(_relics_label)
	_room_label = _hud_label("Комната: 1/1", 15, GamePalette.TEXT_MUTED)
	stats_row.add_child(_room_label)

	_pause_button = UiKit.button("Пауза", false, 44, 82)
	_pause_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pause_button.pressed.connect(_pause)
	row.add_child(_pause_button)
	_restart_button = UiKit.button("Заново", false, 44, 92)
	_restart_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_restart_button.pressed.connect(_restart_same_seed)
	row.add_child(_restart_button)


func _build_overlay() -> void:
	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	_overlay.z_index = 50
	_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_overlay)

	var scrim: ColorRect = ColorRect.new()
	scrim.color = GamePalette.SCRIM
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(scrim)

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL, 16, GamePalette.STROKE, 1, 18, 16))
	var viewport_size: Vector2 = get_viewport_rect().size
	panel.custom_minimum_size = Vector2(clampf(viewport_size.x - 28.0, 300.0, 500.0), 0.0)
	center.add_child(panel)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	_overlay_title = UiKit.label("", 24, GamePalette.TEXT, true)
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_overlay_title)
	_overlay_stats = UiKit.label("", 15, GamePalette.TEXT_MUTED, true)
	_overlay_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_overlay_stats)
	root.add_child(UiKit.separator())

	_overlay_continue_button = UiKit.button("Продолжить", true, 54)
	_overlay_continue_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay_continue_button.pressed.connect(_resume)
	root.add_child(_overlay_continue_button)

	_overlay_retry_button = UiKit.button("Заново", false, 50)
	_overlay_retry_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay_retry_button.pressed.connect(_restart_same_seed)
	root.add_child(_overlay_retry_button)

	_overlay_new_seed_button = UiKit.button("Новый seed", false, 50, 0, false, true)
	_overlay_new_seed_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay_new_seed_button.pressed.connect(_restart_new_seed)
	root.add_child(_overlay_new_seed_button)

	_overlay_touch_button = UiKit.button("Экранные кнопки: выкл", false, 48)
	_overlay_touch_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay_touch_button.toggle_mode = true
	_overlay_touch_button.toggled.connect(_on_overlay_touch_toggled)
	root.add_child(_overlay_touch_button)

	_overlay_editor_button = UiKit.button("Стоп · в редактор", false, 50, 0, true)
	_overlay_editor_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay_editor_button.pressed.connect(_close_to_editor)
	root.add_child(_overlay_editor_button)


# ---------------------------------------------------------------------------
# Запуск, комнаты, рестарт
# ---------------------------------------------------------------------------

func _reset_and_start() -> void:
	if get_tree() != null:
		get_tree().paused = false
	_finished = false
	_paused_game = false
	_overlay.visible = false
	_overlay_mode = ""
	_stats = {"coins": 0, "relics": 0, "kills": 0, "time": 0.0}
	_toast_left = 0.0
	if _toast_label != null:
		_toast_label.visible = false
	_player.configure(_options)
	_player.set_input_enabled(true)
	_touch_controls.dash_available = _player.dash_enabled
	if _touch_controls.visible:
		_touch_controls.set_active(true)
	_load_room(0, "spawn", true)
	_refresh_touch_visibility()


func _load_room(index: int, entry_side: String, revive_player: bool) -> void:
	_room_index = clampi(index, 0, maxi(_rooms.size() - 1, 0))
	_room = _rooms[_room_index] if not _rooms.is_empty() else null
	_fx.clear()
	if _room == null:
		_runtime.clear()
		return
	_runtime.build(_room, self, not _single_mode)
	var entry_cell: Vector2i = _entry_cell(_room, entry_side)
	var spawn_pos: Vector2 = GameConfig.cell_to_center(entry_cell)
	_respawn_pos = spawn_pos
	_transition_lock = TRANSITION_COOLDOWN
	if revive_player:
		_player.revive(spawn_pos)
	else:
		_player.reset_for_room(spawn_pos, 0.45)
	_layout_room()
	_refresh_hud()


func _entry_cell(room: RoomData, entry_side: String) -> Vector2i:
	if entry_side == "left" or entry_side == "right":
		var side_raw: Variant = room.get_connector_cell(entry_side)
		if side_raw != null:
			var door_cell: Vector2i = side_raw
			var offset: Vector2i = Vector2i(2, 0) if entry_side == "left" else Vector2i(-2, 0)
			return _clamp_cell(room, door_cell + offset)
	var spawn_raw: Variant = room.get_spawn_cell()
	if spawn_raw != null:
		return spawn_raw
	return room.find_fallback_spawn_cell()


func _clamp_cell(room: RoomData, cell: Vector2i) -> Vector2i:
	return Vector2i(clampi(cell.x, 0, maxi(room.width - 1, 0)), clampi(cell.y, 0, maxi(room.height - 1, 0)))


func _restart_same_seed() -> void:
	if _player == null:
		return
	if _single_mode and _single_source != null:
		_rooms = [_single_source.clone()]
	_reset_and_start()


func _restart_new_seed() -> void:
	if _single_mode:
		return
	var options: Dictionary = _options.duplicate(true)
	options["seed"] = RunGenerator.make_seed_text()
	var plan: Dictionary = RunGenerator.generate(options, _load_templates())
	if not bool(plan.get("ok", false)):
		var errors: Array = plan.get("errors", [])
		var shown: Array = []
		for index in range(mini(errors.size(), 5)):
			shown.append(str(errors[index]))
		_overlay_stats.text = "Не удалось собрать новый забег:\n%s" % "\n".join(shown)
		return
	_plan = plan
	_rooms = []
	for room_raw in plan.get("rooms", []):
		if room_raw is RoomData:
			_rooms.append((room_raw as RoomData).clone())
	if _rooms.is_empty():
		return
	var plan_options: Variant = plan.get("options", {})
	_options = RunGenerator.normalize_options(plan_options.duplicate(true) if plan_options is Dictionary else options)
	_reset_and_start()


func _load_templates() -> Dictionary:
	var templates: Dictionary = {}
	for room_type in GameConfig.ROOM_TYPES:
		templates[str(room_type)] = []
	for room_type in GameConfig.ROOM_TYPES:
		var result: Dictionary = SaveSystem.load_room("res://data/rooms/%s.json" % str(room_type))
		var room: Variant = result.get("room", null)
		if bool(result.get("ok", false)) and room is RoomData:
			templates[str(room_type)].append(room)
	return templates


func _close_to_editor() -> void:
	if get_tree() != null:
		get_tree().paused = false
	_paused_game = false
	if _touch_controls != null:
		_touch_controls.set_active(false)
	closed.emit()


func _exit_tree() -> void:
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = false
	if _touch_controls != null and is_instance_valid(_touch_controls):
		_touch_controls.set_active(false)


# ---------------------------------------------------------------------------
# Пауза и финал
# ---------------------------------------------------------------------------

func _pause() -> void:
	if _finished or _paused_game:
		return
	_paused_game = true
	if get_tree() != null:
		get_tree().paused = true
	_overlay_mode = "paused"
	_overlay_title.text = "Пауза"
	_overlay_stats.text = "%s\n%s" % [_room_progress_text(), _pause_stats_text()]
	_overlay_continue_button.visible = true
	_overlay_retry_button.text = "Заново"
	_overlay_new_seed_button.visible = not _single_mode
	_overlay_touch_button.set_pressed_no_signal(_touch_enabled)
	_overlay_touch_button.text = "Экранные кнопки: %s" % ("вкл" if _touch_enabled else "выкл")
	_overlay.visible = true
	if _touch_controls != null:
		_touch_controls.set_active(false)


func _resume() -> void:
	if not _paused_game:
		return
	_paused_game = false
	if get_tree() != null:
		get_tree().paused = false
	_overlay.visible = false
	_overlay_mode = ""
	_refresh_touch_visibility()


func _finish(won: bool, title: String) -> void:
	if _finished:
		return
	_finished = true
	_paused_game = false
	_player.set_input_enabled(false)
	if _touch_controls != null:
		_touch_controls.set_active(false)
	if get_tree() != null:
		get_tree().paused = true
	_overlay_mode = "finish"
	_overlay_title.text = title
	_overlay_stats.text = _finish_stats_text(won)
	_overlay_continue_button.visible = false
	_overlay_retry_button.text = "Заново"
	_overlay_new_seed_button.visible = not _single_mode
	_overlay_touch_button.set_pressed_no_signal(_touch_enabled)
	_overlay_touch_button.text = "Экранные кнопки: %s" % ("вкл" if _touch_enabled else "выкл")
	_overlay.visible = true


func _on_overlay_touch_toggled(pressed: bool) -> void:
	_touch_enabled = pressed
	_overlay_touch_button.text = "Экранные кнопки: %s" % ("вкл" if _touch_enabled else "выкл")
	_refresh_touch_visibility()
	if _overlay_mode == "paused":
		# Экранные кнопки находятся под оверлеем и появятся после «Продолжить».
		_touch_controls.set_active(false)


func _refresh_touch_visibility() -> void:
	if _touch_controls == null:
		return
	var show_buttons: bool = _touch_enabled and not _paused_game and not _finished
	_touch_controls.dash_available = _player != null and _player.dash_enabled
	_touch_controls.set_active(show_buttons)
	_layout_room()


func _toggle_pause() -> void:
	if _finished:
		return
	if _paused_game:
		_resume()
	else:
		_pause()


func _unhandled_input(event: InputEvent) -> void:
	if not _configured:
		return
	if event.is_action_pressed("pause"):
		if not event.is_echo():
			_toggle_pause()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart"):
		if not event.is_echo() and not _paused_game:
			_restart_same_seed()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Контекст для сущностей комнаты
# ---------------------------------------------------------------------------

func is_below_room(local_y: float) -> bool:
	if _room == null:
		return local_y > 900.0
	return local_y > float(_room.height * GameConfig.CELL_SIZE) + 120.0


func on_player_fell() -> void:
	if _finished or _paused_game or _player == null:
		return
	var applied: bool = _player.take_damage(FALL_DAMAGE, _player.position)
	if applied and not _finished and not _player.is_dead:
		fx_burst(_player.position, GamePalette.DANGER, 8)
		_player.reset_for_room(_respawn_pos, 0.8)
		notify("Падение!")


func on_player_hit(amount: int, source_pos: Vector2) -> void:
	if _finished or _paused_game or _player == null:
		return
	if _player.take_damage(amount, source_pos):
		fx_burst(_player.position, GamePalette.DANGER, 9)


func on_player_hazard(kind: String, source_pos: Vector2) -> void:
	## Лава обжигает, кислота разъедает: урон без отбрасывания, раз в i-frames.
	if _finished or _paused_game or _player == null:
		return
	if _player.take_damage(1, Vector2.ZERO, false):
		var color: Color = Color("#84cc16") if kind == "acid" else Color("#fb923c")
		fx_burst(source_pos, color, 7)


func get_player_environment(center: Vector2) -> Dictionary:
	## Эффекты материалов в точках, которые пересекает игрок (26×42 px).
	var env: Dictionary = {"water": false, "lava": false, "acid": false, "mud": false, "ice": false}
	if _room == null:
		return env
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var half: Vector2 = Vector2(13.0, 21.0)
	var left: int = int(floor((center.x - half.x) / cell_size))
	var right: int = int(floor((center.x + half.x - 0.001) / cell_size))
	var top: int = int(floor((center.y - half.y) / cell_size))
	var bottom: int = int(floor((center.y + half.y - 0.001) / cell_size))
	for y in range(top, bottom + 1):
		for x in range(left, right + 1):
			var entry: Variant = _room.get_entry(GameConfig.LAYER_TERRAIN, Vector2i(x, y))
			if entry == null:
				continue
			match Registry.effect_of(str(entry.id)):
				"water":
					env["water"] = true
				"lava":
					env["lava"] = true
				"acid":
					env["acid"] = true
	# Клетка под ногами: грязь и лёд действуют, пока игрок стоит на них.
	var feet_y: int = int(floor((center.y + half.y + 4.0) / cell_size))
	for x in range(left, right + 1):
		var entry: Variant = _room.get_entry(GameConfig.LAYER_TERRAIN, Vector2i(x, feet_y))
		if entry == null:
			continue
		var effect: String = Registry.effect_of(str(entry.id))
		if effect == "mud":
			env["mud"] = true
		elif effect == "ice":
			env["ice"] = true
	return env


func on_player_died() -> void:
	_finish(false, "Поражение")


func _on_hp_changed(_hp: int, _max_hp: int) -> void:
	_refresh_hud()


func on_pickup(pickup: Node, local_pos: Vector2) -> void:
	if _finished or _paused_game or pickup == null:
		return
	var kind: String = str(pickup.get("kind"))
	match kind:
		"coin":
			var value: int = maxi(int(pickup.get("value")), 1)
			_stats["coins"] = int(_stats["coins"]) + value
			fx_burst(local_pos, GamePalette.GOLD, 7)
		"relic":
			_stats["relics"] = int(_stats["relics"]) + 1
			fx_burst(local_pos, GamePalette.RELIC, 10)
			notify("Реликвия получена!")
		"heart":
			var heal_amount: int = maxi(int(pickup.get("amount")), 1)
			if _player.heal(heal_amount):
				fx_burst(local_pos, GamePalette.DANGER, 8)
			else:
				notify("HP уже полон")
	_refresh_hud()


func try_buy(price: int, loot_type: String, local_pos: Vector2) -> bool:
	if _finished or _paused_game:
		return false
	var cost: int = maxi(price, 0)
	if int(_stats["coins"]) < cost:
		notify("Нужно монет: %d" % cost)
		return false
	if loot_type == "heal" and _player.hp >= _player.max_hp:
		notify("HP уже полон")
		return false
	_stats["coins"] = int(_stats["coins"]) - cost
	if loot_type == "relic":
		_stats["relics"] = int(_stats["relics"]) + 1
		fx_burst(local_pos + Vector2(0.0, -10.0), GamePalette.RELIC, 12)
		notify("Куплена реликвия!")
	else:
		_player.heal(2)
		fx_burst(local_pos + Vector2(0.0, -10.0), GamePalette.DANGER, 10)
		notify("Куплено лечение!")
	_refresh_hud()
	return true


func on_checkpoint(local_pos: Vector2) -> void:
	if _finished:
		return
	_respawn_pos = local_pos
	_player.heal(1)
	notify("Костёр зажжён")
	_refresh_hud()


func try_transition(side: String) -> void:
	if _finished or _paused_game or _single_mode or _room == null:
		return
	if _transition_lock > 0.0:
		return
	if side != "left" and side != "right":
		return
	var target_index: int = _room_index + (1 if side == "right" else -1)
	if target_index < 0 or target_index >= _rooms.size():
		return
	var entry_side: String = "left" if side == "right" else "right"
	_transition_lock = TRANSITION_COOLDOWN
	_load_room(target_index, entry_side, false)


func on_exit_reached() -> void:
	if _finished or _paused_game:
		return
	_finish(true, "Комната пройдена!" if _single_mode else "Забег пройден!")


func on_enemy_killed(_local_pos: Vector2) -> void:
	_stats["kills"] = int(_stats["kills"]) + 1
	_refresh_hud()


func on_breakable_broken(_local_pos: Vector2) -> void:
	pass


func fx_burst(local_pos: Vector2, color: Color = Color("#fbbf24"), count: int = 8) -> void:
	if _fx != null:
		_fx.burst(local_pos, color, count)


func notify(text: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.visible = true
	_toast_left = TOAST_TIME


# ---------------------------------------------------------------------------
# HUD, оверлей, раскладка
# ---------------------------------------------------------------------------

func _refresh_hud() -> void:
	if _hp_label == null or _player == null:
		return
	var hp: int = _player.hp
	var max_hp: int = maxi(_player.max_hp, 1)
	_hp_label.text = "HP %d/%d" % [hp, max_hp]
	_hp_label.add_theme_color_override("font_color", GamePalette.DANGER if hp <= 1 else GamePalette.TEXT)
	if _coins_label != null:
		_coins_label.text = "Монеты: %d" % int(_stats.get("coins", 0))
	if _relics_label != null:
		_relics_label.text = "Реликвии: %d" % int(_stats.get("relics", 0))
	if _room_label != null:
		_room_label.text = "Комната: %d/%d" % [_room_index + 1, maxi(_rooms.size(), 1)]


func _room_progress_text() -> String:
	if _room == null:
		return "Комната: —"
	return "%s · комната %d/%d" % [GameConfig.room_type_title(_room.room_type), _room_index + 1, maxi(_rooms.size(), 1)]


func _pause_stats_text() -> String:
	var parts: Array = [
		"HP: %d/%d" % [_player.hp, maxi(_player.max_hp, 1)],
		"Монеты: %d" % int(_stats.get("coins", 0)),
		"Реликвии: %d" % int(_stats.get("relics", 0)),
		"Время: %s" % _format_time(float(_stats.get("time", 0.0))),
	]
	if not _single_mode:
		parts.append("Seed: %s" % str(_options.get("seed", "")))
	return "   ".join(PackedStringArray(parts))


func _finish_stats_text(won: bool) -> String:
	var lines: Array = []
	if won:
		lines.append("Забег собран и пройден." if not _single_mode else "Комната пройдена.")
	else:
		lines.append("HP закончились. Попробуйте ещё раз.")
	lines.append("Монеты: %d   ·   Реликвии: %d   ·   Врагов побеждено: %d" % [
		int(_stats.get("coins", 0)), int(_stats.get("relics", 0)), int(_stats.get("kills", 0)),
	])
	lines.append("Время: %s" % _format_time(float(_stats.get("time", 0.0))))
	if not _single_mode:
		lines.append("Seed: %s   ·   Комнат пройдено: %d/%d" % [
			str(_options.get("seed", "")), _room_index + 1, maxi(_rooms.size(), 1),
		])
	return "\n".join(lines)


func _format_time(seconds_value: float) -> String:
	var total: int = maxi(0, int(seconds_value))
	var minutes: int = int(floor(float(total) / 60.0))
	return "%d:%02d" % [minutes, total % 60]


func _on_resized() -> void:
	_layout_room()


func _layout_room() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	var top_reserved: float = HUD_HEIGHT
	var bottom_reserved: float = TOUCH_BOTTOM_RESERVE if (_touch_controls != null and _touch_controls.visible) else 0.0
	if _room == null:
		queue_redraw()
		return
	# Мир всегда рисуется в масштабе 1:1, чтобы скорость и прыжок игрока
	# не зависели от размера комнаты. Камера только сдвигает видимую область.
	_view_area = Rect2(0.0, top_reserved, maxf(size.x, 80.0), maxf(size.y - top_reserved - bottom_reserved, 80.0))
	_update_view(true)


func _update_view(snap: bool, delta: float = 0.0) -> void:
	if _room == null:
		return
	var world: Vector2 = RoomRenderer.world_size(_room)
	var target: Vector2 = world * 0.5
	if _player != null and is_instance_valid(_player):
		target = _player.position
	var target_origin: Vector2 = Vector2.ZERO
	if world.x <= _view_area.size.x:
		target_origin.x = _view_area.position.x + (_view_area.size.x - world.x) * 0.5
	else:
		target_origin.x = clampf(_view_area.position.x + _view_area.size.x * 0.5 - target.x, _view_area.end.x - world.x, _view_area.position.x)
	if world.y <= _view_area.size.y:
		target_origin.y = _view_area.position.y + (_view_area.size.y - world.y) * 0.5
	else:
		target_origin.y = clampf(_view_area.position.y + _view_area.size.y * 0.5 - target.y, _view_area.end.y - world.y, _view_area.position.y)
	var next_origin: Vector2 = target_origin
	if not snap:
		next_origin = _origin.lerp(target_origin, clampf(delta * VIEW_FOLLOW_SPEED, 0.0, 1.0))
	var changed: bool = not next_origin.is_equal_approx(_origin) or not _view_ready
	_origin = next_origin
	_view_ready = true
	for layer_node in [_runtime, _actors, _fx]:
		if layer_node != null:
			var node_2d: Node2D = layer_node
			node_2d.position = _origin
			node_2d.scale = Vector2.ONE
	if changed:
		queue_redraw()


func _process(delta: float) -> void:
	if not _configured:
		return
	if _paused_game or _finished:
		return
	_stats["time"] = float(_stats.get("time", 0.0)) + delta
	if _transition_lock > 0.0:
		_transition_lock = maxf(0.0, _transition_lock - delta)
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0 and _toast_label != null:
			_toast_label.visible = false
	if _room != null and _player != null and is_instance_valid(_player):
		_update_view(false, delta)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#060a12"))
	if _room == null:
		return
	draw_set_transform(_origin, 0.0, Vector2.ONE)
	RoomRenderer.draw_background(self, _room)
	RoomRenderer.draw_terrain(self, _room)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var room_rect: Rect2 = Rect2(_origin, RoomRenderer.world_size(_room))
	draw_rect(room_rect.grow(2.0), GamePalette.with_alpha(GamePalette.STROKE, 0.85), false, 2.0)
