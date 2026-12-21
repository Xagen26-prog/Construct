class_name GearDefs
extends RefCounted
## Справочник экипировки: слоты, редкость, базовые характеристики, эффекты
## и детерминированный выбор предмета по весам.
## Пустое или нулевое значение в props означает «взять значение по умолчанию».

const SLOT_TYPES: Array = ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring", "artifact"]
const EQUIP_SLOTS: Array = ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring1", "ring2", "artifact"]
const WEAPON_SLOTS: Array = ["melee", "ranged"]
const RARITIES: Array = ["common", "rare", "epic"]
const EFFECTS: Array = ["double_jump", "dash", "coin_magnet", "heal_on_kill"]

const SLOT_TITLES: Dictionary = {
	"melee": "Ближнее оружие",
	"ranged": "Дальнее оружие",
	"helmet": "Шлем",
	"chest": "Нагрудник",
	"gloves": "Перчатки",
	"boots": "Сапоги",
	"ring": "Кольцо",
	"ring1": "Кольцо 1",
	"ring2": "Кольцо 2",
	"artifact": "Артефакт",
}

const RARITY_TITLES: Dictionary = {
	"common": "Обычное",
	"rare": "Редкое",
	"epic": "Эпическое",
}

const RARITY_SHORT: Dictionary = {
	"common": "обыч.",
	"rare": "редк.",
	"epic": "эпич.",
}

const RARITY_COLORS: Dictionary = {
	"common": "#cbd5e1",
	"rare": "#60a5fa",
	"epic": "#c084fc",
}

## Множители редкости для характеристик экипировки.
const RARITY_MULT: Dictionary = {
	"common": 1.0,
	"rare": 1.25,
	"epic": 1.6,
}

const RARITY_WEIGHTS: Dictionary = {
	"common": 70.0,
	"rare": 24.0,
	"epic": 6.0,
}

const SLOT_WEIGHTS: Dictionary = {
	"melee": 18.0,
	"ranged": 12.0,
	"helmet": 10.0,
	"chest": 10.0,
	"gloves": 10.0,
	"boots": 10.0,
	"ring": 16.0,
	"artifact": 8.0,
}

const SUBTYPE_WEIGHTS: Dictionary = {
	"sword": 55.0,
	"spear": 45.0,
	"bow": 100.0,
}

const EFFECT_TITLES: Dictionary = {
	"double_jump": "Двойной прыжок",
	"dash": "Рывок",
	"coin_magnet": "Магнит монет",
	"heal_on_kill": "Лечение за убийство",
}

const STAT_KEYS: Array = [
	"damage_pct", "attack_speed_pct", "max_hp", "block_chance",
	"move_speed_pct", "jump_pct", "crit_chance", "knockback_resist",
]

const WEAPON_STAT_KEYS: Array = [
	"damage", "cooldown", "reach", "knockback", "arrow_speed", "max_arrows", "pierce",
]

const STAT_LABELS: Dictionary = {
	"damage_pct": "Урон",
	"attack_speed_pct": "Скорость атаки",
	"max_hp": "Макс. HP",
	"block_chance": "Шанс блока",
	"move_speed_pct": "Скорость ходьбы",
	"jump_pct": "Высота прыжка",
	"crit_chance": "Шанс крита",
	"knockback_resist": "Сопротивление отбрасыванию",
	"damage": "Урон оружия",
	"cooldown": "Перезарядка",
	"reach": "Дальность",
	"knockback": "Отбрасывание",
	"arrow_speed": "Скорость стрелы",
	"max_arrows": "Лимит стрел",
	"pierce": "Пробитие",
	"effect": "Эффект",
}

## Базовые характеристики по типу (для оружия — по подтипу).
const BASE_STATS: Dictionary = {
	"sword": {
		"damage_pct": 10.0, "attack_speed_pct": 5.0, "max_hp": 0, "block_chance": 0.0,
		"move_speed_pct": 0.0, "jump_pct": 0.0, "crit_chance": 0.05, "knockback_resist": 0.0,
	},
	"spear": {
		"damage_pct": 8.0, "attack_speed_pct": 0.0, "max_hp": 0, "block_chance": 0.0,
		"move_speed_pct": 0.0, "jump_pct": 0.0, "crit_chance": 0.03, "knockback_resist": 0.0,
	},
	"bow": {
		"damage_pct": 6.0, "attack_speed_pct": 0.0, "max_hp": 0, "block_chance": 0.0,
		"move_speed_pct": 0.0, "jump_pct": 0.0, "crit_chance": 0.05, "knockback_resist": 0.0,
	},
	"helmet": {
		"damage_pct": 0.0, "attack_speed_pct": 0.0, "max_hp": 1, "block_chance": 0.05,
		"move_speed_pct": 0.0, "jump_pct": 0.0, "crit_chance": 0.0, "knockback_resist": 0.0,
	},
	"chest": {
		"damage_pct": 0.0, "attack_speed_pct": 0.0, "max_hp": 2, "block_chance": 0.08,
		"move_speed_pct": 0.0, "jump_pct": 0.0, "crit_chance": 0.0, "knockback_resist": 0.10,
	},
	"gloves": {
		"damage_pct": 5.0, "attack_speed_pct": 8.0, "max_hp": 0, "block_chance": 0.0,
		"move_speed_pct": 0.0, "jump_pct": 0.0, "crit_chance": 0.03, "knockback_resist": 0.0,
	},
	"boots": {
		"damage_pct": 0.0, "attack_speed_pct": 0.0, "max_hp": 0, "block_chance": 0.0,
		"move_speed_pct": 8.0, "jump_pct": 5.0, "crit_chance": 0.0, "knockback_resist": 0.0,
	},
	"ring": {
		"damage_pct": 4.0, "attack_speed_pct": 0.0, "max_hp": 0, "block_chance": 0.0,
		"move_speed_pct": 0.0, "jump_pct": 0.0, "crit_chance": 0.05, "knockback_resist": 0.0,
	},
	"artifact": {
		"damage_pct": 3.0, "attack_speed_pct": 0.0, "max_hp": 0, "block_chance": 0.0,
		"move_speed_pct": 0.0, "jump_pct": 0.0, "crit_chance": 0.0, "knockback_resist": 0.0,
	},
}

static var _next_item_id: int = 1000


static func next_id() -> int:
	_next_item_id += 1
	return _next_item_id


static func is_valid_slot_type(slot_type: String) -> bool:
	return SLOT_TYPES.has(slot_type)


static func is_valid_rarity(rarity_id: String) -> bool:
	return RARITIES.has(rarity_id)


static func is_valid_effect(effect_id: String) -> bool:
	return EFFECTS.has(effect_id)


static func is_equip_slot(slot: String) -> bool:
	return EQUIP_SLOTS.has(slot)


static func is_weapon_slot(slot: String) -> bool:
	return slot == "melee" or slot == "ranged"


static func slot_title(slot: String) -> String:
	return str(SLOT_TITLES.get(slot, slot))


static func rarity_title(rarity_id: String) -> String:
	return str(RARITY_TITLES.get(rarity_id, rarity_id))


static func rarity_short(rarity_id: String) -> String:
	return str(RARITY_SHORT.get(rarity_id, rarity_id))


static func rarity_color(rarity_id: String) -> Color:
	return Color(str(RARITY_COLORS.get(rarity_id, RARITY_COLORS.common)))


static func rarity_multiplier(rarity_id: String) -> float:
	return float(RARITY_MULT.get(rarity_id, 1.0))


static func effect_title(effect_id: String) -> String:
	return str(EFFECT_TITLES.get(effect_id, effect_id))


static func default_pool() -> Array:
	return SLOT_TYPES.duplicate()


static func normalize_pool(raw: Variant) -> Array:
	if not (raw is Array):
		return default_pool()
	var result: Array = []
	for value in (raw as Array):
		var slot_type: String = str(value)
		if is_valid_slot_type(slot_type) and not result.has(slot_type):
			result.append(slot_type)
	if result.is_empty():
		return default_pool()
	return result


static func normalize_subtype(slot_type: String, raw_subtype: Variant) -> String:
	var subtype: String = str(raw_subtype) if raw_subtype != null else ""
	if slot_type == "melee":
		return subtype if subtype == "sword" or subtype == "spear" else "sword"
	if slot_type == "ranged":
		return "bow"
	return ""


static func default_name(slot_type: String, subtype: String) -> String:
	if slot_type == "melee" or slot_type == "ranged":
		return WeaponDefs.type_title(subtype)
	return slot_title(slot_type)


static func base_stats_for(slot_type: String, subtype: String) -> Dictionary:
	var key: String = subtype if (slot_type == "melee" or slot_type == "ranged") else slot_type
	var source: Dictionary = BASE_STATS.get(key, BASE_STATS.get("helmet", {}))
	return source


static func _number(props: Dictionary, key: String, fallback: float) -> float:
	var raw: Variant = props.get(key, null)
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return float(raw)
	if typeof(raw) == TYPE_STRING and str(raw).is_valid_float():
		return float(raw)
	return fallback


static func _non_negative(props: Dictionary, key: String, fallback: float) -> float:
	var value: float = _number(props, key, 0.0)
	if value <= 0.0:
		return fallback
	return value


static func resolve_props(props: Dictionary) -> Dictionary:
	## Собирает экземпляр предмета из props детали gear_pickup.
	var slot_type: String = str(props.get("slot_type", "melee"))
	if not is_valid_slot_type(slot_type):
		slot_type = "melee"
	var rarity_id: String = str(props.get("rarity", "common"))
	if not is_valid_rarity(rarity_id):
		rarity_id = "common"
	var subtype: String = normalize_subtype(slot_type, props.get("subtype", ""))
	var mult: float = rarity_multiplier(rarity_id)
	var base: Dictionary = base_stats_for(slot_type, subtype)
	var stats: Dictionary = {}
	for key in STAT_KEYS:
		var stat_key: String = str(key)
		var base_value: float = float(base.get(stat_key, 0.0))
		if stat_key == "max_hp":
			var default_hp: float = round(base_value * mult)
			var raw_hp: float = _non_negative(props, stat_key, default_hp)
			stats[stat_key] = maxi(0, int(round(raw_hp)))
			continue
		var default_value: float = base_value * mult
		var value: float = _non_negative(props, stat_key, default_value)
		if stat_key == "block_chance":
			value = clampf(value, 0.0, 0.6)
		elif stat_key == "crit_chance":
			value = clampf(value, 0.0, 1.0)
		elif stat_key == "knockback_resist":
			value = clampf(value, 0.0, 1.0)
		stats[stat_key] = maxf(0.0, value)
	var weapon_data: Dictionary = {}
	if slot_type == "melee" or slot_type == "ranged":
		weapon_data = WeaponDefs.resolve({
			"weapon_type": subtype,
			"rarity": rarity_id,
			"damage": _number(props, "damage", 0.0),
			"cooldown": _number(props, "cooldown", 0.0),
			"reach": _number(props, "reach", 0.0),
			"knockback": _number(props, "knockback", 0.0),
			"arrow_speed": _number(props, "arrow_speed", 0.0),
			"max_arrows": _number(props, "max_arrows", 0.0),
		})
		for key in WEAPON_STAT_KEYS:
			var weapon_key: String = str(key)
			stats[weapon_key] = weapon_data.get(weapon_key, 0)
	var attack_style_id: String = str(props.get("attack_style", "")).strip_edges()
	var effect_id: String = ""
	if slot_type == "artifact":
		var raw_effect: String = str(props.get("effect", ""))
		effect_id = raw_effect if is_valid_effect(raw_effect) else "double_jump"
	var custom_name: String = str(props.get("name", "")).strip_edges()
	var item: Dictionary = {
		"id": next_id(),
		"slot_type": slot_type,
		"subtype": subtype,
		"rarity": rarity_id,
		"name": custom_name if custom_name != "" else default_name(slot_type, subtype),
		"stats": stats,
		"effect": effect_id,
		"attack_style": attack_style_id,
		"weapon": weapon_data,
	}
	return item


static func create_item(props: Dictionary, item_id: int = 0) -> Dictionary:
	var item: Dictionary = resolve_props(props)
	if item_id > 0:
		item["id"] = item_id
	return item


static func make_item(slot_type: String, rarity_id: String = "common", subtype: String = "", overrides: Dictionary = {}) -> Dictionary:
	## Удобная фабрика для тестов и стартовой экипировки.
	var props: Dictionary = overrides.duplicate(true)
	props["slot_type"] = slot_type
	props["rarity"] = rarity_id if is_valid_rarity(rarity_id) else "common"
	if subtype != "":
		props["subtype"] = subtype
	return create_item(props)


static func from_weapon_data(data: Dictionary) -> Dictionary:
	## Совместимость со старым equip_weapon(data): оружие без бонусов экипировки.
	var clean: Dictionary = WeaponDefs.normalize(data)
	if clean.is_empty():
		return {}
	var type_id: String = str(clean.get("type", "sword"))
	var rarity_id: String = str(clean.get("rarity", "common"))
	if not WeaponDefs.is_valid_rarity(rarity_id):
		rarity_id = "common"
	var slot_type: String = "ranged" if type_id == "bow" else "melee"
	var item: Dictionary = resolve_props({
		"slot_type": slot_type,
		"subtype": type_id,
		"rarity": rarity_id,
		"damage": float(clean.get("damage", 0.0)),
		"cooldown": float(clean.get("cooldown", 0.0)),
		"reach": float(clean.get("reach", 0.0)),
		"knockback": float(clean.get("knockback", 0.0)),
		"arrow_speed": float(clean.get("arrow_speed", 0.0)),
		"max_arrows": int(clean.get("max_arrows", 0)),
	})
	# Старое оружие не давало процентных бонусов: обнуляем их.
	for key in STAT_KEYS:
		var stat_key: String = str(key)
		if stat_key == "max_hp":
			item.stats[stat_key] = 0
		else:
			item.stats[stat_key] = 0.0
	item["weapon"] = clean.duplicate(true)
	for key in WEAPON_STAT_KEYS:
		var weapon_key: String = str(key)
		if clean.has(weapon_key):
			item.stats[weapon_key] = clean.get(weapon_key)
	item["name"] = str(clean.get("name", default_name(slot_type, type_id)))
	return item


static func item_to_props(item: Dictionary) -> Dictionary:
	## Обратное преобразование экземпляра в props схемы gear_pickup.
	if item.is_empty():
		return {}
	var stats: Dictionary = item.get("stats", {}) if item.get("stats", {}) is Dictionary else {}
	var props: Dictionary = {
		"slot_type": str(item.get("slot_type", "melee")),
		"subtype": str(item.get("subtype", "")),
		"rarity": str(item.get("rarity", "common")),
		"name": str(item.get("name", "")),
		"effect": str(item.get("effect", "")),
		"attack_style": str(item.get("attack_style", "")),
	}
	for key in STAT_KEYS:
		var stat_key: String = str(key)
		props[stat_key] = stats.get(stat_key, 0)
	for key in ["damage", "cooldown", "reach", "knockback", "arrow_speed", "max_arrows"]:
		var weapon_key: String = str(key)
		props[weapon_key] = stats.get(weapon_key, 0)
	return props


static func _pick_weighted(rng: RandomNumberGenerator, values: Array, weights: Dictionary) -> String:
	var total: float = 0.0
	for value in values:
		total += maxf(float(weights.get(str(value), 1.0)), 0.0)
	if values.is_empty():
		return ""
	if total <= 0.0 or rng == null:
		return str(values[0])
	var roll_value: float = rng.randf() * total
	for value in values:
		roll_value -= maxf(float(weights.get(str(value), 1.0)), 0.0)
		if roll_value <= 0.0:
			return str(value)
	return str(values[values.size() - 1])


static func roll(rng: RandomNumberGenerator, gear_pool: Variant = [], forced_slot: String = "") -> Dictionary:
	## Детерминированный выбор предмета: слот, редкость, подтип оружия.
	var pool: Array = normalize_pool(gear_pool)
	var slot_type: String = forced_slot if is_valid_slot_type(forced_slot) else _pick_weighted(rng, pool, SLOT_WEIGHTS)
	var rarity_id: String = _pick_weighted(rng, RARITIES, RARITY_WEIGHTS)
	var subtype: String = ""
	if slot_type == "melee":
		subtype = _pick_weighted(rng, ["sword", "spear"], SUBTYPE_WEIGHTS)
	elif slot_type == "ranged":
		subtype = "bow"
	return create_item({"slot_type": slot_type, "subtype": subtype, "rarity": rarity_id})
