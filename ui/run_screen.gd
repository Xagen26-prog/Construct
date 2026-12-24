class_name RunScreen
extends Control
## Игровой экран: тест одной комнаты из редактора.
## Рисует фон и платформы в _draw(), держит RoomRuntime, игрока, пул частиц,
## HUD, экранные кнопки, паузу и финальное окно. Возврат в редактор — сигнал closed.
##
## ctx-протокол для сущностей: is_below_room, on_player_fell, on_player_hit,
## on_player_died, on_pickup, try_transition, on_checkpoint, try_buy,
## on_exit_reached, on_enemy_killed, on_breakable_broken, fx_burst, notify.

signal closed

var pending_transition: Dictionary = {}

const HUD_HEIGHT: float = 58.0
const TOUCH_BOTTOM_RESERVE: float = 116.0
const TRANSITION_COOLDOWN: float = 0.35
const FALL_DAMAGE: int = 1
const TOAST_TIME: float = 1.7
## Скорость плавного слежения камеры за игроком (доля на секунду).
const VIEW_FOLLOW_SPEED: float = 9.0
const DEFAULT_RUN_SEED: int = 1337
const DEFAULT_WEAPON_DROP_CHANCE: float = 1.0
const ARROW_SCENE: PackedScene = preload("res://entities/arrow.tscn")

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
var _terrain_layer: TerrainLayer
var _floor_layer: FloorLayerNode
var _actors: Node2D
var _fx: FxPool
var _player: Player
var _touch_controls: TouchControls
var _projectiles: Node2D
var _arrow_pool: ObjectPool
var _active_arrows: Array = []
var _loot_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _run_start_weapon: String = "none"
var _weapon_drop_chance: float = DEFAULT_WEAPON_DROP_CHANCE
var _run_seed: int = DEFAULT_RUN_SEED
var _run_bag_capacity: int = Bag.DEFAULT_CAPACITY
var _run_auto_equip: bool = true
var _run_starting_gear: Dictionary = {}

var _hud: PanelContainer
var _hp_label: Label
var _coins_label: Label
var _relics_label: Label
var _room_label: Label
var _weapon_icon: WeaponIcon
var _weapon_label: Label
var _weapon_cooldown_bar: ProgressBar
var _pause_button: Button
var _restart_button: Button
var _bag_button: Button
var _toast_label: Label
var _inventory_panel: InventoryPanel
var _inventory_open: bool = false
var _quick_bar: PanelContainer
var _quick_cells: Array = []
var _boss_bar: PanelContainer = null
var _boss_name_label: Label = null
var _boss_hp_bar: ProgressBar = null
var _boss_hp_tail: ProgressBar = null
var _boss_phase_label: Label = null
var _arena_locked: bool = false
var _boss_intro_remaining: float = 0.0
var _boss_intro_name: String = ""
var _boss_phase_ticks: Array = []
var _boss_tail_hp: float = 1.0
var _boss_flash_timer: float = 0.0
var _boss_last_phase: String = ""
var _boss_show_bar: bool = true
var _boss_camera_zoom: float = 1.0
var _zoom_target: float = 1.0
var _zoom_current: float = 1.0

var _overlay: Control
var _overlay_title: Label
var _overlay_stats: Label
var _overlay_continue_button: Button
var _overlay_retry_button: Button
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
var _bg_time: float = 0.0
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

	_terrain_layer = TerrainLayer.new()
	_terrain_layer.name = "TerrainLayer"
	add_child(_terrain_layer)
	_floor_layer = FloorLayerNode.new()
	_floor_layer.name = "FloorLayer"
	add_child(_floor_layer)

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
	_player.apply_hero_config(HeroConfig.load_config())
	_player.hp_changed.connect(_on_hp_changed)
	_player.weapon_changed.connect(_on_weapon_changed)
	_player.inventory_changed.connect(_on_player_inventory_changed)
	_player.stats_changed.connect(_on_player_stats_changed)
	_projectiles = Node2D.new()
	_projectiles.name = "Projectiles"
	_actors.add_child(_projectiles)
	_arrow_pool = ObjectPool.new(_create_arrow)

	_fx = FxPool.new()
	_fx.name = "Fx"
	_fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_fx)
	_fx_rng.seed = 246813579

	_build_hud()
	_build_quick_bar()
	_build_boss_bar()

	_inventory_panel = InventoryPanel.new()
	_inventory_panel.name = "InventoryPanel"
	add_child(_inventory_panel)
	_inventory_panel.setup(_player)
	_inventory_panel.drop_requested.connect(_on_inventory_drop_requested)
	_inventory_panel.quick_slot_requested.connect(_on_inventory_quick_slot_requested)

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

	_single_source = null
	var room_raw: Variant = payload.get("room", null)
	if room_raw is RoomData:
		_single_source = (room_raw as RoomData).clone()
	else:
		_single_source = RoomData.new()
	_rooms = [_single_source.clone()]
	_options = {"double_jump": true, "dash": true}
	var run_options_raw: Variant = payload.get("options", {})
	var run_options: Dictionary = run_options_raw if run_options_raw is Dictionary else {}
	var start_weapon: String = str(run_options.get("start_weapon", "none"))
	_run_start_weapon = start_weapon if WeaponDefs.is_valid_type(start_weapon) else "none"
	var drop_raw: Variant = run_options.get("gear_drop_chance", run_options.get("weapon_drop_chance", DEFAULT_WEAPON_DROP_CHANCE))
	_weapon_drop_chance = maxf(0.0, float(drop_raw))
	_run_bag_capacity = clampi(int(run_options.get("bag_capacity", Bag.DEFAULT_CAPACITY)), Bag.MIN_CAPACITY, Bag.MAX_CAPACITY)
	_run_auto_equip = bool(run_options.get("auto_equip", true))
	var raw_start_gear: Variant = run_options.get("starting_gear", {})
	_run_starting_gear = (raw_start_gear as Dictionary).duplicate(true) if raw_start_gear is Dictionary else {}
	_run_seed = int(run_options.get("seed", DEFAULT_RUN_SEED))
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
	_weapon_icon = WeaponIcon.new()
	_weapon_icon.custom_minimum_size = Vector2(28.0, 28.0)
	_weapon_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stats_row.add_child(_weapon_icon)
	_weapon_label = _hud_label("Без оружия", 15, GamePalette.TEXT_MUTED)
	stats_row.add_child(_weapon_label)
	_weapon_cooldown_bar = ProgressBar.new()
	_weapon_cooldown_bar.custom_minimum_size = Vector2(58.0, 10.0)
	_weapon_cooldown_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_weapon_cooldown_bar.min_value = 0.0
	_weapon_cooldown_bar.max_value = 1.0
	_weapon_cooldown_bar.step = 0.01
	_weapon_cooldown_bar.show_percentage = false
	_weapon_cooldown_bar.value = 0.0
	stats_row.add_child(_weapon_cooldown_bar)

	_bag_button = UiKit.button("Сумка", false, 44, 86)
	_bag_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bag_button.pressed.connect(_toggle_inventory)
	row.add_child(_bag_button)
	_pause_button = UiKit.button("Пауза", false, 44, 82)
	_pause_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pause_button.pressed.connect(_pause)
	row.add_child(_pause_button)
	_restart_button = UiKit.button("Заново", false, 44, 92)
	_restart_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_restart_button.pressed.connect(_restart_same_seed)
	row.add_child(_restart_button)


func _build_quick_bar() -> void:
	_quick_bar = PanelContainer.new()
	_quick_bar.name = "QuickBar"
	_quick_bar.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.05, 0.08, 0.14, 0.88), 8, GamePalette.STROKE, 1, 6, 4))
	_quick_bar.z_index = 6
	add_child(_quick_bar)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_quick_bar.add_child(scroll)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(row)
	for number in range(1, 10):
		var cell: GearIconButton = GearIconButton.new()
		cell.custom_minimum_size = Vector2(48.0, 48.0)
		cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.pressed.connect(_on_quick_cell_pressed.bind(number))
		row.add_child(cell)
		_quick_cells.append(cell)
	_layout_quick_bar()
	_refresh_quick_bar()


func _build_boss_bar() -> void:
	_boss_bar = PanelContainer.new()
	_boss_bar.name = "BossBar"
	_boss_bar.visible = false
	_boss_bar.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.06, 0.08, 0.14, 0.95), 10, GamePalette.STROKE, 1, 12, 6))
	_boss_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_boss_bar.offset_left = 24.0
	_boss_bar.offset_right = -24.0
	_boss_bar.offset_top = HUD_HEIGHT + 8.0
	_boss_bar.offset_bottom = HUD_HEIGHT + 8.0 + 100.0
	add_child(_boss_bar)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_boss_bar.add_child(box)
	_boss_name_label = UiKit.label("Босс", 22, GamePalette.TEXT, true)
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_boss_name_label)
	# Tail (delayed damage) as underlay behind main bar: one bar, two layers.
	var hp_stack: Control = Control.new()
	hp_stack.custom_minimum_size = Vector2(0.0, 28.0)
	box.add_child(hp_stack)
	_boss_hp_tail = ProgressBar.new()
	_boss_hp_tail.custom_minimum_size = Vector2(0.0, 28.0)
	_boss_hp_tail.min_value = 0.0
	_boss_hp_tail.max_value = 1.0
	_boss_hp_tail.value = 1.0
	_boss_hp_tail.show_percentage = false
	_boss_hp_tail.modulate = Color(1.0, 0.9, 0.6, 0.7)
	_boss_hp_tail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_stack.add_child(_boss_hp_tail)
	_boss_hp_bar = ProgressBar.new()
	_boss_hp_bar.custom_minimum_size = Vector2(0.0, 28.0)
	_boss_hp_bar.min_value = 0.0
	_boss_hp_bar.max_value = 1.0
	_boss_hp_bar.value = 1.0
	_boss_hp_bar.show_percentage = false
	_boss_hp_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_stack.add_child(_boss_hp_bar)
	_boss_phase_label = UiKit.label("", 13, GamePalette.TEXT_MUTED, true)
	_boss_phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_boss_phase_label)

func _layout_quick_bar() -> void:
	if _quick_bar == null:
		return
	var bar_width: float = minf(maxf(size.x - 16.0, 200.0), 9.0 * 48.0 + 8.0 * 4.0 + 26.0)
	_quick_bar.position = Vector2(maxf(size.x - bar_width - 8.0, 8.0), HUD_HEIGHT + 4.0)
	_quick_bar.size = Vector2(bar_width, 64.0)


func _refresh_quick_bar() -> void:
	if _quick_cells.is_empty() or _player == null:
		return
	var active_slot: String = _player.equipment.active_weapon_slot
	for number in range(1, 10):
		var cell: GearIconButton = _quick_cells[number - 1] as GearIconButton
		if cell == null:
			continue
		var item: Dictionary = {}
		var caption: String = ""
		var empty_hint: String = "—"
		var selected: bool = false
		if number == 1:
			item = _player.equipment.get_slot("melee")
			selected = active_slot == "melee" and not item.is_empty()
		elif number == 2:
			item = _player.equipment.get_slot("ranged")
			selected = active_slot == "ranged" and not item.is_empty()
		else:
			item = _player.get_quick_slot_item(number)
			empty_hint = ""
		if not item.is_empty():
			caption = str(item.get("name", ""))
		cell.set_item_data(item, empty_hint, str(number), caption)
		cell.selected = selected
		cell.queue_redraw()


func _on_quick_cell_pressed(number: int) -> void:
	if _player == null or _finished or _paused_game:
		return
	if number == 1:
		_player.request_active_slot("melee")
	elif number == 2:
		_player.request_active_slot("ranged")
	else:
		_player.use_quick_slot(number)
	_refresh_quick_bar()
	_refresh_weapon_hud()


func _on_player_inventory_changed() -> void:
	_refresh_quick_bar()
	_refresh_weapon_hud()


func _on_player_stats_changed(_stats: Dictionary) -> void:
	_refresh_hud()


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
	_bg_time = 0.0
	_finished = false
	_paused_game = false
	_arena_locked = false
	_boss_intro_remaining = 0.0
	_overlay.visible = false
	_overlay_mode = ""
	_stats = {"coins": 0, "relics": 0, "kills": 0, "time": 0.0}
	_toast_left = 0.0
	if _toast_label != null:
		_toast_label.visible = false
	_loot_rng.seed = _run_seed
	_clear_arrows()
	_set_inventory_open(false)
	_player.set_input_enabled(true)
	if _touch_controls.visible:
		_touch_controls.set_active(true)
	_load_room(0, "spawn", true)
	_refresh_touch_visibility()


func _load_room(index: int, entry_side: String, revive_player: bool) -> void:
	_room_index = clampi(index, 0, maxi(_rooms.size() - 1, 0))
	_room = _rooms[_room_index] if not _rooms.is_empty() else null
	_fx.clear()
	_clear_arrows()
	_stop_hitstop()
	_damage_flash = 0.0
	_shake_time = 0.0
	_shake_strength = 0.0
	_shake_offset = Vector2.ZERO
	_scan_room_fx()
	if _terrain_layer != null:
		_terrain_layer.set_room(_room)
	if _floor_layer != null:
		_floor_layer.set_floor(_room.floor_layer if _room != null else null)
	if _room == null:
		_runtime.clear()
		return
	_runtime.build(_room, self, true)
	_configure_player_from_room()
	var entry_cell: Vector2i = _entry_cell(_room, entry_side)
	var spawn_pos: Vector2 = Vector2(GameConfig.cell_to_center(entry_cell).x, float((entry_cell.y + 1) * GameConfig.CELL_SIZE) - GameConfig.PLAYER_SIZE.y * 0.5)
	_respawn_pos = spawn_pos
	_transition_lock = TRANSITION_COOLDOWN
	if revive_player:
		_player.revive(spawn_pos)
		_apply_start_loadout()
	else:
		_player.reset_for_room(spawn_pos, 0.45)
	_layout_room()
	_refresh_hud()
	_refresh_quick_bar()


func _configure_player_from_room() -> void:
	if _player == null or _room == null:
		return
	var props: Dictionary = {}
	var spawn_cell_variant: Variant = _room.get_spawn_cell()
	if spawn_cell_variant != null:
		var spawn_cell: Vector2i = spawn_cell_variant
		var entry: Variant = _room.get_entry(GameConfig.LAYER_OBJECTS, spawn_cell)
		if entry is Dictionary:
			props = entry.get("props", {})
	_options = {
		"double_jump": bool(props.get("double_jump", true)),
		"dash": bool(props.get("dash", true)),
		"walk_speed": float(props.get("walk_speed", GameConfig.MOVE_SPEED)),
		"jump_height": float(props.get("jump_height", GameConfig.JUMP_HEIGHT_PX)),
	}
	_player.configure(_options)
	if _touch_controls != null:
		_touch_controls.dash_available = _player.dash_enabled


func _build_start_item(slot: String, choice: String) -> Dictionary:
	if slot == "melee":
		var subtype: String = choice if choice == "sword" or choice == "spear" else "sword"
		return GearDefs.make_item("melee", "common", subtype)
	if slot == "ranged":
		return GearDefs.make_item("ranged", "common", "bow")
	var slot_type: String = "ring" if (slot == "ring1" or slot == "ring2") else choice
	if slot_type == "ring1" or slot_type == "ring2":
		slot_type = "ring"
	if slot_type == "melee" or slot_type == "ranged":
		return {}
	if not GearDefs.is_valid_slot_type(slot_type):
		return {}
	return GearDefs.make_item(slot_type, "common")


func _apply_start_loadout() -> void:
	## Стартовая экипировка и параметры сумки из настроек забега.
	if _player == null:
		return
	_player.auto_equip = _run_auto_equip
	_player.bag.set_capacity(_run_bag_capacity)
	for raw_slot in Equipment.SLOTS:
		var slot: String = str(raw_slot)
		var choice: String = str(_run_starting_gear.get(slot, "none"))
		if choice == "" or choice == "none":
			continue
		var item: Dictionary = _build_start_item(slot, choice)
		if item.is_empty():
			continue
		_player.equipment.force_equip_item(item, slot)
	# Старая настройка start_weapon продолжает работать, если оружие не задано слотами.
	if _run_start_weapon != "none" and WeaponDefs.is_valid_type(_run_start_weapon):
		if _player.equipment.get_slot("melee").is_empty() and _player.equipment.get_slot("ranged").is_empty():
			var legacy_item: Dictionary = GearDefs.make_item("ranged" if _run_start_weapon == "bow" else "melee", "common", _run_start_weapon)
			_player.equipment.force_equip_item(legacy_item, "ranged" if _run_start_weapon == "bow" else "melee")
	if not _player.equipment.get_slot("melee").is_empty():
		_player.equipment.force_active_slot("melee")
	elif not _player.equipment.get_slot("ranged").is_empty():
		_player.equipment.force_active_slot("ranged")
	else:
		_player.equipment.force_active_slot("melee")
	_player._refresh_active_weapon()
	_refresh_quick_bar()


func _apply_start_weapon() -> void:
	## Совместимость: старое стартовое оружие без остальной экипировки.
	if _player == null:
		return
	if _run_start_weapon == "none" or not WeaponDefs.is_valid_type(_run_start_weapon):
		_player.equip_weapon({})
	else:
		_player.equip_weapon(WeaponDefs.make_weapon(_run_start_weapon, "common"))


# ---------------------------------------------------------------------------
# Оружие, стрелы и детерминированный лут
# ---------------------------------------------------------------------------

func _create_arrow() -> Arrow:
	var node: Node = ARROW_SCENE.instantiate()
	var arrow: Arrow = node as Arrow
	if arrow == null:
		return null
	_projectiles.add_child(arrow)
	arrow.z_index = 2
	return arrow


func spawn_arrow(pos: Vector2, direction: Vector2, weapon: Dictionary) -> bool:
	if _arrow_pool == null or _projectiles == null:
		return false
	var max_arrows: int = maxi(1, int(weapon.get("max_arrows", 3)))
	if _active_arrows.size() >= max_arrows:
		return false
	var arrow: Arrow = _arrow_pool.acquire() as Arrow
	if arrow == null:
		return false
	arrow.launch(pos, direction, weapon, self)
	_active_arrows.append(arrow)
	return true


func release_arrow(arrow: Node) -> void:
	if arrow == null:
		return
	if not _active_arrows.has(arrow):
		return
	_active_arrows.erase(arrow)
	if arrow is Arrow:
		(arrow as Arrow).deactivate()
	if _arrow_pool != null:
		_arrow_pool.release(arrow)


func _clear_arrows() -> void:
	if _active_arrows.is_empty():
		return
	for arrow in _active_arrows.duplicate():
		if arrow is Arrow:
			(arrow as Arrow).deactivate()
		if _arrow_pool != null:
			_arrow_pool.release(arrow)
	_active_arrows.clear()


func roll_weapon(weapon_pool: Variant = []) -> Dictionary:
	return WeaponDefs.roll(_loot_rng, WeaponDefs.normalize_pool(weapon_pool))


func roll_gear(gear_pool: Variant = []) -> Dictionary:
	## Детерминированный выбор предмета экипировки из seeded RNG забега.
	return GearDefs.roll(_loot_rng, GearDefs.normalize_pool(gear_pool))


func loot_chance_roll(chance: float) -> bool:
	return _loot_rng.randf() < clampf(chance, 0.0, 1.0)


func get_chest_gear_chance() -> float:
	return clampf(_weapon_drop_chance, 0.0, 1.0)


func get_chest_weapon_chance() -> float:
	return get_chest_gear_chance()


func roll_enemy_loot(drop_chance: float, drop_kind: String, gear_pool: Array, local_pos: Vector2, amount: int = 1, boss_drop: bool = false) -> void:
	if _finished or _paused_game or _runtime == null:
		return
	var chance: float = clampf(drop_chance * _weapon_drop_chance, 0.0, 1.0)
	if chance <= 0.0:
		return
	if not loot_chance_roll(chance):
		return
	var offset: Vector2 = Vector2(0.0, 18.0)
	if boss_drop:
		offset = Vector2.ZERO
	match drop_kind:
		"gear", "weapon":
			_runtime.spawn_random_gear(local_pos + offset, gear_pool, 0.0, true)
		"heart":
			_runtime.spawn_pickup_at("heart", local_pos + offset, {"heal": 1})
		"coin":
			var count: int = maxi(1, amount)
			for i in range(count):
				var spread_x: float = 0.0
				if count > 1:
					spread_x = float(i - (count - 1) / 2.0) * 12.0
				_runtime.spawn_pickup_at("coin", local_pos + offset + Vector2(spread_x, 0.0), {"value": 1})


func on_weapon_hit(local_pos: Vector2) -> void:
	if _finished or _paused_game:
		return
	fx_play("enemy_hit", local_pos)
	_apply_hitstop(minf(GameConfig.FX_HITSTOP_TIME, 0.05))


func on_weapon_crit(local_pos: Vector2) -> void:
	if _finished or _paused_game:
		return
	fx_burst(local_pos, Color("#fde047"), 8)


func on_player_block(local_pos: Vector2, _source_pos: Vector2 = Vector2.ZERO) -> void:
	if _finished or _paused_game:
		return
	fx_burst(local_pos + Vector2(0.0, -10.0), Color("#93c5fd"), 10)
	fx_play("enemy_hit", local_pos)
	notify("Блок!")


func on_coin_magnet(local_pos: Vector2) -> void:
	if _finished or _paused_game or _runtime == null:
		return
	_runtime.magnet_coins(local_pos, 150.0)


func _on_weapon_changed(_data: Dictionary) -> void:
	_refresh_weapon_hud()
	_refresh_quick_bar()


func _refresh_weapon_hud() -> void:
	if _weapon_label == null or _player == null:
		return
	var data: Dictionary = _player.get_weapon()
	if data.is_empty():
		_weapon_label.text = "Без оружия"
		_weapon_label.add_theme_color_override("font_color", GamePalette.TEXT_MUTED)
		_weapon_icon.set_weapon("", GamePalette.TEXT_MUTED)
		_weapon_cooldown_bar.value = 0.0
		return
	var color: Color = data.get("color", Color("#cbd5e1")) if data.get("color", null) is Color else Color("#cbd5e1")
	var slot_title: String = GearDefs.slot_title(_player.get_active_slot())
	_weapon_label.text = "%s: %s · %s" % [slot_title, str(data.get("name", "Оружие")), str(data.get("rarity_title", ""))]
	_weapon_label.add_theme_color_override("font_color", color)
	_weapon_icon.set_weapon(str(data.get("type", "sword")), color)
	_weapon_cooldown_bar.value = _player.get_attack_cooldown_ratio()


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
	if _single_source != null:
		_rooms = [_single_source.clone()]
	_reset_and_start()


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
	_set_inventory_open(false)
	_paused_game = true
	if get_tree() != null:
		get_tree().paused = true
	_overlay_mode = "paused"
	_overlay_title.text = "Пауза"
	_overlay_stats.text = "%s\n%s" % [_room_progress_text(), _pause_stats_text()]
	_overlay_continue_button.visible = true
	_overlay_retry_button.text = "Заново"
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
	_set_inventory_open(false)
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
	elif event.is_action_pressed("inventory"):
		if not event.is_echo() and not _paused_game and not _finished:
			_toggle_inventory()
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
	var half: Vector2 = GameConfig.PLAYER_SIZE * 0.5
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


func try_pickup_gear(pickup: Node, local_pos: Vector2) -> bool:
	## Вызывается GearPickup: false — предмет остаётся на полу (например, сумка полна).
	if _finished or _paused_game or pickup == null or _player == null:
		return false
	return _pickup_gear_item(pickup, local_pos)


func _pickup_gear_item(pickup: Node, local_pos: Vector2) -> bool:
	if _player == null or pickup == null:
		return false
	var item: Dictionary = pickup.get_gear() if pickup.has_method("get_gear") else {}
	if item.is_empty():
		return false
	if not _player.bag.add(item):
		notify("Сумка полна")
		return false
	var item_name: String = str(item.get("name", ""))
	var rarity_id: String = str(item.get("rarity", "common"))
	notify("%s (%s) в сумме" % [item_name, GearDefs.rarity_short(rarity_id)])
	if _player.auto_equip:
		var free_slot: String = _player.equipment.free_slot_for(item)
		if free_slot != "":
			_player.equipment.equip(int(item.get("id", -1)), free_slot)
	fx_play("pickup_relic", local_pos)
	_refresh_hud()
	_refresh_quick_bar()
	return true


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
		"gear", "weapon":
			_pickup_gear_item(pickup, local_pos)
	_refresh_hud()


func try_buy(price: int, loot_type: String, local_pos: Vector2, weapon_pool: Variant = []) -> bool:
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
	if loot_type == "gear" or loot_type == "weapon":
		if _runtime != null:
			_runtime.spawn_random_gear(local_pos + Vector2(0.0, 20.0), weapon_pool, 0.25, true)
		fx_play("pickup_relic", local_pos + Vector2(0.0, -10.0))
		notify("Куплена экипировка!")
	elif loot_type == "relic":
		_stats["relics"] = int(_stats["relics"]) + 1
		fx_play("pickup_relic", local_pos + Vector2(0.0, -10.0))
		notify("Куплена реликвия!")
	else:
		_player.heal(2)
		fx_play("pickup_heal", local_pos + Vector2(0.0, -10.0))
		notify("Куплено лечение!")
	_refresh_hud()
	return true


func _toggle_inventory() -> void:
	if _finished or _paused_game:
		return
	_set_inventory_open(not _inventory_open)


func _set_inventory_open(open: bool) -> void:
	_inventory_open = open and not _finished and not _paused_game
	if _inventory_panel != null:
		_inventory_panel.visible = _inventory_open
		if _inventory_open:
			_inventory_panel._on_resized()
			_inventory_panel._refresh()


func get_inventory_bottom_reserve() -> float:
	if _touch_controls != null and _touch_controls.visible:
		var top_y: float = _touch_controls.top_extent_y()
		if top_y > 0.0:
			return maxf(size.y - top_y, 10.0)
	return 10.0


func _on_inventory_drop_requested(item_id: int, from_equip: bool, slot: String) -> void:
	drop_gear_item(item_id, from_equip, slot)


func _on_inventory_quick_slot_requested(item_id: int, number: int) -> void:
	if _player == null:
		return
	if _player.assign_quick_slot(item_id, number):
		notify("Быстрый слот: %d" % number)
		_refresh_quick_bar()


func drop_gear_item(item_id: int, from_equip: bool, slot: String) -> bool:
	## Выбрасывает предмет из сумки или слота на пол с задержкой подбора 0.6 с.
	if _runtime == null or _player == null or _finished or _paused_game:
		return false
	var item: Dictionary = _player.equipment.get_slot(slot) if from_equip else _player.bag.get_item(item_id)
	if item.is_empty():
		return false
	var drop_pos: Vector2 = _player.position + Vector2(-22.0 * float(_player.facing), -8.0)
	var node: Node = _runtime.spawn_gear_pickup(item, drop_pos, 0.6, true)
	if node == null:
		notify("Слишком много предметов на полу")
		return false
	if from_equip:
		_player.equipment.drop_slot(slot)
	else:
		_player.bag.remove(item_id)
	notify("Выброшено: %s" % str(item.get("name", "")))
	_refresh_hud()
	_refresh_quick_bar()
	return true


func on_checkpoint(local_pos: Vector2) -> void:
	if _finished:
		return
	_respawn_pos = local_pos
	_player.heal(1)
	notify("Костёр зажжён")
	_refresh_hud()


var _transition_cooldown: float = 0.0

func try_transition(side: String) -> void:
	if _finished or _paused_game or _player == null or _arena_locked:
		return
	if _transition_cooldown > 0.0:
		return
	var opposite: String = _opposite_side(side)
	var target_cell: Variant = _room.get_connector_cell(opposite)
	if not (target_cell is Vector2i):
		# Если противоположной двери нет, просто подтолкнуть игрока внутрь.
		_target_push_inside(side)
		return
	var cell: Vector2i = target_cell
	var target_pos: Vector2 = GameConfig.cell_to_center(cell)
	# Смещение внутрь комнаты, чтобы не сработал переход сразу.
	var inward: Vector2 = Vector2.ZERO
	match opposite:
		"left": inward = Vector2(GameConfig.CELL_SIZE, 0.0)
		"right": inward = Vector2(-GameConfig.CELL_SIZE, 0.0)
		"top": inward = Vector2(0.0, GameConfig.CELL_SIZE)
		"bottom": inward = Vector2(0.0, -GameConfig.CELL_SIZE)
	_player.position = target_pos + inward
	_player.velocity = Vector2.ZERO
	_transition_cooldown = TRANSITION_COOLDOWN
	fx_play("pickup_coin", _player.position)


func _opposite_side(side: String) -> String:
	match side:
		"left": return "right"
		"right": return "left"
		"top": return "bottom"
		"bottom": return "top"
	return side


func _target_push_inside(side: String) -> void:
	var cell_size: float = float(GameConfig.CELL_SIZE)
	match side:
		"left": _player.position.x += cell_size
		"right": _player.position.x -= cell_size
		"top": _player.position.y += cell_size
		"bottom": _player.position.y -= cell_size
	_player.velocity = Vector2.ZERO
	_transition_cooldown = TRANSITION_COOLDOWN


func on_exit_reached(portal: Node = null) -> void:
	if _finished or _paused_game or _arena_locked:
		return
	var exit_pos: Vector2 = _player.position if _player != null else Vector2.ZERO
	fx_play("exit_reach", exit_pos)
	var target_type: String = "next"
	var target_file: String = ""
	var entry_point: String = ""
	var completes: bool = true
	if portal != null and ("props" in portal):
		var p: Dictionary = portal.props
		target_type = str(p.get("target_type", target_type))
		target_file = str(p.get("target_file", target_file))
		entry_point = str(p.get("entry_point", entry_point))
		completes = bool(p.get("completes", completes))
	if target_type == "map" or target_type == "room":
		pending_transition = {
			"target_type": target_type,
			"target_file": target_file,
			"entry_point": entry_point,
			"completes": completes,
		}
		_close_to_editor()
		return
	_finish(true, "Комната пройдена!")


func start_boss_intro(boss: Node, duration: float, display_name: String) -> void:
	_arena_locked = true
	_boss_show_bar = true
	# min_size check.
	if boss != null and "def" in boss:
		var d0: Variant = boss.get("def")
		if d0 is Dictionary:
			var bd0: Variant = (d0 as Dictionary).get("boss", {})
			if bd0 is Dictionary:
				var arena0: Variant = (bd0 as Dictionary).get("arena", {})
				if arena0 is Dictionary:
					var min_size: Variant = (arena0 as Dictionary).get("min_size", [0, 0])
					if min_size is Array and min_size.size() >= 2 and _room != null:
						if _room.width < int(min_size[0]) or _room.height < int(min_size[1]):
							push_warning("Boss arena room smaller than min_size %s" % str(min_size))
	if boss != null and "def" in boss:
		var d: Variant = boss.get("def")
		if d is Dictionary:
			var bd: Variant = (d as Dictionary).get("boss", {})
			if bd is Dictionary:
				_boss_show_bar = bool((bd as Dictionary).get("show_bar", true))
	_boss_intro_remaining = maxf(duration, 0.1)
	_boss_intro_name = display_name
	if _player != null:
		_player.set_input_enabled(false)
	if _touch_controls != null:
		_touch_controls.set_active(false)
	# Bar is shown only after intro ends; keep hidden during intro.
	if _boss_bar != null:
		_boss_bar.visible = false
	if _boss_name_label != null:
		_boss_name_label.text = display_name
	notify("%s появляется!" % display_name)

func on_boss_killed(_boss: Node) -> void:
	_arena_locked = false
	if _boss_bar != null:
		_boss_bar.visible = false
	if _player != null:
		_player.set_input_enabled(true)
	_refresh_touch_visibility()

func _find_boss() -> Node:
	if _runtime == null:
		return null
	for child in _runtime.get_children():
		if child is Creature and bool(child.get("_is_boss")):
			return child
	return null

func on_enemy_killed(local_pos: Vector2) -> void:
	_stats["kills"] = int(_stats["kills"]) + 1
	_add_shake(GameConfig.FX_SHAKE_WEAK)
	_apply_hitstop(GameConfig.FX_HITSTOP_TIME * 0.6)
	# Артефакт heal_on_kill лечит на 1 HP за убийство.
	if _player != null and _player.has_gear_effect("heal_on_kill"):
		if _player.heal(1):
			fx_play("pickup_heal", local_pos)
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
	_refresh_weapon_hud()


func _background_parallax() -> Vector2:
	## Нормированный сдвиг фона от положения игрока: дальний слой идёт медленнее.
	if _room == null or _player == null or not is_instance_valid(_player):
		return Vector2.ZERO
	var world: Vector2 = RoomRenderer.world_size(_room)
	if world.x <= 0.0 or world.y <= 0.0:
		return Vector2.ZERO
	var center: Vector2 = world * 0.5
	# Сдвиг камеры: фон отстаёт от игрока (правильный параллакс),
	# поэтому берём позицию игрока со знаком минус.
	return Vector2(
		clampf(-( _player.position.x - center.x) / maxf(center.x, 1.0), -1.0, 1.0),
		clampf(-( _player.position.y - center.y) / maxf(center.y, 1.0), -1.0, 1.0)
	)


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
	return "   ".join(PackedStringArray(parts))


func _finish_stats_text(won: bool) -> String:
	var lines: Array = []
	if won:
		lines.append("Комната пройдена.")
	else:
		lines.append("HP закончились. Попробуйте ещё раз.")
	lines.append("Монеты: %d   ·   Реликвии: %d   ·   Врагов побеждено: %d" % [
		int(_stats.get("coins", 0)), int(_stats.get("relics", 0)), int(_stats.get("kills", 0)),
	])
	lines.append("Время: %s" % _format_time(float(_stats.get("time", 0.0))))
	return "\n".join(lines)


func _format_time(seconds_value: float) -> String:
	var total: int = maxi(0, int(seconds_value))
	var minutes: int = int(floor(float(total) / 60.0))
	return "%d:%02d" % [minutes, total % 60]


func _on_resized() -> void:
	_layout_room()
	_layout_quick_bar()
	if _inventory_panel != null:
		_inventory_panel._on_resized()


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
	for layer_node in [_terrain_layer, _floor_layer, _runtime, _actors, _fx]:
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
	if _transition_cooldown > 0.0:
		_transition_cooldown = maxf(0.0, _transition_cooldown - delta)
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0 and _toast_label != null:
			_toast_label.visible = false
	if _damage_flash > 0.0:
		_damage_flash = maxf(0.0, _damage_flash - delta * 3.2)
		queue_redraw()
	# Boss intro countdown.
	if _boss_intro_remaining > 0.0:
		_boss_intro_remaining = maxf(0.0, _boss_intro_remaining - delta)
		if _boss_intro_remaining <= 0.0 and _player != null:
			_player.set_input_enabled(true)
			_refresh_touch_visibility()
	# Boss bar update.
	var boss_node: Node = _find_boss()
	# show_bar check.
	_boss_show_bar = true
	if boss_node != null and is_instance_valid(boss_node) and "def" in boss_node:
		var d: Variant = boss_node.get("def")
		if d is Dictionary:
			var boss_data: Variant = (d as Dictionary).get("boss", {})
			if boss_data is Dictionary:
				_boss_show_bar = bool((boss_data as Dictionary).get("show_bar", true))
	if boss_node != null and is_instance_valid(boss_node) and int(boss_node.get("_hp")) > 0:
		# camera zoom from arena.
		_boss_camera_zoom = 1.0
		if "def" in boss_node:
			var dd: Variant = boss_node.get("def")
			if dd is Dictionary:
				var bd: Variant = (dd as Dictionary).get("boss", {})
				if bd is Dictionary:
					var arena: Variant = (bd as Dictionary).get("arena", {})
					if arena is Dictionary:
						_boss_camera_zoom = float((arena as Dictionary).get("camera_zoom", 1.0))
		_zoom_target = _boss_camera_zoom
	var intro_done: bool = _boss_intro_remaining <= 0.0
	if boss_node != null and is_instance_valid(boss_node) and int(boss_node.get("_hp")) > 0 and _boss_show_bar and intro_done:
		if _boss_bar != null:
			_boss_bar.visible = true
		if _boss_name_label != null:
			_boss_name_label.text = str(boss_node.get("_boss_name"))
		if _boss_hp_bar != null:
			var hp: int = int(boss_node.get("_hp"))
			var max_hp: int = maxi(int(boss_node.get("_max_hp")), 1)
			_boss_hp_bar.max_value = float(max_hp)
			_boss_hp_bar.value = float(hp)
			if _boss_hp_tail != null:
				_boss_hp_tail.max_value = float(max_hp)
				# tail lags behind.
				var target_tail: float = float(hp)
				if _boss_tail_hp < target_tail:
					_boss_tail_hp = target_tail
				else:
					_boss_tail_hp = lerpf(_boss_tail_hp, target_tail, clampf(delta * 2.0, 0.0, 1.0))
				_boss_hp_tail.value = _boss_tail_hp
		# Phase change flash.
		var cur_phase: String = str(boss_node.get("_current_phase_id"))
		if _boss_last_phase != "" and cur_phase != _boss_last_phase:
			_boss_flash_timer = 0.4
		_boss_last_phase = cur_phase
		if _boss_flash_timer > 0.0:
			_boss_flash_timer = maxf(0.0, _boss_flash_timer - delta)
			var flash: float = _boss_flash_timer / 0.4
			if _boss_hp_bar != null:
				_boss_hp_bar.modulate = Color(1.0, 1.0 - 0.3 * flash, 1.0 - 0.3 * flash, 1.0)
		else:
			if _boss_hp_bar != null:
				_boss_hp_bar.modulate = Color.WHITE
		# Fill color from phase tint.
		if _boss_hp_bar != null:
			var tint: Color = Color.WHITE
			if "_phase_tint" in boss_node:
				tint = boss_node.get("_phase_tint")
			_boss_hp_bar.modulate = _boss_hp_bar.modulate * Color(1,1,1,1)  # keep flash
			# set bar fill color via theme? Use self_modulate? Instead set modulate tint base.
			_boss_hp_bar.self_modulate = tint
		if _boss_phase_ticks.is_empty() and _boss_hp_bar != null:
			var phases: Variant = null
			if "def" in boss_node:
				var d2: Variant = boss_node.get("def")
				if d2 is Dictionary:
					phases = (d2 as Dictionary).get("phases", [])
			if phases is Array:
				for p in (phases as Array):
					if not (p is Dictionary):
						continue
					var hb: float = float((p as Dictionary).get("hp_below", 0.0))
					if hb <= 0.0 or hb >= 0.999:
						continue
					var tick := ColorRect.new()
					tick.color = Color(1.0, 1.0, 1.0, 0.8)
					tick.anchor_left = hb
					tick.anchor_right = hb
					tick.anchor_top = 0.0
					tick.anchor_bottom = 1.0
					tick.offset_left = -1.5
					tick.offset_right = 1.5
					_boss_hp_bar.add_child(tick)
					_boss_phase_ticks.append(tick)
					# short phase name under tick.
					var pname_tick: String = str((p as Dictionary).get("name", (p as Dictionary).get("id", "")))
					var tlabel: Label = UiKit.label(pname_tick, 10, GamePalette.TEXT_MUTED, true)
					tlabel.anchor_left = hb
					tlabel.anchor_right = hb
					tlabel.anchor_top = 1.0
					tlabel.anchor_bottom = 1.0
					tlabel.offset_left = -40.0
					tlabel.offset_right = 40.0
					tlabel.offset_top = 2.0
					tlabel.offset_bottom = 16.0
					tlabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					_boss_hp_bar.add_child(tlabel)
					_boss_phase_ticks.append(tlabel)
		if _boss_phase_label != null:
			var pname: String = str(boss_node.get("_current_phase_name"))
			if pname == "":
				pname = str(boss_node.get("_current_phase_id"))
			_boss_phase_label.text = "Фаза: %s" % pname
	else:
		for t in _boss_phase_ticks:
			if is_instance_valid(t):
				t.queue_free()
		_boss_phase_ticks.clear()
		if _boss_bar != null:
			_boss_bar.visible = false
		_boss_tail_hp = 1.0
		_boss_last_phase = ""
		_zoom_target = 1.0
		if _arena_locked and boss_node == null:
			_arena_locked = false
	if _shake_time > 0.0 and screen_shake_enabled:
		_shake_time = maxf(0.0, _shake_time - delta)
		var falloff: float = _shake_time / 0.18
		_shake_offset = Vector2(_fx_rng.randf_range(-1.0, 1.0), _fx_rng.randf_range(-1.0, 1.0)) * _shake_strength * falloff
	elif not _shake_offset.is_zero_approx():
		_shake_offset = Vector2.ZERO
		_shake_strength = 0.0
	if _room != null and _player != null and is_instance_valid(_player):
		_bg_time += delta
		_zoom_current = lerpf(_zoom_current, _zoom_target, clampf(delta * 3.0, 0.0, 1.0))
		_update_view(false, delta)
		_tick_fx(delta)
		_refresh_weapon_hud()
		# Автоскролл фона должен обновляться каждый кадр, даже без движения игрока.
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#060a12"))
	if _room == null:
		return
	var view_origin: Vector2 = _applied_view_origin
	BackgroundController.apply_shader(self, BackgroundController.config_for_room(_room), RoomRenderer.world_size(_room))
	draw_set_transform(view_origin, 0.0, Vector2.ONE)
	RoomRenderer.draw_background(self, _room, _background_parallax(), Transform2D(0.0, view_origin), _bg_time)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var room_rect: Rect2 = Rect2(view_origin, RoomRenderer.world_size(_room))
	draw_rect(room_rect.grow(2.0), GamePalette.with_alpha(GamePalette.STROKE, 0.85), false, 2.0)
	if _damage_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.22, 0.18, 0.22 * clampf(_damage_flash, 0.0, 1.0)))
