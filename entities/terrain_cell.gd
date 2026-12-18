extends Node2D
## Сцена клетки платформы для реестра (предпросмотр и изолированный запуск).
## В комнате статику рисует RoomRenderer, а коллизии строит RoomRuntime.

@export var item_id: String = "stone"


func set_item_id(id: String) -> void:
	item_id = id
	queue_redraw()


func apply_props(_props: Dictionary) -> void:
	queue_redraw()


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	var base: Color = Registry.color_of(item_id)
	if Registry.is_one_way(item_id):
		draw_rect(Rect2(-24.0, -16.0, 48.0, 12.0), base)
		draw_rect(Rect2(-24.0, -16.0, 48.0, 4.0), base.lightened(0.25))
		draw_rect(Rect2(-24.0, -16.0, 48.0, 12.0), base.darkened(0.4), false, 2.0)
		return
	draw_rect(Rect2(-24.0, -24.0, 48.0, 48.0), base)
	draw_rect(Rect2(-24.0, -24.0, 48.0, 4.0), base.lightened(0.25))
	draw_rect(Rect2(-24.0, 18.0, 48.0, 6.0), base.darkened(0.3))
	draw_rect(Rect2(-24.0, -24.0, 48.0, 48.0), base.darkened(0.45), false, 2.0)
