class_name FxRegistry
extends RefCounted
## Единый реестр визуальных эффектов: пресеты, привязки к материалам и ассеты.
## Два слоя эффектов:
##   context — привязаны к материалу/тайлу и событиям сущностей, в JSON не пишутся;
##   game    — боевые и игровые вспышки через FxPool;
##   accent  — опциональные маркеры-эмиттеры в RoomData.fx_markers (лимит на комнату).
## Ассеты перечислены путями от res://; GamePackager берёт только используемые.

const LAYER_CONTEXT: String = "context"
const LAYER_GAME: String = "game"
const LAYER_ACCENT: String = "accent"

const MAX_ACCENTS_PER_ROOM: int = 8
const DESKTOP_PARTICLES: int = 48
const MOBILE_PARTICLES: int = 28
const MAX_POOL_NODES: int = 64
const MAX_PARTICLES_PER_PLAY: int = 14

## Общие ассеты системы эффектов (частицы рисуются кодом, текстур не требуют).
const ASSETS: Array = [
	"res://core/fx_registry.gd",
	"res://core/fx_pool.gd",
	"res://entities/fx_spark.gd",
	"res://entities/fx_spark.tscn",
]

## Привязки материала к пресетам. Ключи — материал (effect_of или id тайла).
const MATERIAL_SLOTS: Dictionary = {
	"water": {"enter": "water_enter", "ambient": "water_ripple", "step": "water_ripple", "land": "water_enter"},
	"lava": {"contact": "lava_contact", "ambient": "lava_ember"},
	"acid": {"contact": "acid_spit", "ambient": "acid_bubble"},
	"ice": {"step": "ice_step", "land": "ice_land"},
	"snow": {"step": "snow_step", "land": "snow_land"},
	"grass": {"step": "grass_step", "land": "grass_land"},
	"mud": {"step": "mud_step", "land": "mud_land"},
	"dirt": {"step": "dirt_step", "land": "dirt_land"},
	"stone": {"step": "stone_step", "land": "stone_land"},
}

const MATERIAL_ITEM_ALIAS: Dictionary = {
	"stone": "stone", "dirt": "dirt", "coal": "stone",
	"snow": "snow", "grass": "grass",
	"metal": "stone", "plank": "dirt", "grate": "stone",
}

## Пресеты. shape: spark (квадрат), puff (круг), shard (осколок).
## cone: radial (во все стороны с подъёмом) | up (вверх) | soft_up.
const PRESETS: Dictionary = {
	# -------- Контекстные: материалы --------
	"water_enter": {"title": "Всплеск воды", "layer": LAYER_CONTEXT, "shape": "puff", "colors": ["#bfdbfe", "#60a5fa", "#ffffff"], "count": 11, "speed": 180.0, "life": [0.25, 0.5], "size": [2.5, 5.0], "gravity": 420.0, "cone": "up", "cooldown": 0.12},
	"water_ripple": {"title": "Рябь воды", "layer": LAYER_CONTEXT, "shape": "puff", "colors": ["#93c5fd", "#e0f2fe"], "count": 2, "speed": 40.0, "life": [0.25, 0.4], "size": [1.8, 3.2], "gravity": -30.0, "cone": "up", "cooldown": 0.38},
	"acid_bubble": {"title": "Пузырьки кислоты", "layer": LAYER_CONTEXT, "shape": "puff", "colors": ["#bef264", "#84cc16", "#d9f99d"], "count": 3, "speed": 55.0, "life": [0.35, 0.7], "size": [2.0, 4.2], "gravity": -80.0, "cone": "up", "cooldown": 0.32},
	"acid_spit": {"title": "Брызги кислоты", "layer": LAYER_CONTEXT, "shape": "spark", "colors": ["#bef264", "#84cc16", "#ecfccb"], "count": 8, "speed": 160.0, "life": [0.22, 0.45], "size": [1.8, 3.4], "gravity": 520.0, "cone": "up", "cooldown": 0.25},
	"lava_ember": {"title": "Угли лавы", "layer": LAYER_CONTEXT, "shape": "spark", "colors": ["#fbbf24", "#fb923c", "#fde047"], "count": 3, "speed": 75.0, "life": [0.4, 0.75], "size": [1.6, 3.0], "gravity": -40.0, "cone": "up", "cooldown": 0.26},
	"lava_contact": {"title": "Ожог лавы", "layer": LAYER_CONTEXT, "shape": "spark", "colors": ["#fb923c", "#f97316", "#fde047"], "count": 9, "speed": 170.0, "life": [0.25, 0.5], "size": [2.0, 3.8], "gravity": 380.0, "cone": "up", "cooldown": 0.25},
	"ice_step": {"title": "Лёд: крошка", "layer": LAYER_CONTEXT, "shape": "shard", "colors": ["#e0f2fe", "#bfdbfe", "#ffffff"], "count": 3, "speed": 85.0, "life": [0.25, 0.45], "size": [1.8, 3.4], "gravity": 420.0, "cone": "up", "cooldown": 0.2},
	"ice_land": {"title": "Лёд: удар", "layer": LAYER_CONTEXT, "shape": "shard", "colors": ["#e0f2fe", "#bfdbfe", "#ffffff"], "count": 7, "speed": 140.0, "life": [0.25, 0.5], "size": [2.0, 3.8], "gravity": 480.0, "cone": "up", "cooldown": 0.12},
	"snow_step": {"title": "Снег: шаг", "layer": LAYER_CONTEXT, "shape": "puff", "colors": ["#ffffff", "#f1f5f9", "#e2e8f0"], "count": 3, "speed": 55.0, "life": [0.25, 0.45], "size": [2.2, 4.0], "gravity": 120.0, "cone": "up", "cooldown": 0.2},
	"snow_land": {"title": "Снег: приземление", "layer": LAYER_CONTEXT, "shape": "puff", "colors": ["#ffffff", "#f1f5f9", "#e2e8f0"], "count": 7, "speed": 95.0, "life": [0.3, 0.55], "size": [2.5, 4.6], "gravity": 150.0, "cone": "up", "cooldown": 0.12},
	"grass_step": {"title": "Трава: шаг", "layer": LAYER_CONTEXT, "shape": "shard", "colors": ["#4ade80", "#86efac", "#facc15"], "count": 3, "speed": 70.0, "life": [0.3, 0.55], "size": [1.8, 3.2], "gravity": 260.0, "cone": "up", "cooldown": 0.2},
	"grass_land": {"title": "Трава: приземление", "layer": LAYER_CONTEXT, "shape": "shard", "colors": ["#4ade80", "#86efac", "#facc15"], "count": 6, "speed": 115.0, "life": [0.3, 0.6], "size": [2.0, 3.6], "gravity": 300.0, "cone": "up", "cooldown": 0.12},
	"dirt_step": {"title": "Земля: шаг", "layer": LAYER_CONTEXT, "shape": "puff", "colors": ["#8b6a4a", "#6b4f35", "#a9784f"], "count": 3, "speed": 65.0, "life": [0.25, 0.45], "size": [2.0, 3.6], "gravity": 300.0, "cone": "up", "cooldown": 0.2},
	"dirt_land": {"title": "Земля: приземление", "layer": LAYER_CONTEXT, "shape": "puff", "colors": ["#8b6a4a", "#6b4f35", "#a9784f"], "count": 6, "speed": 105.0, "life": [0.28, 0.5], "size": [2.2, 4.2], "gravity": 340.0, "cone": "up", "cooldown": 0.12},
	"mud_step": {"title": "Грязь: шаг", "layer": LAYER_CONTEXT, "shape": "puff", "colors": ["#6b4f35", "#4b3322", "#8b6a4a"], "count": 3, "speed": 60.0, "life": [0.25, 0.5], "size": [2.2, 3.8], "gravity": 260.0, "cone": "up", "cooldown": 0.22},
	"mud_land": {"title": "Грязь: приземление", "layer": LAYER_CONTEXT, "shape": "puff", "colors": ["#6b4f35", "#4b3322", "#8b6a4a"], "count": 7, "speed": 100.0, "life": [0.3, 0.55], "size": [2.4, 4.4], "gravity": 300.0, "cone": "up", "cooldown": 0.12},
	"stone_step": {"title": "Гора: пыль", "layer": LAYER_CONTEXT, "shape": "puff", "colors": ["#94a3b8", "#64748b", "#cbd5e1"], "count": 2, "speed": 55.0, "life": [0.22, 0.4], "size": [1.8, 3.2], "gravity": 200.0, "cone": "up", "cooldown": 0.22},
	"stone_land": {"title": "Гора: осколки", "layer": LAYER_CONTEXT, "shape": "shard", "colors": ["#94a3b8", "#64748b", "#cbd5e1"], "count": 6, "speed": 110.0, "life": [0.28, 0.5], "size": [2.0, 3.8], "gravity": 420.0, "cone": "up", "cooldown": 0.12},
	# -------- Игровые и боевые --------
	"jump_dust": {"title": "Пыль прыжка", "layer": LAYER_GAME, "shape": "puff", "colors": ["#e2e8f0", "#cbd5e1"], "count": 4, "speed": 75.0, "life": [0.22, 0.4], "size": [2.0, 3.4], "gravity": 160.0, "cone": "up", "cooldown": 0.1},
	"land_dust": {"title": "Пыль приземления", "layer": LAYER_GAME, "shape": "puff", "colors": ["#e2e8f0", "#cbd5e1"], "count": 5, "speed": 95.0, "life": [0.24, 0.42], "size": [2.0, 3.8], "gravity": 180.0, "cone": "up", "cooldown": 0.1},
	"dash_trail": {"title": "След рывка", "layer": LAYER_GAME, "shape": "spark", "colors": ["#67e8f9", "#38bdf8", "#e0f2fe"], "count": 3, "speed": 60.0, "life": [0.18, 0.32], "size": [1.8, 3.2], "gravity": 0.0, "cone": "radial", "cooldown": 0.03},
	"player_hurt": {"title": "Игрок ранен", "layer": LAYER_GAME, "shape": "spark", "colors": ["#f87171", "#ef4444", "#fecaca"], "count": 9, "speed": 170.0, "life": [0.25, 0.45], "size": [2.0, 3.6], "gravity": 480.0, "cone": "radial", "cooldown": 0.12},
	"spike_hit": {"title": "Удар о шипы", "layer": LAYER_GAME, "shape": "spark", "colors": ["#f87171", "#e2e8f0", "#fecaca"], "count": 7, "speed": 150.0, "life": [0.22, 0.4], "size": [1.8, 3.2], "gravity": 460.0, "cone": "up", "cooldown": 0.12},
	"pickup_coin": {"title": "Подбор монеты", "layer": LAYER_GAME, "shape": "spark", "colors": ["#fbbf24", "#fde047", "#fef3c7"], "count": 7, "speed": 120.0, "life": [0.25, 0.45], "size": [1.8, 3.2], "gravity": 120.0, "cone": "up", "cooldown": 0.05},
	"pickup_heal": {"title": "Подбор лечения", "layer": LAYER_GAME, "shape": "puff", "colors": ["#f87171", "#fecaca", "#ffffff"], "count": 7, "speed": 95.0, "life": [0.3, 0.5], "size": [2.0, 3.8], "gravity": -40.0, "cone": "up", "cooldown": 0.05},
	"pickup_relic": {"title": "Подбор реликвии", "layer": LAYER_GAME, "shape": "spark", "colors": ["#c084fc", "#f3e8ff", "#a855f7"], "count": 10, "speed": 140.0, "life": [0.3, 0.55], "size": [2.0, 3.8], "gravity": -20.0, "cone": "up", "cooldown": 0.06},
	"enemy_hit": {"title": "Враг ранен", "layer": LAYER_GAME, "shape": "spark", "colors": ["#fb7185", "#fecdd3"], "count": 4, "speed": 120.0, "life": [0.2, 0.35], "size": [1.8, 3.0], "gravity": 360.0, "cone": "radial", "cooldown": 0.08},
	"enemy_death": {"title": "Враг погиб", "layer": LAYER_GAME, "shape": "spark", "colors": ["#fb7185", "#f43f5e", "#fecdd3"], "count": 11, "speed": 175.0, "life": [0.3, 0.55], "size": [2.0, 3.8], "gravity": 520.0, "cone": "radial", "cooldown": 0.1},
	"breakable_hit": {"title": "Хрупкая плитка: удар", "layer": LAYER_GAME, "shape": "shard", "colors": ["#d6a45f", "#c9965a", "#7c4f24"], "count": 4, "speed": 120.0, "life": [0.22, 0.4], "size": [1.8, 3.4], "gravity": 460.0, "cone": "radial", "cooldown": 0.08},
	"breakable_break": {"title": "Хрупкая плитка: разрушение", "layer": LAYER_GAME, "shape": "shard", "colors": ["#d6a45f", "#c9965a", "#7c4f24"], "count": 12, "speed": 190.0, "life": [0.3, 0.6], "size": [2.2, 4.4], "gravity": 560.0, "cone": "radial", "cooldown": 0.1},
	"checkpoint_lit": {"title": "Костёр зажжён", "layer": LAYER_GAME, "shape": "spark", "colors": ["#fb923c", "#fde047", "#fef3c7"], "count": 10, "speed": 130.0, "life": [0.35, 0.6], "size": [2.0, 3.6], "gravity": -60.0, "cone": "up", "cooldown": 0.15},
	"chest_open": {"title": "Сундук открыт", "layer": LAYER_GAME, "shape": "spark", "colors": ["#fbbf24", "#fde047", "#fef3c7"], "count": 10, "speed": 150.0, "life": [0.3, 0.55], "size": [2.0, 3.6], "gravity": 280.0, "cone": "up", "cooldown": 0.15},
	"exit_reach": {"title": "Выход достигнут", "layer": LAYER_GAME, "shape": "spark", "colors": ["#2dd4bf", "#5eead4", "#ccfbf1"], "count": 12, "speed": 140.0, "life": [0.35, 0.65], "size": [2.0, 3.8], "gravity": -30.0, "cone": "up", "cooldown": 0.2},
	# -------- Акцентные маркеры (опционально в редакторе) --------
	"accent_steam": {"title": "Пар", "layer": LAYER_ACCENT, "shape": "puff", "colors": ["#e2e8f0", "#cbd5e1", "#f8fafc"], "count": 2, "speed": 34.0, "life": [0.6, 1.0], "size": [2.6, 4.8], "gravity": -55.0, "cone": "up", "cooldown": 0.55},
	"accent_sparks": {"title": "Искры", "layer": LAYER_ACCENT, "shape": "spark", "colors": ["#fbbf24", "#fb923c", "#fef3c7"], "count": 3, "speed": 90.0, "life": [0.35, 0.6], "size": [1.4, 2.6], "gravity": 380.0, "cone": "up", "cooldown": 0.4},
	"accent_torch": {"title": "Факел", "layer": LAYER_ACCENT, "shape": "puff", "colors": ["#fb923c", "#fde047", "#f97316"], "count": 2, "speed": 46.0, "life": [0.3, 0.55], "size": [2.2, 4.0], "gravity": -90.0, "cone": "up", "cooldown": 0.32},
}

static var _warned: Dictionary = {}


static func has_preset(fx_id: String) -> bool:
	return PRESETS.has(fx_id)


static func get_preset(fx_id: String) -> Dictionary:
	if not PRESETS.has(fx_id):
		return {}
	var preset: Dictionary = PRESETS[fx_id]
	if not preset.has("id"):
		preset = preset.duplicate()
		preset["id"] = fx_id
	return preset


static func presets_by_layer(layer: String) -> Array:
	var result: Array = []
	for fx_id in PRESETS.keys():
		var preset: Dictionary = PRESETS[fx_id]
		if str(preset.get("layer", "")) == layer:
			result.append(fx_id)
	return result


static func accent_presets() -> Array:
	return presets_by_layer(LAYER_ACCENT)


static func is_valid_accent(fx_id: String) -> bool:
	if not PRESETS.has(fx_id):
		return false
	return str(PRESETS[fx_id].get("layer", "")) == LAYER_ACCENT


static func material_key(item_id: String) -> String:
	## Материал для привязки контекстных эффектов: effect воды/лавы/кислоты/грязи/льда
	## или id твёрдого тайла (земля, гора, снег, трава).
	var effect: String = Registry.effect_of(item_id)
	if effect != "":
		return effect
	return str(MATERIAL_ITEM_ALIAS.get(item_id, ""))


static func preset_for_material(material: String, slot: String) -> String:
	if material == "":
		return ""
	var slots: Dictionary = MATERIAL_SLOTS.get(material, {})
	return str(slots.get(slot, ""))


static func presets_for_material(material: String) -> Array:
	var result: Array = []
	var slots: Dictionary = MATERIAL_SLOTS.get(material, {})
	for slot in slots.keys():
		var fx_id: String = str(slots[slot])
		if fx_id != "" and not result.has(fx_id):
			result.append(fx_id)
	return result


static func warn_unknown(fx_id: String, where: String = "") -> void:
	## Предупреждение об неизвестном fx_id один раз на id, чтобы не засорять лог.
	var key: String = fx_id + "|" + where
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning("FxRegistry: неизвестный fx_id «%s»%s — пропущен." % [fx_id, (" (" + where + ")") if where != "" else ""])
