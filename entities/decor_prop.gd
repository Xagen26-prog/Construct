class_name DecorProp
extends Node2D
## Декор фона: факел, знамя, кристалл. Одна сцена для трёх деталей реестра.
## Вид задаёт set_item_id(item_id), параметры — apply_props(props).

var item_kind: String = "torch"
var lit: bool = true
var color_name: String = "crimson"
var image_texture: Texture2D = null
var image_size: float = 96.0
var image_tint: Color = Color.WHITE


func set_item_id(item_id: String) -> void:
	item_kind = item_id


func _ready() -> void:
	queue_redraw()


func apply_props(props: Dictionary) -> void:
	lit = bool(props.get("lit", true))
	image_texture = null
	if item_kind == "map_decor":
		var image_path: String = str(props.get("image", ""))
		if image_path != "":
			image_texture = BackgroundController._load_texture(image_path)
		image_size = clampf(float(props.get("size", 96)), 16.0, 1024.0)
		var tint_text: String = str(props.get("tint", "#ffffff"))
		image_tint = Color(tint_text) if Color.html_is_valid(tint_text) else Color.WHITE
	match item_kind:
		"banner":
			var raw_banner: String = str(props.get("color", "crimson"))
			color_name = raw_banner if raw_banner == "crimson" or raw_banner == "azure" or raw_banner == "emerald" else "crimson"
		"crystal":
			var raw_crystal: String = str(props.get("color", "cyan"))
			color_name = raw_crystal if raw_crystal == "cyan" or raw_crystal == "violet" or raw_crystal == "amber" else "cyan"
		_:
			color_name = ""
	queue_redraw()


func _draw() -> void:
	if image_texture != null and image_texture.get_width() > 0:
		var ratio: float = float(image_texture.get_height()) / float(image_texture.get_width())
		var dest: Vector2 = Vector2(image_size, image_size * ratio)
		draw_texture_rect(image_texture, Rect2(-dest * 0.5, dest), false, image_tint)
		return
	match item_kind:
		"banner":
			_draw_banner()
		"crystal":
			_draw_crystal()
		_:
			_draw_torch()


func _draw_torch() -> void:
	# Кронштейн и рукоять
	draw_rect(Rect2(-3.0, -4.0, 6.0, 24.0), Color("#78350f"))
	draw_rect(Rect2(-8.0, 16.0, 16.0, 5.0), Color("#475569"))
	if lit:
		draw_circle(Vector2(0.0, -14.0), 24.0, Color(0.98, 0.57, 0.24, 0.13))
		draw_colored_polygon(PackedVector2Array([Vector2(-10.0, -4.0), Vector2(-7.0, -18.0), Vector2(0.0, -31.0), Vector2(7.0, -18.0), Vector2(10.0, -4.0)]), Color("#fb923c"))
		draw_colored_polygon(PackedVector2Array([Vector2(-5.0, -5.0), Vector2(-2.0, -15.0), Vector2(1.0, -22.0), Vector2(4.0, -14.0), Vector2(6.0, -5.0)]), Color("#fde047"))
		draw_circle(Vector2(0.0, -7.0), 4.0, Color("#fff7ed"))
	else:
		draw_rect(Rect2(-6.0, -10.0, 12.0, 8.0), Color("#334155"))


func _draw_banner() -> void:
	var palette: Dictionary = {
		"crimson": Color("#dc2626"),
		"azure": Color("#3b82f6"),
		"emerald": Color("#10b981"),
	}
	var cloth: Color = palette.get(color_name, Color("#dc2626"))
	draw_rect(Rect2(-3.0, -24.0, 6.0, 48.0), Color("#cbd5e1"))
	draw_circle(Vector2(0.0, -25.0), 4.0, Color("#fbbf24"))
	draw_colored_polygon(PackedVector2Array([Vector2(3.0, -22.0), Vector2(25.0, -22.0), Vector2(25.0, 8.0), Vector2(14.0, 0.0), Vector2(3.0, 8.0)]), cloth)
	draw_polyline(PackedVector2Array([Vector2(3.0, -22.0), Vector2(25.0, -22.0), Vector2(25.0, 8.0), Vector2(14.0, 0.0), Vector2(3.0, 8.0), Vector2(3.0, -22.0)]), cloth.darkened(0.35), 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(14.0, -15.0), Vector2(19.0, -6.0), Vector2(9.0, -6.0)]), cloth.lightened(0.55))


func _draw_crystal() -> void:
	var palette: Dictionary = {
		"cyan": Color("#38bdf8"),
		"violet": Color("#a78bfa"),
		"amber": Color("#fbbf24"),
	}
	var gem: Color = palette.get(color_name, Color("#38bdf8"))
	draw_circle(Vector2(0.0, 0.0), 28.0, Color(gem.r, gem.g, gem.b, 0.10))
	# Центральный кристалл и два боковых
	draw_colored_polygon(PackedVector2Array([Vector2(0.0, -27.0), Vector2(11.0, -7.0), Vector2(0.0, 22.0), Vector2(-11.0, -7.0)]), gem)
	draw_polyline(PackedVector2Array([Vector2(0.0, -27.0), Vector2(11.0, -7.0), Vector2(0.0, 22.0), Vector2(-11.0, -7.0), Vector2(0.0, -27.0)]), gem.darkened(0.4), 2.0)
	draw_line(Vector2(-11.0, -7.0), Vector2(11.0, -7.0), Color(1.0, 1.0, 1.0, 0.75), 1.5)
	draw_line(Vector2(0.0, -27.0), Vector2(0.0, 22.0), Color(1.0, 1.0, 1.0, 0.55), 1.5)
	draw_colored_polygon(PackedVector2Array([Vector2(-10.0, 2.0), Vector2(-4.0, 9.0), Vector2(-12.0, 22.0), Vector2(-19.0, 11.0)]), gem.darkened(0.12))
	draw_colored_polygon(PackedVector2Array([Vector2(10.0, 2.0), Vector2(19.0, 11.0), Vector2(12.0, 22.0), Vector2(4.0, 9.0)]), gem.darkened(0.2))
	draw_rect(Rect2(-20.0, 20.0, 40.0, 5.0), Color("#1e293b"))
