@tool
class_name TerrainBrush
extends Node2D
## Кисть-резец для неровного пола/рельефа с автосборкой верхней кромки.
## Работает в редакторе и в рантайме, внешних плагинов не требует.
##
## Возможности:
##  - штрих режет (CUT) или досыпает (ADD) рельеф капсулами;
##  - траектория мыши сглаживается EMA, шаг интерполяции = brush_radius * 0.2;
##  - булевы операции через Geometry2D, чистка микро-вершин, Chaikin, отсев островов;
##  - каждый остров получает свой Polygon2D и CollisionPolygon2D (с проверкой триангуляции);
##  - верхняя кромка: Line2D-цепочки по рёбрам с нормалью вверх + декор (MultiMesh или PackedScene);
##  - Undo/Redo: в редакторе через EditorUndoRedoManager, в игре свой стек (Ctrl+Z / Ctrl+Y);
##  - сериализация в компактный JSON: базовый контур + массив операций.
##
## Как рисовать в редакторе: выделить узел TerrainBrush в дереве сцены,
## зажать ЛКМ в 2D-вьюпорте и вести мышью. В рантайме: включить input_enabled.

# ---------------------------------------------------------------------------
# Экспортируемые настройки
# ---------------------------------------------------------------------------

@export_group("Кисть")
## Включена ли кисть (в редакторе реагирует только на выделенный узел).
@export var brush_enabled: bool = true
## Рисовать можно и в запущенной игре, а не только в редакторе.
@export var input_enabled: bool = false
## Режим: вырез или досыпка.
@export var tool_mode: ToolMode = ToolMode.CUT
## Радиус капсулы кисти в пикселях.
@export_range(2.0, 512.0, 0.5, "suffix:px") var brush_radius: float = 40.0
## Шаг интерполяции = brush_radius * этот коэффициент.
@export_range(0.05, 1.0, 0.01) var step_ratio: float = 0.2
## Коэффициент EMA-сглаживания траектории мыши (0..1, меньше — плавнее).
@export_range(0.05, 1.0, 0.01) var ema_alpha: float = 0.35

@export_group("Чистка геометрии")
## Минимальное расстояние между вершинами; более близкие удаляются.
@export_range(0.1, 20.0, 0.1, "suffix:px") var min_vertex_dist: float = 1.5
## Количество проходов Chaikin (0..2).
@export_range(0, 2, 1) var smoothing_passes: int = 1
## Острова площадью меньше этой отбрасываются.
@export_range(1.0, 100000.0, 1.0) var min_island_area: float = 64.0

@export_group("Визуал рельефа")
@export var terrain_color: Color = Color(0.24, 0.22, 0.28, 1.0)
## Необязательная текстура заливки (UV по локальным координатам).
@export var terrain_texture: Texture2D
## Размер тайла текстуры заливки в пикселях.
@export_range(8.0, 512.0, 1.0, "suffix:px") var terrain_tile_size: float = 64.0
## Слой физики для StaticBody2D.
@export_flags_2d_physics var collision_layer: int = 1
## Односторонняя коллизия (мосты и платформы, сквозь которые прыгают снизу).
@export var one_way_collision: bool = false
## Отступ односторонней коллизии.
@export var one_way_margin: float = 8.0
## Показывать ли CollisionPolygon2D в редакторе.
@export var show_collision: bool = true

@export_group("Верхняя кромка")
@export var edge_enabled: bool = true
## Толщина кромки в пикселях.
@export_range(1.0, 64.0, 0.5, "suffix:px") var edge_thickness: float = 6.0
## Текстура кромки (тайл вдоль линии).
@export var edge_texture: Texture2D
## Материал кромки. Если задан, используется вместо встроенного world-UV шейдера.
@export var edge_material: Material
## Включить встроенный шейдер с мировыми UV (текстура не тянется вдоль линии).
@export var edge_use_world_uv: bool = false
## Масштаб мировых UV (пикселей на один повтор текстуры).
@export_range(1.0, 1024.0, 1.0) var edge_uv_scale: float = 64.0
## Цвет/оттенок кромки.
@export var edge_tint: Color = Color(0.55, 0.85, 0.45, 1.0)
## Режим отрисовки кромки: сплошная лента, тайл, отдельные сегменты.
@export var edge_mode: EdgeMode = EdgeMode.TILE
## Зазор между сегментами в режиме SEGMENTS.
@export_range(0.0, 32.0, 0.5, "suffix:px") var edge_segment_gap: float = 5.0

@export_group("Декор кромки")
@export var decor_enabled: bool = true
## Готовые сцены-штампы (трава, снег, корни). Если заданы — используются они.
@export var stamp_scene: PackedScene
## Текстура штампа для MultiMeshInstance2D (если stamp_scene не задан).
@export var stamp_texture: Texture2D
## Плотность: штампов на 100 пикселей кромки.
@export_range(0.0, 20.0, 0.05) var stamp_density: float = 1.0
## Seed раскладки декора (детерминированность).
@export var stamp_seed: int = 1337
## Максимум штампов на весь рельеф.
@export_range(0, 2048, 1) var stamp_max_count: int = 256
## Размер квада штампа в MultiMesh.
@export var stamp_size: Vector2 = Vector2(16.0, 16.0)
@export var stamp_tint: Color = Color.WHITE
@export_range(0.05, 4.0, 0.01) var stamp_scale_min: float = 0.8
@export_range(0.05, 4.0, 0.01) var stamp_scale_max: float = 1.2
## Случайный сдвиг штампа от точки на кромке.
@export_range(0.0, 32.0, 0.1, "suffix:px") var stamp_jitter: float = 3.0
## Разброс поворота штампа в градусах.
@export_range(0.0, 180.0, 1.0, "suffix:deg") var stamp_rotation_spread: float = 15.0

@export_group("База и сохранение")
## Базовый контур рельефа. Если пуст — строится прямоугольник base_size.
@export var base_polygon: PackedVector2Array = PackedVector2Array()
## Размер базового прямоугольника (если base_polygon пуст).
@export var base_size: Vector2 = Vector2(480.0, 120.0)
## Служебное: операции штрихов, сохранённые в сцене для пересборки.
@export_storage var stored_ops: Array = []

@export_group("Кнопки редактора")
@export_tool_button("Сбросить к базовому контуру") var reset_action: Callable = _reset_to_base
@export_tool_button("Сохранить кэш в user://") var save_cache_action: Callable = _editor_save_cache
@export_tool_button("Загрузить кэш из user://") var load_cache_action: Callable = _editor_load_cache

enum ToolMode { CUT, ADD }
enum EdgeMode { SOLID, TILE, SEGMENTS }

const CACHE_PATH: String = "user://terrain_brush.json"
const DATA_VERSION: int = 1
const UP_NORMAL_THRESHOLD: float = -0.45
const SNAPSHOT_PRECISION: float = 0.01

# ---------------------------------------------------------------------------
# Внутреннее состояние (не сериализуется в сцену напрямую)
# ---------------------------------------------------------------------------

## Актуальные острова рельефа (внешние контуры, площадь > 0).
var _polys: Array = []
## Базовый контур, от которого пересобирается рельеф.
var _base: PackedVector2Array = PackedVector2Array()
## Список операций: {mode: String, points: PackedVector2Array, radius: float, seed: int}.
var _ops: Array = []
## Цепочки верхней кромки, собранные в последнем _rebuild().
var _chains: Array = []

var _stroke_active: bool = false
var _stroke_before: Dictionary = {}
var _stroke_points: PackedVector2Array = PackedVector2Array()
var _ema_point: Vector2 = Vector2.ZERO
var _last_emit: Vector2 = Vector2.ZERO

var _undo_stack: Array = []
var _redo_stack: Array = []

# Ссылки на узлы (создаются скриптом).
var _visual: Node2D
var _edge_root: Node2D
var _decor_root: Node2D
var _physics: StaticBody2D
var _world_uv_material: ShaderMaterial


# ---------------------------------------------------------------------------
# Жизненный цикл
# ---------------------------------------------------------------------------

func _ready() -> void:
	_base = _resolve_base()
	_ensure_nodes()
	if _polys.is_empty():
		# Начальное состояние всегда одно и то же: базовый контур после чистки.
		_polys = [_base.duplicate()]
		_postprocess()
		if not stored_ops.is_empty():
			_replay_ops(stored_ops)
	_rebuild()


func _ensure_nodes() -> void:
	_visual = _get_or_create_child(self, "Visual", Node2D.new()) as Node2D
	_physics = _get_or_create_child(self, "Physics", StaticBody2D.new()) as StaticBody2D
	_edge_root = _get_or_create_child(_visual, "EdgeRoot", Node2D.new()) as Node2D
	_decor_root = _get_or_create_child(_visual, "Decor", Node2D.new()) as Node2D
	_physics.collision_layer = collision_layer
	_physics.collision_mask = 0


func _get_or_create_child(parent: Node, node_name: String, fallback: Node) -> Node:
	var existing: Node = parent.get_node_or_null(node_name)
	if existing != null:
		return existing
	fallback.name = node_name
	parent.add_child(fallback)
	return fallback


# ---------------------------------------------------------------------------
# Ввод (редактор и рантайм)
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		if not brush_enabled:
			return
		if not _editor_node_selected():
			return
	elif not input_enabled:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_stroke(get_local_mouse_position())
				get_viewport().set_input_as_handled()
			elif _stroke_active:
				_end_stroke(get_local_mouse_position())
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _stroke_active:
		_continue_stroke(get_local_mouse_position())
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and not Engine.is_editor_hint():
		var key: InputEventKey = event
		if key.pressed and key.ctrl_pressed and not key.echo:
			if key.keycode == KEY_Z:
				undo()
				get_viewport().set_input_as_handled()
			elif key.keycode == KEY_Y:
				redo()
				get_viewport().set_input_as_handled()


func _editor_node_selected() -> bool:
	var editor_interface: Object = Engine.get_singleton("EditorInterface")
	if editor_interface == null:
		return false
	var selection: Object = editor_interface.get_selection()
	if selection == null:
		return false
	var nodes: Array = selection.get_selected_nodes()
	return nodes.has(self)


func _begin_stroke(pos: Vector2) -> void:
	_stroke_active = true
	_stroke_before = _make_snapshot()
	_stroke_points = PackedVector2Array()
	_stroke_points.append(pos)
	_ema_point = pos
	_last_emit = pos


func _continue_stroke(raw: Vector2) -> void:
	# EMA-фильтр гасит дёрганые точки мыши.
	_ema_point = _ema_point.lerp(raw, clampf(ema_alpha, 0.02, 1.0))
	_emit_steps_to(_ema_point)
	_rebuild()


func _emit_steps_to(target: Vector2) -> void:
	var step: float = maxf(brush_radius * step_ratio, 0.25)
	var guard: int = 0
	while _last_emit.distance_to(target) >= step and guard < 512:
		var next_point: Vector2 = _last_emit.move_toward(target, step)
		_apply_capsule_raw(_mode_string(), _last_emit, next_point, brush_radius)
		_stroke_points.append(next_point)
		_last_emit = next_point
		guard += 1


func _end_stroke(raw: Vector2) -> void:
	if not _stroke_active:
		return
	_stroke_active = false
	# На отпускании доводим штрих ровно до курсора, чтобы не обрывать его.
	_ema_point = raw
	_emit_steps_to(_ema_point)
	# Остаток до последней точки, чтобы штрих не обрывался.
	if _last_emit.distance_to(_ema_point) > 0.01:
		_apply_capsule_raw(_mode_string(), _last_emit, _ema_point, brush_radius)
		_stroke_points.append(_ema_point)
		_last_emit = _ema_point

	# Финальная чистка после всего штриха.
	_postprocess()
	var op: Dictionary = {
		"mode": _mode_string(),
		"points": _stroke_points.duplicate(),
		"radius": brush_radius,
		"seed": stamp_seed + _ops.size(),
	}
	_ops.append(op)
	stored_ops = _serialize_ops()
	var after: Dictionary = _make_snapshot()
	_push_undo(_stroke_before, after)
	_stroke_before = {}
	_stroke_points = PackedVector2Array()
	_rebuild()


func _mode_string() -> String:
	return "add" if tool_mode == ToolMode.ADD else "cut"


# ---------------------------------------------------------------------------
# Публичное API для внешнего инструмента (конструктор комнат)
# ---------------------------------------------------------------------------

## Задаёт режим штриха строкой: "cut" или "add".
func set_brush_mode(mode: String) -> void:
	tool_mode = ToolMode.ADD if mode == "add" else ToolMode.CUT


## Задаёт радиус кисти (минимум 2 px).
func set_brush_radius(value: float) -> void:
	brush_radius = maxf(value, 2.0)


## Начинает штрих в локальных координатах узла (пиксели комнаты).
func begin_stroke_at(pos: Vector2) -> void:
	_begin_stroke(pos)


## Продолжает штрих до точки pos (EMA + шаг radius * step_ratio).
func move_stroke_to(pos: Vector2) -> void:
	if _stroke_active:
		_continue_stroke(pos)


## Завершает штрих, чистит геометрию и возвращает компактный словарь рельефа.
func end_stroke_at(pos: Vector2) -> Dictionary:
	if not _stroke_active:
		return to_dict()
	_end_stroke(pos)
	return to_dict()


func is_stroke_active() -> bool:
	return _stroke_active


# ---------------------------------------------------------------------------
# Булевы операции и чистка геометрии
# ---------------------------------------------------------------------------

func _apply_capsule_raw(mode: String, a: Vector2, b: Vector2, radius: float) -> void:
	var capsule: PackedVector2Array = _make_capsule(a, b, radius)
	if capsule.size() < 3:
		return
	if mode == "cut":
		var cut_out: Array = []
		for poly in _polys:
			cut_out.append_array(Geometry2D.clip_polygons(poly, capsule))
		_polys = _keep_outer_contours(cut_out)
	else:
		var merged: Array = [capsule]
		for poly in _polys:
			var next_merged: Array = []
			for contour in merged:
				next_merged.append_array(Geometry2D.merge_polygons(contour, poly))
			merged = next_merged
		_polys = _keep_outer_contours(merged)


## Выпуклая капсула вокруг отрезка a-b (или круг, если a == b).
func _make_capsule(a: Vector2, b: Vector2, radius: float) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	var segments: int = clampi(int(radius * 0.35) + 6, 6, 16)
	var delta: Vector2 = b - a
	if delta.length_squared() < 0.000001:
		for i in segments:
			var ang: float = TAU * float(i) / float(segments)
			result.append(a + Vector2(cos(ang), sin(ang)) * radius)
		return _normalize_outer(result)
	var angle: float = delta.angle()
	# Полукруг вокруг точки b.
	for i in range(segments + 1):
		var ang_b: float = angle - PI * 0.5 + PI * float(i) / float(segments)
		result.append(b + Vector2(cos(ang_b), sin(ang_b)) * radius)
	# Полукруг вокруг точки a.
	for i in range(segments + 1):
		var ang_a: float = angle + PI * 0.5 + PI * float(i) / float(segments)
		result.append(a + Vector2(cos(ang_a), sin(ang_a)) * radius)
	return _normalize_outer(result)


## Оставляет только внешние контуры (отбрасывает дырки и вырожденные полигоны).
func _keep_outer_contours(polys: Array) -> Array:
	var result: Array = []
	for poly in polys:
		if not (poly is PackedVector2Array):
			continue
		var contour: PackedVector2Array = poly
		if contour.size() < 3:
			continue
		var area: float = _signed_area(contour)
		if absf(area) < 0.01:
			continue
		# Geometry2D возвращает внешние контуры с площадью > 0, а дырки — с площадью < 0.
		if area < 0.0:
			continue
		result.append(contour)
	return result


func _postprocess() -> void:
	var cleaned: Array = []
	for poly in _polys:
		var p: PackedVector2Array = _remove_micro_vertices(poly, min_vertex_dist)
		if p.size() < 3:
			continue
		for _pass in range(clampi(smoothing_passes, 0, 2)):
			p = _chaikin(p)
		p = _remove_micro_vertices(p, min_vertex_dist * 0.5)
		if p.size() < 3:
			continue
		p = _normalize_outer(p)
		if absf(_signed_area(p)) < min_island_area:
			continue
		if not _is_polygon_safe(p):
			continue
		cleaned.append(p)
	_polys = cleaned


func _remove_micro_vertices(poly: PackedVector2Array, min_dist: float) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	for point in poly:
		if result.is_empty() or result[result.size() - 1].distance_to(point) >= min_dist:
			result.append(point)
	while result.size() >= 2 and result[0].distance_to(result[result.size() - 1]) < min_dist:
		result.remove_at(result.size() - 1)
	if result.size() >= 2 and result[0].distance_to(result[result.size() - 1]) < min_dist:
		result.remove_at(result.size() - 1)
	return result


## Один проход Chaikin для замкнутого контура (срезает углы, уменьшает «пилу»).
func _chaikin(poly: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	var n: int = poly.size()
	if n < 3:
		return poly
	for i in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		result.append(a.lerp(b, 0.25))
		result.append(a.lerp(b, 0.75))
	return result


func _signed_area(poly: PackedVector2Array) -> float:
	var area: float = 0.0
	var n: int = poly.size()
	for i in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	return area * 0.5


## Приводит контур к ориентации внешнего контура (площадь > 0).
func _normalize_outer(poly: PackedVector2Array) -> PackedVector2Array:
	if poly.size() >= 3 and _signed_area(poly) < 0.0:
		var copy: PackedVector2Array = poly.duplicate()
		copy.reverse()
		return copy
	return poly


## Проверка перед физикой: полигон не ломает триангуляцию и не самопересекается.
func _is_polygon_safe(poly: PackedVector2Array) -> bool:
	if poly.size() < 3:
		return false
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(poly)
	return not tris.is_empty()


# ---------------------------------------------------------------------------
# Пересборка узлов: визуал, коллизия, кромка, декор
# ---------------------------------------------------------------------------

func _rebuild() -> void:
	_ensure_nodes()
	_clear_children(_edge_root)
	_clear_children(_decor_root)
	# Polygon2D лежат прямо в Visual; удаляем только их, служебные узлы не трогаем.
	for child in _visual.get_children():
		if child is Polygon2D:
			_visual.remove_child(child)
			child.queue_free()
	_clear_children(_physics)
	_physics.collision_layer = collision_layer
	_physics.collision_mask = 0
	_physics.visible = show_collision

	_chains.clear()
	for i in _polys.size():
		var poly: PackedVector2Array = _polys[i]
		if not _is_polygon_safe(poly):
			continue
		_add_visual_polygon(poly, i)
		_add_collision_polygon(poly)
		for chain in _extract_top_chains(poly):
			_chains.append(chain)

	if edge_enabled:
		for chain in _chains:
			_add_edge_lines(chain)
	if decor_enabled:
		_build_decor()


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _add_visual_polygon(poly: PackedVector2Array, index: int) -> void:
	var polygon_node: Polygon2D = Polygon2D.new()
	polygon_node.name = "Island_%d" % index
	polygon_node.polygon = poly
	polygon_node.color = terrain_color
	if terrain_texture != null:
		polygon_node.texture = terrain_texture
		polygon_node.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		polygon_node.texture_scale = Vector2.ONE / maxf(terrain_tile_size, 1.0)
	_visual.add_child(polygon_node)
	_visual.move_child(polygon_node, 0)


func _add_collision_polygon(poly: PackedVector2Array) -> void:
	var collision: CollisionPolygon2D = CollisionPolygon2D.new()
	collision.polygon = poly
	collision.one_way_collision = one_way_collision
	collision.one_way_collision_margin = one_way_margin
	_physics.add_child(collision)


## Ищет непрерывные цепочки рёбер с нормалью вверх (normal.y < -0.45).
func _extract_top_chains(poly: PackedVector2Array) -> Array:
	var chains: Array = []
	var n: int = poly.size()
	if n < 3:
		return chains
	var centroid: Vector2 = Vector2.ZERO
	for point in poly:
		centroid += point
	centroid /= float(n)

	var up: Array = []
	up.resize(n)
	for i in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		var edge: Vector2 = b - a
		var is_up: bool = false
		if edge.length_squared() > 0.000001:
			var normal: Vector2 = Vector2(edge.y, -edge.x).normalized()
			# Нормаль всегда наружу от центра контура.
			if normal.dot((a + b) * 0.5 - centroid) < 0.0:
				normal = -normal
			is_up = normal.y < UP_NORMAL_THRESHOLD
		up[i] = is_up

	# Старт цепочки — ребро вверх, предыдущее ребро не вверх.
	var starts: Array = []
	for i in n:
		if up[i] and not up[(i - 1 + n) % n]:
			starts.append(i)
	if starts.is_empty() and up.has(true):
		for i in n:
			if up[i]:
				starts.append(i)
				break

	var used: Array = []
	used.resize(n)
	for i in n:
		used[i] = false
	for start in starts:
		var chain: PackedVector2Array = PackedVector2Array()
		chain.append(poly[start])
		var i: int = start
		var guard: int = 0
		while guard < n and up[i] and not used[i]:
			used[i] = true
			chain.append(poly[(i + 1) % n])
			i = (i + 1) % n
			guard += 1
		if chain.size() >= 2:
			chains.append(chain)
	return chains


func _edge_material_or_null() -> Material:
	if edge_material != null:
		return edge_material
	if not edge_use_world_uv or edge_texture == null:
		return null
	if _world_uv_material == null:
		var shader: Shader = Shader.new()
		shader.code = "shader_type canvas_item;\nuniform float uv_scale = 64.0;\nvoid vertex() {\n\tUV = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy / uv_scale;\n}\n"
		_world_uv_material = ShaderMaterial.new()
		_world_uv_material.shader = shader
	_world_uv_material.set_shader_parameter("uv_scale", maxf(edge_uv_scale, 0.01))
	return _world_uv_material


func _make_edge_line(points: PackedVector2Array) -> Line2D:
	var line: Line2D = Line2D.new()
	line.points = points
	line.width = edge_thickness
	line.default_color = edge_tint
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.antialiased = true
	if edge_mode != EdgeMode.SOLID and edge_texture != null:
		line.texture = edge_texture
		line.texture_mode = Line2D.LINE_TEXTURE_TILE
	var material: Material = _edge_material_or_null()
	if material != null:
		line.material = material
	return line


func _add_edge_lines(chain: PackedVector2Array) -> void:
	if edge_mode == EdgeMode.SEGMENTS:
		for i in range(chain.size() - 1):
			var a: Vector2 = chain[i]
			var b: Vector2 = chain[i + 1]
			var delta: Vector2 = b - a
			var length: float = delta.length()
			if length <= edge_segment_gap * 2.0:
				continue
			var dir: Vector2 = delta / length
			var start: Vector2 = a + dir * edge_segment_gap * 0.5
			var end: Vector2 = b - dir * edge_segment_gap * 0.5
			var piece: PackedVector2Array = PackedVector2Array([start, end])
			_edge_root.add_child(_make_edge_line(piece))
	else:
		_edge_root.add_child(_make_edge_line(chain))


func _build_decor() -> void:
	if stamp_density <= 0.0:
		return
	if stamp_scene == null and stamp_texture == null:
		return
	var placements: Array = _collect_stamp_placements()
	if placements.is_empty():
		return
	if stamp_scene != null:
		for placement in placements:
			var instance: Node = stamp_scene.instantiate()
			if instance is Node2D:
				var node: Node2D = instance
				node.position = placement.pos
				node.rotation = placement.rot
				node.scale = Vector2(placement.scale, placement.scale)
				_decor_root.add_child(node)
			else:
				var wrapper: Node2D = Node2D.new()
				wrapper.position = placement.pos
				wrapper.rotation = placement.rot
				wrapper.scale = Vector2(placement.scale, placement.scale)
				wrapper.add_child(instance)
				_decor_root.add_child(wrapper)
		return
	# MultiMesh-вариант: один квад на штамп, текстура общая.
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	var quad: QuadMesh = QuadMesh.new()
	quad.size = stamp_size
	multimesh.mesh = quad
	multimesh.instance_count = placements.size()
	for i in placements.size():
		var placement: Dictionary = placements[i]
		var xf: Transform2D = Transform2D(placement.rot, Vector2(placement.scale, placement.scale), 0.0, placement.pos)
		multimesh.set_instance_transform_2d(i, xf)
	var mmi: MultiMeshInstance2D = MultiMeshInstance2D.new()
	mmi.name = "Stamps"
	mmi.multimesh = multimesh
	mmi.texture = stamp_texture
	mmi.modulate = stamp_tint
	_decor_root.add_child(mmi)


## Детерминированная раскладка штампов вдоль цепочек кромки.
func _collect_stamp_placements() -> Array:
	var placements: Array = []
	var spacing: float = 100.0 / maxf(stamp_density, 0.001)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = stamp_seed
	for chain in _chains:
		var next_dist: float = rng.randf_range(0.0, spacing)
		for i in range(chain.size() - 1):
			var a: Vector2 = chain[i]
			var b: Vector2 = chain[i + 1]
			var delta: Vector2 = b - a
			var seg_len: float = delta.length()
			if seg_len < 0.001:
				continue
			var dir: Vector2 = delta / seg_len
			while next_dist <= seg_len:
				if placements.size() >= stamp_max_count:
					return placements
				var pos: Vector2 = a + dir * next_dist
				pos += Vector2(
					rng.randf_range(-stamp_jitter, stamp_jitter),
					rng.randf_range(-stamp_jitter, stamp_jitter) * 0.5
				)
				var rot: float = deg_to_rad(rng.randf_range(-stamp_rotation_spread, stamp_rotation_spread))
				var sc: float = rng.randf_range(stamp_scale_min, stamp_scale_max)
				placements.append({"pos": pos, "rot": rot, "scale": sc})
				next_dist += spacing
			next_dist -= seg_len
	return placements


# ---------------------------------------------------------------------------
# Undo / Redo
# ---------------------------------------------------------------------------

func _make_snapshot() -> Dictionary:
	return {
		"polys": _polys.duplicate(true),
		"ops": _ops.duplicate(true),
	}


func _apply_snapshot(snapshot: Dictionary) -> void:
	_polys = snapshot.get("polys", []).duplicate(true)
	_ops = snapshot.get("ops", []).duplicate(true)
	stored_ops = _serialize_ops()
	_rebuild()


func _push_undo(before: Dictionary, after: Dictionary) -> void:
	_undo_stack.append(before)
	_redo_stack.clear()
	if not Engine.is_editor_hint():
		return
	# В редакторе пишем штрих в общий EditorUndoRedoManager, чтобы работал Ctrl+Z.
	var editor_interface: Object = Engine.get_singleton("EditorInterface")
	if editor_interface == null:
		return
	var undo_redo: Object = editor_interface.get_editor_undo_redo()
	if undo_redo == null:
		return
	undo_redo.create_action("Штрих кисти рельефа")
	undo_redo.add_do_method(self, "_apply_snapshot", after)
	undo_redo.add_undo_method(self, "_apply_snapshot", before)
	undo_redo.commit_action()


func undo() -> bool:
	if _undo_stack.is_empty():
		return false
	_redo_stack.append(_make_snapshot())
	_apply_snapshot(_undo_stack.pop_back())
	return true


func redo() -> bool:
	if _redo_stack.is_empty():
		return false
	_undo_stack.append(_make_snapshot())
	_apply_snapshot(_redo_stack.pop_back())
	return true


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func can_redo() -> bool:
	return not _redo_stack.is_empty()


# ---------------------------------------------------------------------------
# Сериализация: базовый контур + операции
# ---------------------------------------------------------------------------

func _resolve_base() -> PackedVector2Array:
	if base_polygon.size() >= 3:
		return _normalize_outer(base_polygon.duplicate())
	var w: float = maxf(base_size.x, 8.0)
	var h: float = maxf(base_size.y, 8.0)
	var rect: PackedVector2Array = PackedVector2Array([
		Vector2(-w * 0.5, 0.0),
		Vector2(w * 0.5, 0.0),
		Vector2(w * 0.5, h),
		Vector2(-w * 0.5, h),
	])
	return _normalize_outer(rect)


func _pack_points(points: PackedVector2Array) -> Array:
	var out: Array = []
	for point in points:
		out.append([snappedf(point.x, SNAPSHOT_PRECISION), snappedf(point.y, SNAPSHOT_PRECISION)])
	return out


func _unpack_points(raw: Variant) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if not (raw is Array):
		return out
	for item in raw:
		if item is Array and item.size() == 2:
			var pair: Array = item
			if (pair[0] is float or pair[0] is int) and (pair[1] is float or pair[1] is int):
				out.append(Vector2(float(pair[0]), float(pair[1])))
		elif item is Dictionary:
			var dict: Dictionary = item
			if dict.has("x") and dict.has("y"):
				out.append(Vector2(float(dict.x), float(dict.y)))
	return out


func _serialize_ops() -> Array:
	var out: Array = []
	for op in _ops:
		var points_value: Variant = op.get("points", PackedVector2Array())
		var packed: Array = []
		if points_value is PackedVector2Array:
			packed = _pack_points(points_value)
		elif points_value is Array:
			packed = (points_value as Array).duplicate(true)
		out.append({
			"mode": str(op.get("mode", "cut")),
			"points": packed,
			"radius": float(op.get("radius", brush_radius)),
			"seed": int(op.get("seed", 0)),
		})
	return out


## Проверка структуры словаря рельефа (без пересборки).
static func is_valid_data(data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var root: Dictionary = data
	var raw_base: Variant = root.get("base", null)
	if not (raw_base is Array) or (raw_base as Array).size() < 3:
		return false
	for item in raw_base:
		if not (item is Array) or (item as Array).size() != 2:
			return false
		if not ((item[0] is float or item[0] is int) and (item[1] is float or item[1] is int)):
			return false
	var raw_ops: Variant = root.get("ops", [])
	if not (raw_ops is Array):
		return false
	for op in raw_ops:
		if not (op is Dictionary):
			return false
		if str(op.get("mode", "")) != "cut" and str(op.get("mode", "")) != "add":
			return false
		if not (op.get("points", null) is Array):
			return false
		var radius: Variant = op.get("radius", null)
		if not (radius is float or radius is int) or float(radius) <= 0.0:
			return false
	return true


## Компактный словарь для JSON: базовый контур + массив операций.
func to_dict() -> Dictionary:
	return {
		"version": DATA_VERSION,
		"base": _pack_points(_base),
		"ops": _serialize_ops(),
	}


## Полная детерминированная пересборка рельефа из словаря.
func from_dict(data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var root: Dictionary = data
	var raw_base: PackedVector2Array = _unpack_points(root.get("base", []))
	if raw_base.size() < 3:
		return false
	_base = _normalize_outer(raw_base)
	base_polygon = _base.duplicate()
	_polys = [_base.duplicate()]
	_postprocess()
	_ops.clear()
	_undo_stack.clear()
	_redo_stack.clear()
	_replay_ops(root.get("ops", []))
	stored_ops = _serialize_ops()
	_rebuild()
	return true


func _replay_ops(ops: Variant) -> void:
	if not (ops is Array):
		return
	for raw in ops:
		if not (raw is Dictionary):
			continue
		var op: Dictionary = raw
		var mode: String = str(op.get("mode", "cut"))
		if mode != "cut" and mode != "add":
			continue
		var radius: float = float(op.get("radius", 0.0))
		if radius <= 0.0:
			continue
		var points: PackedVector2Array = _unpack_points(op.get("points", []))
		if points.is_empty():
			continue
		_apply_path_raw(mode, points, radius)
		_postprocess()
		_ops.append({
			"mode": mode,
			"points": points,
			"radius": radius,
			"seed": int(op.get("seed", 0)),
		})


## Применяет путь операции с интерполяцией шагом radius * step_ratio.
func _apply_path_raw(mode: String, points: PackedVector2Array, radius: float) -> void:
	if points.size() == 1:
		_apply_capsule_raw(mode, points[0], points[0], radius)
		return
	var step: float = maxf(radius * step_ratio, 0.25)
	for i in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var dist: float = a.distance_to(b)
		if dist < 0.0001:
			continue
		# Небольшой допуск: после округления JSON отрезок длиной ровно в шаг
		# не должен дробиться на две части.
		var pieces: int = maxi(int(ceil((dist - step * 0.02) / step)), 1)
		var prev: Vector2 = a
		for j in range(1, pieces + 1):
			var next_point: Vector2 = a.lerp(b, float(j) / float(pieces))
			_apply_capsule_raw(mode, prev, next_point, radius)
			prev = next_point


## Сохраняет JSON в файл. Возвращает OK или код ошибки.
func save_to_file(path: String = CACHE_PATH) -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict()))
	file.close()
	return OK


## Загружает JSON из файла и пересобирает рельеф.
func load_from_file(path: String = CACHE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		return false
	return from_dict(parsed)


func save_cache() -> Error:
	return save_to_file(CACHE_PATH)


func load_cache() -> bool:
	return load_from_file(CACHE_PATH)


# ---------------------------------------------------------------------------
# Кнопки редактора
# ---------------------------------------------------------------------------

func _reset_to_base() -> void:
	_base = _resolve_base()
	_polys = [_base.duplicate()]
	_ops.clear()
	stored_ops.clear()
	_undo_stack.clear()
	_redo_stack.clear()
	_postprocess()
	_rebuild()


func _editor_save_cache() -> void:
	var err: Error = save_cache()
	if err == OK:
		print("Кэш рельефа сохранён в %s" % CACHE_PATH)
	else:
		print("Не удалось сохранить кэш рельефа (код %d)" % err)


func _editor_load_cache() -> void:
	if not load_cache() and Engine.is_editor_hint():
		print("Не удалось загрузить кэш рельефа из %s" % CACHE_PATH)
