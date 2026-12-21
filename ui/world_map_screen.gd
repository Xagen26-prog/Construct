class_name WorldMapScreen
extends Control
## Экран карты мира: вид сверху, движение без боя.

signal closed

var _room: RoomData = null
var _runtime: RoomRuntime = null
var _player = null
var _camera_pos: Vector2 = Vector2.ZERO
const _MapPlayerScript = preload("res://entities/map_player.gd")
var _campaign = null
var _hud: PanelContainer = null
var _hp_label: Label = null
var _coins_label: Label = null
var _relics_label: Label = null
var _room_label: Label = null
var _spawn: Vector2 = Vector2.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process_mode(Node.PROCESS_MODE_ALWAYS)
	set_process(true)
	_runtime = RoomRuntime.new()
	add_child(_runtime)
	_player = _MapPlayerScript.new()
	add_child(_player)
	_campaign = preload("res://core/campaign_state.gd").new()
	_build_hud()

func setup(payload: Dictionary) -> void:
	var room_raw: Variant = payload.get("room", null)
	if room_raw is RoomData:
		_room = (room_raw as RoomData).clone()
	else:
		_room = RoomData.new(16, 10, "combat", "map")
	_runtime.build(_room, self, false)
	_player.position = _spawn_position()
	_spawn = _player.position
	_camera_pos = _player.position
	_update_camera(0.0)
	if _room_label != null and _room != null:
		_room_label.text = str(_room.name)

func _process(delta: float) -> void:
	if _room == null or _player == null:
		return
	_update_slow()
	_update_camera(delta)
	if _hp_label != null and _campaign != null:
		_hp_label.text = "HP: %d/%d" % [_campaign.hp, _campaign.max_hp]
		_coins_label.text = "Монеты: %d" % _campaign.coins
	queue_redraw()

func _spawn_position() -> Vector2:
	if _room == null:
		return Vector2.ZERO
	var spawn_cell: Variant = _room.get_spawn_cell() if _room.has_method("get_spawn_cell") else null
	# map_start marker may be used; fallback to first map_start object
	if spawn_cell == null:
		for row in _room.get_ordered_entries(GameConfig.LAYER_OBJECTS):
			if str(row.entry.id) == "map_start":
				spawn_cell = row.cell
				break
	if spawn_cell is Vector2i:
		return GameConfig.cell_to_center(spawn_cell)
	return Vector2(2.0 * GameConfig.CELL_SIZE, 2.0 * GameConfig.CELL_SIZE)

func _update_slow() -> void:
	if _room == null:
		return
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var cell: Vector2i = Vector2i(int(floor(_player.position.x / cell_size)), int(floor(_player.position.y / cell_size)))
	var entry: Variant = _room.get_entry(GameConfig.LAYER_TERRAIN, cell)
	var factor: float = 1.0
	if entry is Dictionary:
		var id: String = str(entry.get("id", ""))
		if Registry.effect_of(id) == "slow":
			factor = float(entry.get("props", {}).get("speed_factor", 0.6))
	_player.apply_slow_factor(factor)

func _draw() -> void:
	if _room == null:
		return
	var viewport: Vector2 = size
	if viewport == Vector2.ZERO:
		viewport = Vector2(1280.0, 720.0)
	var offset: Vector2 = viewport * 0.5 - _camera_pos
	draw_set_transform(offset, 0.0, Vector2.ONE)
	RoomRenderer.draw_background(self, _room)
	RoomRenderer.draw_terrain(self, _room)
	if _player != null:
		draw_circle(_player.position, 10.0, Color(0.18, 0.83, 0.75, 1.0))
		draw_arc(_player.position, 10.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.8), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _update_camera(delta: float) -> void:
	if _room == null or _player == null:
		return
	var world: Vector2 = RoomRenderer.world_size(_room)
	var viewport: Vector2 = size
	if viewport == Vector2.ZERO:
		viewport = Vector2(1280.0, 720.0)
	var half: Vector2 = viewport * 0.5
	var desired: Vector2 = _player.position
	desired.x = clampf(desired.x, half.x, maxf(half.x, world.x - half.x))
	desired.y = clampf(desired.y, half.y, maxf(half.y, world.y - half.y))
	var speed: float = 1.0
	if delta > 0.0:
		speed = 1.0 - exp(-8.0 * delta)
	_camera_pos = _camera_pos.lerp(desired, speed)

func _update_camera_limits() -> void:
	_update_camera(0.0)

func _build_hud() -> void:
	_hud = PanelContainer.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hud.custom_minimum_size = Vector2(0.0, 52.0)
	add_child(_hud)
	var hbox: HBoxContainer = HBoxContainer.new()
	_hud.add_child(hbox)
	_room_label = Label.new()
	_room_label.text = "Карта"
	hbox.add_child(_room_label)
	_hp_label = Label.new()
	_hp_label.text = "HP: %d/%d" % [_campaign.hp, _campaign.max_hp]
	hbox.add_child(_hp_label)
	_coins_label = Label.new()
	_coins_label.text = "Монеты: %d" % _campaign.coins
	hbox.add_child(_coins_label)
	_relics_label = Label.new()
	_relics_label.text = "Реликвии: 0"
	hbox.add_child(_relics_label)
	var bag_button: Button = Button.new()
	bag_button.text = "Сумка"
	bag_button.pressed.connect(func() -> void: pass)
	hbox.add_child(bag_button)
	var restart_button: Button = Button.new()
	restart_button.text = "Заново"
	restart_button.pressed.connect(_on_restart_pressed)
	hbox.add_child(restart_button)
	var pause_button: Button = Button.new()
	pause_button.text = "Пауза"
	pause_button.pressed.connect(func() -> void: closed.emit())
	hbox.add_child(pause_button)


func _on_restart_pressed() -> void:
	if _player != null:
		_player.position = _spawn
		_camera_pos = _player.position


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		closed.emit()
