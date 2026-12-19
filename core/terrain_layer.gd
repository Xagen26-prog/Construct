class_name TerrainLayer
extends Node2D
## Слой платформ с обрезкой по форме края.
## Локальные координаты — пиксели комнаты: родитель ставит position/scale
## (в редакторе это pan/zoom, в игре — сдвиг камеры). Шейдер маски получает
## VERTEX в этих же локальных координатах, поэтому маска всегда совпадает
## с платформами.

var _room: RoomData = null
var _preview: PackedVector2Array = PackedVector2Array()
var _applied_signature: String = "#none"


func set_room(room: RoomData) -> void:
	if room != _room:
		_preview = PackedVector2Array()
	_room = room
	_apply(true)


func set_preview(points: PackedVector2Array) -> void:
	if points == _preview:
		return
	_preview = points.duplicate()
	_apply(false)


func get_preview() -> PackedVector2Array:
	return _preview


func _apply(force: bool) -> void:
	var sig: String = TerrainMask.signature(_room, _preview)
	if not force and sig == _applied_signature:
		return
	_applied_signature = sig
	TerrainMask.apply_material(self, _room, _preview)
	queue_redraw()


func _draw() -> void:
	if _room != null:
		RoomRenderer.draw_terrain(self, _room)
