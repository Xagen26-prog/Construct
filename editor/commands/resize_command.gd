class_name ResizeCommand
extends EditorCommand
## Изменение размера комнаты с возможностью отмены.
## При уменьшении клетки за новыми границами удаляются и запоминаются;
## undo возвращает прежний размер и все удалённые клетки.

var room: RoomData
var old_width: int
var old_height: int
var new_width: int
var new_height: int
var removed: Array = []
var removed_fx: Dictionary = {}
var old_floor: FloorLayer = null


func _init(p_room: RoomData = null, p_new_width: int = 0, p_new_height: int = 0) -> void:
	room = p_room
	if room != null:
		old_width = room.width
		old_height = room.height
	new_width = p_new_width
	new_height = p_new_height
	label = "Размер комнаты: %d×%d" % [new_width, new_height]


func execute() -> void:
	if room == null:
		return
	removed.clear()
	removed_fx.clear()
	old_floor = room.floor_layer.clone() if room.floor_layer != null else null
	room.width = new_width
	room.height = new_height
	if room.floor_layer != null:
		room.floor_layer.configure(new_width * GameConfig.CELL_SIZE, new_height * GameConfig.CELL_SIZE)
	for fx_cell in room.fx_markers.keys():
		if not room.in_bounds(fx_cell):
			removed_fx[fx_cell] = str(room.fx_markers[fx_cell])
			room.fx_markers.erase(fx_cell)
	for layer_name in GameConfig.LAYERS:
		if not room.layers.has(layer_name):
			continue
		var layer_map: Dictionary = room.layers[layer_name]
		var out_cells: Array = []
		for cell in layer_map.keys():
			if not room.in_bounds(cell):
				out_cells.append(cell)
		for cell in out_cells:
			removed.append({
				"layer": layer_name,
				"cell": cell,
				"entry": layer_map[cell],
			})
			layer_map.erase(cell)


func undo() -> void:
	if room == null:
		return
	room.width = old_width
	room.height = old_height
	for item in removed:
		room.set_entry(str(item.layer), item.cell, item.entry)
	removed.clear()
	for fx_cell in removed_fx.keys():
		room.fx_markers[fx_cell] = str(removed_fx[fx_cell])
	removed_fx.clear()
	if old_floor != null:
		room.floor_layer = old_floor.clone()
	old_floor = null
