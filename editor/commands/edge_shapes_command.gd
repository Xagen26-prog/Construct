class_name EdgeShapesCommand
extends EditorCommand
## Изменение форм края комнаты (RoomData.edge_shapes) одной командой Undo/Redo.
## Формы — массив PackedVector2Array в пикселях комнаты.

var room: RoomData
var before_shapes: Array
var after_shapes: Array


func _init(p_room: RoomData = null, p_before: Array = [], p_after: Array = [], p_label: String = "Форма края") -> void:
	room = p_room
	before_shapes = _copy_shapes(p_before)
	after_shapes = _copy_shapes(p_after)
	label = p_label


func execute() -> void:
	if room != null:
		room.edge_shapes = _copy_shapes(after_shapes)


func undo() -> void:
	if room != null:
		room.edge_shapes = _copy_shapes(before_shapes)


static func _copy_shapes(shapes: Array) -> Array:
	var out: Array = []
	for shape in shapes:
		if shape is PackedVector2Array:
			out.append((shape as PackedVector2Array).duplicate())
	return out
