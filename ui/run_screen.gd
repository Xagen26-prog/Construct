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
var _overlay_shake_button: Button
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

# Визуальные эффекты: вспышка урона, тряска, hitstop, акценты и жидкости.
var screen_shake_enabled: bool = true
var hitstop_enabled: bool = true
var _damage_flash: float = 0.0
var _shake_time: float = 0.0
var _shake_strength: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _applied_view_origin: Vector2 = Vector2.ZERO
var _hitstop_until_ms: int = 0
var _hitstop_active: bool = false
var _fx_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _liquid_cells: Dictionary = {}
var _accents: Array = []
var _accent_timers: Array = []
var _ambient_timer: float = 0.0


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
	_fx_rng.seed = 246813579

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

	_overlay_shake_button = UiKit.button("Тряска экрана: вкл", false, 48)
	_overlay_shake_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay_shake_button.toggle_mode = true
	_overlay_shake_button.button_pressed = true
	_overlay_shake_button.toggled.connect(_on_overlay_shake_toggled)
	root.add_child(_overlay_shake_button)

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
	_stop_hitstop()
	if _fx != null:
		_fx.clear()
	_damage_flash = 0.0
	_shake_time = 0.0
	_shake_strength = 0.0
	_shake_offset = Vector2.ZERO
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
	_stop_hitstop()
	_damage_flash = 0.0
	_shake_time = 0.0
	_shake_strength = 0.0
	_shake_offset = Vector2.ZERO
	_scan_room_fx()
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
	_stop_hitstop()
	if get_tree() != null:
		get_tree().paused = false
	_paused_game = false
	if _touch_controls != null:
		_touch_controls.set_active(false)
	closed.emit()


func _exit_tree() -> void:
	_stop_hitstop()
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
	_overlay_shake_button.set_pressed_no_signal(screen_shake_enabled)
	_overlay_shake_button.text = "Тряска экрана: %s" % ("вкл" if screen_shake_enabled else "выкл")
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
	_stop_hitstop()
	if _fx != null:
		_fx.clear()
	_damage_flash = 0.0
	_shake_time = 0.0
	_shake_strength = 0.0
	_shake_offset = Vector2.ZERO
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
	_overlay_shake_button.set_pressed_no_signal(screen_shake_enabled)
	_overlay_shake_button.text = "Тряска экрана: %s" % ("вкл" if screen_shake_enabled else "выкл")
	_overlay.visible = true


func _on_overlay_shake_toggled(pressed: bool) -> void:
	screen_shake_enabled = pressed
	_overlay_shake_button.text = "Тряска экрана: %s" % ("вкл" if screen_shake_enabled else "выкл")
	if not screen_shake_enabled:
		_shake_time = 0.0
		_shake_strength = 0.0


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
		fx_play("player_hurt", _player.position)
		_damage_flash = 1.0
		_add_shake(GameConfig.FX_SHAKE_WEAK)
		_player.reset_for_room(_respawn_pos, 0.8)
		notify("Падение!")


func on_player_hit(amount: int, source_pos: Vector2) -> void:
	if _finished or _paused_game or _player == null:
		return
	if _player.take_damage(amount, source_pos):
		fx_play("player_hurt", _player.position)
		_damage_flash = 1.0
		_add_shake(GameConfig.FX_SHAKE_STRONG)
		_apply_hitstop(GameConfig.FX_HITSTOP_TIME)


func on_player_hazard(kind: String, source_pos: Vector2) -> void:
	## Лава обжигает, кислота разъедает: урон без отбрасывания, раз в i-frames.
	if _finished or _paused_game or _player == null:
		return
	if _player.take_damage(1, Vector2.ZERO, false):
		fx_play("acid_spit" if kind == "acid" else "lava_contact", source_pos)
		_damage_flash = 0.65
		_add_shake(GameConfig.FX_SHAKE_WEAK * 0.6)


# ---------------------------------------------------------------------------
# Контекстные эффекты материалов и движения (через FxPool и пресеты)
# ---------------------------------------------------------------------------

func on_player_jump(pos: Vector2) -> void:
	if _finished or _paused_game:
		return
	fx_play("jump_dust", pos + Vector2(0.0, 22.0))
	var step_id: String = FxRegistry.preset_for_material(_ground_material(pos), "step")
	if step_id != "":
		fx_play(step_id, pos + Vector2(0.0, 22.0), 0.6)


func on_player_landed(pos: Vector2, impact_speed: float) -> void:
	if _finished or _paused_game:
		return
	var scale_value: float = clampf(impact_speed / 500.0, 0.5, 1.4)
	var land_id: String = FxRegistry.preset_for_material(_ground_material(pos), "land")
	if land_id != "":
		fx_play(land_id, pos + Vector2(0.0, 22.0), scale_value)
	if impact_speed > 260.0:
		fx_play("land_dust", pos + Vector2(0.0, 22.0), scale_value)


func on_player_step(pos: Vector2) -> void:
	if _finished or _paused_game:
		return
	var step_id: String = FxRegistry.preset_for_material(_ground_material(pos), "step")
	if step_id != "":
		fx_play(step_id, pos + Vector2(0.0, 22.0))


func on_player_enter_water(pos: Vector2, fall_speed: float) -> void:
	if _finished or _paused_game:
		return
	var scale_value: float = clampf(fall_speed / 400.0, 0.6, 1.6)
	fx_play("water_enter", pos, scale_value)


func on_player_in_water(pos: Vector2) -> void:
	if _finished or _paused_game:
		return
	fx_play("water_ripple", pos + Vector2(0.0, -8.0))


func on_player_ice_slide(pos: Vector2) -> void:
	if _finished or _paused_game:
		return
	fx_play("ice_step", pos + Vector2(0.0, 22.0), 0.8)


func _ground_material(center: Vector2) -> String:
	## Материал твёрдой опоры под ногами игрока.
	if _room == null:
		return ""
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var cell: Vector2i = Vector2i(int(floor(center.x / cell_size)), int(floor((center.y + 25.0) / cell_size)))
	var entry: Variant = _room.get_entry(GameConfig.LAYER_TERRAIN, cell)
	if entry == null:
		return ""
	return FxRegistry.material_key(str(entry.id))


func _scan_room_fx() -> void:
	## Собирает жидкости для фоновых эффектов и акцентные эмиттеры комнаты.
	_liquid_cells = {"water": [], "lava": [], "acid": []}
	_accents.clear()
	_accent_timers.clear()
	_ambient_timer = 0.0
	if _room == null:
		return
	for row in _room.get_ordered_entries(GameConfig.LAYER_TERRAIN):
		var effect: String = Registry.effect_of(str(row.entry.id))
		if _liquid_cells.has(effect):
			var list: Array = _liquid_cells[effect]
			list.append(row.cell)
	for fx_cell in _room.fx_markers.keys():
		if _accents.size() >= FxRegistry.MAX_ACCENTS_PER_ROOM:
			break
		if not _room.in_bounds(fx_cell):
			continue
		var fx_id: String = str(_room.fx_markers[fx_cell])
		if not FxRegistry.is_valid_accent(fx_id):
			FxRegistry.warn_unknown(fx_id, "RunScreen")
			continue
		_accents.append({"id": fx_id, "cell": fx_cell, "pos": GameConfig.cell_to_center(fx_cell)})
		_accent_timers.append(_fx_rng.randf_range(0.0, 0.5))


func _tick_fx(delta: float) -> void:
	## Акценты и редкие фоновые эффекты жидкостей рядом с игроком.
	if _room == null:
		return
	for index in range(_accents.size()):
		_accent_timers[index] = float(_accent_timers[index]) - delta
		if float(_accent_timers[index]) <= 0.0:
			var accent: Dictionary = _accents[index]
			var preset: Dictionary = FxRegistry.get_preset(str(accent.id))
			_accent_timers[index] = maxf(float(preset.get("cooldown", 0.5)) * _fx_rng.randf_range(0.8, 1.25), 0.2)
			fx_play(str(accent.id), accent.pos + Vector2(0.0, -10.0))
	_ambient_timer -= delta
	if _ambient_timer > 0.0:
		return
	_ambient_timer = 0.28
	var player_pos: Vector2 = _player.position if _player != null and is_instance_valid(_player) else Vector2.ZERO
	var max_dist: float = float(GameConfig.CELL_SIZE * 9)
	for effect in ["lava", "acid", "water"]:
		var cells: Array = _liquid_cells.get(effect, [])
		if cells.is_empty():
			continue
		var ambient_id: String = FxRegistry.preset_for_material(effect, "ambient")
		if ambient_id == "":
			continue
		for _attempt in range(3):
			var cell: Vector2i = cells[_fx_rng.randi_range(0, cells.size() - 1)]
			var cell_pos: Vector2 = GameConfig.cell_to_center(cell)
			if cell_pos.distance_to(player_pos) <= max_dist:
				fx_play(ambient_id, cell_pos + Vector2(0.0, -6.0))
				break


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
			fx_play("pickup_coin", local_pos)
		"relic":
			_stats["relics"] = int(_stats["relics"]) + 1
			fx_play("pickup_relic", local_pos)
			notify("Реликвия получена!")
		"heart":
			var heal_amount: int = maxi(int(pickup.get("amount")), 1)
			if _player.heal(heal_amount):
				fx_play("pickup_heal", local_pos)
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
		fx_play("pickup_relic", local_pos + Vector2(0.0, -10.0))
		notify("Куплена реликвия!")
	else:
		_player.heal(2)
		fx_play("pickup_heal", local_pos + Vector2(0.0, -10.0))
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
	var exit_pos: Vector2 = _player.position if _player != null else Vector2.ZERO
	fx_play("exit_reach", exit_pos)
	_finish(true, "Комната пройдена!" if _single_mode else "Забег пройден!")


func on_enemy_killed(_local_pos: Vector2) -> void:
	_stats["kills"] = int(_stats["kills"]) + 1
	_add_shake(GameConfig.FX_SHAKE_WEAK)
	_apply_hitstop(GameConfig.FX_HITSTOP_TIME * 0.6)
	_refresh_hud()


func on_breakable_broken(_local_pos: Vector2) -> void:
	_add_shake(GameConfig.FX_SHAKE_WEAK * 0.7)
	_apply_hitstop(GameConfig.FX_HITSTOP_TIME * 0.5)


func fx_burst(local_pos: Vector2, color: Color = Color("#fbbf24"), count: int = 8) -> void:
	if _fx != null:
		_fx.burst(local_pos, color, count)


func fx_play(preset_id: String, local_pos: Vector2, count_scale: float = 1.0) -> int:
	## Единая точка запуска эффектов из FxRegistry через FxPool.
	if _fx == null or _finished:
		return 0
	return _fx.play(preset_id, local_pos, count_scale)


func _apply_hitstop(seconds: float) -> void:
	if not hitstop_enabled or seconds <= 0.0:
		return
	Engine.time_scale = GameConfig.FX_HITSTOP_SCALE
	_hitstop_until_ms = Time.get_ticks_msec() + int(round(seconds * 1000.0))
	_hitstop_active = true


func _stop_hitstop() -> void:
	if _hitstop_active:
		Engine.time_scale = 1.0
		_hitstop_active = false


func _add_shake(strength: float) -> void:
	if not screen_shake_enabled:
		return
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time = maxf(_shake_time, 0.18)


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
	_origin = next_origin
	var render_origin: Vector2 = _origin + _shake_offset
	var changed: bool = not render_origin.is_equal_approx(_applied_view_origin) or not _view_ready
	_applied_view_origin = render_origin
	_view_ready = true
	for layer_node in [_runtime, _actors, _fx]:
		if layer_node != null:
			var node_2d: Node2D = layer_node
			node_2d.position = render_origin
			node_2d.scale = Vector2.ONE
	if changed:
		queue_redraw()


func _process(delta: float) -> void:
	if not _configured:
		return
	if _hitstop_active and Time.get_ticks_msec() >= _hitstop_until_ms:
		_stop_hitstop()
	if _paused_game or _finished:
		return
	_stats["time"] = float(_stats.get("time", 0.0)) + delta
	if _transition_lock > 0.0:
		_transition_lock = maxf(0.0, _transition_lock - delta)
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0 and _toast_label != null:
			_toast_label.visible = false
	if _damage_flash > 0.0:
		_damage_flash = maxf(0.0, _damage_flash - delta * 3.2)
		queue_redraw()
	if _shake_time > 0.0 and screen_shake_enabled:
		_shake_time = maxf(0.0, _shake_time - delta)
		var falloff: float = _shake_time / 0.18
		_shake_offset = Vector2(_fx_rng.randf_range(-1.0, 1.0), _fx_rng.randf_range(-1.0, 1.0)) * _shake_strength * falloff
	elif not _shake_offset.is_zero_approx():
		_shake_offset = Vector2.ZERO
		_shake_strength = 0.0
	if _room != null and _player != null and is_instance_valid(_player):
		_update_view(false, delta)
		_tick_fx(delta)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#060a12"))
	if _room == null:
		return
	var view_origin: Vector2 = _applied_view_origin
	draw_set_transform(view_origin, 0.0, Vector2.ONE)
	RoomRenderer.draw_background(self, _room)
	RoomRenderer.draw_terrain(self, _room)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var room_rect: Rect2 = Rect2(view_origin, RoomRenderer.world_size(_room))
	draw_rect(room_rect.grow(2.0), GamePalette.with_alpha(GamePalette.STROKE, 0.85), false, 2.0)
	if _damage_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.22, 0.18, 0.22 * clampf(_damage_flash, 0.0, 1.0)))
