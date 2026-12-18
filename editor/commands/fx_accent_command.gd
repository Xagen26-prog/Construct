class_name FxAccentCommand
extends EditorCommand
## Акцентный эффект-эмиттер в клетке комнаты (Undo/Redo).
## Пустой after убирает маркер; данные хранятся в RoomData.fx_markers.

var room: RoomData
var cell: Vector2i
var before_fx: String
var after_fx: String


func _init(p_room: RoomData = null, p_cell: Vector2i = Vector2i.ZERO, p_before: String = "", p_after: String = "") -> void:
	room = p_room
	cell = p_cell
	before_fx = p_before
	after_fx = p_after
	label = "Убрать акцент" if after_fx == "" else "Акцент: %s" % FxRegistry.get_preset(after_fx).get("title", after_fx)


func execute() -> void:
	_apply(after_fx)


func undo() -> void:
	_apply(before_fx)


func _apply(fx_id: String) -> void:
	if room == null:
		return
	if fx_id == "":
		room.fx_markers.erase(cell)
	else:
		room.fx_markers[cell] = fx_id
