class_name FloorLayerNode
extends Node2D
## Слой пола в дереве отрисовки: локальные координаты — пиксели комнаты.
## Родитель ставит position/scale (pan/zoom в редакторе, камера в игре).
## Углы пола прямые: скругление краёв убрано, шейдер не применяется.

var _floor: FloorLayer = null


func set_floor(floor: FloorLayer) -> void:
	_floor = floor
	if material is ShaderMaterial and material.resource_name == TerrainMask.MATERIAL_TAG:
		material = null
	queue_redraw()


func _draw() -> void:
	if _floor != null:
		FloorRenderer.draw(self, _floor)
