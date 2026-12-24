class_name CreatureDef
extends RefCounted
## Модель существа. Хранит данные в виде словаря, сохраняя неизвестные ключи.

const SCHEMA_VERSION: int = 1
const BUILTIN_IDS: Array = ["walker", "flyer", "turret", "charger", "jumper", "boss"]

var data: Dictionary = {}


static func default_data() -> Dictionary:
	return {
		"version": SCHEMA_VERSION,
		"id": "",
		"name": "",
		"kind": "enemy",
		"stats": {
			"hp": 3, "contact_damage": 1, "speed": 70, "armor": 0, "knockback_resist": 0.0,
			"poise": 0, "stompable": true, "stomp_damage": 1, "size": [30, 44], "size_mult": 1.0, "gravity": true, "tags": [],
		},
		"movement": {"type": "walker", "patrol_cells": 4, "turn_at_edge": true, "turn_at_wall": true},
		"senses": {"aggro_range": 260.0, "lose_range": 420.0, "need_line_of_sight": true, "memory_time": 2.0},
		"attacks": [],
		"phases": [],
		"boss": null,
		"loot": {"drops": [], "guaranteed": []},
		"visual": {"sheet": "", "frame": [96, 96], "scale": 1.0, "offset": [0, 0], "feet_row": 0, "smoothing": "nearest", "animations": {}, "fallback": {"shape": "knight", "color": "#fb7185"}},
		"balance": {"hp_mult": 1.0, "damage_mult": 1.0, "elite_allowed": true},
	}


static func from_dict(raw: Variant) -> CreatureDef:
	var def = new()
	var source: Dictionary = raw if raw is Dictionary else {}
	var base: Dictionary = default_data().duplicate(true)
	# Сохраняем неизвестные ключи верхнего уровня.
	for key in source.keys():
		base[str(key)] = _clone_value(source[key])
	# Нормализация базовых полей.
	base["version"] = int(_as_int(source.get("version", base.get("version", SCHEMA_VERSION)), SCHEMA_VERSION))
	if not source.has("id"):
		base["id"] = ""
	if not source.has("name"):
		base["name"] = str(base.get("id", ""))
	if not source.has("kind") or str(source.get("kind", "")) not in ["enemy", "boss"]:
		base["kind"] = "enemy"
	# Вложенные словари: дефолты + неизвестные ключи.
	for section in ["stats", "movement", "senses", "loot", "visual", "balance"]:
		var def_section: Dictionary = default_data().get(section, {})
		var src_section: Variant = source.get(section, {})
		var merged: Dictionary = def_section.duplicate(true) if def_section is Dictionary else {}
		if src_section is Dictionary:
			for k in (src_section as Dictionary).keys():
				merged[str(k)] = _clone_value((src_section as Dictionary)[k])
		base[section] = merged
	if source.has("attacks") and source["attacks"] is Array:
		base["attacks"] = (source["attacks"] as Array).duplicate(true)
	if source.has("phases") and source["phases"] is Array:
		base["phases"] = (source["phases"] as Array).duplicate(true)
	if source.has("boss"):
		base["boss"] = _clone_value(source["boss"])
	def.data = base
	return def


func to_dict() -> Dictionary:
	return data.duplicate(true)


func validate() -> Dictionary:
	var errors: Array = []
	var warnings: Array = []
	var id: String = str(data.get("id", ""))
	if id.strip_edges() == "":
		errors.append("Пустой id существа.")
	var kind: String = str(data.get("kind", "enemy"))
	if not (kind in ["enemy", "boss"]):
		errors.append("Неверный kind: %s" % kind)
	var stats: Variant = data.get("stats", {})
	if not (stats is Dictionary):
		errors.append("stats должен быть объектом.")
	else:
		var sd: Dictionary = stats
		var sm: float = float(sd.get("size_mult", 1.0))
		if sm < 0.5 or sm > 6.0:
			errors.append("size_mult вне диапазона 0.5..6.0.")
		var size_arr: Variant = sd.get("size", [30, 44])
		var hb_h: float = 44.0
		if size_arr is Array and size_arr.size() >= 2:
			hb_h = float(size_arr[1]) * sm
		if hb_h > 4.0 * 48.0:
			warnings.append("Итоговая высота хитбокса больше 4 клеток.")
	var attacks: Variant = data.get("attacks", [])
	if not (attacks is Array):
		errors.append("attacks должен быть массивом.")
	# Проверка атак.
	if attacks is Array:
		for a in attacks:
			if not (a is Dictionary):
				warnings.append("Атака не объект.")
				continue
			var ad: Dictionary = a
			var min_r: float = float(ad.get("min_range", 0))
			var max_r: float = float(ad.get("max_range", 0))
			if min_r > max_r:
				warnings.append("min_range больше max_range у атаки %s." % str(ad.get("id", "")))
			var telegraph: Variant = ad.get("telegraph", {})
			var t_time: float = 0.25
			if telegraph is Dictionary:
				t_time = float((telegraph as Dictionary).get("time", 0.25))
			if t_time < 0.25 and not bool(ad.get("unfair_ok", false)):
				warnings.append("Предупреждение короче минимума у атаки %s." % str(ad.get("id", "")))
	var phases: Variant = data.get("phases", [])
	if kind == "boss" and (not (phases is Array) or (phases as Array).is_empty()):
		warnings.append("У босса нет фаз: он не будет менять поведение по ходу боя.")
	if phases is Array:
		var attack_ids: Array = []
		if attacks is Array:
			for a in attacks:
				if a is Dictionary:
					attack_ids.append(str((a as Dictionary).get("id", "")))
		for p in phases:
			if not (p is Dictionary):
				continue
			var pd: Dictionary = p
			var enabled: Variant = pd.get("attacks_enabled", [])
			if not (enabled is Array) and pd.has("set") and pd.get("set") is Dictionary:
				enabled = (pd.get("set") as Dictionary).get("attacks_enabled", [])
			if enabled is Array:
				for aid in enabled:
					if not attack_ids.has(str(aid)):
						warnings.append("Фаза ссылается на несуществующую атаку %s." % str(aid))
			if pd.has("tint"):
				var tint_value: Variant = pd.get("tint")
				if not (tint_value is String) or not Color.html_is_valid(str(tint_value)):
					warnings.append("Фаза %s: некорректный цвет tint %s." % [str(pd.get("id", "")), str(tint_value)])
	# Summon cycle check (basic): creature_id exists.
	return {"errors": errors, "warnings": warnings}


static func _clone_value(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value


static func _as_int(value: Variant, fallback: int) -> int:
	if value is int:
		return value
	if value is float:
		return int(round(value))
	if value is String and (value as String).is_valid_int():
		return int(value)
	return fallback