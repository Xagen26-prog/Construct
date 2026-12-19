class_name FloorRenderer
extends RefCounted
## Отрисовка слоя пола: автотайлинг по 8-соседям (4 стороны + 4 угла),
## верхняя кромка, боковые обрывы, тени внутренних углов и односторонние настилы.
## Работает в пикселях комнаты (tile_size на клетку).

const MASK_N: int = 1
const MASK_E: int = 2
const MASK_S: int = 4
const MASK_W: int = 8
const MASK_NE: int = 16
const MASK_SE: int = 32
const MASK_SW: int = 64
const MASK_NW: int = 128
const TOP_BAND: float = 11.0
const SIDE_BAND: float = 5.0
const BOTTOM_BAND: float = 8.0


static func neighbor_mask(floor: FloorLayer, cell: Vector2i) -> int:
	var mask: int = 0
	if floor.is_floor_present_cell(cell + Vector2i(0, -1)):
		mask |= MASK_N
	if floor.is_floor_present_cell(cell + Vector2i(1, 0)):
		mask |= MASK_E
	if floor.is_floor_present_cell(cell + Vector2i(0, 1)):
		mask |= MASK_S
	if floor.is_floor_present_cell(cell + Vector2i(-1, 0)):
		mask |= MASK_W
	if floor.is_floor_present_cell(cell + Vector2i(1, -1)):
		mask |= MASK_NE
	if floor.is_floor_present_cell(cell + Vector2i(1, 1)):
		mask |= MASK_SE
	if floor.is_floor_present_cell(cell + Vector2i(-1, 1)):
		mask |= MASK_SW
	if floor.is_floor_present_cell(cell + Vector2i(-1, -1)):
		mask |= MASK_NW
	return mask


static func draw(canvas: CanvasItem, floor: FloorLayer) -> void:
	if floor == null:
		return
	# Кэш вида по id пола: общий пол комнаты и отдельные полы клеток.
	var looks: Dictionary = {}
	for y in range(floor.grid_height):
		for x in range(floor.grid_width):
			var cell: Vector2i = Vector2i(x, y)
			if not floor.is_solid(cell):
				continue
			var look_id: String = floor.get_cell_floor(cell)
			if look_id == "":
				look_id = floor.floor_id
			if not looks.has(look_id):
				var resolved: Dictionary = FloorThemes.resolve_look(look_id, floor.theme_id)
				looks[look_id] = {
					"colors": FloorThemes.look_colors(resolved),
					"floor_tex": SpriteLoader.load_texture(str(resolved.get("floor_sprite", ""))),
					"edge_tex": SpriteLoader.load_texture(str(resolved.get("edge_sprite", ""))),
				}
			var look_data: Dictionary = looks[look_id]
			_draw_solid(canvas, floor, cell, neighbor_mask(floor, cell), look_data.colors, look_data.floor_tex, look_data.edge_tex)
	# Свободные плиты пола: размер, угол и положение задаются вручную.
	for raw_piece in floor.pieces:
		if not (raw_piece is Dictionary):
			continue
		var piece: Dictionary = raw_piece
		var piece_look: String = str(piece.get("floor_id", ""))
		if piece_look == "":
			piece_look = floor.floor_id
		if not looks.has(piece_look):
			var piece_resolved: Dictionary = FloorThemes.resolve_look(piece_look, floor.theme_id)
			looks[piece_look] = {
				"colors": FloorThemes.look_colors(piece_resolved),
				"floor_tex": SpriteLoader.load_texture(str(piece_resolved.get("floor_sprite", ""))),
				"edge_tex": SpriteLoader.load_texture(str(piece_resolved.get("edge_sprite", ""))),
			}
		var piece_data: Dictionary = looks[piece_look]
		_draw_piece(canvas, floor, piece, piece_data.colors, piece_data.floor_tex, piece_data.edge_tex)
	for platform in floor.one_way_platforms:
		if platform is Dictionary:
			_draw_one_way(canvas, floor, platform)


static func _hash(x: int, y: int, salt: int = 0) -> int:
	var value: int = (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	return absi(value) % 1000


static func _draw_solid(canvas: CanvasItem, floor: FloorLayer, cell: Vector2i, mask: int, colors: Dictionary, floor_tex: Texture2D = null, edge_tex: Texture2D = null) -> void:
	var s: float = float(floor.tile_size)
	var origin: Vector2 = floor.cell_origin(cell)
	var rect: Rect2 = Rect2(origin, Vector2(s, s))
	var fill: Color = colors.fill if (cell.x + cell.y) % 2 == 0 else colors.fill_alt
	var top: Color = colors.top
	var top_light: Color = colors.top_light
	var side: Color = colors.side
	var side_dark: Color = colors.side_dark
	var outline: Color = colors.outline
	var speck: Color = colors.speck
	var open_n: bool = (mask & MASK_N) == 0
	var open_e: bool = (mask & MASK_E) == 0
	var open_s: bool = (mask & MASK_S) == 0
	var open_w: bool = (mask & MASK_W) == 0
	# Вырезы без кромки: не рисуем кромку/обрыв на стороне, примыкающей к ним.
	if floor.edgeless_holes.has(cell + Vector2i(0, -1)):
		open_n = false
	if floor.edgeless_holes.has(cell + Vector2i(1, 0)):
		open_e = false
	if floor.edgeless_holes.has(cell + Vector2i(0, 1)):
		open_s = false
	if floor.edgeless_holes.has(cell + Vector2i(-1, 0)):
		open_w = false

	# Основная заливка клетки: загруженный спрайт пола или процедурный узор темы.
	if floor_tex != null:
		canvas.draw_texture_rect(floor_tex, rect, false)
		if (cell.x + cell.y) % 2 != 0:
			canvas.draw_rect(rect, Color(0.0, 0.0, 0.0, 0.05))
	else:
		_draw_procedural_fill(canvas, cell, colors, origin, s, rect, fill, outline, speck)

	# Верхняя кромка (трава/камень/кирпич): только если сверху пусто.
	if open_n:
		if edge_tex != null:
			# Загруженная кромка: 48×16 px растягивается на ширину клетки.
			var edge_w: float = maxf(float(edge_tex.get_width()), 1.0)
			var edge_h: float = clampf(s * float(edge_tex.get_height()) / edge_w, 1.0, s)
			canvas.draw_texture_rect(edge_tex, Rect2(origin, Vector2(s, edge_h)), false)
		else:
			canvas.draw_rect(Rect2(origin, Vector2(s, TOP_BAND)), top)
			canvas.draw_rect(Rect2(origin, Vector2(s, 3.0)), top_light)
			canvas.draw_rect(Rect2(origin + Vector2(0.0, TOP_BAND), Vector2(s, 2.0)), Color(outline.r, outline.g, outline.b, 0.42))
			# Зубчики кромки, чтобы край не был идеально прямым.
			var teeth: int = 3
			for index in range(teeth):
				var hx: int = _hash(cell.x, cell.y, 10 + index)
				var tx: float = origin.x + float((hx % maxi(1, int(s) - 10)) + 3)
				var tw: float = 4.0 + float(hx % 4)
				canvas.draw_rect(Rect2(Vector2(tx, origin.y + TOP_BAND), Vector2(tw, 3.0 + float(hx % 3))), Color(top.r, top.g, top.b, 0.9))

	# Боковые обрывы слева и справа.
	if open_w:
		canvas.draw_rect(Rect2(origin, Vector2(SIDE_BAND, s)), side)
		canvas.draw_rect(Rect2(origin, Vector2(2.0, s)), Color(1.0, 1.0, 1.0, 0.08))
		canvas.draw_rect(Rect2(origin + Vector2(SIDE_BAND, 0.0), Vector2(1.5, s)), Color(outline.r, outline.g, outline.b, 0.45))
	if open_e:
		canvas.draw_rect(Rect2(origin + Vector2(s - SIDE_BAND, 0.0), Vector2(SIDE_BAND, s)), side_dark)
		canvas.draw_rect(Rect2(origin + Vector2(s - SIDE_BAND - 1.5, 0.0), Vector2(1.5, s)), Color(outline.r, outline.g, outline.b, 0.45))

	# Нижняя тень открытого низа (в том числе потолки и нависания).
	if open_s:
		canvas.draw_rect(Rect2(origin + Vector2(0.0, s - BOTTOM_BAND), Vector2(s, BOTTOM_BAND)), side_dark)
		canvas.draw_rect(Rect2(origin + Vector2(0.0, s - 2.0), Vector2(s, 2.0)), Color(outline.r, outline.g, outline.b, 0.55))
		canvas.draw_rect(Rect2(origin + Vector2(0.0, s - BOTTOM_BAND - 2.0), Vector2(s, 1.5)), Color(1.0, 1.0, 1.0, 0.08))

	# Внутренние углы: тёмная четверть, когда соседние клетки есть, а диагональ пуста.
	var shade: Color = Color(0.0, 0.0, 0.0, 0.26)
	if (mask & MASK_N) != 0 and (mask & MASK_W) != 0 and (mask & MASK_NW) == 0:
		canvas.draw_rect(Rect2(origin, Vector2(9.0, 9.0)), shade)
	if (mask & MASK_N) != 0 and (mask & MASK_E) != 0 and (mask & MASK_NE) == 0:
		canvas.draw_rect(Rect2(origin + Vector2(s - 9.0, 0.0), Vector2(9.0, 9.0)), shade)
	if (mask & MASK_S) != 0 and (mask & MASK_W) != 0 and (mask & MASK_SW) == 0:
		canvas.draw_rect(Rect2(origin + Vector2(0.0, s - 9.0), Vector2(9.0, 9.0)), shade)
	if (mask & MASK_S) != 0 and (mask & MASK_E) != 0 and (mask & MASK_SE) == 0:
		canvas.draw_rect(Rect2(origin + Vector2(s - 9.0, s - 9.0), Vector2(9.0, 9.0)), shade)


static func _draw_piece(canvas: CanvasItem, floor: FloorLayer, piece: Dictionary, colors: Dictionary, floor_tex: Texture2D = null, edge_tex: Texture2D = null) -> void:
	var s: float = float(floor.tile_size)
	var w: float = maxf(float(piece.get("w", 1.0)), 0.05) * s
	var h: float = maxf(float(piece.get("h", 1.0)), 0.05) * s
	var cx: float = (float(piece.get("x", 0.0)) + float(piece.get("w", 1.0)) * 0.5) * s
	var cy: float = (float(piece.get("y", 0.0)) + float(piece.get("h", 1.0)) * 0.5) * s
	var rect: Rect2 = Rect2(-Vector2(w, h) * 0.5, Vector2(w, h))
	var fill: Color = colors.fill
	var top: Color = colors.top
	var top_light: Color = colors.top_light
	var side: Color = colors.side
	var side_dark: Color = colors.side_dark
	var outline: Color = colors.outline
	var piece_angle_rad: float = deg_to_rad(float(piece.get("angle", 0.0)))
	# Соседи по сторонам плиты (в мировых координатах), чтобы края сливались с общим полом.
	var eps: float = 6.0
	var steps: int = 5
	var solid_left: bool = false
	var solid_right: bool = false
	var solid_top: bool = false
	var solid_bottom: bool = false
	for i in range(steps):
		var t: float = (float(i) / float(steps - 1)) * 2.0 - 1.0 if steps > 1 else 0.0
		var pt_left: Vector2 = Vector2(cx, cy) + Vector2(-w * 0.5 - eps, 0.0).rotated(piece_angle_rad) + Vector2(0.0, 1.0).rotated(piece_angle_rad) * t * (h * 0.5)
		var pt_right: Vector2 = Vector2(cx, cy) + Vector2(w * 0.5 + eps, 0.0).rotated(piece_angle_rad) + Vector2(0.0, 1.0).rotated(piece_angle_rad) * t * (h * 0.5)
		var pt_top: Vector2 = Vector2(cx, cy) + Vector2(0.0, -h * 0.5 - eps).rotated(piece_angle_rad) + Vector2(1.0, 0.0).rotated(piece_angle_rad) * t * (w * 0.5)
		var pt_bottom: Vector2 = Vector2(cx, cy) + Vector2(0.0, h * 0.5 + eps).rotated(piece_angle_rad) + Vector2(1.0, 0.0).rotated(piece_angle_rad) * t * (w * 0.5)
		if floor.is_floor_present_at(pt_left) or floor.edgeless_holes.has(floor.pixel_to_cell(pt_left)):
			solid_left = true
		if floor.is_floor_present_at(pt_right) or floor.edgeless_holes.has(floor.pixel_to_cell(pt_right)):
			solid_right = true
		if floor.is_floor_present_at(pt_top) or floor.edgeless_holes.has(floor.pixel_to_cell(pt_top)):
			solid_top = true
		if floor.is_floor_present_at(pt_bottom) or floor.edgeless_holes.has(floor.pixel_to_cell(pt_bottom)):
			solid_bottom = true
	canvas.draw_set_transform(Vector2(cx, cy), piece_angle_rad, Vector2.ONE)
	# Тень под плитой.
	canvas.draw_rect(Rect2(rect.position + Vector2(1.5, 2.5), rect.size), Color(0.0, 0.0, 0.0, 0.22))
	if floor_tex != null:
		canvas.draw_texture_rect(floor_tex, rect, true)
	else:
		canvas.draw_rect(rect, fill)
	# Верхняя кромка — только если сверху нет пола.
	if not solid_top:
		var top_band: float = minf(minf(TOP_BAND, h * 0.35), s * 0.3)
		if edge_tex != null:
			var edge_w: float = maxf(float(edge_tex.get_width()), 1.0)
			var edge_h: float = clampf(w * float(edge_tex.get_height()) / edge_w, 1.0, h)
			canvas.draw_texture_rect(edge_tex, Rect2(rect.position, Vector2(w, edge_h)), false)
		else:
			canvas.draw_rect(Rect2(rect.position, Vector2(w, top_band)), top)
			canvas.draw_rect(Rect2(rect.position, Vector2(w, minf(3.0, top_band))), top_light)
	# Боковые и нижняя тени — только где нет примыкающего пола.
	var side_band: float = minf(SIDE_BAND, w * 0.15)
	var bottom_band: float = minf(BOTTOM_BAND, h * 0.25)
	if not solid_left:
		canvas.draw_rect(Rect2(rect.position, Vector2(side_band, h)), Color(side.r, side.g, side.b, 0.75))
	if not solid_right:
		canvas.draw_rect(Rect2(rect.position + Vector2(w - side_band, 0.0), Vector2(side_band, h)), Color(side_dark.r, side_dark.g, side_dark.b, 0.75))
	if not solid_bottom:
		canvas.draw_rect(Rect2(rect.position + Vector2(0.0, h - bottom_band), Vector2(w, bottom_band)), Color(side_dark.r, side_dark.g, side_dark.b, 0.8))
	# Обводка только с открытых сторон, чтобы плиты стыковались без шва.
	var ol: Color = Color(outline.r, outline.g, outline.b, 0.55)
	if not solid_top:
		canvas.draw_line(rect.position, rect.position + Vector2(w, 0.0), ol, 1.5)
	if not solid_bottom:
		canvas.draw_line(rect.position + Vector2(0.0, h), rect.position + Vector2(w, h), ol, 1.5)
	if not solid_left:
		canvas.draw_line(rect.position, rect.position + Vector2(0.0, h), ol, 1.5)
	if not solid_right:
		canvas.draw_line(rect.position + Vector2(w, 0.0), rect.position + Vector2(w, h), ol, 1.5)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_procedural_fill(canvas: CanvasItem, cell: Vector2i, colors: Dictionary, origin: Vector2, s: float, rect: Rect2, fill: Color, outline: Color, speck: Color) -> void:
	# Процедурная текстура внутри клетки: зависит от темы (земля — крапинки, подземелье — блоки, замок — кирпичи).
	canvas.draw_rect(rect, fill)
	var base_theme: String = str(colors.get("base_theme", "earth"))
	if base_theme == "castle":
		var joint: Color = Color(outline.r, outline.g, outline.b, 0.30)
		var mid_y: float = origin.y + s * 0.5
		canvas.draw_line(Vector2(origin.x, mid_y), Vector2(origin.x + s, mid_y), joint, 1.5)
		var stagger: float = s * 0.5 if (cell.y % 2) == 0 else s * 0.25
		canvas.draw_line(Vector2(origin.x + stagger, origin.y), Vector2(origin.x + stagger, mid_y), joint, 1.5)
		var stagger2: float = s * 0.75 if (cell.y % 2) == 0 else s * 0.55
		canvas.draw_line(Vector2(origin.x + stagger2, mid_y), Vector2(origin.x + stagger2, origin.y + s), joint, 1.5)
		canvas.draw_rect(Rect2(origin + Vector2(4.0, 4.0), Vector2(s - 8.0, 3.0)), Color(1.0, 1.0, 1.0, 0.06))
	elif base_theme == "dungeon":
		var crack: Color = Color(outline.r, outline.g, outline.b, 0.34)
		var h1: int = _hash(cell.x, cell.y, 1)
		var h2: int = _hash(cell.x, cell.y, 2)
		var p1: Vector2 = origin + Vector2(6.0 + float(h1 % 10), 10.0 + float(h2 % 14))
		var p2: Vector2 = p1 + Vector2(8.0 + float(h1 % 8), 5.0 + float(h2 % 6))
		canvas.draw_line(p1, p2, crack, 1.6)
		canvas.draw_line(p2, p2 + Vector2(-3.0, 7.0), crack, 1.3)
		canvas.draw_rect(Rect2(origin + Vector2(s - 15.0, s - 17.0), Vector2(6.0, 4.0)), Color(1.0, 1.0, 1.0, 0.08))
	else:
		var h: int = _hash(cell.x, cell.y, 3)
		canvas.draw_circle(origin + Vector2(9.0 + float(h % 12), 19.0 + float((h * 7) % 14)), 2.2, Color(speck.r, speck.g, speck.b, 0.55))
		canvas.draw_circle(origin + Vector2(s - 13.0, s - 15.0), 1.8, Color(speck.r, speck.g, speck.b, 0.45))
		canvas.draw_rect(Rect2(origin + Vector2(6.0, s - 11.0), Vector2(9.0, 3.0)), Color(1.0, 1.0, 1.0, 0.06))


static func _draw_one_way(canvas: CanvasItem, floor: FloorLayer, platform: Dictionary) -> void:
	var s: float = float(floor.tile_size)
	var px: int = int(platform.get("x", 0))
	var py: int = int(platform.get("y", 0))
	var length: int = int(platform.get("length_cells", 1))
	var style: String = str(platform.get("style", "wood"))
	var base: Color = Color("#9a6b3f") if style == "wood" else Color("#7b8794")
	var light: Color = Color("#d0a06a") if style == "wood" else Color("#c3ccd6")
	var dark: Color = Color("#5c3d22") if style == "wood" else Color("#3f4954")
	var alpha: float = 0.90
	for index in range(length):
		var cell_x: int = px + index
		var origin: Vector2 = Vector2(float(cell_x) * s, float(py) * s)
		var plank: Rect2 = Rect2(origin + Vector2(0.0, 3.0), Vector2(s, 11.0))
		# Тень под настилом.
		canvas.draw_rect(Rect2(origin + Vector2(2.0, 16.0), Vector2(s - 4.0, 3.0)), Color(0.0, 0.0, 0.0, 0.22))
		# Полупрозрачный настил.
		canvas.draw_rect(plank, Color(base.r, base.g, base.b, alpha))
		canvas.draw_rect(Rect2(origin + Vector2(0.0, 3.0), Vector2(s, 3.0)), Color(light.r, light.g, light.b, alpha))
		canvas.draw_rect(Rect2(origin + Vector2(0.0, 12.0), Vector2(s, 2.0)), Color(dark.r, dark.g, dark.b, alpha))
		# Стык досок/секций.
		if index > 0 or true:
			canvas.draw_line(origin + Vector2(0.0, 3.0), origin + Vector2(0.0, 14.0), Color(dark.r, dark.g, dark.b, 0.55), 1.5)
		if style == "metal":
			canvas.draw_circle(origin + Vector2(7.0, 8.5), 1.8, Color(dark.r, dark.g, dark.b, 0.9))
			canvas.draw_circle(origin + Vector2(s - 7.0, 8.5), 1.8, Color(dark.r, dark.g, dark.b, 0.9))
		else:
			canvas.draw_line(origin + Vector2(10.0, 6.0), origin + Vector2(s - 14.0, 10.5), Color(dark.r, dark.g, dark.b, 0.35), 1.4)
	# Торцы моста: скруглённые тёмные накладки.
	var left_origin: Vector2 = Vector2(float(px) * s, float(py) * s)
	var right_origin: Vector2 = Vector2(float(px + length - 1) * s, float(py) * s)
	canvas.draw_rect(Rect2(left_origin + Vector2(0.0, 11.0), Vector2(4.0, 6.0)), Color(dark.r, dark.g, dark.b, alpha))
	canvas.draw_rect(Rect2(right_origin + Vector2(s - 4.0, 11.0), Vector2(4.0, 6.0)), Color(dark.r, dark.g, dark.b, alpha))
