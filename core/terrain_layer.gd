class_name TerrainLayer
extends Node2D
## Слой платформ с автоматическим скруглением внешних углов рельефа.
## Локальные координаты — пиксели комнаты: родитель ставит position/scale
## (в редакторе это pan/zoom, в игре — сдвиг камеры). Шейдер края получает
## VERTEX в этих же локальных координатах, поэтому скругление всегда совпадает
## с платформами.

var _room: RoomData = null
## В редакторе штампы рисует верхний слой (оверлей), чтобы не было дубля.
var editor_mode: bool = false


func set_room(room: RoomData) -> void:
	_room = room
	TerrainMask.apply_material(self, _room)
	queue_redraw()


func _draw() -> void:
	if _room != null:
		RoomRenderer.draw_terrain(self, _room)
		RoomRenderer.draw_terrain_polygons(self, _room)
		if not editor_mode:
			RoomRenderer.draw_texture_stamps(self, _room)
