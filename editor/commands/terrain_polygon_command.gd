class_name TerrainPolygonCommand
extends EditorCommand
## Команда Undo/Redo для изменений terrain_polygons (создание, резка, правка).
## Хранит снимки массива до и после.

var room: RoomData
var before: Array
var after: Array
var label_text: String = "Полигон"

func _init(p_room: RoomData, p_before: Array, p_after: Array, p_label: String = "Полигон") -> void:
	room = p_room
	before = p_before.duplicate(true)
	after = p_after.duplicate(true)
	label = p_label
	label_text = p_label

func execute() -> void:
	if room != null:
		room.terrain_polygons = after.duplicate(true)

func undo() -> void:
	if room != null:
		room.terrain_polygons = before.duplicate(true)
