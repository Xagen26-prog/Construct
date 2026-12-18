extends Pickup
## Сердце. Prop "heal" (1..5) задаёт лечение.


func _init() -> void:
	kind = "heart"
	value = 0


func apply_props(props: Dictionary) -> void:
	amount = clampi(int(props.get("heal", 1)), 1, 5)
