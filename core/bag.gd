class_name Bag
extends RefCounted
## Сумка персонажа: ограниченное хранилище предметов экипировки.
## Монеты, сердца и реликвии сюда не попадают — они применяются сразу.

signal changed

const MIN_CAPACITY: int = 1
const MAX_CAPACITY: int = 40
const DEFAULT_CAPACITY: int = 16

var _capacity: int = DEFAULT_CAPACITY
var _items: Array = []


func _init(p_capacity: int = DEFAULT_CAPACITY) -> void:
	_capacity = clampi(p_capacity, MIN_CAPACITY, MAX_CAPACITY)


func capacity() -> int:
	return _capacity


func set_capacity(value: int) -> void:
	var next_capacity: int = clampi(value, MIN_CAPACITY, MAX_CAPACITY)
	if next_capacity == _capacity:
		return
	_capacity = next_capacity
	changed.emit()


func items() -> Array:
	return _items.duplicate()


func count() -> int:
	return _items.size()


func is_full() -> bool:
	return _items.size() >= _capacity


func add(item: Dictionary) -> bool:
	if item.is_empty() or is_full():
		return false
	if not item.has("id"):
		item["id"] = GearDefs.next_id()
	_items.append(item)
	changed.emit()
	return true


func remove(id: int) -> Dictionary:
	for index in range(_items.size()):
		var item: Dictionary = _items[index]
		if int(item.get("id", -1)) == id:
			_items.remove_at(index)
			changed.emit()
			return item
	return {}


func get_item(id: int) -> Dictionary:
	for item in _items:
		if item is Dictionary and int((item as Dictionary).get("id", -1)) == id:
			return item
	return {}


func has_item(id: int) -> bool:
	return not get_item(id).is_empty()


func clear() -> void:
	if _items.is_empty():
		return
	_items.clear()
	changed.emit()
