class_name GamePalette
extends RefCounted
## Палитра интерфейса и цвета биомов.
## Используется рендерером комнаты, HUD и UI-темой (этап 2).

# --- Интерфейс ---
const BG := Color("#0b1220")
const PANEL := Color("#141f33")
const PANEL_ALT := Color("#1b2940")
const PANEL_HOVER := Color("#243553")
const STROKE := Color("#2a3b57")
const TEXT := Color("#e6edf7")
const TEXT_MUTED := Color("#93a4bd")
const ACCENT := Color("#f59e0b")
const ACCENT_DARK := Color("#b45309")
const TEAL := Color("#2dd4bf")
const TEAL_DARK := Color("#0f766e")
const DANGER := Color("#f87171")
const DANGER_DARK := Color("#7f1d1d")
const SUCCESS := Color("#4ade80")
const GOLD := Color("#fbbf24")
const RELIC := Color("#c084fc")
const SCRIM := Color(0.02, 0.04, 0.08, 0.78)

# --- Биомы ---
## bg — фон комнаты, band — полоса фона, floor — подмес к цвету тайлов,
## tint — акцент биома, fog — дальний план.
const BIOMES: Dictionary = {
	"forest": {
		"title": "Лес",
		"bg": Color("#0f1b17"),
		"band": Color("#13251c"),
		"floor": Color("#28412f"),
		"tint": Color("#4ade80"),
		"fog": Color("#1c3a2b"),
	},
	"cave": {
		"title": "Пещера",
		"bg": Color("#101425"),
		"band": Color("#161b33"),
		"floor": Color("#2b3153"),
		"tint": Color("#60a5fa"),
		"fog": Color("#1b2242"),
	},
	"foundry": {
		"title": "Завод",
		"bg": Color("#1b1310"),
		"band": Color("#271914"),
		"floor": Color("#3a2a25"),
		"tint": Color("#fb923c"),
		"fog": Color("#38231b"),
	},
}
const BIOME_ORDER: Array = ["forest", "cave", "foundry"]
const DEFAULT_BIOME: String = "cave"


static func is_valid_biome(biome: String) -> bool:
	return BIOMES.has(biome)


static func biome_title(biome: String) -> String:
	return str(BIOMES.get(biome, {}).get("title", biome))


static func biome_colors(biome: String) -> Dictionary:
	return BIOMES.get(biome, BIOMES[DEFAULT_BIOME])


static func with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, alpha)
