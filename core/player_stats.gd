class_name PlayerStats
extends RefCounted
## Пересчёт итоговых характеристик персонажа:
## база из GameConfig + сумма stats надетых предметов.


static func compute(equipment: Equipment, base_walk_speed: float = GameConfig.MOVE_SPEED, base_jump_height: float = GameConfig.JUMP_HEIGHT_PX) -> Dictionary:
	var bonus: Dictionary = {}
	if equipment != null:
		bonus = equipment.total_stats()
	else:
		for key in GearDefs.STAT_KEYS:
			bonus[str(key)] = 0.0
		bonus["max_hp"] = 0
		bonus["effects"] = {}
	var effects: Dictionary = bonus.get("effects", {}) if bonus.get("effects", {}) is Dictionary else {}
	var max_hp: int = maxi(1, GameConfig.PLAYER_MAX_HP + int(bonus.get("max_hp", 0)))
	var move_speed_pct: float = float(bonus.get("move_speed_pct", 0.0))
	var jump_pct: float = float(bonus.get("jump_pct", 0.0))
	var stats: Dictionary = {
		"base_max_hp": GameConfig.PLAYER_MAX_HP,
		"base_walk_speed": base_walk_speed,
		"base_jump_height": base_jump_height,
		"max_hp": max_hp,
		"walk_speed": base_walk_speed * (1.0 + move_speed_pct / 100.0),
		"jump_height": base_jump_height * (1.0 + jump_pct / 100.0),
		"damage_pct": maxf(0.0, float(bonus.get("damage_pct", 0.0))),
		"attack_speed_pct": maxf(0.0, float(bonus.get("attack_speed_pct", 0.0))),
		"block_chance": clampf(float(bonus.get("block_chance", 0.0)), 0.0, 0.6),
		"move_speed_pct": maxf(0.0, move_speed_pct),
		"jump_pct": maxf(0.0, jump_pct),
		"crit_chance": clampf(float(bonus.get("crit_chance", 0.0)), 0.0, 1.0),
		"knockback_resist": clampf(float(bonus.get("knockback_resist", 0.0)), 0.0, 1.0),
		"double_jump_effect": bool(effects.get("double_jump", false)),
		"dash_effect": bool(effects.get("dash", false)),
		"coin_magnet": bool(effects.get("coin_magnet", false)),
		"heal_on_kill": bool(effects.get("heal_on_kill", false)),
	}
	return stats


static func base_stats(base_walk_speed: float = GameConfig.MOVE_SPEED, base_jump_height: float = GameConfig.JUMP_HEIGHT_PX) -> Dictionary:
	## Итоговые характеристики без единого предмета — равны текущему поведению игры.
	return compute(null, base_walk_speed, base_jump_height)
