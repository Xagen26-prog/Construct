class_name WeaponDefs
extends RefCounted
## Справочник оружия: типы, редкость, базовые параметры и детерминированный выбор.
## Любое свойство можно переопределить через props предмета weapon_pickup.
## Числовое значение 0 (или меньше) в props означает «взять значение по умолчанию».

const TYPES: Array = ["sword", "spear", "bow"]
const RARITIES: Array = ["common", "rare", "epic"]

const TYPE_TITLES: Dictionary = {
	"sword": "Меч",
	"spear": "Копьё",
	"bow": "Лук",
}

const RARITY_TITLES: Dictionary = {
	"common": "Обычное",
	"rare": "Редкое",
	"epic": "Эпическое",
}

## Множитель урона от редкости.
const RARITY_DAMAGE_MULT: Dictionary = {
	"common": 1.0,
	"rare": 1.2,
	"epic": 1.5,
}

## Цвет свечения иконки и HUD от редкости.
const RARITY_COLORS: Dictionary = {
	"common": "#cbd5e1",
	"rare": "#60a5fa",
	"epic": "#c084fc",
}

const RARITY_WEIGHTS: Dictionary = {
	"common": 70.0,
	"rare": 24.0,
	"epic": 6.0,
}

const TYPE_WEIGHTS: Dictionary = {
	"sword": 50.0,
	"spear": 30.0,
	"bow": 20.0,
}

## Базовые параметры. pierce — сколько врагов задевает один удар/стрела.
const DEFAULTS: Dictionary = {
	"sword": {
		"damage": 2.0,
		"cooldown": 0.38,
		"windup": 0.07,
		"active_time": 0.12,
		"recovery": 0.17,
		"reach": 56.0,
		"hit_width": 48.0,
		"knockback": 230.0,
		"pierce": 1,
		"arrow_speed": 0.0,
		"max_arrows": 0,
	},
	"spear": {
		"damage": 3.0,
		"cooldown": 0.62,
		"windup": 0.15,
		"active_time": 0.14,
		"recovery": 0.23,
		"reach": 96.0,
		"hit_width": 18.0,
		"knockback": 180.0,
		"pierce": 2,
		"arrow_speed": 0.0,
		"max_arrows": 0,
	},
	"bow": {
		"damage": 2.0,
		"cooldown": 0.72,
		"windup": 0.16,
		"active_time": 0.06,
		"recovery": 0.24,
		"reach": 360.0,
		"hit_width": 10.0,
		"knockback": 120.0,
		"pierce": 1,
		"arrow_speed": 620.0,
		"max_arrows": 3,
	},
}


static func is_valid_type(type_id: String) -> bool:
	return TYPES.has(type_id)


static func is_valid_rarity(rarity_id: String) -> bool:
	return RARITIES.has(rarity_id)


static func default_weapon_pool() -> Array:
	return TYPES.duplicate()


static func normalize_pool(raw: Variant) -> Array:
	if not (raw is Array):
		return default_weapon_pool()
	var result: Array = []
	for value in raw:
		var type_id: String = str(value)
		if is_valid_type(type_id) and not result.has(type_id):
			result.append(type_id)
	if result.is_empty():
		return default_weapon_pool()
	return result


static func type_title(type_id: String) -> String:
	return str(TYPE_TITLES.get(type_id, type_id))


static func rarity_title(rarity_id: String) -> String:
	return str(RARITY_TITLES.get(rarity_id, rarity_id))


static func rarity_color(rarity_id: String) -> Color:
	var raw: String = str(RARITY_COLORS.get(rarity_id, RARITY_COLORS.common))
	return Color(raw)


static func rarity_multiplier(rarity_id: String) -> float:
	return float(RARITY_DAMAGE_MULT.get(rarity_id, 1.0))


static func default_props(type_id: String) -> Dictionary:
	return {
		"weapon_type": type_id if is_valid_type(type_id) else "sword",
		"rarity": "common",
		"damage": 0.0,
		"cooldown": 0.0,
		"reach": 0.0,
		"knockback": 0.0,
		"arrow_speed": 0.0,
		"max_arrows": 0,
	}


static func resolve(props: Dictionary) -> Dictionary:
	## Собирает полные параметры оружия из props предмета.
	var type_id: String = str(props.get("weapon_type", "sword"))
	if not is_valid_type(type_id):
		type_id = "sword"
	var rarity_id: String = str(props.get("rarity", "common"))
	if not is_valid_rarity(rarity_id):
		rarity_id = "common"
	var base: Dictionary = DEFAULTS.get(type_id, DEFAULTS.sword)
	var override_damage: float = maxf(0.0, _number(props, "damage", 0.0))
	var damage_value: float = override_damage if override_damage > 0.0 else float(base.damage) * rarity_multiplier(rarity_id)
	var data: Dictionary = {
		"type": type_id,
		"rarity": rarity_id,
		"name": type_title(type_id),
		"rarity_title": rarity_title(rarity_id),
		"color": rarity_color(rarity_id),
		"damage": maxi(1, int(round(damage_value))),
		"cooldown": _override_or(props, "cooldown", float(base.cooldown), 0.05),
		"windup": float(base.windup),
		"active_time": float(base.active_time),
		"recovery": float(base.recovery),
		"reach": _override_or(props, "reach", float(base.reach), 4.0),
		"hit_width": float(base.hit_width),
		"knockback": _override_or(props, "knockback", float(base.knockback), 0.0),
		"pierce": int(base.pierce),
		"arrow_speed": _override_or(props, "arrow_speed", float(base.arrow_speed), 0.0),
		"max_arrows": int(round(_override_or(props, "max_arrows", float(base.max_arrows), 0.0))),
	}
	data["total_time"] = float(data.windup) + float(data.active_time) + float(data.recovery)
	return data


static func _number(props: Dictionary, key: String, fallback: float) -> float:
	var raw: Variant = props.get(key, null)
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return float(raw)
	if typeof(raw) == TYPE_STRING and str(raw).is_valid_float():
		return float(raw)
	return fallback


static func _override_or(props: Dictionary, key: String, fallback: float, minimum: float) -> float:
	var value: float = _number(props, key, 0.0)
	if value <= 0.0:
		return fallback
	return maxf(value, minimum) if minimum > 0.0 else value


static func make_weapon(type_id: String, rarity_id: String = "common") -> Dictionary:
	if not is_valid_type(type_id):
		return {}
	return resolve({"weapon_type": type_id, "rarity": rarity_id if is_valid_rarity(rarity_id) else "common"})


static func to_props(data: Dictionary) -> Dictionary:
	## Обратное преобразование параметров оружия в props предмета weapon_pickup.
	if data.is_empty():
		return {}
	return {
		"weapon_type": str(data.get("type", "sword")),
		"rarity": str(data.get("rarity", "common")),
		"damage": float(data.get("damage", 0.0)),
		"cooldown": float(data.get("cooldown", 0.0)),
		"reach": float(data.get("reach", 0.0)),
		"knockback": float(data.get("knockback", 0.0)),
		"arrow_speed": float(data.get("arrow_speed", 0.0)),
		"max_arrows": int(data.get("max_arrows", 0)),
	}


static func normalize(data: Variant) -> Dictionary:
	if not (data is Dictionary):
		return {}
	var source: Dictionary = data
	if source.is_empty():
		return {}
	if source.has("type") and source.has("damage"):
		var type_id: String = str(source.get("type", "sword"))
		if not is_valid_type(type_id):
			return {}
		var rarity_id: String = str(source.get("rarity", "common"))
		if not is_valid_rarity(rarity_id):
			rarity_id = "common"
		var clean: Dictionary = source.duplicate(true)
		clean["type"] = type_id
		clean["rarity"] = rarity_id
		clean["name"] = type_title(type_id)
		clean["rarity_title"] = rarity_title(rarity_id)
		clean["color"] = rarity_color(rarity_id)
		return clean
	return resolve(source)


static func roll(rng: RandomNumberGenerator, weapon_pool: Variant = []) -> Dictionary:
	## Детерминированный выбор типа и редкости по весам. RNG передаёт вызывающий.
	var pool: Array = normalize_pool(weapon_pool)
	var type_total: float = 0.0
	for type_id in pool:
		type_total += float(TYPE_WEIGHTS.get(type_id, 1.0))
	var type_pick: String = str(pool[0])
	if rng != null and type_total > 0.0:
		var type_roll: float = rng.randf() * type_total
		for type_id in pool:
			type_roll -= float(TYPE_WEIGHTS.get(type_id, 1.0))
			if type_roll <= 0.0:
				type_pick = str(type_id)
				break
	var rarity_total: float = 0.0
	for rarity_id in RARITIES:
		rarity_total += float(RARITY_WEIGHTS.get(rarity_id, 0.0))
	var rarity_pick: String = "common"
	if rng != null and rarity_total > 0.0:
		var rarity_roll: float = rng.randf() * rarity_total
		for rarity_id in RARITIES:
			rarity_roll -= float(RARITY_WEIGHTS.get(rarity_id, 0.0))
			if rarity_roll <= 0.0:
				rarity_pick = str(rarity_id)
				break
	return make_weapon(type_pick, rarity_pick)
