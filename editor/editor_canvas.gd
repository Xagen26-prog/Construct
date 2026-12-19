class_name EditorCanvas
extends Control
## Рабочее поле редактора: отрисовка комнаты, сетка, «призрак» активной детали,
## выделение, рамка заливки, pan/zoom (колесо, средняя кнопка, «Ладонь», пинч).
## Вся логика изменения комнаты — в EditorController; canvas только рисует и
## передаёт клетки/жесты. Перерисовка идёт по queue_redraw(), не каждый кадр.

signal view_changed(zoom: float)
signal hover_changed(cell: Vector2i)

const INVALID_CELL: Vector2i = Vector2i(-1, -1)
const MIN_ZOOM: float = 0.3
const MAX_ZOOM: float = 3.0
const WHEEL_FACTOR: float = 1.12
const PINCH_ZOOM_FACTOR: float = 1.0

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

var _touches: Dictionary = {}
var _pinching: bool = false
var _pinch_start_distance: float = 1.0
var _pinch_start_zoom: float = 1.0
var _pinch_world_anchor: Vector2 = Vector2.ZERO
var _ignore_mouse_until: int = 0

# Свободный рельеф (кисть-резец) — дочерний узел canvas в координатах комнаты.
var _terrain_brush: TerrainBrush = null
var _terrain_cursor: Line2D = null
var _terrain_source_key: String = ""
var _hover_local: Vector2 = Vector2.ZERO
var _hover_local_valid: bool = false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(160.0, 160.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	set_process(true)
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	if not mouse_exited.is_connected(_on_mouse_exited):
		mouse_exited.connect(_on_mouse_exited)
	_setup_terrain_brush()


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
	if not controller.terrain_settings_changed.is_connected(_on_terrain_settings_changed):
		controller.terrain_settings_changed.connect(_on_terrain_settings_changed)
	if _terrain_brush != null:
		_terrain_source_key = ""
		_sync_terrain_from_room(true)
	canvas_size_hint_changed()
	call_deferred("fit_view")


func canvas_size_hint_changed() -> void:
	## Вызывается после смены раскладки, чтобы кадр перерисовался.
	queue_redraw()


# ---------------------------------------------------------------------------
# Свободный рельеф (TerrainBrush)
# ---------------------------------------------------------------------------

func _setup_terrain_brush() -> void:
	if _terrain_brush != null:
		return
	_terrain_brush = TerrainBrush.new()
	_terrain_brush.name = "TerrainBrush"
	# Вводом управляет canvas, а не сам TerrainBrush.
	_terrain_brush.input_enabled = false
	_terrain_brush.brush_enabled = false
	_terrain_brush.show_collision = false
	add_child(_terrain_brush)
	# Кольцо курсора рисуется поверх рельефа (дочерний узел кисти).
	_terrain_cursor = Line2D.new()
	_terrain_cursor.name = "BrushCursor"
	_terrain_cursor.closed = true
	_terrain_cursor.width = 2.0
	_terrain_cursor.joint_mode = Line2D.LINE_JOINT_ROUND
	_terrain_cursor.antialiased = true
	_terrain_cursor.z_index = 10
	_terrain_cursor.visible = false
	_terrain_brush.add_child(_terrain_cursor)
	if controller != null and controller.room != null:
		_sync_terrain_from_room(true)


func _sync_terrain_from_room(force: bool = false) -> void:
	if _terrain_brush == null or controller == null or controller.room == null:
		return
	var has_data: bool = not controller.room.terrain.is_empty()
	var want_show: bool = has_data or controller.tool == "terrain"
	_terrain_brush.visible = want_show
	if not want_show:
		_update_terrain_cursor()
		return
	var data: Dictionary = controller.terrain_data_for_edit()
	var key: String = JSON.stringify(data)
	if force or key != _terrain_source_key:
		_terrain_source_key = key
		_terrain_brush.from_dict(data)
	_apply_terrain_settings()
	_update_terrain_cursor()


func _apply_terrain_settings() -> void:
	if _terrain_brush == null or controller == null:
		return
	_terrain_brush.set_brush_mode(controller.terrain_mode)
	_terrain_brush.set_brush_radius(controller.terrain_radius)


func _on_terrain_settings_changed() -> void:
	_apply_terrain_settings()
	_update_terrain_cursor()
	queue_redraw()


func _sync_terrain_view() -> void:
	if _terrain_brush == null:
		return
	_terrain_brush.position = pan
	_terrain_brush.scale = Vector2(zoom, zoom)


func _update_terrain_cursor() -> void:
	if _terrain_cursor == null or _terrain_brush == null or controller == null:
		return
	var show: bool = controller.tool == "terrain" and _hover_local_valid and controller.room != null and _terrain_brush.visible
	_terrain_cursor.visible = show
	if not show:
		return
	var center: Vector2 = screen_to_world(_hover_local)
	var radius: float = maxf(controller.terrain_radius, 2.0)
	var points: PackedVector2Array = PackedVector2Array()
	var segments: int = 48
	for i in range(segments):
		var angle: float = TAU * float(i) / float(segments)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	_terrain_cursor.points = points
	_terrain_cursor.width = maxf(2.0 / maxf(zoom, 0.05), 0.5)
	if controller.terrain_mode == EditorController.TERRAIN_MODE_ADD:
		_terrain_cursor.default_color = Color(0.45, 0.95, 0.55, 0.92)
	else:
		_terrain_cursor.default_color = Color(1.0, 0.42, 0.42, 0.92)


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
	_sync_terrain_view()
	_update_terrain_cursor()
	queue_redraw()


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
	_sync_terrain_view()
	_update_terrain_cursor()
	queue_redraw()


func screen_to_world(local_pos: Vector2) -> Vector2:
	return (local_pos - pan) / zoom


func local_to_cell(local_pos: Vector2) -> Vector2i:
	var world: Vector2 = screen_to_world(local_pos)
	return Vector2i(int(floor(world.x / float(GameConfig.CELL_SIZE))), int(floor(world.y / float(GameConfig.CELL_SIZE))))


func set_show_grid(enabled: bool) -> void:
	show_grid = enabled
	queue_redraw()


func set_fx_preview_enabled(enabled: bool) -> void:
	fx_preview_enabled = enabled
	if not enabled:
		_fx_time = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	## Анимация маркеров — только когда есть акценты и включён предпросмотр.
	if not fx_preview_enabled or controller == null or controller.room == null:
		return
	if controller.room.fx_markers.is_empty():
		return
	_fx_time = fmod(_fx_time + delta, 100.0)
	queue_redraw()


# ---------------------------------------------------------------------------
# Отрисовка
# ---------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#070d18"))
	if controller == null or controller.room == null:
		return
	var room: RoomData = controller.room
	_sync_terrain_view()
	var view_transform: Transform2D = Transform2D(0.0, Vector2(zoom, zoom), 0.0, pan)
	BackgroundController.apply_shader(self, BackgroundController.config_for_room(room), RoomRenderer.world_size(room))
	draw_set_transform(pan, 0.0, Vector2(zoom, zoom))
	RoomRenderer.draw_background(self, room, Vector2.ZERO, view_transform)
	if show_grid:
		RoomRenderer.draw_grid(self, room, zoom)
	RoomRenderer.draw_terrain(self, room)
	for row in room.get_ordered_entries(GameConfig.LAYER_BACK):
		ItemVisuals.draw_entry(self, row.entry, GameConfig.cell_to_center(row.cell))
	for row in room.get_ordered_entries(GameConfig.LAYER_OBJECTS):
		ItemVisuals.draw_entry(self, row.entry, GameConfig.cell_to_center(row.cell))
	_draw_overlays(room)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_overlays(room: RoomData) -> void:
	var px: float = 1.0 / maxf(zoom, 0.05)
	# Выделенная деталь.
	if controller.selected_cell != null:
		var selected: Vector2i = controller.selected_cell
		if room.in_bounds(selected):
			var selected_rect: Rect2 = GameConfig.cell_rect(selected)
			draw_rect(selected_rect.grow(4.0 * px), Color(1.0, 0.82, 0.3, 0.30), false, 5.0 * px)
			draw_rect(selected_rect.grow(1.5 * px), GamePalette.ACCENT, false, 2.5 * px)

	var hover_valid: bool = room.in_bounds(_hover_cell)
	if hover_valid and controller.tool != "terrain":
		var hover_rect: Rect2 = GameConfig.cell_rect(_hover_cell)
		draw_rect(hover_rect, Color(1.0, 1.0, 1.0, 0.35), false, maxf(1.0, 1.2 * px))

	_draw_fx_accents(room, px)

	var tool: String = controller.tool
	if tool == "hand" or tool == "terrain":
		return

	if tool == "brush" and hover_valid:
		var item_id: String = controller.active_item_id
		if Registry.has_item(item_id):
			var ghost: Dictionary = Registry.make_entry(item_id)
			ItemVisuals.draw_entry(self, ghost, GameConfig.cell_to_center(_hover_cell), 0.58)
			draw_rect(GameConfig.cell_rect(_hover_cell).grow(1.0), Color(1.0, 0.82, 0.3, 0.75), false, 2.0 * px)
	elif tool == "eraser" and hover_valid:
		var hover_rect_erase: Rect2 = GameConfig.cell_rect(_hover_cell)
		draw_rect(hover_rect_erase.grow(-2.0), Color(1.0, 0.32, 0.32, 0.20))
		draw_rect(hover_rect_erase.grow(-1.0), Color(1.0, 0.45, 0.45, 0.95), false, 2.5 * px)
		draw_line(hover_rect_erase.position + Vector2(12.0, 12.0), hover_rect_erase.end - Vector2(12.0, 12.0), Color(1.0, 0.45, 0.45, 0.8), 3.0 * px)
		draw_line(Vector2(hover_rect_erase.end.x - 12.0, hover_rect_erase.position.y + 12.0), Vector2(hover_rect_erase.position.x + 12.0, hover_rect_erase.end.y - 12.0), Color(1.0, 0.45, 0.45, 0.8), 3.0 * px)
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
		draw_rect(area, tint)
		draw_rect(area, outline, false, 2.5 * px)
		if fillable:
			ItemVisuals.draw_entry(self, Registry.make_entry(controller.active_item_id), GameConfig.cell_to_center(end_cell), 0.60)
		# Размер области в клетках — без текста, чтобы не зависеть от шрифта в _draw.
	elif tool == "picker" and hover_valid:
		draw_rect(GameConfig.cell_rect(_hover_cell).grow(-1.0), GamePalette.TEAL, false, 2.5 * px)
	elif tool == "select" and _drag_kind == "move" and _drag_start_cell.x >= 0:
		var target_cell: Vector2i = _drag_end_cell if _drag_end_cell.x >= 0 else _drag_start_cell
		if controller.selected_cell != null and controller.selected_layer != "":
			var entry: Variant = controller.get_selected_entry()
			if entry != null:
				if target_cell != controller.selected_cell:
					ItemVisuals.draw_entry(self, entry, GameConfig.cell_to_center(target_cell), 0.62)
				draw_rect(GameConfig.cell_rect(target_cell).grow(1.0), GamePalette.ACCENT, false, 2.5 * px)


func _draw_fx_accents(room: RoomData, px: float) -> void:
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
			draw_arc(center, 7.0, 0.0, TAU, 16, Color(color.r, color.g, color.b, 0.55), 2.0 * px)
			draw_circle(center, 2.5, Color(color.r, color.g, color.b, 0.65))
			continue
		var pulse: float = 0.5 + 0.5 * sin(_fx_time * 4.0 + float(cell.x + cell.y))
		draw_circle(center, 12.0 + pulse * 3.0, Color(color.r, color.g, color.b, 0.14))
		for index in range(3):
			var phase: float = fmod(_fx_time * 1.3 + float(index) * 0.33, 1.0)
			var rise: float = phase * 24.0
			var drift: float = sin((_fx_time + float(index)) * 3.0) * 5.0
			var p: Vector2 = center + Vector2(drift, -rise)
			var alpha: float = (1.0 - phase) * 0.9
			if str(preset.get("shape", "spark")) == "puff":
				draw_circle(p, 2.2 + phase * 2.4, Color(color.r, color.g, color.b, alpha * 0.6))
			else:
				draw_rect(Rect2(p - Vector2(1.6, 1.6), Vector2(3.2, 3.2)), Color(color.r, color.g, color.b, alpha))
		if fx_id == "accent_torch":
			draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -18.0), center + Vector2(6.0, -3.0), center + Vector2(0.0, 4.0), center + Vector2(-6.0, -3.0)]), Color("#fde047", 0.85))
		elif fx_id == "accent_sparks":
			draw_arc(center, 8.0, 0.0, TAU, 16, Color(color.r, color.g, color.b, 0.7), 2.0 * px)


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
		_hover_local = local_pos
		_hover_local_valid = true
		_sync_terrain_view()
		_update_terrain_cursor()
		queue_redraw()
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
	_hover_local_valid = false
	_update_terrain_cursor()
	if _hover_cell != INVALID_CELL:
		_hover_cell = INVALID_CELL
		hover_changed.emit(INVALID_CELL)
		queue_redraw()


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
			queue_redraw()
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
	_cancel_terrain_stroke()
	queue_redraw()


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
	_sync_terrain_view()
	_update_terrain_cursor()
	queue_redraw()


# ---------------------------------------------------------------------------
# Ввод: действия указателя
# ---------------------------------------------------------------------------

func _set_hover_from_local(local_pos: Vector2) -> void:
	_hover_local = local_pos
	_hover_local_valid = true
	_update_terrain_cursor()
	var cell: Vector2i = local_to_cell(local_pos)
	if controller == null or controller.room == null or not controller.room.in_bounds(cell):
		cell = INVALID_CELL
	if cell != _hover_cell:
		_hover_cell = cell
		hover_changed.emit(cell)
		queue_redraw()


func _begin_pointer_press(local_pos: Vector2, button_index: int) -> void:
	if button_index == MOUSE_BUTTON_MIDDLE or controller.tool == "hand":
		if button_index == MOUSE_BUTTON_MIDDLE or button_index == MOUSE_BUTTON_LEFT:
			_pointer_down = true
			_panning = true
			_pan_last = local_pos
			_drag_kind = ""
		return
	if controller.tool == "terrain":
		_sync_terrain_from_room()
		_terrain_brush.begin_stroke_at(screen_to_world(local_pos))
		_pointer_down = true
		_drag_kind = "terrain"
		queue_redraw()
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
	queue_redraw()


func _pointer_drag(local_pos: Vector2) -> void:
	if not _pointer_down or _panning:
		return
	if _drag_kind == "terrain":
		if _terrain_brush != null:
			_terrain_brush.move_stroke_to(screen_to_world(local_pos))
			queue_redraw()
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
				queue_redraw()
		"move":
			if cell != _drag_end_cell:
				_drag_end_cell = cell
				queue_redraw()


func _begin_pointer_release(local_pos: Vector2) -> void:
	if _panning:
		_panning = false
		_pointer_down = false
		_set_hover_from_local(local_pos)
		return
	if not _pointer_down:
		return
	_pointer_down = false
	if _drag_kind == "terrain":
		_drag_kind = ""
		if _terrain_brush != null:
			var data: Dictionary = _terrain_brush.end_stroke_at(screen_to_world(local_pos))
			_terrain_source_key = JSON.stringify(data)
			if not controller.commit_terrain(data):
				_terrain_source_key = ""
				_sync_terrain_from_room(true)
		_set_hover_from_local(local_pos)
		queue_redraw()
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
	queue_redraw()


# ---------------------------------------------------------------------------
# Реакция на контроллер
# ---------------------------------------------------------------------------

func _on_room_changed() -> void:
	_sync_terrain_from_room()
	queue_redraw()


func _cancel_terrain_stroke() -> void:
	## Прерывает незавершённый штрих рельефа (пинч, смена комнаты) без записи.
	if _terrain_brush != null and _terrain_brush.is_stroke_active():
		_terrain_brush.end_stroke_at(screen_to_world(_hover_local))
		_terrain_source_key = ""
		_sync_terrain_from_room(true)


func _on_selection_changed() -> void:
	queue_redraw()


func _on_tool_changed(_tool_id: String) -> void:
	_drag_kind = ""
	_drag_start_cell = INVALID_CELL
	_drag_end_cell = INVALID_CELL
	_pointer_down = false
	_cancel_terrain_stroke()
	_sync_terrain_from_room()
	_update_terrain_cursor()
	queue_redraw()


func _on_active_item_changed(_item_id: String) -> void:
	queue_redraw()


func _on_room_replaced() -> void:
	_pointer_down = false
	_panning = false
	_drag_kind = ""
	_drag_start_cell = INVALID_CELL
	_drag_end_cell = INVALID_CELL
	_last_paint_cell = INVALID_CELL
	_terrain_source_key = ""
	_sync_terrain_from_room(true)
	_update_terrain_cursor()
	if is_inside_tree():
		call_deferred("fit_view")
