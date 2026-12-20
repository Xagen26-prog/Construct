class_name CampaignState
extends RefCounted
## Состояние кампании: переживает переходы между файлами.

var current_file: String = ""
var entry_point: String = ""
var origin_location_id: String = ""
var completed_locations: Array = []
var hp: int = GameConfig.PLAYER_MAX_HP
var max_hp: int = GameConfig.PLAYER_MAX_HP
var coins: int = 0
var bag: Dictionary = {}
var equipment: Dictionary = {}
var stats: Dictionary = {"kills": 0, "time": 0.0}
var seed: int = 0
var last_map_file: String = ""
var last_map_position: Vector2 = Vector2.ZERO
var death_policy: String = "last_map"
var start_file: String = ""
var start_equipment: Dictionary = {}
var bag_capacity: int = 0
var has_save: bool = false

func reset() -> void:
	completed_locations.clear()
	hp = max_hp
	coins = 0
	bag = start_equipment.duplicate(true)
	equipment = start_equipment.duplicate(true)
	stats = {"kills": 0, "time": 0.0}
	origin_location_id = ""
	last_map_file = ""
	last_map_position = Vector2.ZERO

func is_completed(location_id: String) -> bool:
	return completed_locations.has(location_id)

func mark_completed(location_id: String) -> void:
	if location_id != "" and not completed_locations.has(location_id):
		completed_locations.append(location_id)

func available_requires(requires: Array) -> bool:
	for req in requires:
		if not completed_locations.has(str(req)):
			return false
	return true

func save_progress() -> Dictionary:
	var dir: String = "user://saves"
	DirAccess.make_dir_recursive_absolute(dir)
	var path: String = "%s/campaign.json" % dir
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "path": path}
	var data: Dictionary = {
		"current_file": current_file,
		"entry_point": entry_point,
		"origin_location_id": origin_location_id,
		"completed_locations": completed_locations.duplicate(),
		"hp": hp,
		"max_hp": max_hp,
		"coins": coins,
		"bag": bag.duplicate(true),
		"equipment": equipment.duplicate(true),
		"stats": stats.duplicate(true),
		"seed": seed,
		"last_map_file": last_map_file,
		"last_map_position": [last_map_position.x, last_map_position.y],
		"death_policy": death_policy,
		"start_file": start_file,
	}
	file.store_string(JSON.stringify(data, "\t") + "\n")
	file.close()
	has_save = true
	return {"ok": true, "path": path}

func load_progress() -> Dictionary:
	var path: String = "user://saves/campaign.json"
	if not FileAccess.file_exists(path):
		return {"ok": false}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false}
	var parser: JSON = JSON.new()
	var err: int = parser.parse(file.get_as_text())
	file.close()
	if err != OK:
		return {"ok": false}
	var data: Variant = parser.data
	if not (data is Dictionary):
		return {"ok": false}
	var d: Dictionary = data
	current_file = str(d.get("current_file", ""))
	entry_point = str(d.get("entry_point", ""))
	origin_location_id = str(d.get("origin_location_id", ""))
	completed_locations = d.get("completed_locations", []).duplicate()
	hp = int(d.get("hp", max_hp))
	max_hp = int(d.get("max_hp", max_hp))
	coins = int(d.get("coins", 0))
	bag = d.get("bag", {}).duplicate(true)
	equipment = d.get("equipment", {}).duplicate(true)
	stats = d.get("stats", stats).duplicate(true)
	seed = int(d.get("seed", 0))
	last_map_file = str(d.get("last_map_file", ""))
	var pos: Variant = d.get("last_map_position", [0.0, 0.0])
	if pos is Array and pos.size() == 2:
		last_map_position = Vector2(float(pos[0]), float(pos[1]))
	death_policy = str(d.get("death_policy", death_policy))
	start_file = str(d.get("start_file", start_file))
	has_save = true
	return {"ok": true}
