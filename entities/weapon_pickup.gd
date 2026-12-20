class_name WeaponPickup
extends GearPickup
## Совместимая обёртка старой детали weapon_pickup.
## Создаёт gear_pickup с slot_type melee или ranged и подтипом оружия.

func _init() -> void:
	super._init()
	kind = "weapon"


func apply_props(props: Dictionary) -> void:
	gear_props = props.duplicate(true)
	var raw_type: String = str(props.get("weapon_type", props.get("subtype", "sword")))
	if not WeaponDefs.is_valid_type(raw_type):
		raw_type = "sword"
	var legacy_weapon: Dictionary = WeaponDefs.resolve({
		"weapon_type": raw_type,
		"rarity": props.get("rarity", "common"),
		"damage": props.get("damage", 0.0),
		"cooldown": props.get("cooldown", 0.0),
		"reach": props.get("reach", 0.0),
		"knockback": props.get("knockback", 0.0),
		"arrow_speed": props.get("arrow_speed", 0.0),
		"max_arrows": props.get("max_arrows", 0),
	})
	gear_item = GearDefs.from_weapon_data(legacy_weapon)
	if gear_item.is_empty():
		gear_item = GearDefs.resolve_props({"slot_type": "ranged" if raw_type == "bow" else "melee", "subtype": raw_type, "rarity": "common"})
	gear_item["weapon"] = legacy_weapon
	value = 0
	amount = 1
	queue_redraw()
