extends Node2D
## Сцена маркера спавна игрока для реестра. Runtime использует клетку маркера
## как точку старта, а не создаёт этот узел.


func apply_props(_props: Dictionary) -> void:
	pass


func _draw() -> void:
	var color: Color = Color("#4ade80")
	draw_circle(Vector2.ZERO, 20.0, Color(color.r, color.g, color.b, 0.16))
	draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 28, color, 3.0)
	draw_circle(Vector2(0.0, -4.0), 5.0, color.lightened(0.45))
	draw_colored_polygon(PackedVector2Array([Vector2(-10.0, 12.0), Vector2(-6.0, 3.0), Vector2(6.0, 3.0), Vector2(10.0, 12.0)]), color.lightened(0.35))
