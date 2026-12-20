class_name GearIconButton
extends Button
## Квадратная ячейка слота/сумки/быстрого слота: иконка предмета, цвет редкости,
## номер и подпись. Рисуется кодом через ItemVisuals.

var item: Dictionary = {}
var slot_title: String = ""
var number_text: String = ""
var caption: String = ""
var selected: bool = false
var highlight_color: Color = GamePalette.ACCENT


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(72.0, 72.0)
	for style_name in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(style_name, StyleBoxEmpty.new())


func set_item_data(p_item: Dictionary, p_slot_title: String = "", p_number: String = "", p_caption: String = "") -> void:
	item = p_item
	slot_title = p_slot_title
	number_text = p_number
	caption = p_caption
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 4.0 or h < 4.0:
		return
	var hovered: bool = is_hovered()
	var rarity_color: Color = GearDefs.rarity_color(str(item.get("rarity", "common"))) if not item.is_empty() else GamePalette.STROKE
	var bg: Color = Color(0.08, 0.12, 0.20, 0.94)
	if not item.is_empty():
		bg = Color(0.10 + rarity_color.r * 0.05, 0.14 + rarity_color.g * 0.05, 0.22 + rarity_color.b * 0.05, 0.96)
	if hovered:
		bg = bg.lightened(0.10)
	var rect: Rect2 = Rect2(1.0, 1.0, w - 2.0, h - 2.0)
	draw_rect(rect, bg, true)
	var border: Color = rarity_color if not item.is_empty() else GamePalette.STROKE
	var border_width: float = 2.0
	if selected:
		border = highlight_color
		border_width = 3.5
	draw_rect(rect, border, false, border_width)
	var font: Font = ThemeDB.fallback_font
	if not item.is_empty():
		var icon_radius: float = minf(w, h) * 0.30
		var center: Vector2 = Vector2(w * 0.5, h * 0.42 if (caption != "" or slot_title != "") else h * 0.5)
		ItemVisuals.draw_gear_icon(self, item, center, icon_radius)
		if slot_title != "":
			var title_text: String = slot_title
			if caption != "":
				title_text = caption
			if font != null:
				var text_color: Color = rarity_color.lightened(0.35)
				draw_string(font, Vector2(4.0, h - 8.0), title_text, HORIZONTAL_ALIGNMENT_CENTER, w - 8.0, 11, text_color)
	else:
		if font != null:
			var empty_text: String = slot_title if slot_title != "" else "Пусто"
			draw_string(font, Vector2(4.0, h * 0.5 + 4.0), empty_text, HORIZONTAL_ALIGNMENT_CENTER, w - 8.0, 11, GamePalette.TEXT_MUTED)
	if number_text != "" and font != null:
		draw_string(font, Vector2(5.0, 15.0), number_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, GamePalette.TEXT)
