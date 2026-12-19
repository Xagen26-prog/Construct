class_name EditorCanvas
extends Control
## Рабочее поле редактора: отрисовка комнаты, сетка, «призрак» активной детали,
## выделение, рамка заливки, pan/zoom (колесо, средняя кнопка, «Ладонь», пинч).
## Вся логика изменения комнаты — в EditorController; canvas только рисует и
## передаёт клетки/жесты. Перерисовка идёт по queue_redraw(), не каждый кадр.
##
## Отрисовка разбита на три дочерних слоя по порядку:
## BaseLayer (фон + сетка) -> TerrainLayer (платформы со скруглённым краем)
## -> FloorLayerNode (пол Mario Maker) -> ContentLayer (фон-декор, объекты, оверлеи).
## Parent сам ничего не рисует, поэтому платформы оказываются между фоном и объектами.

signal view_changed(zoom: float)
signal hover_changed(cell: Vector2i)

const INVALID_CELL: Vector2i = Vector2i(-1, -1)
const MIN_ZOOM: float = 0.3
const MAX_ZOOM: float = 3.0
const WHEEL_FACTOR: float = 1.12
const PINCH_ZOOM_FACTOR: float = 1.0


class CanvasLayerDraw extends Control:
	var owner_canvas: EditorCanvas = null
	var layer_kind: int = 0

	func _draw() -> void:
		if owner_canvas != null:
			owner_canvas.draw_layer(self, layer_kind)


var controller: EditorController = null
var show_grid: bool = true
var fx_preview_enabled: bool = true
var zoom: float = 1.0
var pan: Vector2 = Vector2.ZERO
var _fx_time: float = 0.0

var _hover_cell: Vector2i = INVALID_CELL
var _pointer_down: bool = false
var _panning: bool = false
var _pan_last: Vector2 = Vector2.ZERO
## "" | "stroke" (кисть/ластик) | "rect" (заливка) | "move" (перенос выделения)
var _drag_kind: String = ""
var _drag_start_cell: Vector2i = INVALID_CELL
var _drag_end_cell: Vector2i = INVALID_CELL
var _last_paint_cell: Vector2i = INVALID_CELL
var _hover_floor_cell: Vector2i = INVALID_CELL
var _last_floor_cell: Vector2i = INVALID_CELL
var _hover_world: Vector2 = Vector2.ZERO
var _terrain_texture_cache: Dictionary = {}
var _drag_piece_index: int = -1
var _last_piece_center: Vector2 = Vector2.ZERO
## Точки ломаной для обрезки пола по линии (мировые пиксели).
var _carve_points: Array = []
var _carve_active: bool = false
var _carve_last_click_msec: int = 0
## Правка вершины полигона.
var _drag_poly_index: int = -1
var _drag_vertex_index: int = -1

var _touches: Dictionary = {}
var _pinching: bool = false
var _pinch_start_distance: float = 1.0
var _pinch_start_zoom: float = 1.0
var _pinch_world_anchor: Vector2 = Vector2.ZERO
var _ignore_mouse_until: int = 0

var _base_layer: Control = null
var _terrain_layer: TerrainLayer = null
var _floor_layer: FloorLayerNode = null
var _content_layer: Control = null


func _init() -> void:
	_ensure_layers()


func _ensure_layers() -> void:
	if _base_layer != null:
		return
	_base_layer = CanvasLayerDraw.new()
	_base_layer.name = "BaseLayer"
	(_base_layer as CanvasLayerDraw).owner_canvas = self
	(_base_layer as CanvasLayerDraw).layer_kind = 0
	_base_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_base_layer)
	_terrain_layer = TerrainLayer.new()
	_terrain_layer.name = "TerrainLayer"
	add_child(_terrain_layer)
	_floor_layer = FloorLayerNode.new()
	_floor_layer.name = "FloorLayer"
	add_child(_floor_layer)
	_content_layer = CanvasLayerDraw.new()
	_content_layer.name = "ContentLayer"
	(_content_layer as CanvasLayerDraw).owner_canvas = self
	(_content_layer as CanvasLayerDraw).layer_kind = 1
	_content_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content_layer)


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(160.0, 160.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	set_process(true)
	_ensure_layers()
	_base_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	if not mouse_exited.is_connected(_on_mouse_exited):
		mouse_exited.connect(_on_mouse_exited)


func setup(p_controller: EditorController) -> void:
	controller = p_controller
	if controller == null:
		return
	if not controller.data_changed.is_connected(_on_room_changed):
		controller.data_changed.connect(_on_room_changed)
	if not controller.selection_changed.is_connected(_on_selection_changed):
		controller.selection_changed.connect(_on_selection_changed)
	if not controller.tool_changed.is_connected(_on_tool_changed):
		controller.tool_changed.connect(_on_tool_changed)
	if not controller.active_item_changed.is_connected(_on_active_item_changed):
		controller.active_item_changed.connect(_on_active_item_changed)
	if not controller.room_replaced.is_connected(_on_room_replaced):
		controller.room_replaced.connect(_on_room_replaced)
	if not controller.grid_changed.is_connected(_on_grid_changed):
		controller.grid_changed.connect(_on_grid_changed)
	show_grid = controller.show_grid
	_sync_terrain_layer()
	canvas_size_hint_changed()
	call_deferred("fit_view")


func canvas_size_hint_changed() -> void:
	## Вызывается после смены раскладки, чтобы кадр перерисовался.
	_queue_redraw_all()


func _queue_redraw_all() -> void:
	_sync_layer_view()
	if _base_layer != null:
		_base_layer.queue_redraw()
	if _terrain_layer != null:
		_terrain_layer.queue_redraw()
	if _floor_layer != null:
		_floor_layer.queue_redraw()
	if _content_layer != null:
		_content_layer.queue_redraw()


func _sync_layer_view() -> void:
	if _terrain_layer != null:
		_terrain_layer.position = pan
		_terrain_layer.scale = Vector2(zoom, zoom)
	if _floor_layer != null:
		_floor_layer.position = pan
		_floor_layer.scale = Vector2(zoom, zoom)


func _sync_terrain_layer() -> void:
	if _terrain_layer == null or controller == null:
		return
	_terrain_layer.set_room(controller.room)
	if _floor_layer != null and controller.room != null:
		_floor_layer.set_floor(controller.room.floor_layer)

# ---------------------------------------------------------------------------
# Вид: масштаб и панорамирование
# ---------------------------------------------------------------------------

func fit_view() -> void:
	if controller == null or controller.room == null or not is_inside_tree():
		return
	if size.x < 24.0 or size.y < 24.0:
		call_deferred("fit_view")
		return
	var world: Vector2 = RoomRenderer.world_size(controller.room)
	var fit_zoom: float = minf((size.x - 24.0) / world.x, (size.y - 24.0) / world.y)
	zoom = clampf(fit_zoom, MIN_ZOOM, MAX_ZOOM)
	pan = (size - world * zoom) * 0.5
	view_changed.emit(zoom)
	_queue_redraw_all()


func zoom_by(factor: float) -> void:
	zoom_at(clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM), size * 0.5)


func zoom_at(new_zoom: float, at_local: Vector2) -> void:
	var clamped: float = clampf(new_zoom, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(clamped, zoom):
		return
	var world_at: Vector2 = (at_local - pan) / zoom
	zoom = clamped
	pan = at_local - world_at * zoom
	view_changed.emit(zoom)
	_queue_redraw_all()


func screen_to_world(local_pos: Vector2) -> Vector2:
	return (local_pos - pan) / zoom


func local_to_cell(local_pos: Vector2) -> Vector2i:
	var world: Vector2 = screen_to_world(local_pos)
	return Vector2i(int(floor(world.x / float(GameConfig.CELL_SIZE))), int(floor(world.y / float(GameConfig.CELL_SIZE))))


func local_to_floor_cell(local_pos: Vector2) -> Vector2i:
	## Клетка сетки пола под точкой экрана (шаг — tile_size текущего слоя пола).
	if controller == null or controller.room == null or controller.room.floor_layer == null:
		return INVALID_CELL
	return controller.room.floor_layer.pixel_to_cell(screen_to_world(local_pos))


func set_show_grid(enabled: bool) -> void:
	show_grid = enabled
	if controller != null and controller.show_grid != enabled:
		controller.set_show_grid(enabled)
	_queue_redraw_all()


func _on_grid_changed(enabled: bool) -> void:
	show_grid = enabled
	_queue_redraw_all()


func set_fx_preview_enabled(enabled: bool) -> void:
	fx_preview_enabled = enabled
	if not enabled:
		_fx_time = 0.0
	_queue_redraw_all()


func _process(delta: float) -> void:
	## Анимация маркеров — только когда есть акценты и включён предпросмотр.
	if not fx_preview_enabled or controller == null or controller.room == null:
		return
	if controller.room.fx_markers.is_empty():
		return
	_fx_time = fmod(_fx_time + delta, 100.0)
	_queue_redraw_all()


# ---------------------------------------------------------------------------
# Отрисовка слоёв
# ---------------------------------------------------------------------------

func draw_layer(layer: Control, kind: int) -> void:
	if controller == null or controller.room == null:
		return
	var room: RoomData = controller.room
	if kind == 0:
		# Фон рисует только нижний слой; верхние слои прозрачные.
		layer.draw_rect(Rect2(Vector2.ZERO, size), Color("#070d18"))
		var view_transform: Transform2D = Transform2D(0.0, Vector2(zoom, zoom), 0.0, pan)
		BackgroundController.apply_shader(layer, BackgroundController.config_for_room(room), RoomRenderer.world_size(room))
		layer.draw_set_transform(pan, 0.0, Vector2(zoom, zoom))
		RoomRenderer.draw_background(layer, room, Vector2.ZERO, view_transform)
		if show_grid:
			RoomRenderer.draw_grid(layer, room, zoom)
		layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	layer.draw_set_transform(pan, 0.0, Vector2(zoom, zoom))
	for row in room.get_ordered_entries(GameConfig.LAYER_BACK):
		ItemVisuals.draw_entry(layer, row.entry, GameConfig.cell_to_center(row.cell))
	for row in room.get_ordered_entries(GameConfig.LAYER_OBJECTS):
		ItemVisuals.draw_entry(layer, row.entry, GameConfig.cell_to_center(row.cell))
	_draw_overlays(layer, room)
	layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _point_to_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var t: float = (p - a).dot(ab) / maxf(ab.length_squared(), 0.0001)
	t = clampf(t, 0.0, 1.0)
	var closest: Vector2 = a + ab * t
	return p.distance_to(closest)


func is_carve_active() -> bool:
	return _carve_active


func finish_carve_line() -> void:
	if not _carve_active:
		return
	if _carve_points.size() >= 2 and controller != null:
		controller.carve_floor_polyline(_carve_points)
	controller.end_floor_stroke()
	_carve_points.clear()
	_carve_active = false
	_queue_redraw_all()


func cancel_carve_line() -> void:
	if not _carve_active:
		return
	if controller != null:
		controller.cancel_floor_stroke()
	_carve_points.clear()
	_carve_active = false
	_queue_redraw_all()


func undo_carve_point() -> void:
	if not _carve_active:
		return
	if _carve_points.size() > 1:
		_carve_points.pop_back()
	else:
		cancel_carve_line()
	_queue_redraw_all()


func _draw_overlays(canvas: CanvasItem, room: RoomData) -> void:
	var px: float = 1.0 / maxf(zoom, 0.05)
	# Выделенная деталь.
	if controller.selected_cell != null:
		var selected: Vector2i = controller.selected_cell
		if room.in_bounds(selected):
			var selected_rect: Rect2 = GameConfig.cell_rect(selected)
			canvas.draw_rect(selected_rect.grow(4.0 * px), Color(1.0, 0.82, 0.3, 0.30), false, 5.0 * px)
			canvas.draw_rect(selected_rect.grow(1.5 * px), GamePalette.ACCENT, false, 2.5 * px)

	var tool: String = controller.tool
	var hover_valid: bool = room.in_bounds(_hover_cell)
	if hover_valid:
		var hover_rect: Rect2 = GameConfig.cell_rect(_hover_cell)
		canvas.draw_rect(hover_rect, Color(1.0, 1.0, 1.0, 0.35), false, maxf(1.0, 1.2 * px))

	_draw_fx_accents(canvas, room, px)

	if tool == "hand":
		return

	# Рендер полигонов наклонного пола (всегда).
	if room != null and room.terrain_polygons.size() > 0:
		for poly in room.terrain_polygons:
			var pts: PackedVector2Array = PackedVector2Array()
			for pt in poly.get("points", []):
				pts.append(Vector2(float(pt[0]), float(pt[1])))
			if pts.size() < 3:
				continue
			# Нормализуем обход в CCW, чтобы верхние грани имели normal.y < 0.
			var _area: float = 0.0
			for _i in range(pts.size()):
				var _a: Vector2 = pts[_i]
				var _b: Vector2 = pts[(_i + 1) % pts.size()]
				_area += _a.x * _b.y - _b.x * _a.y
			if _area < 0.0:
				var _rev: PackedVector2Array = PackedVector2Array()
				for _i in range(pts.size() - 1, -1, -1):
					_rev.append(pts[_i])
				pts = _rev
			var fill_color: Color = Color(0.55, 0.4, 0.25, 0.85)
			var tint_str: String = str(poly.get("fill_tint", "#ffffff"))
			var tint: Color = Color(tint_str) if tint_str.begins_with("#") else Color.WHITE
			fill_color = fill_color * tint
			var fill_tex_path: String = str(poly.get("fill_texture_path", ""))
			var fill_tex: Texture2D = _terrain_texture(fill_tex_path)
			if fill_tex != null:
				var fill_scale: float = float(poly.get("fill_scale", 1.0))
				var tex_size: Vector2 = fill_tex.get_size()
				var uvs: PackedVector2Array = PackedVector2Array()
				for p in pts:
					uvs.append(Vector2(p.x / maxf(tex_size.x * fill_scale, 1.0), p.y / maxf(tex_size.y * fill_scale, 1.0)))
				canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
				canvas.draw_colored_polygon(pts, tint, uvs, fill_tex)
				canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
			else:
				canvas.draw_colored_polygon(pts, fill_color)
			# Кромка: рёбра, где внешняя нормаль.y < threshold.
			var threshold: float = float(poly.get("edge_normal_threshold", -0.35))
			var edge_color: Color = Color(0.12, 0.08, 0.05, 1.0)
			var edge_tex_path: String = str(poly.get("edge_texture_path", ""))
			var edge_tex: Texture2D = null
			if edge_tex_path.strip_edges() != "":
				edge_tex = _terrain_texture(edge_tex_path)
			for i in range(pts.size()):
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[(i + 1) % pts.size()]
				var edge: Vector2 = b - a
				var normal: Vector2 = Vector2(edge.y, -edge.x).normalized()
				if normal.y < threshold:
					var edge_thickness_world: float = maxf(1.0, float(poly.get("edge_thickness", 4.0)))
					var edge_thickness_px: float = maxf(1.0, edge_thickness_world * px)
					canvas.draw_line(a, b, edge_color, edge_thickness_px)
					if edge_tex != null:
						var center: Vector2 = (a + b) * 0.5
						var length: float = edge.length()
						var angle: float = edge.angle()
						canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
						canvas.draw_set_transform(center, angle, Vector2.ONE)
						var rect: Rect2 = Rect2(Vector2(-length * 0.5, -edge_thickness_world * 0.5), Vector2(length, edge_thickness_world))
						canvas.draw_texture_rect(edge_tex, rect, true, Color.WHITE)
						canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
						canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
			# Гарантированный сброс трансформации и repeat после полигона.
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED

	# Вершины выбранного полигона (правка).
	if controller != null and controller.tool == "terrain_polygon" and not controller.terrain_polygon_drawing and controller.terrain_polygon_selected >= 0 and controller.room != null and controller.terrain_polygon_selected < controller.room.terrain_polygons.size():
		var sel_poly: Dictionary = controller.room.terrain_polygons[controller.terrain_polygon_selected]
		for pt in sel_poly.get("points", []):
			canvas.draw_circle(Vector2(float(pt[0]), float(pt[1])), 5.0 * px, Color(1.0, 0.85, 0.3, 1.0))

	# Превью создаваемого полигона.
	if controller != null and controller.tool == "terrain_polygon" and controller.terrain_polygon_drawing:
		if controller.terrain_polygon_points.size() >= 1:
			var preview_color: Color = Color(0.3, 0.8, 1.0, 0.8)
			for i in range(controller.terrain_polygon_points.size() - 1):
				canvas.draw_line(controller.terrain_polygon_points[i], controller.terrain_polygon_points[i + 1], preview_color, 2.0 * px)
			if controller.terrain_polygon_points.size() >= 2:
				canvas.draw_line(controller.terrain_polygon_points.back(), controller.terrain_polygon_points[0], Color(0.3, 0.8, 1.0, 0.4), 1.5 * px)
			for pt in controller.terrain_polygon_points:
				canvas.draw_circle(pt, 4.0 * px, Color(0.3, 0.8, 1.0, 1.0))
		return

	# Превью реза.
	if controller != null and controller.tool == "terrain_cut" and controller.terrain_cut_drawing:
		if controller.terrain_cut_points.size() >= 1:
			var cut_color: Color = Color(1.0, 0.3, 0.3, 0.9)
			for i in range(controller.terrain_cut_points.size() - 1):
				canvas.draw_line(controller.terrain_cut_points[i], controller.terrain_cut_points[i + 1], cut_color, 2.0 * px)
			for pt in controller.terrain_cut_points:
				canvas.draw_circle(pt, 4.0 * px, Color(1.0, 0.3, 0.3, 1.0))
			if controller.terrain_cut_points.size() >= 1 and _hover_world != Vector2.ZERO:
				canvas.draw_line(controller.terrain_cut_points.back(), _hover_world, Color(1.0, 0.3, 0.3, 0.5), 1.5 * px)
		return

	if tool == "floor_carve" and _carve_active:
		if _carve_points.size() >= 1:
			var line_color: Color = Color(1.0, 0.32, 0.32, 0.9)
			for i in range(_carve_points.size() - 1):
				canvas.draw_line(_carve_points[i], _carve_points[i + 1], line_color, 2.5 * px)
			for pt in _carve_points:
				canvas.draw_circle(pt, 5.0 * px, Color(1.0, 0.45, 0.45, 1.0))
			if _hover_world != Vector2.ZERO:
				canvas.draw_line(_carve_points.back(), _hover_world, Color(1.0, 0.45, 0.45, 0.6), 1.5 * px)
		return

	if controller.is_floor_tool():
		var floor: FloorLayer = room.floor_layer
		if floor != null and tool == "floor_piece":
			# Призрак будущей плиты: размер и угол как у активной плиты.
			var tile: float = float(floor.tile_size)
			var size: Vector2 = controller.active_floor_piece_size() * tile
			var angle: float = deg_to_rad(controller.active_floor_piece_angle())
			var in_room: bool = _hover_world.x >= 0.0 and _hover_world.y >= 0.0 and _hover_world.x <= floor.pixel_size().x and _hover_world.y <= floor.pixel_size().y
			if in_room:
				canvas.draw_set_transform(_hover_world, angle, Vector2.ONE)
				canvas.draw_rect(Rect2(-size * 0.5, size), Color(0.27, 0.86, 0.76, 0.22))
				canvas.draw_rect(Rect2(-size * 0.5, size), Color(0.27, 0.86, 0.76, 0.95), false, maxf(1.5, 2.0 * px))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if controller.selected_piece_valid():
				var piece: Dictionary = floor.pieces[controller.selected_piece]
				var pw: float = float(piece.get("w", 1.0)) * tile
				var ph: float = float(piece.get("h", 1.0)) * tile
				var pc: Vector2 = Vector2((float(piece.get("x", 0.0)) + float(piece.get("w", 1.0)) * 0.5) * tile, (float(piece.get("y", 0.0)) + float(piece.get("h", 1.0)) * 0.5) * tile)
				canvas.draw_set_transform(pc, deg_to_rad(float(piece.get("angle", 0.0))), Vector2.ONE)
				canvas.draw_rect(Rect2(-Vector2(pw, ph) * 0.5, Vector2(pw, ph)), Color(1.0, 0.82, 0.3, 0.95), false, maxf(1.5, 2.5 * px))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			return
		if floor != null and floor.in_grid(_hover_floor_cell):
			var floor_rect: Rect2 = floor.cell_rect(_hover_floor_cell)
			match tool:
				"floor_eraser", "floor_carve":
					canvas.draw_rect(floor_rect.grow(-2.0), Color(1.0, 0.32, 0.32, 0.22))
					canvas.draw_rect(floor_rect.grow(-1.0), Color(1.0, 0.45, 0.45, 0.95), false, 2.5 * px)
				"bridge":
					canvas.draw_rect(floor_rect.grow(-2.0), Color(0.18, 0.83, 0.75, 0.20))
					canvas.draw_rect(Rect2(floor_rect.position + Vector2(0.0, 3.0), Vector2(float(floor.tile_size), 11.0)), Color(0.18, 0.83, 0.75, 0.55))
					canvas.draw_rect(floor_rect.grow(-1.0), Color(0.18, 0.83, 0.75, 0.95), false, 2.5 * px)
				_:
					canvas.draw_rect(floor_rect.grow(-2.0), Color(1.0, 0.82, 0.3, 0.18))
					canvas.draw_rect(floor_rect.grow(-1.0), Color(1.0, 0.82, 0.3, 0.9), false, 2.5 * px)
		return

	if tool == "brush" and hover_valid:
		var item_id: String = controller.active_item_id
		if Registry.has_item(item_id):
			var ghost: Dictionary = Registry.make_entry(item_id)
			ItemVisuals.draw_entry(canvas, ghost, GameConfig.cell_to_center(_hover_cell), 0.58)
			canvas.draw_rect(GameConfig.cell_rect(_hover_cell).grow(1.0), Color(1.0, 0.82, 0.3, 0.75), false, 2.0 * px)
	elif tool == "eraser" and hover_valid:
		var hover_rect_erase: Rect2 = GameConfig.cell_rect(_hover_cell)
		canvas.draw_rect(hover_rect_erase.grow(-2.0), Color(1.0, 0.32, 0.32, 0.20))
		canvas.draw_rect(hover_rect_erase.grow(-1.0), Color(1.0, 0.45, 0.45, 0.95), false, 2.5 * px)
		canvas.draw_line(hover_rect_erase.position + Vector2(12.0, 12.0), hover_rect_erase.end - Vector2(12.0, 12.0), Color(1.0, 0.45, 0.45, 0.8), 3.0 * px)
		canvas.draw_line(Vector2(hover_rect_erase.end.x - 12.0, hover_rect_erase.position.y + 12.0), Vector2(hover_rect_erase.position.x + 12.0, hover_rect_erase.end.y - 12.0), Color(1.0, 0.45, 0.45, 0.8), 3.0 * px)
	elif tool == "rect" and _drag_kind == "rect" and _drag_start_cell.x >= 0:
		var end_cell: Vector2i = _drag_end_cell if _drag_end_cell.x >= 0 else _drag_start_cell
		var fillable: bool = Registry.is_fillable(controller.active_item_id)
		var tint: Color = Color(0.18, 0.83, 0.75, 0.16) if fillable else Color(1.0, 0.45, 0.45, 0.16)
		var outline: Color = Color(0.18, 0.83, 0.75, 0.95) if fillable else Color(1.0, 0.45, 0.45, 0.95)
		var x0: int = mini(_drag_start_cell.x, end_cell.x)
		var y0: int = mini(_drag_start_cell.y, end_cell.y)
		var x1: int = maxi(_drag_start_cell.x, end_cell.x)
		var y1: int = maxi(_drag_start_cell.y, end_cell.y)
		var area: Rect2 = Rect2(Vector2(float(x0) * GameConfig.CELL_SIZE, float(y0) * GameConfig.CELL_SIZE), Vector2(float(x1 - x0 + 1) * GameConfig.CELL_SIZE, float(y1 - y0 + 1) * GameConfig.CELL_SIZE))
		canvas.draw_rect(area, tint)
		canvas.draw_rect(area, outline, false, 2.5 * px)
		if fillable:
			ItemVisuals.draw_entry(canvas, Registry.make_entry(controller.active_item_id), GameConfig.cell_to_center(end_cell), 0.60)
		# Размер области в клетках — без текста, чтобы не зависеть от шрифта в _draw.
	elif tool == "picker" and hover_valid:
		canvas.draw_rect(GameConfig.cell_rect(_hover_cell).grow(-1.0), GamePalette.TEAL, false, 2.5 * px)
	elif tool == "select" and _drag_kind == "move" and _drag_start_cell.x >= 0:
		var target_cell: Vector2i = _drag_end_cell if _drag_end_cell.x >= 0 else _drag_start_cell
		if controller.selected_cell != null and controller.selected_layer != "":
			var entry: Variant = controller.get_selected_entry()
			if entry != null:
				if target_cell != controller.selected_cell:
					ItemVisuals.draw_entry(canvas, entry, GameConfig.cell_to_center(target_cell), 0.62)
				canvas.draw_rect(GameConfig.cell_rect(target_cell).grow(1.0), GamePalette.ACCENT, false, 2.5 * px)


func _draw_fx_accents(canvas: CanvasItem, room: RoomData, px: float) -> void:
	## Маркеры-эмиттеры: при включённом предпросмотре лёгкая анимация,
	## при выключенном — только тусклая точка, чтобы маркер не терялся.
	if room.fx_markers.is_empty():
		return
	for cell in room.fx_markers.keys():
		if not room.in_bounds(cell):
			continue
		var fx_id: String = str(room.fx_markers[cell])
		var preset: Dictionary = FxRegistry.get_preset(fx_id)
		if preset.is_empty():
			continue
		var center: Vector2 = GameConfig.cell_to_center(cell)
		var colors: Array = preset.get("colors", ["#ffffff"])
		var color: Color = Color(str(colors[0]))
		if not fx_preview_enabled:
			canvas.draw_arc(center, 7.0, 0.0, TAU, 16, Color(color.r, color.g, color.b, 0.55), 2.0 * px)
			canvas.draw_circle(center, 2.5, Color(color.r, color.g, color.b, 0.65))
			continue
		var pulse: float = 0.5 + 0.5 * sin(_fx_time * 4.0 + float(cell.x + cell.y))
		canvas.draw_circle(center, 12.0 + pulse * 3.0, Color(color.r, color.g, color.b, 0.14))
		for index in range(3):
			var phase: float = fmod(_fx_time * 1.3 + float(index) * 0.33, 1.0)
			var rise: float = phase * 24.0
			var drift: float = sin((_fx_time + float(index)) * 3.0) * 5.0
			var p: Vector2 = center + Vector2(drift, -rise)
			var alpha: float = (1.0 - phase) * 0.9
			if str(preset.get("shape", "spark")) == "puff":
				canvas.draw_circle(p, 2.2 + phase * 2.4, Color(color.r, color.g, color.b, alpha * 0.6))
			else:
				canvas.draw_rect(Rect2(p - Vector2(1.6, 1.6), Vector2(3.2, 3.2)), Color(color.r, color.g, color.b, alpha))
		if fx_id == "accent_torch":
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -18.0), center + Vector2(6.0, -3.0), center + Vector2(0.0, 4.0), center + Vector2(-6.0, -3.0)]), Color("#fde047", 0.85))
		elif fx_id == "accent_sparks":
			canvas.draw_arc(center, 8.0, 0.0, TAU, 16, Color(color.r, color.g, color.b, 0.7), 2.0 * px)


# ---------------------------------------------------------------------------
# Ввод: мышь
# ---------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if controller == null or controller.room == null:
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event)
	elif event is InputEventScreenTouch:
		_handle_screen_touch(event)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event)


func _mouse_blocked() -> bool:
	return _pinching or _touches.size() >= 2 or Time.get_ticks_msec() < _ignore_mouse_until


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if _mouse_blocked():
		accept_event()
		return
	var local_pos: Vector2 = event.position
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		if event.pressed:
			zoom_at(zoom * WHEEL_FACTOR, local_pos)
		accept_event()
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if event.pressed:
			zoom_at(zoom / WHEEL_FACTOR, local_pos)
		accept_event()
		return
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		if event.pressed:
			_begin_pointer_press(local_pos, MOUSE_BUTTON_MIDDLE)
		else:
			_begin_pointer_release(local_pos)
		accept_event()
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			grab_focus()
			_set_hover_from_local(local_pos)
			_begin_pointer_press(local_pos, MOUSE_BUTTON_LEFT)
		else:
			_begin_pointer_release(local_pos)
		accept_event()


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _mouse_blocked():
		return
	var local_pos: Vector2 = event.position
	var left_held: bool = (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	var middle_held: bool = (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0
	if middle_held or _panning:
		if not _panning and middle_held:
			# Средняя кнопка могла быть нажата вне canvas — начинаем панораму здесь.
			_panning = true
			_pointer_down = true
			_pan_last = local_pos
		var delta: Vector2 = local_pos - _pan_last
		_pan_last = local_pos
		pan += delta
		_queue_redraw_all()
		accept_event()
		return
	_set_hover_from_local(local_pos)
	if _pointer_down and left_held:
		_pointer_drag(local_pos)
		accept_event()
	elif _pointer_down and not left_held:
		_begin_pointer_release(local_pos)


func _on_mouse_exited() -> void:
	if _pointer_down or _panning or _pinching:
		return
	if _hover_cell != INVALID_CELL or _hover_floor_cell != INVALID_CELL:
		_hover_cell = INVALID_CELL
		_hover_floor_cell = INVALID_CELL
		hover_changed.emit(INVALID_CELL)
		_queue_redraw_all()


func _on_resized() -> void:
	if is_inside_tree() and controller != null and controller.room != null:
		call_deferred("fit_view")


# ---------------------------------------------------------------------------
# Ввод: касания (мультитач-пинч; одиночные касания приходят как мышь)
# ---------------------------------------------------------------------------

func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_touches[event.index] = event.position
		if _touches.size() == 2:
			if _drag_kind == "floor":
				controller.cancel_floor_stroke()
			_begin_pinch()
	else:
		_touches.erase(event.index)
		if _pinching and _touches.size() < 2:
			_pinching = false
			_ignore_mouse_until = Time.get_ticks_msec() + 250
			_pointer_down = false
			_panning = false
			_drag_kind = ""
			_drag_start_cell = INVALID_CELL
			_drag_end_cell = INVALID_CELL
			_last_paint_cell = INVALID_CELL
			_queue_redraw_all()
	accept_event()


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if _touches.has(event.index):
		_touches[event.index] = _touches[event.index] + event.relative
		if _pinching and _touches.size() >= 2:
			_update_pinch()
	accept_event()


func _begin_pinch() -> void:
	var points: Array = []
	for key in _touches.keys():
		points.append(_touches[key])
	if points.size() < 2:
		return
	var p1: Vector2 = points[0]
	var p2: Vector2 = points[1]
	var center: Vector2 = (p1 + p2) * 0.5
	_pinch_start_distance = maxf(p1.distance_to(p2), 1.0)
	_pinch_start_zoom = zoom
	_pinch_world_anchor = (center - pan) / zoom
	_pinching = true
	_ignore_mouse_until = 0
	# Отменяем незавершённый жест одним пальцем (рамка/перенос), но не кисть.
	_pointer_down = false
	_panning = false
	_drag_kind = ""
	_drag_start_cell = INVALID_CELL
	_drag_end_cell = INVALID_CELL
	_last_paint_cell = INVALID_CELL
	_queue_redraw_all()


func _update_pinch() -> void:
	var points: Array = []
	for key in _touches.keys():
		points.append(_touches[key])
	if points.size() < 2:
		return
	var p1: Vector2 = points[0]
	var p2: Vector2 = points[1]
	var center: Vector2 = (p1 + p2) * 0.5
	var distance: float = maxf(p1.distance_to(p2), 1.0)
	var new_zoom: float = clampf(_pinch_start_zoom * distance / _pinch_start_distance, MIN_ZOOM, MAX_ZOOM)
	zoom = new_zoom
	pan = center - _pinch_world_anchor * zoom
	view_changed.emit(zoom)
	_queue_redraw_all()


# ---------------------------------------------------------------------------
# Ввод: действия указателя
# ---------------------------------------------------------------------------

func _set_hover_from_local(local_pos: Vector2) -> void:
	_hover_world = screen_to_world(local_pos)
	var cell: Vector2i = local_to_cell(local_pos)
	if controller == null or controller.room == null or not controller.room.in_bounds(cell):
		cell = INVALID_CELL
	var floor_cell: Vector2i = INVALID_CELL
	if controller != null and controller.is_floor_tool():
		var raw_floor: Vector2i = local_to_floor_cell(local_pos)
		if controller.room != null and controller.room.floor_layer != null and controller.room.floor_layer.in_grid(raw_floor):
			floor_cell = raw_floor
	if cell != _hover_cell or floor_cell != _hover_floor_cell:
		_hover_cell = cell
		_hover_floor_cell = floor_cell
		hover_changed.emit(cell)
		_queue_redraw_all()


func _terrain_texture(path: String) -> Texture2D:
	var clean: String = path.strip_edges()
	if clean == "":
		return null
	if _terrain_texture_cache.has(clean):
		return _terrain_texture_cache[clean]
	var tex: Texture2D = SpriteLoader.load_texture(clean)
	if tex == null:
		tex = SpriteLoader.fallback_checker()
	_terrain_texture_cache[clean] = tex
	return tex


func _terrain_polygon_at(world: Vector2) -> int:
	if controller == null or controller.room == null:
		return -1
	for i in range(controller.room.terrain_polygons.size() - 1, -1, -1):
		var poly: Dictionary = controller.room.terrain_polygons[i]
		var pts: PackedVector2Array = PackedVector2Array()
		for pt in poly.get("points", []):
			pts.append(Vector2(float(pt[0]), float(pt[1])))
		if pts.size() < 3:
			continue
		if Geometry2D.is_point_in_polygon(world, pts):
			return i
	return -1


func _begin_pointer_press(local_pos: Vector2, button_index: int) -> void:
	if button_index == MOUSE_BUTTON_MIDDLE or controller.tool == "hand":
		if button_index == MOUSE_BUTTON_MIDDLE or button_index == MOUSE_BUTTON_LEFT:
			_pointer_down = true
			_panning = true
			_pan_last = local_pos
			_drag_kind = ""
		return
	if controller.is_floor_tool() or controller.tool == "terrain_polygon" or controller.tool == "terrain_cut":
		var floor_cell: Vector2i = INVALID_CELL
		var tile_size: float = 48.0
		var point_cells: Vector2 = Vector2.ZERO
		if controller.is_floor_tool():
			floor_cell = local_to_floor_cell(local_pos)
			if controller.room.floor_layer == null or not controller.room.floor_layer.in_grid(floor_cell):
				_pointer_down = false
				return
			tile_size = float(controller.room.floor_layer.tile_size)
			point_cells = screen_to_world(local_pos) / tile_size
		if controller.tool == "floor_carve":
			if not _carve_active:
				if not controller.begin_floor_stroke("floor_carve"):
					_pointer_down = false
					return
				_carve_active = true
				_carve_points = [screen_to_world(local_pos)]
			else:
				var now: int = Time.get_ticks_msec()
				var last_pt: Vector2 = _carve_points.back() if not _carve_points.is_empty() else screen_to_world(local_pos)
				var cur: Vector2 = screen_to_world(local_pos)
				if now - _carve_last_click_msec < 350 and last_pt.distance_to(cur) < 12.0:
					finish_carve_line()
					_pointer_down = false
					return
				_carve_points.append(cur)
				_carve_last_click_msec = now
			_pointer_down = false
			_queue_redraw_all()
			return
		if controller.tool == "terrain_polygon":
			# Правка вершины выбранного полигона (если не рисуем новый).
			if not controller.terrain_polygon_drawing and controller.terrain_polygon_selected >= 0 and controller.room != null and controller.terrain_polygon_selected < controller.room.terrain_polygons.size():
				var poly: Dictionary = controller.room.terrain_polygons[controller.terrain_polygon_selected]
				var pts: Array = poly.get("points", [])
				var world: Vector2 = screen_to_world(local_pos)
				for i in range(pts.size()):
					var pt: Vector2 = Vector2(float(pts[i][0]), float(pts[i][1]))
					if pt.distance_to(world) < 12.0:
						_drag_poly_index = controller.terrain_polygon_selected
						_drag_vertex_index = i
						_pointer_down = true
						_drag_kind = "terrain_vertex"
						return
			# Правка выбранного полигона (правый клик / ребро).
			if not controller.terrain_polygon_drawing and controller.terrain_polygon_selected >= 0 and controller.room != null and controller.terrain_polygon_selected < controller.room.terrain_polygons.size():
				var poly2: Dictionary = controller.room.terrain_polygons[controller.terrain_polygon_selected]
				var pts2: Array = poly2.get("points", [])
				var world2: Vector2 = screen_to_world(local_pos)
				# Правый клик по вершине — удалить вершину.
				if button_index == MOUSE_BUTTON_RIGHT:
					for i in range(pts2.size()):
						var pt: Vector2 = Vector2(float(pts2[i][0]), float(pts2[i][1]))
						if pt.distance_to(world2) < 12.0:
							if pts2.size() > 3:
								pts2.remove_at(i)
								controller.room.terrain_polygons[controller.terrain_polygon_selected]["points"] = pts2
								controller.data_changed.emit()
								_queue_redraw_all()
							return
				# Клик по ребру — вставить вершину.
				for i in range(pts2.size()):
					var a: Vector2 = Vector2(float(pts2[i][0]), float(pts2[i][1]))
					var b: Vector2 = Vector2(float(pts2[(i + 1) % pts2.size()][0]), float(pts2[(i + 1) % pts2.size()][1]))
					var seg_dist: float = _point_to_segment_distance(world2, a, b)
					if seg_dist < 8.0:
						pts2.insert(i + 1, [world2.x, world2.y])
						controller.room.terrain_polygons[controller.terrain_polygon_selected]["points"] = pts2
						controller.data_changed.emit()
						_queue_redraw_all()
						return
			if not controller.terrain_polygon_drawing:
				var hit_poly: int = _terrain_polygon_at(screen_to_world(local_pos))
				if hit_poly >= 0:
					controller.terrain_polygon_selected = hit_poly
					controller.selection_changed.emit()
					_pointer_down = false
					_queue_redraw_all()
					return
				controller.terrain_polygon_drawing = true
				controller.terrain_polygon_points = [screen_to_world(local_pos)]
			else:
				var now: int = Time.get_ticks_msec()
				var first_pt: Vector2 = controller.terrain_polygon_points[0] if not controller.terrain_polygon_points.is_empty() else screen_to_world(local_pos)
				var cur: Vector2 = screen_to_world(local_pos)
				if controller.terrain_polygon_points.size() >= 3 and first_pt.distance_to(cur) < 12.0:
					controller.finish_terrain_polygon()
					_pointer_down = false
					return
				controller.terrain_polygon_points.append(cur)
			_pointer_down = false
			_queue_redraw_all()
			return
		if controller.tool == "terrain_cut":
			if not controller.terrain_cut_drawing:
				controller.terrain_cut_drawing = true
				controller.terrain_cut_points = [screen_to_world(local_pos)]
			else:
				controller.terrain_cut_points.append(screen_to_world(local_pos))
			_pointer_down = false
			_queue_redraw_all()
			return
		if controller.tool == "floor_piece":
			# Клик по плите — выбрать и тащить; клик по пустому месту — поставить новую.
			if not controller.begin_floor_stroke("floor_piece"):
				_pointer_down = false
				return
			var shift_held: bool = Input.is_key_pressed(KEY_SHIFT)
			if shift_held:
				# Непрерывное ведение: ставим плиты вдоль движения мыши.
				_drag_piece_index = -1
				_last_piece_center = point_cells
				controller.place_floor_piece(point_cells, false)
				_pointer_down = true
				_drag_kind = "floor_piece_paint"
				_last_floor_cell = floor_cell
				_queue_redraw_all()
				return
			var hit: int = controller.room.floor_layer.piece_at(point_cells)
			if hit >= 0:
				controller.select_floor_piece(hit)
				_drag_piece_index = hit
			else:
				_drag_piece_index = controller.place_floor_piece(point_cells)
			if _drag_piece_index < 0:
				controller.cancel_floor_stroke()
				_pointer_down = false
				return
			_pointer_down = true
			_drag_kind = "floor_piece"
			_last_floor_cell = floor_cell
			_queue_redraw_all()
			return
		if (controller.tool == "floor_eraser" or controller.tool == "floor_carve") and controller.room.floor_layer.piece_at(point_cells) >= 0:
			if not controller.begin_floor_stroke("floor_eraser"):
				_pointer_down = false
				return
			controller.remove_floor_piece_at(point_cells)
			_pointer_down = true
			_drag_kind = "floor_piece_erase"
			_last_floor_cell = floor_cell
			_queue_redraw_all()
			return
		if not controller.begin_floor_stroke(controller.tool):
			_pointer_down = false
			return
		_pointer_down = true
		_drag_kind = "floor"
		_last_floor_cell = floor_cell
		controller.stroke_floor_line(floor_cell, floor_cell, controller.tool)
		_queue_redraw_all()
		return
	var cell: Vector2i = local_to_cell(local_pos)
	if not controller.room.in_bounds(cell):
		_pointer_down = false
		return
	_pointer_down = true
	match controller.tool:
		"brush":
			controller.paint_at(cell)
			_drag_kind = "stroke"
			_last_paint_cell = cell
		"eraser":
			controller.erase_at(cell)
			_drag_kind = "stroke"
			_last_paint_cell = cell
		"rect":
			_drag_kind = "rect"
			_drag_start_cell = cell
			_drag_end_cell = cell
		"picker":
			var hit_poly_picker: int = _terrain_polygon_at(screen_to_world(local_pos))
			if hit_poly_picker >= 0:
				controller.terrain_polygon_selected = hit_poly_picker
				controller.set_tool("terrain_polygon")
				_pointer_down = false
				_drag_kind = ""
				_queue_redraw_all()
				return
			controller.pick_at(cell)
			_pointer_down = false
			_drag_kind = ""
		"select":
			controller.select_at(cell)
			if controller.selected_cell != null:
				_drag_kind = "move"
				_drag_start_cell = controller.selected_cell
				_drag_end_cell = controller.selected_cell
			else:
				_drag_kind = ""
				_pointer_down = false
	_queue_redraw_all()


func _pointer_drag(local_pos: Vector2) -> void:
	if not _pointer_down or _panning:
		return
	if _drag_kind == "terrain_vertex":
		if _drag_poly_index >= 0 and _drag_vertex_index >= 0 and controller != null and controller.room != null and _drag_poly_index < controller.room.terrain_polygons.size():
			var poly: Dictionary = controller.room.terrain_polygons[_drag_poly_index]
			var pts: Array = poly.get("points", [])
			if _drag_vertex_index < pts.size():
				var world: Vector2 = screen_to_world(local_pos)
				pts[_drag_vertex_index] = [world.x, world.y]
				controller.room.terrain_polygons[_drag_poly_index]["points"] = pts
				controller.data_changed.emit()
				_queue_redraw_all()
		return
	if _drag_kind == "floor_carve_freehand":
		controller.carve_floor_at(screen_to_world(local_pos))
		_queue_redraw_all()
		return
	if _drag_kind == "floor":
		var floor_cell: Vector2i = local_to_floor_cell(local_pos)
		if floor_cell != _last_floor_cell:
			controller.stroke_floor_line(_last_floor_cell, floor_cell, controller.tool)
			_last_floor_cell = floor_cell
		return
	if _drag_kind == "floor_piece_paint":
		if controller.room.floor_layer != null:
			var tile_size_p: float = float(controller.room.floor_layer.tile_size)
			var center: Vector2 = screen_to_world(local_pos) / tile_size_p
			var size: Vector2 = controller.active_floor_piece_size()
			var step: float = maxf(0.25, minf(size.x, size.y) * 0.7)
			var remaining: Vector2 = center - _last_piece_center
			var dist: float = remaining.length()
			if dist >= step:
				var dir: Vector2 = remaining / dist
				var steps: int = int(dist / step)
				if steps > 30:
					steps = 30
				for i in range(1, steps + 1):
					var pos: Vector2 = _last_piece_center + dir * (step * float(i))
					controller.place_floor_piece(pos, false)
				_last_piece_center = _last_piece_center + dir * (step * float(steps))
				_queue_redraw_all()
		return
	if _drag_kind == "floor_piece":
		if controller.room.floor_layer != null and _drag_piece_index >= 0:
			var tile_size: float = float(controller.room.floor_layer.tile_size)
			controller.move_floor_piece(_drag_piece_index, screen_to_world(local_pos) / tile_size)
			_queue_redraw_all()
		return
	if _drag_kind == "floor_piece_erase":
		if controller.room.floor_layer != null:
			var tile_size_e: float = float(controller.room.floor_layer.tile_size)
			controller.remove_floor_piece_at(screen_to_world(local_pos) / tile_size_e)
			_queue_redraw_all()
		return
	var cell: Vector2i = local_to_cell(local_pos)
	if not controller.room.in_bounds(cell):
		return
	match _drag_kind:
		"stroke":
			if cell != _last_paint_cell:
				_last_paint_cell = cell
				if controller.tool == "eraser":
					controller.erase_at(cell)
				else:
					controller.paint_at(cell)
		"rect":
			if cell != _drag_end_cell:
				_drag_end_cell = cell
				_queue_redraw_all()
		"move":
			if cell != _drag_end_cell:
				_drag_end_cell = cell
				_queue_redraw_all()


func _begin_pointer_release(local_pos: Vector2) -> void:
	if _panning:
		_panning = false
		_pointer_down = false
		_set_hover_from_local(local_pos)
		return
	if not _pointer_down:
		return
	_pointer_down = false
	if _drag_kind == "floor" or _drag_kind == "floor_piece" or _drag_kind == "floor_piece_erase" or _drag_kind == "floor_piece_paint" or _drag_kind == "floor_carve_freehand":
		_drag_kind = ""
		_last_floor_cell = INVALID_CELL
		_drag_piece_index = -1
		controller.end_floor_stroke()
		_set_hover_from_local(local_pos)
		_queue_redraw_all()
		return
	if _drag_kind == "terrain_vertex":
		_drag_kind = ""
		_drag_poly_index = -1
		_drag_vertex_index = -1
		_set_hover_from_local(local_pos)
		_queue_redraw_all()
		return
	var cell: Vector2i = local_to_cell(local_pos)
	var inside: bool = controller.room.in_bounds(cell)
	if _drag_kind == "rect" and _drag_start_cell.x >= 0:
		var end_cell: Vector2i = cell if inside else _drag_end_cell
		if end_cell.x < 0:
			end_cell = _drag_start_cell
		controller.fill_rect(_drag_start_cell, end_cell)
	elif _drag_kind == "move" and _drag_start_cell.x >= 0:
		if inside and cell != _drag_start_cell:
			controller.move_selected(cell)
	_drag_kind = ""
	_drag_start_cell = INVALID_CELL
	_drag_end_cell = INVALID_CELL
	_last_paint_cell = INVALID_CELL
	_set_hover_from_local(local_pos)
	_queue_redraw_all()


# ---------------------------------------------------------------------------
# Реакция на контроллер
# ---------------------------------------------------------------------------

func _on_room_changed() -> void:
	_sync_terrain_layer()
	_queue_redraw_all()


func _on_selection_changed() -> void:
	_queue_redraw_all()


func _on_tool_changed(_tool_id: String) -> void:
	if _carve_active:
		cancel_carve_line()
	if controller != null and controller.terrain_polygon_drawing:
		controller.cancel_terrain_polygon()
	if controller != null and controller.terrain_cut_drawing:
		controller.cancel_terrain_cut()
	if _drag_kind == "floor" or _drag_kind == "floor_piece" or _drag_kind == "floor_piece_erase" or _drag_kind == "floor_piece_paint" or _drag_kind == "floor_carve_freehand":
		controller.end_floor_stroke()
	_drag_kind = ""
	_drag_start_cell = INVALID_CELL
	_drag_end_cell = INVALID_CELL
	_last_floor_cell = INVALID_CELL
	_drag_piece_index = -1
	_pointer_down = false
	_queue_redraw_all()


func _on_active_item_changed(_item_id: String) -> void:
	_queue_redraw_all()


func _on_room_replaced() -> void:
	_pointer_down = false
	_panning = false
	_drag_kind = ""
	_drag_start_cell = INVALID_CELL
	_drag_end_cell = INVALID_CELL
	_last_paint_cell = INVALID_CELL
	_last_floor_cell = INVALID_CELL
	_drag_piece_index = -1
	_hover_floor_cell = INVALID_CELL
	_sync_terrain_layer()
	_queue_redraw_all()
	if is_inside_tree():
		call_deferred("fit_view")
