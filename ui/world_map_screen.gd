class_name WorldMapScreen
extends Control
## Экран карты мира: вид сверху, движение без боя.

signal closed

var _room: RoomData = null
var _runtime: RoomRuntime = null
var _player = null
const _MapPlayerScript = preload("res://entities/map_player.gd")
var _camera: Camera2D = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_runtime = RoomRuntime.new()
	add_child(_runtime)
	_player = _MapPlayerScript.new()
	add_child(_player)
	_camera = Camera2D.new()
	_player.add_child(_camera)
	_camera.enabled = true

func setup(payload: Dictionary) -> void:
	var room_raw: Variant = payload.get("room", null)
	if room_raw is RoomData:
		_room = (room_raw as RoomData).clone()
	else:
		_room = RoomData.new(16, 10, "combat", "map")
	_runtime.build(_room, self, false)
	_player.position = _spawn_position()
	_update_camera_limits()

func _process(_delta: float) -> void:
	if _room == null or _player == null:
		return
	_update_slow()
	_update_camera()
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
	RoomRenderer.draw_background(self, _room)
	RoomRenderer.draw_terrain(self, _room)
	if _player != null:
		draw_circle(_player.position, 10.0, Color(0.18, 0.83, 0.75, 1.0))
		draw_arc(_player.position, 10.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.8), 2.0)

func _update_camera() -> void:
	if _camera == null or _room == null:
		return
	_camera.position = Vector2.ZERO
	var world: Vector2 = RoomRenderer.world_size(_room)
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = int(world.x)
	_camera.limit_bottom = int(world.y)

func _update_camera_limits() -> void:
	_update_camera()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		closed.emit()
