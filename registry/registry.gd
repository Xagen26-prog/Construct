class_name Registry
extends RefCounted
## Публичный API реестра деталей.
## Все остальные модули читают состав деталей, сцены, иконки и схемы props
## только через этот класс. Палитра и инспектор не хранят своих списков деталей.

static var _items: Dictionary = {}
static var _order: Array = []
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for raw_def in ItemDefs.ITEMS:
		var item: Dictionary = raw_def.duplicate(true)
		if not item.has("modes"):
			item["modes"] = ["side"]
		else:
			item["modes"] = (item["modes"] as Array).duplicate()
		var by_key: Dictionary = {}
		for schema in item.get("props", []):
			by_key[str(schema.get("key", ""))] = schema
		item["props_by_key"] = by_key
		var item_id: String = str(item.get("id", ""))
		if item_id == "" or _items.has(item_id):
			push_error("Registry: пустой или повторяющийся id детали: «%s»" % item_id)
			continue
		_items[item_id] = item
		_order.append(item_id)


# ---------------------------------------------------------------------------
# Справочники
# ---------------------------------------------------------------------------

static func categories() -> Array:
	## [{"id": String, "title": String}, ...] в порядке вкладок палитры.
	return ItemDefs.CATEGORIES


static func category_title(category_id: String) -> String:
	for category in ItemDefs.CATEGORIES:
		if str(category.get("id", "")) == category_id:
			return str(category.get("title", category_id))
	return category_id


static func has_category(category_id: String) -> bool:
	for category in ItemDefs.CATEGORIES:
		if str(category.get("id", "")) == category_id:
			return true
	return false


static func all() -> Array:
	## Массив записей реестра в порядке объявления. Только чтение.
	_ensure_loaded()
	var result: Array = []
	for item_id in _order:
		result.append(_items[item_id])
	return result


static func ids() -> Array:
	_ensure_loaded()
	return _order.duplicate()


static func has_item(item_id: String) -> bool:
	_ensure_loaded()
	return _items.has(item_id)


static func get_item(item_id: String) -> Dictionary:
	## Запись реестра или пустой словарь. Только чтение: не изменяйте результат.
	_ensure_loaded()
	return _items.get(item_id, {})


static func by_category(category_id: String) -> Array:
	_ensure_loaded()
	var result: Array = []
	for item_id in _order:
		var item: Dictionary = _items[item_id]
		if str(item.get("category", "")) == category_id:
			result.append(item)
	return result


static func modes_for(item_id: String) -> Array:
	_ensure_loaded()
	return (_items.get(item_id, {}).get("modes", ["side"]) as Array).duplicate()


static func supports_mode(item_id: String, mode: String) -> bool:
	return modes_for(item_id).has(mode)


static func title_of(item_id: String) -> String:
	return str(get_item(item_id).get("name", item_id))


static func category_of(item_id: String) -> String:
	return str(get_item(item_id).get("category", ""))


static func layer_for(item_id: String) -> String:
	return str(get_item(item_id).get("layer", ""))


static func scene_path(item_id: String) -> String:
	return str(get_item(item_id).get("scene", ""))


static func icon_path(item_id: String) -> String:
	return str(get_item(item_id).get("icon", ""))


static func color_of(item_id: String) -> Color:
	var raw: String = str(get_item(item_id).get("color", "#94a3b8"))
	return Color(raw)


# ---------------------------------------------------------------------------
# Свойства деталей
# ---------------------------------------------------------------------------

static func is_single(item_id: String) -> bool:
	## Маркер, который может быть только один на комнату (двери, spawn).
	return bool(get_item(item_id).get("single", false))


static func is_marker(item_id: String) -> bool:
	return is_single(item_id)


static func marker_side(item_id: String) -> String:
	## "left" | "right" | "top" | "bottom" для door_*; иначе "".
	if item_id.begins_with("door_"):
		var side: String = item_id.trim_prefix("door_")
		if GameConfig.is_valid_connector_side(side):
			return side
	return ""


static func is_fillable(item_id: String) -> bool:
	## Прямоугольная заливка доступна только для платформ и односторонних.
	return bool(get_item(item_id).get("fillable", false))


static func autotile_group(item_id: String) -> String:
	## Группа связных твёрдых плиток; "" — не твёрдая плитка.
	return str(get_item(item_id).get("autotile", ""))


static func is_solid_tile(item_id: String) -> bool:
	if autotile_group(item_id) != "":
		return true
	return bool(get_item(item_id).get("solid", false))


static func is_one_way(item_id: String) -> bool:
	return category_of(item_id) == "one_way"


static func is_liquid(item_id: String) -> bool:
	## Жидкость: не твёрдая, не односторонняя, рисуется в слое платформ.
	return bool(get_item(item_id).get("liquid", false))


static func effect_of(item_id: String) -> String:
	## Эффект материала для игрока: "" | "water" | "lava" | "acid" | "mud" | "ice".
	return str(get_item(item_id).get("effect", ""))


static func prop_schema(item_id: String, key: String) -> Dictionary:
	_ensure_loaded()
	var item: Dictionary = _items.get(item_id, {})
	return item.get("props_by_key", {}).get(key, {})


static func default_props(item_id: String) -> Dictionary:
	_ensure_loaded()
	var item: Dictionary = _items.get(item_id, {})
	var result: Dictionary = {}
	for schema in item.get("props", []):
		var key: String = str(schema.get("key", ""))
		if key == "":
			continue
		result[key] = schema.get("default")
	return result


static func make_entry(item_id: String, overrides: Dictionary = {}) -> Dictionary:
	## Готовая запись клетки: {"id": item_id, "props": {…}}.
	## overrides приводятся к схеме; неизвестные ключи отбрасываются.
	if not has_item(item_id):
		return {}
	var clean: Dictionary = sanitize_props(item_id, overrides).get("props", {})
	return {"id": item_id, "props": clean}


static func sanitize_props(item_id: String, raw_props: Variant) -> Dictionary:
	## Единственное место приведения props к схеме.
	## Возвращает {"props": Dictionary, "warnings": Array[String]}.
	## Пропущенные параметры получают значения по умолчанию.
	_ensure_loaded()
	var warnings: Array = []
	if not has_item(item_id):
		warnings.append("Неизвестная деталь: «%s»" % item_id)
		return {"props": {}, "warnings": warnings}
	var result: Dictionary = default_props(item_id)
	if raw_props == null:
		return {"props": result, "warnings": warnings}
	if typeof(raw_props) != TYPE_DICTIONARY:
		warnings.append("%s: props не является словарём, взяты значения по умолчанию" % item_id)
		return {"props": result, "warnings": warnings}
	if item_id == "walker":
		raw_props = _migrate_legacy_walker(raw_props)
	if item_id == "walker" and raw_props is Dictionary and str((raw_props as Dictionary).get("drop_kind", "")) == "weapon":
		# Совместимость: старое оружие в дропе теперь называется экипировкой.
		raw_props = (raw_props as Dictionary).duplicate(true)
		raw_props["drop_kind"] = "gear"
	if item_id == "chest" and raw_props is Dictionary and str((raw_props as Dictionary).get("loot_type", "")) == "heal":
		# Совместимость старых комнат: loot_type "heal" теперь называется "heart".
		raw_props = (raw_props as Dictionary).duplicate(true)
		raw_props["loot_type"] = "heart"
	if (item_id == "chest" or item_id == "shop_altar") and raw_props is Dictionary and str((raw_props as Dictionary).get("loot_type", "")) == "weapon":
		# Совместимость: старый товар/лут "weapon" теперь "gear".
		raw_props = (raw_props as Dictionary).duplicate(true)
		raw_props["loot_type"] = "gear"
	var schemas: Dictionary = _items[item_id].get("props_by_key", {})
	for raw_key in raw_props.keys():
		var key: String = str(raw_key)
		if not schemas.has(key):
			warnings.append("%s: неизвестный параметр «%s» отброшен" % [item_id, key])
			continue
		var schema: Dictionary = schemas[key]
		var coerced: Variant = _coerce_value(schema, raw_props[raw_key], "%s.%s" % [item_id, key], warnings)
		if key == "weapon_pool":
			coerced = _sanitize_weapon_pool(coerced, "%s.%s" % [item_id, key], warnings)
		elif key == "gear_pool":
			coerced = _sanitize_gear_pool(coerced, "%s.%s" % [item_id, key], warnings)
		result[key] = coerced
	return {"props": result, "warnings": warnings}


static func _sanitize_gear_pool(raw: Variant, label: String, warnings: Array) -> Array:
	if not (raw is Array):
		return GearDefs.default_pool()
	var result: Array = []
	for value in (raw as Array):
		var slot_type: String = str(value)
		if not GearDefs.is_valid_slot_type(slot_type):
			warnings.append("%s: неизвестный слот экипировки «%s» отброшен" % [label, slot_type])
			continue
		if not result.has(slot_type):
			result.append(slot_type)
	if result.is_empty():
		return GearDefs.default_pool()
	return result


static func _sanitize_weapon_pool(raw: Variant, label: String, warnings: Array) -> Array:
	if not (raw is Array):
		return WeaponDefs.default_weapon_pool()
	var result: Array = []
	for value in (raw as Array):
		var type_id: String = str(value)
		if not WeaponDefs.is_valid_type(type_id):
			warnings.append("%s: неизвестный тип оружия «%s» отброшен" % [label, type_id])
			continue
		if not result.has(type_id):
			result.append(type_id)
	if result.is_empty():
		return WeaponDefs.default_weapon_pool()
	return result


static func _migrate_legacy_walker(raw_props: Dictionary) -> Dictionary:
	## Старые комнаты хранили speed/hp/damage/direction/range прямо в props.
	## Переносим их в оверрайды экземпляра, чтобы не дублировать пресет.
	var legacy_keys: Array = ["speed", "hp", "damage", "direction", "range"]
	var has_legacy: bool = false
	for key in legacy_keys:
		if raw_props.has(key):
			has_legacy = true
			break
	if not has_legacy:
		return raw_props
	var clean: Dictionary = raw_props.duplicate(true)
	var overrides: Dictionary = clean.get("override_stats", {}).duplicate(true) if clean.get("override_stats", {}) is Dictionary else {}
	if clean.has("speed"):
		overrides["physics.move_speed"] = float(clean.speed)
	if clean.has("hp"):
		overrides["combat.max_hp"] = int(clean.hp)
	if clean.has("damage"):
		overrides["combat.damage"] = int(clean.damage)
	if clean.has("direction") and not clean.has("facing"):
		clean["facing"] = "right" if str(clean.direction) == "right" else "left"
	if clean.has("range") and not clean.has("patrol_points"):
		var cells: int = clampi(int(round(float(clean.range))), 1, 8)
		var points: Array = []
		for index in range(cells + 1):
			points.append([index * 48, 0])
		clean["patrol_points"] = points
	clean["override_stats"] = overrides
	for key in legacy_keys:
		clean.erase(key)
	return clean


static func _coerce_value(schema: Dictionary, value: Variant, label: String, warnings: Array) -> Variant:
	var type_name: String = str(schema.get("type", "int"))
	match type_name:
		"int", "float":
			var number: float = 0.0
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				number = float(value)
			elif typeof(value) == TYPE_STRING and str(value).is_valid_float():
				number = float(value)
				warnings.append("%s: строка «%s» прочитана как число" % [label, str(value)])
			else:
				warnings.append("%s: ожидается число, взято значение по умолчанию" % label)
				return schema.get("default")
			var min_v: float = float(schema.get("min", number))
			var max_v: float = float(schema.get("max", number))
			if min_v > max_v:
				var tmp: float = min_v
				min_v = max_v
				max_v = tmp
			var step_v: float = absf(float(schema.get("step", 1.0)))
			if step_v < 0.00001:
				step_v = 1.0
			var clamped: float = clampf(number, min_v, max_v)
			var snapped: float = min_v + round((clamped - min_v) / step_v) * step_v
			snapped = clampf(snapped, min_v, max_v)
			if not is_equal_approx(clamped, number):
				warnings.append("%s: значение %s ограничено до %s" % [label, str(number), str(snapped)])
			elif not is_equal_approx(snapped, clamped):
				warnings.append("%s: значение %s выровнено по шагу %s → %s" % [label, str(number), str(step_v), str(snapped)])
			if type_name == "int":
				return int(round(snapped))
			return snapped
		"bool":
			if typeof(value) == TYPE_BOOL:
				return value
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				warnings.append("%s: число %s прочитано как логическое значение" % [label, str(value)])
				return float(value) != 0.0
			warnings.append("%s: ожидается логическое значение, взято значение по умолчанию" % label)
			return bool(schema.get("default", false))
		"enum":
			var options: Array = schema.get("options", [])
			for option in options:
				if option is Dictionary and option.get("value") == value:
					return option.get("value")
			warnings.append("%s: недопустимое значение «%s», взято «%s»" % [label, str(value), str(schema.get("default"))])
			return schema.get("default")
		"string":
			if typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME:
				var text: String = str(value)
				var max_len: int = int(schema.get("max_len", 0))
				if max_len > 0 and text.length() > max_len:
					text = text.substr(0, max_len)
					warnings.append("%s: строка обрезана до %d символов" % [label, max_len])
				return text
			warnings.append("%s: ожидается строка, взято значение по умолчанию" % label)
			return str(schema.get("default", ""))
		"array":
			if typeof(value) == TYPE_ARRAY:
				return EnemyPresets._sanitize_array(label, value)
			warnings.append("%s: ожидается массив, взято значение по умолчанию" % label)
			return (schema.get("default", []) as Array).duplicate(true)
		"dict":
			if typeof(value) == TYPE_DICTIONARY:
				return EnemyPresets._sanitize_dict(value)
			warnings.append("%s: ожидается объект, взято значение по умолчанию" % label)
			return (schema.get("default", {}) as Dictionary).duplicate(true)
	warnings.append("%s: неизвестный тип параметра «%s»" % [label, type_name])
	return schema.get("default")
