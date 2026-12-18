class_name BatchCommand
extends EditorCommand
## Пакет изменений клеток.
## changes[i] = {"layer": String, "cell": Vector2i, "before": Dictionary|null, "after": Dictionary|null}
## Одна команда может удалить маркер в старой клетке и поставить его в новую,
## залить прямоугольник или изменить props выбранной детали.

var room: RoomData
var changes: Array = []


func _init(p_room: RoomData = null, p_changes: Array = [], p_label: String = "Изменение") -> void:
	room = p_room
	changes = p_changes
	label = p_label


func execute() -> void:
	if room == null:
		return
	for change in changes:
		_apply(change, "after")


func undo() -> void:
	if room == null:
		return
	for index in range(changes.size() - 1, -1, -1):
		_apply(changes[index], "before")


func is_empty() -> bool:
	return changes.is_empty()


func _apply(change: Dictionary, field: String) -> void:
	var layer_name: String = str(change.get("layer", ""))
	var cell: Vector2i = change.get("cell", Vector2i.ZERO)
	var value: Variant = change.get(field, null)
	if value == null:
		room.remove_entry(layer_name, cell)
	else:
		room.set_entry(layer_name, cell, value)
