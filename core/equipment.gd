class_name Equipment
extends RefCounted
## Слоты экипировки персонажа: 9 слотов.
## Предметы надеваются из сумки; старый предмет возвращается в освободившееся место сумки.

signal changed
signal active_weapon_changed(item)

const SLOTS: Array = ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring1", "ring2", "artifact"]

var bag: Bag = null
var active_weapon_slot: String = "melee"
var _slots: Dictionary = {}


func _init(p_bag: Bag = null) -> void:
	bag = p_bag
	_clear_slots()


func _clear_slots() -> void:
	_slots.clear()
	for slot in SLOTS:
		_slots[str(slot)] = {}


func set_bag(p_bag: Bag) -> void:
	bag = p_bag


func get_slot(slot: String) -> Dictionary:
	if not _slots.has(slot):
		return {}
	var value: Variant = _slots[slot]
	if value is Dictionary and not (value as Dictionary).is_empty():
		return value
	return {}


func get_active_item() -> Dictionary:
	return get_slot(active_weapon_slot)


func get_active_weapon() -> Dictionary:
	var item: Dictionary = get_active_item()
	if item.is_empty():
		return {}
	var weapon: Variant = item.get("weapon", {})
	if weapon is Dictionary and not (weapon as Dictionary).is_empty():
		return (weapon as Dictionary).duplicate(true)
	return {}


func slot_for_item(item: Dictionary, preferred_slot: String = "") -> String:
	## Слот, куда предмет может лечь. Для колец — первый свободный, либо выбранный.
	var slot_type: String = str(item.get("slot_type", ""))
	if preferred_slot != "":
		if not GearDefs.is_equip_slot(preferred_slot):
			return ""
		if preferred_slot == "ring1" or preferred_slot == "ring2":
			return preferred_slot if slot_type == "ring" else ""
		return preferred_slot if preferred_slot == slot_type else ""
	if slot_type == "ring":
		if get_slot("ring1").is_empty():
			return "ring1"
		if get_slot("ring2").is_empty():
			return "ring2"
		return ""
	if GearDefs.is_equip_slot(slot_type):
		return slot_type
	return ""


func free_slot_for(item: Dictionary) -> String:
	## Только пустой слот. Для колец — первый свободный; если оба заняты, "".
	var target: String = slot_for_item(item)
	if target == "":
		return ""
	if get_slot(target).is_empty():
		return target
	return ""


func is_slot_free_for(item: Dictionary) -> bool:
	return free_slot_for(item) != ""


func equip(item_id: int, target_slot: String = "") -> bool:
	## Надевает предмет из сумки. Занятый слот обменивается: старый предмет идёт в сумку.
	if bag == null:
		return false
	var item: Dictionary = bag.get_item(item_id)
	if item.is_empty():
		return false
	var slot: String = slot_for_item(item, target_slot)
	if slot == "":
		return false
	var old_item: Dictionary = get_slot(slot)
	# Сначала убираем новый предмет из сумки: его место примет старый.
	bag.remove(item_id)
	if not old_item.is_empty():
		if not bag.add(old_item):
			# Сумка неожиданно полна — возвращаем новый предмет обратно.
			bag.add(item)
			return false
	_slots[slot] = item
	changed.emit()
	if slot == active_weapon_slot:
		active_weapon_changed.emit(item)
	return true


func force_equip_item(item: Dictionary, target_slot: String = "") -> bool:
	## Кладёт предмет в слот напрямую, без сумки (стартовая экипировка, совместимость).
	if item.is_empty():
		return false
	var slot: String = slot_for_item(item, target_slot)
	if slot == "":
		return false
	_slots[slot] = item
	changed.emit()
	if slot == active_weapon_slot:
		active_weapon_changed.emit(item)
	return true


func drop_slot(slot: String) -> Dictionary:
	## Забирает предмет из слота без возврата в сумку (выброс на пол).
	if not _slots.has(slot):
		return {}
	var item: Dictionary = get_slot(slot)
	if item.is_empty():
		return {}
	_slots[slot] = {}
	changed.emit()
	if slot == active_weapon_slot:
		active_weapon_changed.emit({})
	return item


func unequip(slot: String) -> bool:
	## Снимает предмет в сумку. Без места в сумке снятие невозможно.
	if bag == null or bag.is_full():
		return false
	var item: Dictionary = get_slot(slot)
	if item.is_empty():
		return false
	if not bag.add(item):
		return false
	_slots[slot] = {}
	changed.emit()
	if slot == active_weapon_slot:
		active_weapon_changed.emit({})
	return true


func set_active_slot(slot: String) -> bool:
	## Делает слот активным. Пустой слот активировать нельзя.
	if slot != "melee" and slot != "ranged":
		return false
	if get_slot(slot).is_empty():
		return false
	if active_weapon_slot == slot:
		return true
	active_weapon_slot = slot
	active_weapon_changed.emit(get_slot(slot))
	return true


func force_active_slot(slot: String) -> void:
	## Принудительно делает слот активным (совместимость и стартовая экипировка).
	if slot != "melee" and slot != "ranged":
		return
	active_weapon_slot = slot
	active_weapon_changed.emit(get_slot(slot))


func can_activate(slot: String) -> bool:
	return (slot == "melee" or slot == "ranged") and not get_slot(slot).is_empty()


func other_weapon_slot() -> String:
	return "ranged" if active_weapon_slot == "melee" else "melee"


func find_item(id: int) -> Dictionary:
	for slot in SLOTS:
		var item: Dictionary = get_slot(str(slot))
		if not item.is_empty() and int(item.get("id", -1)) == id:
			return item
	return {}


func slot_of_item(id: int) -> String:
	for slot in SLOTS:
		var item: Dictionary = get_slot(str(slot))
		if not item.is_empty() and int(item.get("id", -1)) == id:
			return str(slot)
	return ""


func total_stats() -> Dictionary:
	## Сумма stats всех надетых предметов.
	var result: Dictionary = {}
	for key in GearDefs.STAT_KEYS:
		result[str(key)] = 0.0
	result["max_hp"] = 0
	var effects: Dictionary = {}
	for slot in SLOTS:
		var item: Dictionary = get_slot(str(slot))
		if item.is_empty():
			continue
		var stats: Variant = item.get("stats", {})
		if stats is Dictionary:
			for raw_key in (stats as Dictionary).keys():
				var key: String = str(raw_key)
				if key == "max_hp":
					result["max_hp"] = int(result.get("max_hp", 0)) + int((stats as Dictionary)[raw_key])
				elif result.has(key):
					result[key] = float(result.get(key, 0.0)) + float((stats as Dictionary)[raw_key])
		if str(item.get("slot_type", "")) == "artifact":
			var effect_id: String = str(item.get("effect", ""))
			if effect_id != "":
				effects[effect_id] = true
	result["effects"] = effects
	return result


func clear() -> void:
	_clear_slots()
	active_weapon_slot = "melee"
	changed.emit()
	active_weapon_changed.emit({})
