class_name MetaCommand
extends EditorCommand
## Изменение метаданных комнаты: room_type, biome, name, id.

var room: RoomData
var field: String
var before_value: Variant
var after_value: Variant


func _init(p_room: RoomData = null, p_field: String = "", p_before: Variant = null, p_after: Variant = null, p_label: String = "Метаданные") -> void:
	room = p_room
	field = p_field
	before_value = p_before
	after_value = p_after
	label = p_label


func execute() -> void:
	if room != null:
		room.set_meta_value(field, after_value)


func undo() -> void:
	if room != null:
		room.set_meta_value(field, before_value)
