class_name GamePalette
extends RefCounted
## Палитра интерфейса и цвета фона комнаты.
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

# --- Фон комнаты ---
## bg — фон комнаты, band — полоса фона, floor — подмес к цвету тайлов, fog — дальний план.
const ROOM_BG := Color("#101425")
const ROOM_BAND := Color("#161b33")
const ROOM_FLOOR := Color("#2b3153")
const ROOM_FOG := Color("#1b2242")


static func room_colors() -> Dictionary:
	return {"bg": ROOM_BG, "band": ROOM_BAND, "floor": ROOM_FLOOR, "fog": ROOM_FOG}


static func with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, alpha)
