extends SceneTree
## Кисть тайлов из атласа: godot --headless --path . --script res://tests/tile_brush_test.gd

var _failed: int = 0


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("FAIL: " + message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _tile_of(props: Dictionary) -> Vector2i:
	var raw: Variant = props.get("tile", [])
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(round(float(raw[0]))), int(round(float(raw[1]))))
	return Vector2i(-1, -1)


func _run() -> void:
	App.register_input_actions()

	# Атлас 4x3 клетки по 16 px создаётся во временной папке.
	var temp_dir: String = "user://tile_brush_test"
	DirAccess.make_dir_recursive_absolute(temp_dir)
	var source_image: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	source_image.fill(Color(0.8, 0.4, 0.2, 1.0))
	source_image.set_pixel(1, 1, Color(0.0, 1.0, 0.0, 0.5))
	var source_path: String = temp_dir + "/atlas_src.png"
	source_image.save_png(source_path)

	# Импорт атласа.
	var imported: Dictionary = BackgroundController.import_image(source_path, TileBrush.ASSET_KIND)
	_check(bool(imported.get("ok", false)), "import atlas ok")
	var atlas_path: String = str(imported.get("path", ""))
	_check("/atlas/" in atlas_path, "atlas stored in atlas folder")

	# Размер клетки: по умолчанию 48, потом из JSON 16.
	_check(TileBrush.tile_size_of(atlas_path) == Vector2i(48, 48), "default tile size is 48")
	_check(TileBrush.save_tile_size(atlas_path, Vector2i(16, 16)), "save tile size json")
	_check(FileAccess.file_exists(TileBrush.size_json_path(atlas_path)), "json file next to atlas")
	_check(TileBrush.tile_size_of(atlas_path) == Vector2i(16, 16), "tile size read from json")
	TileBrush.clear_caches()

	# Покраска одного тайла и штампа 2x2.
	var room: RoomData = RoomData.new(10, 10, "start", "map")
	var controller: EditorController = EditorController.new(room)
	controller.set_active_item("map_ground")
	controller.set_tile_atlas(atlas_path, Vector2i(1, 0), Vector2i.ONE, false)
	_check(controller.paint_at(Vector2i(2, 3)), "paint single tile")
	var single: Variant = room.get_entry(GameConfig.LAYER_BACK, Vector2i(2, 3))
	_check(single != null and str(single.props.get("tile_atlas", "")) == atlas_path, "single cell stores atlas")
	_check(single != null and _tile_of(single.props) == Vector2i(1, 0), "single cell stores tile")

	controller.set_tile_atlas(atlas_path, Vector2i(0, 1), Vector2i(2, 2), false)
	_check(controller.stamp_tile_atlas(Vector2i(4, 4)), "stamp 2x2")
	var expected: Dictionary = {
		Vector2i(4, 4): Vector2i(0, 1), Vector2i(5, 4): Vector2i(1, 1),
		Vector2i(4, 5): Vector2i(0, 2), Vector2i(5, 5): Vector2i(1, 2),
	}
	for cell in expected.keys():
		var entry: Variant = room.get_entry(GameConfig.LAYER_BACK, cell)
		_check(entry != null and str(entry.props.get("tile_atlas", "")) == atlas_path and _tile_of(entry.props) == expected[cell], "stamp cell %s" % str(cell))

	# Один штамп — одна команда Undo/Redo.
	controller.undo()
	var all_gone: bool = true
	for cell in expected.keys():
		if room.get_entry(GameConfig.LAYER_BACK, cell) != null:
			all_gone = false
	_check(all_gone, "one undo removes whole stamp")
	controller.redo()
	var all_back: bool = true
	for cell in expected.keys():
		if room.get_entry(GameConfig.LAYER_BACK, cell) == null:
			all_back = false
	_check(all_back, "one redo restores whole stamp")

	# Сериализация туда и обратно.
	var dict_text: String = JSON.stringify(room.to_dict())
	var loaded: Dictionary = RoomData.from_dict(JSON.parse_string(dict_text))
	_check(bool(loaded.get("ok", false)), "room loads after save")
	var loaded_room: RoomData = loaded.get("room", null)
	var loaded_entry: Variant = loaded_room.get_entry(GameConfig.LAYER_BACK, Vector2i(5, 4)) if loaded_room != null else null
	_check(loaded_entry != null and str(loaded_entry.props.get("tile_atlas", "")) == atlas_path and _tile_of(loaded_entry.props) == Vector2i(1, 1), "tile survives save and load")

	# Старое сохранение без новых полей загружается.
	var old_room: RoomData = RoomData.new(6, 6, "start", "map")
	old_room.set_entry(GameConfig.LAYER_BACK, Vector2i(1, 1), {"id": "map_ground", "props": {"texture": "", "tint": "#888888", "layer": 1}})
	var old_loaded: Dictionary = RoomData.from_dict(JSON.parse_string(JSON.stringify(old_room.to_dict())))
	_check(bool(old_loaded.get("ok", false)), "old room loads")
	var old_loaded_room: RoomData = old_loaded.get("room", null)
	_check(old_loaded_room != null and old_loaded_room.get_entry(GameConfig.LAYER_BACK, Vector2i(1, 1)) != null, "old room keeps ground cell")

	# План отрисовки: исходный прямоугольник тайла из атласа.
	TileBrush.clear_caches()
	var plan: Array = TileBrush.draw_plan(room)
	_check(plan.size() == 5, "plan has five tile cells")
	var found_src: bool = false
	var found_single: bool = false
	for op in plan:
		var dest: Rect2 = op[1]
		var src: Rect2 = op[2]
		if dest.position == Vector2(4.0, 4.0) * float(GameConfig.CELL_SIZE) and src == Rect2(0.0, 16.0, 16.0, 16.0):
			found_src = true
		if dest.position == Vector2(2.0, 3.0) * float(GameConfig.CELL_SIZE) and src == Rect2(16.0, 0.0, 16.0, 16.0):
			found_single = true
	_check(found_src, "plan source rect for stamp tile")
	_check(found_single, "plan source rect for single tile")

	# Ластик убирает клетку, Undo возвращает, Redo повторяет.
	_check(controller.erase_at(Vector2i(4, 4)), "eraser removes tile cell")
	_check(room.get_entry(GameConfig.LAYER_BACK, Vector2i(4, 4)) == null, "cell erased")
	controller.undo()
	_check(room.get_entry(GameConfig.LAYER_BACK, Vector2i(4, 4)) != null, "undo restores erased cell")
	controller.redo()
	_check(room.get_entry(GameConfig.LAYER_BACK, Vector2i(4, 4)) == null, "redo erases again")
	controller.undo()

	# Набор тайлов для случайного чередования (как Probability в TileMap).
	var random_room: RoomData = RoomData.new(10, 10, "start", "map")
	var random_controller: EditorController = EditorController.new(random_room)
	random_controller.set_active_item("map_ground")
	var variant_set: Array = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]
	random_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i.ONE, false, variant_set)
	_check(random_controller.tile_atlas_variants.size() == 3, "three variants stored")
	var seen: Array = []
	var all_in_set: bool = true
	for x in range(8):
		for y in range(2):
			random_controller.paint_at(Vector2i(x, y))
			var painted: Variant = random_room.get_entry(GameConfig.LAYER_BACK, Vector2i(x, y))
			if painted == null or str(painted.props.get("tile_atlas", "")) != atlas_path:
				all_in_set = false
				continue
			var pos: Vector2i = _tile_of(painted.props)
			if not variant_set.has(pos):
				all_in_set = false
			if not seen.has(pos):
				seen.append(pos)
	_check(all_in_set, "painted tiles come only from variant set")
	_check(seen.size() >= 2, "variants alternate randomly over stroke")

	# Веса: тяжёлый тайл выпадает чаще, веса сохраняются в JSON рядом с атласом.
	var heavy: Vector2i = Vector2i(1, 0)
	_check(TileBrush.save_tile_weights(atlas_path, {Vector2i(0, 0): 1.0, heavy: 100.0}), "save tile weights json")
	var loaded_weights: Dictionary = TileBrush.tile_weights_of(atlas_path)
	_check(is_equal_approx(float(loaded_weights.get(heavy, 0.0)), 100.0), "tile weights read from json")
	_check(TileBrush.save_tile_size(atlas_path, Vector2i(16, 16)), "save size keeps weights")
	_check(is_equal_approx(float(TileBrush.tile_weights_of(atlas_path).get(heavy, 0.0)), 100.0), "size save does not lose weights")
	var weighted_room: RoomData = RoomData.new(10, 10, "start", "map")
	var weighted_controller: EditorController = EditorController.new(weighted_room)
	weighted_controller.set_active_item("map_ground")
	weighted_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i.ONE, false, [Vector2i(0, 0), heavy], {Vector2i(0, 0): 1.0, heavy: 100.0})
	var heavy_hits: int = 0
	for x in range(8):
		for y in range(2):
			weighted_controller.paint_at(Vector2i(x, y))
			var weighted_entry: Variant = weighted_room.get_entry(GameConfig.LAYER_BACK, Vector2i(x, y))
			if weighted_entry != null and _tile_of(weighted_entry.props) == heavy:
				heavy_hits += 1
	_check(heavy_hits > 12, "heavy variant is picked more often (%d of 16)" % heavy_hits)

	# Штамп с карты (паттерн): копируем 2×2 с карты и ставим в другое место.
	var pattern_room: RoomData = RoomData.new(12, 12, "start", "map")
	var pattern_controller: EditorController = EditorController.new(pattern_room)
	pattern_controller.set_active_item("map_ground")
	pattern_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i(2, 2), false)
	pattern_controller.stamp_tile_atlas(Vector2i(1, 1))
	var copied_ok: int = pattern_controller.copy_tile_pattern(Vector2i(1, 1), Vector2i(2, 2))
	_check(copied_ok == 4 and pattern_controller.pattern_size == Vector2i(2, 2), "pattern copies 2x2 block")
	_check(pattern_controller.is_tile_pattern(), "pattern is active after copy")
	_check(pattern_controller.stamp_tile_pattern(Vector2i(6, 6)), "pattern stamps at new place")
	var pattern_match: bool = true
	for dy in range(2):
		for dx in range(2):
			var src_entry: Variant = pattern_room.get_entry(GameConfig.LAYER_BACK, Vector2i(1 + dx, 1 + dy))
			var dst_entry: Variant = pattern_room.get_entry(GameConfig.LAYER_BACK, Vector2i(6 + dx, 6 + dy))
			if src_entry == null or dst_entry == null or _tile_of(src_entry.props) != _tile_of(dst_entry.props):
				pattern_match = false
	_check(pattern_match, "pattern keeps tile positions")
	pattern_controller.undo()
	var pattern_gone: bool = true
	for dy in range(2):
		for dx in range(2):
			if pattern_room.get_entry(GameConfig.LAYER_BACK, Vector2i(6 + dx, 6 + dy)) != null:
				pattern_gone = false
	_check(pattern_gone, "one undo removes whole pattern stamp")

	# Поворот и отражение штампа целиком (как кнопки R/F в панели TileMap Godot).
	_check(pattern_controller.rotate_tile_pattern_cw() and pattern_controller.pattern_size == Vector2i(2, 2), "pattern rotates keeping 2x2")
	_check(pattern_controller.stamp_tile_pattern(Vector2i(6, 8)), "rotated pattern stamps")
	var rot_corner: Variant = pattern_room.get_entry(GameConfig.LAYER_BACK, Vector2i(7, 8))
	var rot_other: Variant = pattern_room.get_entry(GameConfig.LAYER_BACK, Vector2i(6, 8))
	_check(rot_corner != null and _tile_of(rot_corner.props) == Vector2i(0, 0) and int(rot_corner.props.get("rot", 0)) == 1, "rotated pattern moves corner tile and turns it")
	_check(rot_other != null and _tile_of(rot_other.props) == Vector2i(0, 1), "rotated pattern moves bottom-left tile to top-left")
	pattern_controller.undo()
	_check(pattern_controller.flip_tile_pattern_h(), "pattern flips horizontally")
	_check(pattern_controller.stamp_tile_pattern(Vector2i(6, 8)), "flipped pattern stamps")
	var flip_entry: Variant = pattern_room.get_entry(GameConfig.LAYER_BACK, Vector2i(6, 9))
	_check(flip_entry != null and _tile_of(flip_entry.props) == Vector2i(1, 0), "flipped pattern keeps cell order mirrored")
	if flip_entry != null:
		# Исходный тайл (1,0) без поворотов после поворота и отражения снова горизонтально отражён.
		var f_axes: Array = pattern_controller._tile_axes(posmod(int(round(float(flip_entry.props.get("rot", 0)))), 4), bool(flip_entry.props.get("transpose", false)), bool(flip_entry.props.get("flip_h", false)), bool(flip_entry.props.get("flip_v", false)))
		# Поворот на 90° по часовой дал оси (0,1) и (-1,0), отражение по горизонтали — (0,1) и (1,0).
		_check(f_axes[0] == Vector2(0.0, 1.0) and f_axes[1] == Vector2(1.0, 0.0), "rotated then flipped tile turns back correctly")
	pattern_controller.undo()

	# Автотайл 4×4 (как Terrains в Godot): тайл выбирается по соседям.
	var terrain_room: RoomData = RoomData.new(6, 6, "start", "map")
	var terrain_controller: EditorController = EditorController.new(terrain_room)
	terrain_controller.set_active_item("map_ground")
	terrain_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i.ONE, false, [], {}, true)
	_check(terrain_controller.tile_atlas_terrain, "terrain brush flag set")
	terrain_controller.paint_at(Vector2i(2, 2))
	terrain_controller.paint_at(Vector2i(3, 2))
	var terrain_left: Variant = terrain_room.get_entry(GameConfig.LAYER_BACK, Vector2i(2, 2))
	var terrain_right: Variant = terrain_room.get_entry(GameConfig.LAYER_BACK, Vector2i(3, 2))
	_check(terrain_left != null and str(terrain_left.props.get("terrain", "")) == "0,0", "terrain cell stores block base")
	_check(terrain_right != null and str(terrain_right.props.get("terrain", "")) == "0,0", "terrain neighbor belongs to same terrain")
	TileBrush.clear_caches()
	var terrain_plan: Array = TileBrush.draw_plan(terrain_room)
	var left_src: Rect2 = Rect2()
	var right_src: Rect2 = Rect2()
	for op in terrain_plan:
		var terrain_dest: Rect2 = op[1]
		if terrain_dest.position == Vector2(2.0, 2.0) * float(GameConfig.CELL_SIZE):
			left_src = op[2]
		if terrain_dest.position == Vector2(3.0, 2.0) * float(GameConfig.CELL_SIZE):
			right_src = op[2]
	# Левый сосед имеет соседа справа (бит 2 → col+2), правый — соседа слева (бит 8 → row+2).
	_check(left_src == Rect2(32.0, 0.0, 16.0, 16.0), "terrain mask right picks block col 2")
	_check(right_src == Rect2(0.0, 32.0, 16.0, 16.0), "terrain mask left picks block row 2")

	# Автотайл: внутренние углы (ряд base.y + 4 под блоком 4×4).
	var corner_room: RoomData = RoomData.new(6, 6, "start", "map")
	var corner_controller: EditorController = EditorController.new(corner_room)
	corner_controller.set_active_item("map_ground")
	corner_controller.set_tile_terrain_options(true, 1)
	corner_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i.ONE, false, [], {}, true)
	for cell in [Vector2i(2, 2), Vector2i(2, 1), Vector2i(1, 2)]:
		corner_controller.paint_at(cell)
	var corner_entry: Variant = corner_room.get_entry(GameConfig.LAYER_BACK, Vector2i(2, 2))
	_check(corner_entry != null and bool(corner_entry.props.get("terrain_corners", false)), "terrain corner flag stored")
	var corner_back: Dictionary = corner_room.layers.get(GameConfig.LAYER_BACK, {})
	# У клетки (2,2) верх и лево свои, диагональ (1,1) пустая → внутренний угол лево-верх.
	_check(TileBrush.terrain_tile_pos(corner_back, Vector2i(2, 2), atlas_path, "0,0", Vector2i(0, 0), true, 1) == Vector2i(0, 4), "inner corner tile below block")
	# Если диагональ своя — обычный тайл блока 4×4 (биты верх+лево → col 1, row 2).
	corner_controller.paint_at(Vector2i(1, 1))
	_check(TileBrush.terrain_tile_pos(corner_back, Vector2i(2, 2), atlas_path, "0,0", Vector2i(0, 0), true, 1) == Vector2i(1, 2), "filled corner uses sides mask")
	_check(TileBrush.terrain_tile_pos(corner_back, Vector2i(2, 2), atlas_path, "0,0", Vector2i(0, 0), false, 1) == Vector2i(1, 2), "sides-only mode ignores corners")

	# Приоритет территории: старшую территорию младшая кисть не перекрашивает.
	var prio_room: RoomData = RoomData.new(5, 5, "start", "map")
	var prio_controller: EditorController = EditorController.new(prio_room)
	prio_controller.set_active_item("map_ground")
	prio_controller.set_tile_terrain_options(false, 5)
	prio_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i.ONE, false, [], {}, true)
	_check(prio_controller.paint_at(Vector2i(2, 2)), "high priority terrain painted")
	prio_controller.set_tile_terrain_options(false, 1)
	prio_controller.set_tile_atlas(atlas_path, Vector2i(0, 1), Vector2i.ONE, false, [], {}, true)
	_check(not prio_controller.paint_at(Vector2i(2, 2)), "low priority brush cannot overwrite high priority terrain")
	prio_controller.set_tile_terrain_options(false, 7)
	prio_controller.set_tile_atlas(atlas_path, Vector2i(0, 1), Vector2i.ONE, false, [], {}, true)
	_check(prio_controller.paint_at(Vector2i(2, 2)), "higher priority brush overwrites terrain")
	prio_controller.set_tile_terrain_options(false, 1)
	prio_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i.ONE, false, [], {}, true)
	prio_controller.paint_at(Vector2i(3, 2))
	var prio_back: Dictionary = prio_room.layers.get(GameConfig.LAYER_BACK, {})
	# У (3,2) сосед слева (2,2) — старшая территория (приоритет 7), бит лево=8 → col 0, row 2.
	_check(TileBrush.terrain_tile_pos(prio_back, Vector2i(3, 2), atlas_path, "0,0", Vector2i(0, 0), false, 1) == Vector2i(0, 2), "higher priority neighbor counts as own terrain")

	# Автотайл разметкой (как Terrains в Godot): биты соседей у тайлов в JSON атласа.
	# Биты: 0 верх, 1 право, 2 низ, 3 лево, 4 угол ЛВ, 5 угол ПВ, 6 угол ПН, 7 угол ЛН.
	var marked_tiles: Dictionary = {
		Vector2i(0, 0): 0,   # соседей нет — одиночный тайл
		Vector2i(1, 0): 2,   # свой сосед справа
		Vector2i(0, 1): 8,   # свой сосед слева
		Vector2i(1, 1): 9,   # верх (1) + лево (8): внутренний угол, диагональ лево-верх пустая
	}
	_check(TileBrush.save_terrain_tiles(atlas_path, "земля", marked_tiles), "save terrain peering tiles")
	_check(TileBrush.terrain_names_of(atlas_path) == ["земля"], "terrain name listed from json")
	_check(TileBrush.save_terrain_tiles(atlas_path, "пустая", {}), "save empty terrain")
	_check(TileBrush.terrain_names_of(atlas_path) == ["земля", "пустая"], "empty terrain kept in list")
	_check(TileBrush.save_tile_size(atlas_path, Vector2i(16, 16)), "size save keeps terrains")
	TileBrush.clear_caches()
	var loaded_tiles: Dictionary = TileBrush.terrain_tiles_of(atlas_path, "земля")
	_check(loaded_tiles.size() == 4 and int(loaded_tiles.get(Vector2i(1, 1), 0)) == 9, "terrain peering tiles read from json")
	var marked_room: RoomData = RoomData.new(6, 6, "start", "map")
	var marked_controller: EditorController = EditorController.new(marked_room)
	marked_controller.set_active_item("map_ground")
	marked_controller.set_tile_terrain_options(false, 1, true, "земля", 0)
	marked_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i.ONE, false, [], {}, true)
	_check(marked_controller.tile_atlas_terrain and marked_controller.tile_atlas_terrain_marked, "marked terrain brush flag set")
	_check(marked_controller.paint_at(Vector2i(2, 2)), "paint marked terrain cell")
	_check(marked_controller.paint_at(Vector2i(3, 2)), "paint marked terrain neighbor")
	var marked_entry: Variant = marked_room.get_entry(GameConfig.LAYER_BACK, Vector2i(2, 2))
	_check(marked_entry != null and str(marked_entry.props.get("terrain", "")) == "земля" and bool(marked_entry.props.get("terrain_marked", false)), "marked terrain cell stores terrain name")
	var marked_back: Dictionary = marked_room.layers.get(GameConfig.LAYER_BACK, {})
	# Левый (2,2): свой сосед справа → бит 2. Правый (3,2): свой сосед слева → бит 8.
	_check(TileBrush.peering_pattern(marked_back, Vector2i(2, 2), atlas_path, "земля", 1) == 2, "peering pattern sees right neighbor only")
	_check(TileBrush.peering_pattern(marked_back, Vector2i(3, 2), atlas_path, "земля", 1) == 8, "peering pattern sees left neighbor only")
	TileBrush.clear_caches()
	var marked_plan: Array = TileBrush.draw_plan(marked_room)
	var marked_left_src: Rect2 = Rect2()
	var marked_right_src: Rect2 = Rect2()
	for op in marked_plan:
		var marked_dest: Rect2 = op[1]
		if marked_dest.position == Vector2(2.0, 2.0) * float(GameConfig.CELL_SIZE):
			marked_left_src = op[2]
		if marked_dest.position == Vector2(3.0, 2.0) * float(GameConfig.CELL_SIZE):
			marked_right_src = op[2]
	_check(marked_left_src == Rect2(16.0, 0.0, 16.0, 16.0), "peering picks right-neighbor tile")
	_check(marked_right_src == Rect2(0.0, 16.0, 16.0, 16.0), "peering picks left-neighbor tile")

	# Внутренний угол: верх и лево свои, диагональ пустая → тайл с битами 9 (верх + лево).
	_check(marked_controller.erase_at(Vector2i(3, 2)), "erase marked terrain right neighbor")
	marked_controller.paint_at(Vector2i(2, 1))
	marked_controller.paint_at(Vector2i(1, 2))
	var marked_back2: Dictionary = marked_room.layers.get(GameConfig.LAYER_BACK, {})
	_check(TileBrush.peering_pattern(marked_back2, Vector2i(2, 2), atlas_path, "земля", 1) == 9, "peering pattern sees top, left and empty inner corner")
	TileBrush.clear_caches()
	var corner_marked_plan: Array = TileBrush.draw_plan(marked_room)
	var corner_marked_src: Rect2 = Rect2()
	for op in corner_marked_plan:
		if (op[1] as Rect2).position == Vector2(2.0, 2.0) * float(GameConfig.CELL_SIZE):
			corner_marked_src = op[2]
	_check(corner_marked_src == Rect2(16.0, 16.0, 16.0, 16.0), "peering picks inner corner tile")

	# Режимы разметки: точное совпадение нужных бит важнее лишних.
	_check(TileBrush.peering_tile_pos(2, {Vector2i(0, 0): 2, Vector2i(1, 0): 18}, TileBrush.TERRAIN_MATCH_BOTH) == Vector2i(0, 0), "exact match wins in both mode")
	_check(TileBrush.peering_tile_pos(2, {Vector2i(0, 0): 0, Vector2i(1, 0): 2}, TileBrush.TERRAIN_MATCH_SIDES) == Vector2i(1, 0), "sides-only match ignores unrelated corners")
	_check(TileBrush.peering_tile_pos(2, {Vector2i(0, 0): 0, Vector2i(1, 0): 18}, TileBrush.TERRAIN_MATCH_CORNERS) == Vector2i(0, 0), "corners-only match ignores sides")
	# Битам «стороны» 0 не нужны стороны: в режиме «только стороны» подойдёт любой тайл без сторон.
	_check(TileBrush.peering_tile_pos(0, {Vector2i(0, 0): 5, Vector2i(1, 0): 1}, TileBrush.TERRAIN_MATCH_SIDES) == Vector2i(1, 0), "sides-only match picks fewest mismatches")
	_check(TileBrush.peering_tile_pos(0, {}, TileBrush.TERRAIN_MATCH_BOTH) == Vector2i(-1, -1), "empty terrain has no tile")

	# Смешивание наборов: одна кисть чередует тайлы из двух атласов, у каждого свой вес.
	var source2: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	source2.fill(Color(0.2, 0.5, 0.9, 1.0))
	var source2_path: String = temp_dir + "/atlas2_src.png"
	source2.save_png(source2_path)
	var imported2: Dictionary = BackgroundController.import_image(source2_path, TileBrush.ASSET_KIND)
	_check(bool(imported2.get("ok", false)), "import second atlas ok")
	var atlas2_path: String = str(imported2.get("path", ""))
	_check(TileBrush.save_tile_size(atlas2_path, Vector2i(16, 16)), "save second atlas tile size")
	var mixed_room: RoomData = RoomData.new(10, 10, "start", "map")
	var mixed_controller: EditorController = EditorController.new(mixed_room)
	mixed_controller.set_active_item("map_ground")
	var mixed_key1: String = mixed_controller._tile_weight_key(atlas_path, Vector2i(0, 0))
	var mixed_key2: String = mixed_controller._tile_weight_key(atlas2_path, Vector2i(1, 1))
	mixed_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i.ONE, false, [
		{"path": atlas_path, "tile": Vector2i(0, 0)},
		{"path": atlas2_path, "tile": Vector2i(1, 1)},
	], {mixed_key1: 1.0, mixed_key2: 100.0})
	_check(mixed_controller.tile_atlas_variants.size() == 2, "mixed set keeps tiles from both atlases")
	var mixed_seen: Dictionary = {}
	var mixed_ok: bool = true
	for x in range(8):
		for y in range(2):
			mixed_controller.paint_at(Vector2i(x, y))
			var mixed_entry: Variant = mixed_room.get_entry(GameConfig.LAYER_BACK, Vector2i(x, y))
			if mixed_entry == null:
				mixed_ok = false
				continue
			var cell_atlas: String = str(mixed_entry.props.get("tile_atlas", ""))
			var cell_tile: Vector2i = _tile_of(mixed_entry.props)
			if not ((cell_atlas == atlas_path and cell_tile == Vector2i(0, 0)) or (cell_atlas == atlas2_path and cell_tile == Vector2i(1, 1))):
				mixed_ok = false
			var seen_key: String = "%s:%s" % [cell_atlas, str(cell_tile)]
			mixed_seen[seen_key] = int(mixed_seen.get(seen_key, 0)) + 1
	_check(mixed_ok, "mixed brush paints tiles from both atlases")
	_check(int(mixed_seen.get("%s:%s" % [atlas2_path, str(Vector2i(1, 1))], 0)) > 12, "heavy tile from second atlas is picked more often")
	BackgroundController.delete_custom_asset(atlas2_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(source2_path))

	# Ориентация тайла: отражение по вертикали, поворот на 90° и транспонирование.
	var orient_room: RoomData = RoomData.new(6, 6, "start", "map")
	var orient_controller: EditorController = EditorController.new(orient_room)
	orient_controller.set_active_item("map_ground")
	orient_controller.set_tile_transform(true, 1, true)
	orient_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i.ONE, false)
	orient_controller.paint_at(Vector2i(1, 1))
	var orient_entry: Variant = orient_room.get_entry(GameConfig.LAYER_BACK, Vector2i(1, 1))
	_check(orient_entry != null and bool(orient_entry.props.get("flip_v", false)) and int(orient_entry.props.get("rot", 0)) == 1 and bool(orient_entry.props.get("transpose", false)), "tile orientation stored")
	TileBrush.clear_caches()
	var orient_plan: Array = TileBrush.draw_plan(orient_room)
	_check(orient_plan.size() == 1, "orientation plan has one tile")
	if orient_plan.size() == 1:
		var orient_src: Rect2 = orient_plan[0][2]
		_check(orient_src == Rect2(0.0, 16.0, 16.0, -16.0), "vertical flip uses negative source height")
		var orient_dest: Rect2 = orient_plan[0][1]
		# Транспонирование: оси (0,1) и (1,0), затем поворот на 90° по часовой: (-1,0) и (0,1).
		var expected_xf: Transform2D = Transform2D(Vector2(-1.0, 0.0), Vector2(0.0, 1.0), orient_dest.position + Vector2(float(GameConfig.CELL_SIZE), 0.0))
		_check(orient_plan[0][4] == expected_xf, "rotation and transpose matrix")
	var cell_rect: Rect2 = Rect2(Vector2(96.0, 96.0), Vector2(48.0, 48.0))
	_check(TileBrush.tile_draw_transform(cell_rect, 48.0, 0, false) == Transform2D(Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(96.0, 96.0)), "no rotation keeps tile in place")
	_check(TileBrush.tile_draw_transform(cell_rect, 48.0, 1, false) == Transform2D(Vector2(0.0, 1.0), Vector2(-1.0, 0.0), Vector2(144.0, 96.0)), "rotate 90 clockwise matrix")
	_check(TileBrush.tile_draw_transform(cell_rect, 48.0, 0, true) == Transform2D(Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(96.0, 96.0)), "transpose swaps axes")

	# Слои тайла: физ. слой (твёрдые клетки), навигация и окклюзия.
	var layers_room: RoomData = RoomData.new(6, 6, "start", "map")
	var layers_controller: EditorController = EditorController.new(layers_room)
	layers_controller.set_active_item("map_ground")
	layers_controller.set_tile_layers(true, true, true)
	layers_controller.set_tile_atlas(atlas_path, Vector2i(0, 0), Vector2i.ONE, false)
	layers_controller.paint_at(Vector2i(1, 1))
	layers_controller.paint_at(Vector2i(2, 1))
	var layers_entry: Variant = layers_room.get_entry(GameConfig.LAYER_BACK, Vector2i(1, 1))
	_check(layers_entry != null and bool(layers_entry.props.get("tile_solid", false)) and bool(layers_entry.props.get("tile_nav", false)) and bool(layers_entry.props.get("tile_occluder", false)), "tile layer flags stored")
	var layers_loaded: Dictionary = RoomData.from_dict(JSON.parse_string(JSON.stringify(layers_room.to_dict())))
	var layers_loaded_room: RoomData = layers_loaded.get("room", null)
	var layers_loaded_entry: Variant = layers_loaded_room.get_entry(GameConfig.LAYER_BACK, Vector2i(1, 1)) if layers_loaded_room != null else null
	_check(layers_loaded_entry != null and bool(layers_loaded_entry.props.get("tile_solid", false)), "tile layer flags survive save and load")
	var runtime: RoomRuntime = RoomRuntime.new()
	runtime.build(layers_room, null, false)
	var tile_body: StaticBody2D = runtime.get_node_or_null("GroundTiles") as StaticBody2D
	_check(tile_body != null, "solid ground tiles build a static body")
	_check(tile_body != null and tile_body.get_child_count() == 1, "two adjacent solid tiles merge into one collision shape")
	runtime.clear()
	runtime.free()

	# Отсутствующий файл и индекс вне атласа пропускаются без ошибок.
	var missing_room: RoomData = RoomData.new(4, 4, "start", "map")
	missing_room.set_entry(GameConfig.LAYER_BACK, Vector2i(1, 1), {"id": "map_ground", "props": {"tile_atlas": "res://missing_atlas/atlas.png", "tile": [0, 0]}})
	missing_room.set_entry(GameConfig.LAYER_BACK, Vector2i(2, 2), {"id": "map_ground", "props": {"tile_atlas": atlas_path, "tile": [99, 99]}})
	TileBrush.clear_caches()
	var missing_plan: Array = TileBrush.draw_plan(missing_room)
	_check(missing_plan.is_empty(), "missing atlas and out-of-range tile are skipped")

	# Уборка временных файлов.
	BackgroundController.delete_custom_asset(atlas_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(source_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_dir))

	print("tile_brush_test: ", "OK" if _failed == 0 else "FAILED %d" % _failed)
	quit(0 if _failed == 0 else 1)
