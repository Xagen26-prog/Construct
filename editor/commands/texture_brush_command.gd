class_name TextureBrushCommand
extends EditorCommand

var room: RoomData
var before: Array
var after: Array

func _init(p_room: RoomData, p_before: Array, p_after: Array) -> void:
	room = p_room
	before = p_before.duplicate(true)
	after = p_after.duplicate(true)
	label = "Кисть текстурой"

func execute() -> void:
	if room != null:
		room.texture_stamps = after.duplicate(true)

func undo() -> void:
	if room != null:
		room.texture_stamps = before.duplicate(true)