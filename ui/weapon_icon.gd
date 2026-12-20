class_name WeaponIcon
extends Control
## Маленькая векторная иконка оружия для HUD. Цвет — редкость оружия.

var weapon_type: String = ""
var rarity_color: Color = Color("#cbd5e1")


func _ready() -> void:
	custom_minimum_size = Vector2(28.0, 28.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func set_weapon(type_id: String, color: Color) -> void:
	if weapon_type == type_id and rarity_color == color:
		return
	weapon_type = type_id
	rarity_color = color
	queue_redraw()


func _draw() -> void:
	if weapon_type == "":
		return
	var c: Vector2 = size * 0.5
	var ink: Color = Color("#f8fafc")
	var glow: Color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.35)
	draw_circle(c, 13.0, glow)
	match weapon_type:
		"spear":
			draw_line(c + Vector2(-10.0, 9.0), c + Vector2(8.0, -7.0), Color("#b45309"), 3.0)
			draw_line(c + Vector2(-9.0, 8.0), c + Vector2(9.0, -8.0), rarity_color, 1.5)
			draw_colored_polygon(PackedVector2Array([c + Vector2(12.0, -11.0), c + Vector2(5.0, -8.0), c + Vector2(8.0, -3.0)]), ink)
		"bow":
			draw_arc(c + Vector2(3.0, 0.0), 10.5, -1.45, 1.45, 14, rarity_color, 2.5)
			draw_arc(c + Vector2(3.0, 0.0), 10.5, -1.45, 1.45, 14, ink, 1.1)
			draw_line(c + Vector2(1.0, -10.0), c + Vector2(-7.0, 0.0), Color("#e2e8f0"), 1.2)
			draw_line(c + Vector2(1.0, 10.0), c + Vector2(-7.0, 0.0), Color("#e2e8f0"), 1.2)
			draw_line(c + Vector2(-7.0, 0.0), c + Vector2(11.0, 0.0), ink, 1.5)
		_:
			draw_line(c + Vector2(-7.0, 7.0), c + Vector2(8.0, -8.0), Color("#78350f"), 3.5)
			draw_line(c + Vector2(-6.0, 6.0), c + Vector2(9.0, -9.0), ink, 2.2)
			draw_line(c + Vector2(-6.0, 6.0), c + Vector2(9.0, -9.0), rarity_color, 1.1)
			draw_line(c + Vector2(-10.0, 3.0), c + Vector2(-3.0, 10.0), Color("#78350f"), 2.5)
