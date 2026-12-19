class_name FloorLayerNode
extends Node2D
## Слой пола в дереве отрисовки: локальные координаты — пиксели комнаты.
## Родитель ставит position/scale (pan/zoom в редакторе, камера в игре).
## Шейдер скругляет внешние углы клеток пола по карте занятости.

var _floor: FloorLayer = null


func set_floor(floor: FloorLayer) -> void:
	_floor = floor
	TerrainMask.apply_floor_material(self, _floor)
	queue_redraw()


func _draw() -> void:
	if _floor != null:
		FloorRenderer.draw(self, _floor)
