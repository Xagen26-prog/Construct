class_name ItemVisuals
extends RefCounted
## Векторные изображения деталей для редактора, ghost и предпросмотра.
## Runtime рисует сущности своими сценами. Новая деталь без своей ветки
## получает общий ромб цвета из реестра — палитра и редактор работают сразу.


static func _c(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * alpha)


static func draw_entry(canvas: CanvasItem, entry: Dictionary, center: Vector2, alpha: float = 1.0) -> void:
	var item_id: String = str(entry.get("id", ""))
	var item: Dictionary = Registry.get_item(item_id)
	if item.is_empty():
		return
	if Registry.is_liquid(item_id):
		_draw_liquid_preview(canvas, item_id, center, alpha)
		return
	if Registry.is_solid_tile(item_id) or Registry.is_one_way(item_id):
		_draw_tile_preview(canvas, item_id, center, alpha)
		return
	if item_id == "map_zone":
		_draw_map_zone_marker(canvas, entry, center, alpha)
		return
	if item_id == "map_decor":
		var decor_props: Dictionary = entry.get("props", {})
		var decor_path: String = str(decor_props.get("image", ""))
		if decor_path != "":
			var decor_tex: Texture2D = BackgroundController._load_texture(decor_path)
			if decor_tex != null and decor_tex.get_width() > 0:
				var decor_size: float = clampf(float(decor_props.get("size", 96)), 16.0, 1024.0)
				var decor_dest: Vector2 = Vector2(decor_size, decor_size * float(decor_tex.get_height()) / float(decor_tex.get_width()))
				var tint_text: String = str(decor_props.get("tint", "#ffffff"))
				var tint: Color = Color(tint_text) if Color.html_is_valid(tint_text) else Color.WHITE
				tint.a *= alpha
				canvas.draw_texture_rect(decor_tex, Rect2(center - decor_dest * 0.5, decor_dest), false, tint)
				return
	match item_id:
		"spikes":
			_draw_spikes(canvas, center, alpha)
		"breakable":
			_draw_breakable(canvas, center, alpha)
		"moving_platform":
			_draw_moving_platform(canvas, center, alpha)
		"walker":
			_draw_walker(canvas, center, alpha, entry)
		"checkpoint":
			_draw_checkpoint(canvas, center, alpha)
		"shop_altar":
			_draw_shop_altar(canvas, center, alpha, str(entry.get("props", {}).get("loot_type", "heal")))
		"exit_portal":
			_draw_portal(canvas, center, alpha)
		"door_left", "door_right", "door_top", "door_bottom":
			_draw_door(canvas, center, alpha, Registry.marker_side(item_id))
		"player_spawn":
			_draw_spawn(canvas, center, alpha)
		"creature":
			_draw_creature(canvas, center, alpha, entry)
		"coin", "heart", "relic":
			_draw_pickup(canvas, center, alpha, item_id)
		"chest":
			_draw_chest(canvas, center, alpha)
		"weapon_pickup":
			_draw_weapon_pickup(canvas, center, alpha, entry)
		"gear_pickup":
			_draw_gear_pickup(canvas, center, alpha, entry)
		"torch", "banner", "crystal":
			_draw_decor(canvas, center, alpha, item_id, entry.get("props", {}))
		_:
			_draw_fallback(canvas, center, alpha, Registry.color_of(item_id))


static func _draw_liquid_preview(canvas: CanvasItem, item_id: String, center: Vector2, alpha: float) -> void:
	var color: Color = Registry.color_of(item_id)
	var rect: Rect2 = Rect2(center - Vector2(22.0, 22.0), Vector2(44.0, 44.0))
	canvas.draw_rect(rect, _c(color, alpha))
	if RoomRenderer.draw_item_texture(canvas, item_id, rect, alpha):
		canvas.draw_rect(rect, _c(color.darkened(0.5), alpha), false, 2.0)
		return
	canvas.draw_rect(Rect2(rect.position, Vector2(44.0, 5.0)), _c(color.lightened(0.40), alpha))
	canvas.draw_line(rect.position + Vector2(0.0, 5.0), rect.position + Vector2(44.0, 5.0), _c(color.lightened(0.62), alpha), 1.5)
	match Registry.effect_of(item_id):
		"lava":
			canvas.draw_line(center + Vector2(-17.0, -6.0), center + Vector2(-4.0, 4.0), _c(Color("#fde047"), alpha), 2.2)
			canvas.draw_line(center + Vector2(-4.0, 4.0), center + Vector2(8.0, -2.0), _c(Color("#fde047"), alpha), 2.2)
			canvas.draw_line(center + Vector2(8.0, -2.0), center + Vector2(18.0, 12.0), _c(Color("#fde047"), alpha), 2.0)
		"acid":
			canvas.draw_arc(center + Vector2(-8.0, 2.0), 4.0, 0.0, TAU, 10, _c(Color("#d9f99d"), alpha), 1.5)
			canvas.draw_arc(center + Vector2(8.0, 10.0), 3.0, 0.0, TAU, 10, _c(Color("#d9f99d"), alpha), 1.5)
		_:
			canvas.draw_arc(center + Vector2(-7.0, 6.0), 4.0, PI, TAU, 8, _c(Color(0.85, 0.95, 1.0), alpha * 0.8), 1.5)
			canvas.draw_arc(center + Vector2(9.0, 12.0), 4.0, PI, TAU, 8, _c(Color(0.85, 0.95, 1.0), alpha * 0.8), 1.5)
	canvas.draw_rect(rect, _c(color.darkened(0.5), alpha), false, 2.0)


static func _draw_tile_preview(canvas: CanvasItem, item_id: String, center: Vector2, alpha: float) -> void:
	var color: Color = Registry.color_of(item_id)
	if Registry.is_solid_tile(item_id):
		var rect: Rect2 = Rect2(center - Vector2(22.0, 22.0), Vector2(44.0, 44.0))
		if RoomRenderer.draw_item_texture(canvas, item_id, rect, alpha):
			canvas.draw_rect(rect, _c(color.darkened(0.5), alpha), false, 2.0)
			return
		canvas.draw_rect(rect, _c(color, alpha))
		canvas.draw_rect(Rect2(rect.position, Vector2(44.0, 4.0)), _c(color.lightened(0.28), alpha))
		canvas.draw_rect(Rect2(rect.position, Vector2(4.0, 44.0)), _c(color.lightened(0.18), alpha))
		canvas.draw_rect(Rect2(rect.position + Vector2(40.0, 0.0), Vector2(4.0, 44.0)), _c(color.darkened(0.34), alpha))
		canvas.draw_rect(Rect2(rect.position + Vector2(0.0, 40.0), Vector2(44.0, 4.0)), _c(color.darkened(0.42), alpha))
		canvas.draw_rect(rect, _c(color.darkened(0.5), alpha), false, 2.0)
	else:
		# Односторонняя платформа: тонкая полоса в верхней части клетки.
		var bar: Rect2 = Rect2(center + Vector2(-23.0, -16.0), Vector2(46.0, 12.0))
		canvas.draw_rect(bar, _c(color, alpha))
		canvas.draw_rect(Rect2(bar.position, Vector2(46.0, 3.0)), _c(color.lightened(0.3), alpha))
		canvas.draw_rect(Rect2(bar.position + Vector2(0.0, 9.0), Vector2(46.0, 3.0)), _c(color.darkened(0.36), alpha))
		canvas.draw_rect(bar, _c(color.darkened(0.5), alpha), false, 2.0)


static func _draw_spikes(canvas: CanvasItem, center: Vector2, alpha: float) -> void:
	canvas.draw_rect(Rect2(center + Vector2(-22.0, 16.0), Vector2(44.0, 8.0)), _c(Color("#475569"), alpha))
	for index in range(4):
		var left_x: float = center.x - 22.0 + float(index) * 11.0
		var y: float = center.y
		var triangle: PackedVector2Array = PackedVector2Array([
			Vector2(left_x + 1.0, y + 16.0),
			Vector2(left_x + 5.5, y - 2.0),
			Vector2(left_x + 10.0, y + 16.0),
		])
		canvas.draw_colored_polygon(triangle, _c(Color("#e2e8f0"), alpha))
		canvas.draw_line(Vector2(left_x + 5.5, y - 2.0), Vector2(left_x + 5.5, y + 12.0), _c(Color("#f87171"), alpha), 2.0)
		canvas.draw_polyline(PackedVector2Array([triangle[0], triangle[1], triangle[2]]), _c(Color("#334155"), alpha), 1.5)


static func _draw_breakable(canvas: CanvasItem, center: Vector2, alpha: float) -> void:
	var base: Color = Color("#c9965a")
	var dark: Color = Color("#7c4f24")
	canvas.draw_rect(Rect2(center - Vector2(22.0, 21.0), Vector2(44.0, 42.0)), _c(base, alpha))
	canvas.draw_rect(Rect2(center - Vector2(22.0, 21.0), Vector2(44.0, 5.0)), _c(base.lightened(0.25), alpha))
	canvas.draw_rect(Rect2(center - Vector2(22.0, 21.0), Vector2(44.0, 42.0)), _c(dark, alpha), false, 2.5)
	canvas.draw_line(center + Vector2(-8.0, -19.0), center + Vector2(-2.0, -7.0), _c(dark, alpha), 2.0)
	canvas.draw_line(center + Vector2(-2.0, -7.0), center + Vector2(-8.0, 3.0), _c(dark, alpha), 2.0)
	canvas.draw_line(center + Vector2(10.0, -19.0), center + Vector2(4.0, -6.0), _c(dark, alpha), 2.0)
	canvas.draw_line(center + Vector2(4.0, -6.0), center + Vector2(10.0, 5.0), _c(dark, alpha), 2.0)


static func _draw_moving_platform(canvas: CanvasItem, center: Vector2, alpha: float) -> void:
	var body_color: Color = Color("#38bdf8")
	var dark: Color = Color("#075985")
	canvas.draw_rect(Rect2(center - Vector2(20.0, 6.0), Vector2(40.0, 12.0)), _c(body_color, alpha))
	canvas.draw_rect(Rect2(center - Vector2(20.0, 6.0), Vector2(40.0, 4.0)), _c(body_color.lightened(0.35), alpha))
	canvas.draw_rect(Rect2(center - Vector2(20.0, 6.0), Vector2(40.0, 12.0)), _c(dark, alpha), false, 2.0)
	canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-27.0, 0.0), center + Vector2(-21.0, -4.0), center + Vector2(-21.0, 4.0)]), _c(Color("#e0f2fe"), alpha))
	canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(27.0, 0.0), center + Vector2(21.0, -4.0), center + Vector2(21.0, 4.0)]), _c(Color("#e0f2fe"), alpha))


static func _draw_walker(canvas: CanvasItem, center: Vector2, alpha: float, entry: Dictionary) -> void:
	var props: Dictionary = entry.get("props", {})
	var resolved: Dictionary = EnemyPresets.resolve_entry(entry)
	var sprite_path: String = str(resolved.get("sprite_path", ""))
	var texture: Texture2D = SpriteLoader.load_texture(sprite_path)
	if texture != null:
		var visual: Dictionary = resolved.get("visual", {})
		var mult: float = clampf(float(visual.get("scale_multiplier", 1.0)), 0.25, 4.0)
		var size: Vector2 = texture.get_size() * mult
		var rect: Rect2 = Rect2(center - size * 0.5, size)
		canvas.draw_texture_rect(texture, rect, false, Color(1.0, 1.0, 1.0, alpha))
		return
	var body_color: Color = Color("#fb7185")
	var palette_hex: String = str((resolved.get("visual", {}) as Dictionary).get("palette_override", ""))
	if palette_hex != "" and Color.html_is_valid(palette_hex):
		body_color = Color.html(palette_hex)
	var dark: Color = body_color.darkened(0.55)
	var direction: String = str(props.get("facing", "left"))
	var dir: float = -1.0 if direction == "left" else 1.0
	canvas.draw_rect(Rect2(center + Vector2(-13.0, 13.0), Vector2(8.0, 6.0)), _c(dark, alpha))
	canvas.draw_rect(Rect2(center + Vector2(5.0, 13.0), Vector2(8.0, 6.0)), _c(dark, alpha))
	canvas.draw_circle(center, 18.0, _c(body_color, alpha))
	canvas.draw_arc(center, 18.0, 0.0, TAU, 28, _c(dark, alpha), 2.5)
	var eye_shift: float = 3.0 * dir
	canvas.draw_circle(center + Vector2(-6.0 + eye_shift, -2.0), 5.0, _c(Color("#fff1f2"), alpha))
	canvas.draw_circle(center + Vector2(7.0 + eye_shift, -2.0), 5.0, _c(Color("#fff1f2"), alpha))
	canvas.draw_circle(center + Vector2(-5.0 + eye_shift * 1.5, -2.0), 2.2, _c(Color("#1f2937"), alpha))
	canvas.draw_circle(center + Vector2(8.0 + eye_shift * 1.5, -2.0), 2.2, _c(Color("#1f2937"), alpha))
	canvas.draw_line(center + Vector2(-11.0 + eye_shift, -8.0), center + Vector2(-2.0 + eye_shift, -6.0), _c(dark, alpha), 2.5)
	canvas.draw_line(center + Vector2(12.0 + eye_shift, -8.0), center + Vector2(3.0 + eye_shift, -6.0), _c(dark, alpha), 2.5)


static func _draw_checkpoint(canvas: CanvasItem, center: Vector2, alpha: float) -> void:
	canvas.draw_line(center + Vector2(-18.0, 21.0), center + Vector2(16.0, 15.0), _c(Color("#78350f"), alpha), 6.0)
	canvas.draw_line(center + Vector2(-16.0, 15.0), center + Vector2(18.0, 21.0), _c(Color("#92400e"), alpha), 6.0)
	canvas.draw_circle(center + Vector2(0.0, 2.0), 22.0, Color(0.98, 0.57, 0.24, 0.14 * alpha))
	canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-12.0, 14.0), center + Vector2(-4.0, -8.0), center + Vector2(0.0, -22.0), center + Vector2(6.0, -6.0), center + Vector2(12.0, 14.0)]), _c(Color("#fb923c"), alpha))
	canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-6.0, 14.0), center + Vector2(-1.0, 0.0), center + Vector2(2.0, -10.0), center + Vector2(5.0, 2.0), center + Vector2(7.0, 14.0)]), _c(Color("#fde047"), alpha))


static func _draw_shop_altar(canvas: CanvasItem, center: Vector2, alpha: float, loot_type: String) -> void:
	var stone: Color = Color("#64748b")
	canvas.draw_rect(Rect2(center + Vector2(-20.0, 12.0), Vector2(40.0, 10.0)), _c(stone, alpha))
	canvas.draw_rect(Rect2(center + Vector2(-20.0, 12.0), Vector2(40.0, 3.0)), _c(Color("#94a3b8"), alpha))
	canvas.draw_rect(Rect2(center + Vector2(-14.0, 2.0), Vector2(28.0, 10.0)), _c(stone.darkened(0.12), alpha))
	var gem: Color = Color("#c084fc") if loot_type == "relic" else Color("#f87171")
	if loot_type == "weapon" or loot_type == "gear":
		gem = Color("#60a5fa")
		canvas.draw_circle(center + Vector2(0.0, -9.0), 20.0, Color(gem.r, gem.g, gem.b, 0.16 * alpha))
		canvas.draw_line(center + Vector2(-10.0, 2.0), center + Vector2(9.0, -16.0), _c(Color("#78350f"), alpha), 4.0)
		canvas.draw_line(center + Vector2(-8.0, 0.0), center + Vector2(10.0, -17.0), _c(Color("#f8fafc"), alpha), 3.0)
		canvas.draw_line(center + Vector2(-8.0, 0.0), center + Vector2(10.0, -17.0), _c(gem, alpha), 1.4)
		canvas.draw_line(center + Vector2(-14.0, -3.0), center + Vector2(-5.0, 6.0), _c(Color("#f59e0b"), alpha), 3.0)
		return
	if loot_type == "relic":
		canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -24.0), center + Vector2(12.0, -10.0), center + Vector2(0.0, 2.0), center + Vector2(-12.0, -10.0)]), _c(gem, alpha))
		canvas.draw_line(center + Vector2(-12.0, -10.0), center + Vector2(12.0, -10.0), _c(Color("#f3e8ff"), alpha), 2.0)
	else:
		canvas.draw_circle(center + Vector2(-5.0, -12.0), 7.0, _c(gem, alpha))
		canvas.draw_circle(center + Vector2(5.0, -12.0), 7.0, _c(gem, alpha))
		canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-11.5, -8.0), center + Vector2(11.5, -8.0), center + Vector2(0.0, 3.0)]), _c(gem, alpha))


static func _draw_portal(canvas: CanvasItem, center: Vector2, alpha: float) -> void:
	var teal: Color = Color("#2dd4bf")
	canvas.draw_circle(center, 34.0, Color(teal.r, teal.g, teal.b, 0.10 * alpha))
	canvas.draw_circle(center, 25.0, _c(Color("#0f766e"), alpha))
	canvas.draw_arc(center, 25.0, 0.0, TAU, 32, _c(teal, alpha), 4.0)
	canvas.draw_arc(center, 17.0, 0.0, TAU, 28, _c(Color("#5eead4"), alpha), 3.0)
	canvas.draw_circle(center, 10.0, _c(Color("#042f2e"), alpha))
	canvas.draw_circle(center, 3.5, _c(Color("#ccfbf1"), alpha))


static func _draw_door(canvas: CanvasItem, center: Vector2, alpha: float, side: String) -> void:
	var color: Color = Color("#60a5fa")
	canvas.draw_rect(Rect2(center - Vector2(20.0, 23.0), Vector2(40.0, 46.0)), Color(color.r, color.g, color.b, 0.20 * alpha))
	canvas.draw_rect(Rect2(center - Vector2(20.0, 23.0), Vector2(40.0, 46.0)), _c(color, alpha), false, 2.5)
	var direction: Vector2 = Vector2.RIGHT
	if side == "left":
		direction = Vector2.LEFT
	elif side == "top":
		direction = Vector2.UP
	elif side == "bottom":
		direction = Vector2.DOWN
	var tip: Vector2 = center + direction * 13.0
	var left: Vector2 = center + direction.rotated(2.3) * 9.0
	var right: Vector2 = center + direction.rotated(-2.3) * 9.0
	canvas.draw_line(left, tip, _c(color.lightened(0.4), alpha), 4.0)
	canvas.draw_line(right, tip, _c(color.lightened(0.4), alpha), 4.0)


static func _draw_spawn(canvas: CanvasItem, center: Vector2, alpha: float) -> void:
	var color: Color = Color("#4ade80")
	canvas.draw_circle(center, 20.0, Color(color.r, color.g, color.b, 0.16 * alpha))
	canvas.draw_arc(center, 20.0, 0.0, TAU, 28, _c(color, alpha), 3.0)
	canvas.draw_circle(center + Vector2(0.0, -4.0), 5.0, _c(color.lightened(0.45), alpha))
	canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-10.0, 12.0), center + Vector2(-6.0, 3.0), center + Vector2(6.0, 3.0), center + Vector2(10.0, 12.0)]), _c(color.lightened(0.35), alpha))


static func _draw_pickup(canvas: CanvasItem, center: Vector2, alpha: float, kind: String) -> void:
	match kind:
		"coin":
			canvas.draw_circle(center, 13.0, _c(Color("#fbbf24"), alpha))
			canvas.draw_arc(center, 13.0, 0.0, TAU, 24, _c(Color("#92400e"), alpha), 2.0)
			canvas.draw_arc(center, 8.0, 0.0, TAU, 20, _c(Color("#fef3c7"), alpha), 2.0)
			canvas.draw_line(center + Vector2(0.0, -5.0), center + Vector2(0.0, 5.0), _c(Color("#fef3c7"), alpha), 2.5)
		"heart":
			var red: Color = _c(Color("#f87171"), alpha)
			canvas.draw_circle(center + Vector2(-5.0, -3.0), 7.0, red)
			canvas.draw_circle(center + Vector2(5.0, -3.0), 7.0, red)
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-11.5, 1.0), center + Vector2(11.5, 1.0), center + Vector2(0.0, 13.0)]), red)
		"relic":
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -14.0), center + Vector2(11.0, -3.0), center + Vector2(0.0, 14.0), center + Vector2(-11.0, -3.0)]), _c(Color("#c084fc"), alpha))
			canvas.draw_polyline(PackedVector2Array([center + Vector2(0.0, -14.0), center + Vector2(11.0, -3.0), center + Vector2(0.0, 14.0), center + Vector2(-11.0, -3.0), center + Vector2(0.0, -14.0)]), _c(Color("#581c87"), alpha), 2.0)
			canvas.draw_line(center + Vector2(-11.0, -3.0), center + Vector2(11.0, -3.0), _c(Color("#f3e8ff"), alpha), 1.5)


static func _draw_chest(canvas: CanvasItem, center: Vector2, alpha: float) -> void:
	var wood: Color = Color("#b45309")
	var gold: Color = Color("#fbbf24")
	var outline: Color = Color("#78350f")
	canvas.draw_rect(Rect2(center + Vector2(-20.0, -14.0), Vector2(40.0, 13.0)), _c(wood.lightened(0.12), alpha))
	canvas.draw_rect(Rect2(center + Vector2(-20.0, 0.0), Vector2(40.0, 18.0)), _c(wood, alpha))
	canvas.draw_rect(Rect2(center + Vector2(-20.0, -14.0), Vector2(40.0, 32.0)), _c(outline, alpha), false, 2.5)
	canvas.draw_line(center + Vector2(-20.0, 0.0), center + Vector2(20.0, 0.0), _c(outline, alpha), 2.5)
	canvas.draw_rect(Rect2(center + Vector2(-5.0, -5.0), Vector2(10.0, 11.0)), _c(gold, alpha))
	canvas.draw_rect(Rect2(center + Vector2(-5.0, -5.0), Vector2(10.0, 11.0)), _c(outline, alpha), false, 2.0)


static func _draw_weapon_pickup(canvas: CanvasItem, center: Vector2, alpha: float, entry: Dictionary) -> void:
	var data: Dictionary = WeaponDefs.resolve(entry.get("props", {}))
	var color: Color = data.get("color", Color("#cbd5e1")) if data.get("color", null) is Color else Color("#cbd5e1")
	canvas.draw_circle(center, 22.0, Color(color.r, color.g, color.b, 0.16 * alpha))
	canvas.draw_arc(center, 22.0, 0.0, TAU, 24, _c(color, alpha), 2.0)
	var ink: Color = _c(Color("#f8fafc"), alpha)
	match str(data.get("type", "sword")):
		"spear":
			canvas.draw_line(center + Vector2(-16.0, 12.0), center + Vector2(12.0, -10.0), _c(Color("#b45309"), alpha), 3.0)
			canvas.draw_line(center + Vector2(-14.0, 10.0), center + Vector2(13.0, -11.0), _c(color, alpha), 1.5)
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(18.0, -14.0), center + Vector2(8.0, -12.0), center + Vector2(12.0, -4.0)]), ink)
		"bow":
			canvas.draw_arc(center + Vector2(4.0, 0.0), 14.0, -1.45, 1.45, 16, _c(color, alpha), 3.0)
			canvas.draw_arc(center + Vector2(4.0, 0.0), 14.0, -1.45, 1.45, 16, ink, 1.3)
			canvas.draw_line(center + Vector2(2.0, -13.0), center + Vector2(-8.0, 0.0), _c(Color("#e2e8f0"), alpha), 1.5)
			canvas.draw_line(center + Vector2(2.0, 13.0), center + Vector2(-8.0, 0.0), _c(Color("#e2e8f0"), alpha), 1.5)
			canvas.draw_line(center + Vector2(-8.0, 0.0), center + Vector2(14.0, 0.0), ink, 1.8)
		_:
			canvas.draw_line(center + Vector2(-10.0, 10.0), center + Vector2(11.0, -11.0), _c(Color("#78350f"), alpha), 4.0)
			canvas.draw_line(center + Vector2(-8.0, 8.0), center + Vector2(12.0, -12.0), ink, 3.0)
			canvas.draw_line(center + Vector2(-8.0, 8.0), center + Vector2(12.0, -12.0), _c(color, alpha), 1.5)
			canvas.draw_line(center + Vector2(-15.0, 4.0), center + Vector2(-4.0, 15.0), _c(Color("#78350f"), alpha), 3.0)


static func draw_gear_icon(canvas: CanvasItem, item: Dictionary, center: Vector2, radius: float = 20.0, alpha: float = 1.0) -> void:
	## Простой образ на тип слота; цвет — по редкости предмета.
	if item.is_empty():
		return
	var slot_type: String = str(item.get("slot_type", "melee"))
	var subtype: String = str(item.get("subtype", ""))
	var color: Color = GearDefs.rarity_color(str(item.get("rarity", "common")))
	var ink: Color = Color("#f8fafc")
	var wood: Color = Color("#b45309")
	var s: float = radius / 20.0
	match slot_type:
		"melee":
			if subtype == "spear":
				canvas.draw_line(center + Vector2(-16.0, 14.0) * s, center + Vector2(11.0, -10.0) * s, _c(wood, alpha), maxf(3.0 * s, 2.0))
				canvas.draw_line(center + Vector2(-14.0, 12.0) * s, center + Vector2(12.0, -11.0) * s, _c(color, alpha), maxf(1.5 * s, 1.0))
				canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(18.0, -16.0) * s, center + Vector2(7.0, -13.0) * s, center + Vector2(12.0, -6.0) * s]), _c(ink, alpha))
			else:
				canvas.draw_line(center + Vector2(-10.0, 12.0) * s, center + Vector2(11.0, -11.0) * s, _c(Color("#78350f"), alpha), maxf(4.0 * s, 2.5))
				canvas.draw_line(center + Vector2(-8.0, 10.0) * s, center + Vector2(12.0, -12.0) * s, _c(ink, alpha), maxf(3.0 * s, 2.0))
				canvas.draw_line(center + Vector2(-8.0, 10.0) * s, center + Vector2(12.0, -12.0) * s, _c(color, alpha), maxf(1.5 * s, 1.0))
				canvas.draw_line(center + Vector2(-15.0, 5.0) * s, center + Vector2(-4.0, 15.0) * s, _c(Color("#78350f"), alpha), maxf(3.0 * s, 2.0))
		"ranged":
			var bow_center: Vector2 = center + Vector2(4.0, 0.0) * s
			canvas.draw_arc(bow_center, 15.0 * s, -1.45, 1.45, 16, _c(color, alpha), maxf(3.0 * s, 2.0))
			canvas.draw_arc(bow_center, 15.0 * s, -1.45, 1.45, 16, _c(ink, alpha), maxf(1.3 * s, 1.0))
			canvas.draw_line(center + Vector2(2.0, -13.0) * s, center + Vector2(-8.0, 0.0) * s, _c(Color("#e2e8f0"), alpha), maxf(1.5 * s, 1.0))
			canvas.draw_line(center + Vector2(2.0, 13.0) * s, center + Vector2(-8.0, 0.0) * s, _c(Color("#e2e8f0"), alpha), maxf(1.5 * s, 1.0))
			canvas.draw_line(center + Vector2(-8.0, 0.0) * s, center + Vector2(14.0, 0.0) * s, _c(ink, alpha), maxf(1.8 * s, 1.0))
		"helmet":
			canvas.draw_arc(center + Vector2(0.0, 2.0) * s, 14.0 * s, PI, TAU, 18, _c(color, alpha), maxf(4.0 * s, 2.5))
			canvas.draw_line(center + Vector2(-14.0, 2.0) * s, center + Vector2(14.0, 2.0) * s, _c(ink, alpha), maxf(2.5 * s, 1.5))
			canvas.draw_line(center + Vector2(0.0, -12.0) * s, center + Vector2(0.0, 2.0) * s, _c(ink, alpha), maxf(2.0 * s, 1.2))
			canvas.draw_line(center + Vector2(-14.0, 2.0) * s, center + Vector2(-14.0, 12.0) * s, _c(color, alpha), maxf(3.0 * s, 2.0))
			canvas.draw_line(center + Vector2(14.0, 2.0) * s, center + Vector2(14.0, 12.0) * s, _c(color, alpha), maxf(3.0 * s, 2.0))
		"chest":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(-11.0, -14.0) * s, center + Vector2(11.0, -14.0) * s,
				center + Vector2(15.0, -4.0) * s, center + Vector2(12.0, 14.0) * s,
				center + Vector2(-12.0, 14.0) * s, center + Vector2(-15.0, -4.0) * s,
			]), _c(Color(color.r, color.g, color.b, 0.85 * alpha), alpha))
			canvas.draw_line(center + Vector2(-11.0, -14.0) * s, center + Vector2(11.0, -14.0) * s, _c(ink, alpha), maxf(2.0 * s, 1.2))
			canvas.draw_line(center + Vector2(0.0, -14.0) * s, center + Vector2(0.0, 14.0) * s, _c(ink, alpha), maxf(1.5 * s, 1.0))
			canvas.draw_line(center + Vector2(-12.0, 4.0) * s, center + Vector2(12.0, 4.0) * s, _c(Color("#0f172a"), alpha), maxf(2.0 * s, 1.2))
		"gloves":
			canvas.draw_rect(Rect2(center + Vector2(-10.0, -4.0) * s, Vector2(20.0, 16.0) * s), _c(color, alpha))
			for finger in range(4):
				var fx: float = -10.0 + float(finger) * 5.5
				canvas.draw_rect(Rect2(center + Vector2(fx, -15.0) * s, Vector2(4.0, 13.0) * s), _c(color.lightened(0.15), alpha))
			canvas.draw_rect(Rect2(center + Vector2(-15.0, 0.0) * s, Vector2(6.0, 10.0) * s), _c(color.darkened(0.12), alpha))
			canvas.draw_line(center + Vector2(-10.0, 8.0) * s, center + Vector2(10.0, 8.0) * s, _c(ink, alpha), maxf(1.8 * s, 1.0))
		"boots":
			canvas.draw_rect(Rect2(center + Vector2(-7.0, -15.0) * s, Vector2(12.0, 20.0) * s), _c(color, alpha))
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(-7.0, 5.0) * s, center + Vector2(5.0, 5.0) * s,
				center + Vector2(17.0, 9.0) * s, center + Vector2(17.0, 14.0) * s,
				center + Vector2(-7.0, 14.0) * s,
			]), _c(color.darkened(0.15), alpha))
			canvas.draw_line(center + Vector2(-8.0, -14.0) * s, center + Vector2(6.0, -14.0) * s, _c(ink, alpha), maxf(2.2 * s, 1.2))
			canvas.draw_line(center + Vector2(-7.0, 6.0) * s, center + Vector2(16.0, 12.0) * s, _c(ink, alpha), maxf(1.5 * s, 1.0))
		"ring":
			canvas.draw_arc(center, 12.0 * s, 0.0, TAU, 24, _c(color, alpha), maxf(4.0 * s, 2.5))
			canvas.draw_arc(center, 12.0 * s, 0.0, TAU, 24, _c(ink, alpha), maxf(1.2 * s, 1.0))
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -19.0) * s, center + Vector2(6.0, -13.0) * s, center + Vector2(0.0, -7.0) * s, center + Vector2(-6.0, -13.0) * s]), _c(color.lightened(0.35), alpha))
		"artifact":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0.0, -18.0) * s, center + Vector2(6.0, -6.0) * s, center + Vector2(18.0, 0.0) * s,
				center + Vector2(6.0, 6.0) * s, center + Vector2(0.0, 18.0) * s, center + Vector2(-6.0, 6.0) * s,
				center + Vector2(-18.0, 0.0) * s, center + Vector2(-6.0, -6.0) * s,
			]), _c(Color(color.r, color.g, color.b, 0.9 * alpha), alpha))
			canvas.draw_circle(center, 5.0 * s, _c(ink, alpha))
		_:
			canvas.draw_circle(center, 13.0 * s, _c(color, alpha))


static func _draw_gear_pickup(canvas: CanvasItem, center: Vector2, alpha: float, entry: Dictionary) -> void:
	var item: Dictionary = GearDefs.resolve_props(entry.get("props", {}))
	var color: Color = GearDefs.rarity_color(str(item.get("rarity", "common")))
	canvas.draw_circle(center, 22.0, Color(color.r, color.g, color.b, 0.16 * alpha))
	canvas.draw_arc(center, 22.0, 0.0, TAU, 24, _c(color, alpha), 2.0)
	draw_gear_icon(canvas, item, center, 20.0, alpha)


static func _draw_decor(canvas: CanvasItem, center: Vector2, alpha: float, item_id: String, props: Dictionary) -> void:
	match item_id:
		"torch":
			canvas.draw_rect(Rect2(center + Vector2(-3.0, -4.0), Vector2(6.0, 24.0)), _c(Color("#78350f"), alpha))
			canvas.draw_rect(Rect2(center + Vector2(-8.0, 16.0), Vector2(16.0, 5.0)), _c(Color("#475569"), alpha))
			if bool(props.get("lit", true)):
				canvas.draw_circle(center + Vector2(0.0, -14.0), 24.0, Color(0.98, 0.57, 0.24, 0.13 * alpha))
				canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-10.0, -4.0), center + Vector2(-7.0, -18.0), center + Vector2(0.0, -31.0), center + Vector2(7.0, -18.0), center + Vector2(10.0, -4.0)]), _c(Color("#fb923c"), alpha))
				canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-5.0, -5.0), center + Vector2(-2.0, -15.0), center + Vector2(1.0, -22.0), center + Vector2(4.0, -14.0), center + Vector2(6.0, -5.0)]), _c(Color("#fde047"), alpha))
			else:
				canvas.draw_rect(Rect2(center + Vector2(-6.0, -10.0), Vector2(12.0, 8.0)), _c(Color("#334155"), alpha))
		"banner":
			var palette: Dictionary = {"crimson": Color("#dc2626"), "azure": Color("#3b82f6"), "emerald": Color("#10b981")}
			var cloth: Color = palette.get(str(props.get("color", "crimson")), Color("#dc2626"))
			canvas.draw_rect(Rect2(center + Vector2(-3.0, -24.0), Vector2(6.0, 48.0)), _c(Color("#cbd5e1"), alpha))
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(3.0, -22.0), center + Vector2(25.0, -22.0), center + Vector2(25.0, 8.0), center + Vector2(14.0, 0.0), center + Vector2(3.0, 8.0)]), _c(cloth, alpha))
		"crystal":
			var palette: Dictionary = {"cyan": Color("#38bdf8"), "violet": Color("#a78bfa"), "amber": Color("#fbbf24")}
			var gem: Color = palette.get(str(props.get("color", "cyan")), Color("#38bdf8"))
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -27.0), center + Vector2(11.0, -7.0), center + Vector2(0.0, 22.0), center + Vector2(-11.0, -7.0)]), _c(gem, alpha))
			canvas.draw_line(center + Vector2(-11.0, -7.0), center + Vector2(11.0, -7.0), _c(Color(1.0, 1.0, 1.0, 0.75), alpha), 1.5)
			canvas.draw_rect(Rect2(center + Vector2(-20.0, 20.0), Vector2(40.0, 5.0)), _c(Color("#1e293b"), alpha))


static func _draw_creature(canvas: CanvasItem, center: Vector2, alpha: float, entry: Dictionary) -> void:
	var color: Color = Registry.color_of("creature")
	canvas.draw_circle(center, 18.0, _c(color, alpha))
	canvas.draw_arc(center, 18.0, 0.0, TAU, 32, _c(color.darkened(0.45), alpha), 2.5)
	canvas.draw_circle(center, 5.0, _c(Color("#ffffff"), alpha))


static func _draw_fallback(canvas: CanvasItem, center: Vector2, alpha: float, color: Color) -> void:
	## Новая деталь без собственной ветки: цветной ромб с обводкой.
	var diamond: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -17.0),
		center + Vector2(17.0, 0.0),
		center + Vector2(0.0, 17.0),
		center + Vector2(-17.0, 0.0),
	])
	canvas.draw_colored_polygon(diamond, _c(color, alpha))
	canvas.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), _c(color.darkened(0.45), alpha), 2.5)
	canvas.draw_circle(center, 4.5, _c(color.lightened(0.5), alpha))


static func _draw_map_zone_marker(canvas: CanvasItem, entry: Dictionary, center: Vector2, alpha: float) -> void:
	## В редакторе: рамка зоны и значок в её левом верхнем углу (клетка зоны).
	var props: Dictionary = entry.get("props", {})
	var cell_size: float = float(GameConfig.CELL_SIZE)
	var top_left: Vector2 = center - Vector2(cell_size, cell_size) * 0.5
	var rect: Rect2 = Rect2(top_left, Vector2(
		float(maxi(int(props.get("cells_w", 10)), 1)), float(maxi(int(props.get("cells_h", 8)), 1))) * cell_size)
	var line: Color = Color(0.65, 0.55, 0.98, 0.9 * alpha)
	canvas.draw_rect(rect, line, false, 3.0)
	canvas.draw_rect(Rect2(top_left, Vector2(cell_size, cell_size)), Color(0.65, 0.55, 0.98, 0.45 * alpha))
	canvas.draw_rect(Rect2(top_left, Vector2(cell_size, cell_size)), line, false, 2.0)
