class_name ObjectPool
extends RefCounted
## Простой пул объектов с фабрикой.
## acquire() возвращает свободный объект или создаёт новый,
## release() кладёт объект обратно в пул.

var _factory: Callable
var _free: Array = []
var _created: int = 0


func _init(factory: Callable) -> void:
	_factory = factory


func acquire() -> Variant:
	if _free.is_empty():
		_created += 1
		return _factory.call()
	return _free.pop_back()


func release(obj: Variant) -> void:
	_free.append(obj)


func free_count() -> int:
	return _free.size()


func created_count() -> int:
	return _created
