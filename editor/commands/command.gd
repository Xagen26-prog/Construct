class_name EditorCommand
extends RefCounted
## Базовая команда Undo/Redo.
## Наследники меняют RoomData в execute() и возвращают её в прежнее состояние в undo().

var label: String = "Действие"


func execute() -> void:
	pass


func undo() -> void:
	pass
