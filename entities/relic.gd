extends Pickup
## Реликвия. Отдельных props нет; увеличивает счётчик реликвий забега.


func _init() -> void:
	kind = "relic"
	value = 0
	amount = 1


func apply_props(_props: Dictionary) -> void:
	pass
