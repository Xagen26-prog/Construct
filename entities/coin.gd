extends Pickup
## Монета. Prop "value" (1..20) задаёт ценность.


func _init() -> void:
	kind = "coin"


func apply_props(props: Dictionary) -> void:
	value = clampi(int(props.get("value", 1)), 1, 20)
	amount = value
