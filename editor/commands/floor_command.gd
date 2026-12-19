class_name FloorCommand
extends EditorCommand
## Изменение слоя пола (штрих кисти/ластика/моста, тема, базовый пол, сброс).
## Хранит полные копии FloorLayer до и после, поэтому Undo/Redo всегда точны.

var room: RoomData
var before: FloorLayer
var after: FloorLayer


func _init(p_room: RoomData = null, p_before: FloorLayer = null, p_after: FloorLayer = null, p_label: String = "Пол") -> void:
	room = p_room
	before = p_before.clone() if p_before != null else null
	after = p_after.clone() if p_after != null else null
	label = p_label


func execute() -> void:
	if room != null and after != null:
		room.floor_layer = after.clone()


func undo() -> void:
	if room != null and before != null:
		room.floor_layer = before.clone()
