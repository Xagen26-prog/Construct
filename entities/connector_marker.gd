extends Node2D
## Сцена маркера двери для реестра. В редакторе маркеры рисует ItemVisuals,
## в runtime они не создаются: RoomRuntime строит зоны перехода сам.

@export var side: String = "right"


func apply_props(_props: Dictionary) -> void:
	pass


func _draw() -> void:
	var color: Color = Color("#60a5fa")
	draw_rect(Rect2(-18.0, -22.0, 36.0, 44.0), Color(color.r, color.g, color.b, 0.22))
	draw_rect(Rect2(-18.0, -22.0, 36.0, 44.0), color, false, 2.5)
	var direction: Vector2 = Vector2.RIGHT
	if side == "left":
		direction = Vector2.LEFT
	elif side == "top":
		direction = Vector2.UP
	elif side == "bottom":
		direction = Vector2.DOWN
	var tip: Vector2 = direction * 12.0
	var left: Vector2 = direction.rotated(2.3) * 8.0
	var right: Vector2 = direction.rotated(-2.3) * 8.0
	draw_line(left, tip, color.lightened(0.35), 3.5)
	draw_line(right, tip, color.lightened(0.35), 3.5)
