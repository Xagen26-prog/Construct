class_name TerrainCommand
extends EditorCommand
## Изменение свободного рельефа комнаты (TerrainBrush) одной командой Undo/Redo.
## before/after — компактные словари {"version", "base", "ops"}.

var room: RoomData
var before_terrain: Dictionary
var after_terrain: Dictionary


func _init(p_room: RoomData = null, p_before: Dictionary = {}, p_after: Dictionary = {}, p_label: String = "Рельеф") -> void:
	room = p_room
	before_terrain = p_before.duplicate(true)
	after_terrain = p_after.duplicate(true)
	label = p_label


func execute() -> void:
	if room != null:
		room.terrain = after_terrain.duplicate(true)


func undo() -> void:
	if room != null:
		room.terrain = before_terrain.duplicate(true)
