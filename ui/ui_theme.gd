class_name UiTheme
extends RefCounted
## Общая тема приложения: тёмная палитра.
## build() — обычная тема для игровых экранов, build_editor() — плотная тема конструктора
## (как у редактора Godot: мелкий шрифт, мало отступов, тонкие панели).


static func build() -> Theme:
	return _build(false)


static func build_editor() -> Theme:
	## Плотная тема для экрана конструктора и его окон.
	return _build(true)


static func _build(dense: bool) -> Theme:
	var theme: Theme = Theme.new()
	var font_size: int = 12 if dense else 15
	var margin_h: int = 8 if dense else 14
	var margin_v: int = 5 if dense else 9
	var radius: int = 6 if dense else 10
	theme.default_font_size = 12 if dense else 15

	# --- Button ---
	theme.set_stylebox("normal", "Button", UiKit.panel_style(GamePalette.PANEL_ALT, radius, GamePalette.STROKE, 1, margin_h, margin_v))
	theme.set_stylebox("hover", "Button", UiKit.panel_style(GamePalette.PANEL_HOVER, radius, GamePalette.ACCENT.darkened(0.2), 1, margin_h, margin_v))
	theme.set_stylebox("pressed", "Button", UiKit.panel_style(GamePalette.STROKE, radius, GamePalette.ACCENT, 2, margin_h, margin_v))
	theme.set_stylebox("disabled", "Button", UiKit.panel_style(GamePalette.PANEL, radius, GamePalette.STROKE.darkened(0.2), 1, margin_h, margin_v))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_color", "Button", GamePalette.TEXT)
	theme.set_color("font_hover_color", "Button", GamePalette.TEXT)
	theme.set_color("font_pressed_color", "Button", GamePalette.ACCENT)
	theme.set_color("font_hover_pressed_color", "Button", GamePalette.ACCENT)
	theme.set_color("font_disabled_color", "Button", GamePalette.TEXT_MUTED.darkened(0.2))
	theme.set_color("font_focus_color", "Button", GamePalette.TEXT)
	theme.set_font_size("font_size", "Button", font_size)

	# --- Label ---
	theme.set_color("font_color", "Label", GamePalette.TEXT)
	theme.set_font_size("font_size", "Label", font_size)

	# --- Panels ---
	var panel_margin: int = 8 if dense else 10
	var panel_radius: int = 8 if dense else 12
	theme.set_stylebox("panel", "PanelContainer", UiKit.panel_style(GamePalette.PANEL, panel_radius, GamePalette.STROKE, 1, panel_margin, panel_margin))
	theme.set_stylebox("panel", "Panel", UiKit.panel_style(GamePalette.PANEL, panel_radius, GamePalette.STROKE, 1, panel_margin, panel_margin))

	# --- LineEdit ---
	var edit_radius: int = 6 if dense else 8
	var edit_normal: StyleBoxFlat = UiKit.panel_style(GamePalette.PANEL_ALT, edit_radius, GamePalette.STROKE, 1, margin_h, margin_v)
	var edit_focus: StyleBoxFlat = UiKit.panel_style(GamePalette.PANEL_ALT, edit_radius, GamePalette.ACCENT, 2, margin_h, margin_v)
	theme.set_stylebox("normal", "LineEdit", edit_normal)
	theme.set_stylebox("focus", "LineEdit", edit_focus)
	theme.set_stylebox("read_only", "LineEdit", UiKit.panel_style(GamePalette.PANEL, edit_radius, GamePalette.STROKE, 1, margin_h, margin_v))
	theme.set_color("font_color", "LineEdit", GamePalette.TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", GamePalette.TEXT_MUTED)
	theme.set_color("font_selected_color", "LineEdit", GamePalette.BG)
	theme.set_color("selection_color", "LineEdit", GamePalette.ACCENT)
	theme.set_color("caret_color", "LineEdit", GamePalette.ACCENT)
	theme.set_font_size("font_size", "LineEdit", 13 if dense else 16)

	# --- OptionButton ---
	theme.set_stylebox("normal", "OptionButton", UiKit.panel_style(GamePalette.PANEL_ALT, radius, GamePalette.STROKE, 1, margin_h, margin_v))
	theme.set_stylebox("hover", "OptionButton", UiKit.panel_style(GamePalette.PANEL_HOVER, radius, GamePalette.ACCENT.darkened(0.2), 1, margin_h, margin_v))
	theme.set_stylebox("pressed", "OptionButton", UiKit.panel_style(GamePalette.STROKE, radius, GamePalette.ACCENT, 2, margin_h, margin_v))
	theme.set_stylebox("disabled", "OptionButton", UiKit.panel_style(GamePalette.PANEL, radius, GamePalette.STROKE.darkened(0.2), 1, margin_h, margin_v))
	theme.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	theme.set_color("font_color", "OptionButton", GamePalette.TEXT)
	theme.set_color("font_hover_color", "OptionButton", GamePalette.TEXT)
	theme.set_color("font_pressed_color", "OptionButton", GamePalette.ACCENT)
	theme.set_color("font_disabled_color", "OptionButton", GamePalette.TEXT_MUTED.darkened(0.2))
	theme.set_color("font_focus_color", "OptionButton", GamePalette.TEXT)
	theme.set_font_size("font_size", "OptionButton", font_size)

	# --- PopupMenu (выпадающие списки) ---
	var popup_margin: int = 4 if dense else 8
	theme.set_stylebox("panel", "PopupMenu", UiKit.panel_style(GamePalette.PANEL_ALT, radius, GamePalette.STROKE, 1, 6 if dense else 8, popup_margin))
	theme.set_stylebox("hover", "PopupMenu", UiKit.panel_style(GamePalette.STROKE, 4 if dense else 6, Color(0, 0, 0, 0), 0, 6 if dense else 8, 4 if dense else 7))
	theme.set_color("font_color", "PopupMenu", GamePalette.TEXT)
	theme.set_color("font_hover_color", "PopupMenu", GamePalette.ACCENT)
	theme.set_font_size("font_size", "PopupMenu", 12 if dense else 16)

	# --- HSlider ---
	theme.set_stylebox("slider", "HSlider", UiKit.panel_style(GamePalette.PANEL_ALT, 4, GamePalette.STROKE, 1, 0, 4))
	theme.set_stylebox("grabber_area", "HSlider", UiKit.panel_style(GamePalette.ACCENT_DARK, 4, GamePalette.ACCENT_DARK, 0, 0, 4))
	theme.set_stylebox("grabber_area_highlight", "HSlider", UiKit.panel_style(GamePalette.ACCENT, 4, GamePalette.ACCENT, 0, 0, 4))
	var grabber_size: int = 18 if dense else 28
	theme.set_icon("grabber", "HSlider", UiKit.circle_texture(grabber_size, GamePalette.ACCENT, Color("#fff3d6"), 2.0))
	theme.set_icon("grabber_highlight", "HSlider", UiKit.circle_texture(grabber_size + 2, GamePalette.ACCENT.lightened(0.2), Color("#fff7e6"), 2.2))
	theme.set_icon("grabber_disabled", "HSlider", UiKit.circle_texture(grabber_size, GamePalette.TEXT_MUTED.darkened(0.3), GamePalette.STROKE, 2.0))

	# --- CheckButton / CheckBox ---
	theme.set_color("font_color", "CheckButton", GamePalette.TEXT)
	theme.set_color("font_hover_color", "CheckButton", GamePalette.TEXT)
	theme.set_color("font_pressed_color", "CheckButton", GamePalette.TEXT)
	theme.set_color("font_focus_color", "CheckButton", GamePalette.TEXT)
	theme.set_color("font_hover_pressed_color", "CheckButton", GamePalette.TEXT)
	theme.set_font_size("font_size", "CheckButton", font_size)
	theme.set_color("font_color", "CheckBox", GamePalette.TEXT)
	theme.set_font_size("font_size", "CheckBox", font_size)

	# --- Полосы прокрутки ---
	theme.set_stylebox("scroll", "VScrollBar", UiKit.panel_style(GamePalette.PANEL, 5, Color(0, 0, 0, 0), 0, 4, 4))
	theme.set_stylebox("grabber", "VScrollBar", UiKit.panel_style(GamePalette.STROKE, 5, Color(0, 0, 0, 0), 0, 4, 4))
	theme.set_stylebox("grabber_highlight", "VScrollBar", UiKit.panel_style(GamePalette.ACCENT_DARK, 5, Color(0, 0, 0, 0), 0, 4, 4))
	theme.set_stylebox("grabber_pressed", "VScrollBar", UiKit.panel_style(GamePalette.ACCENT, 5, Color(0, 0, 0, 0), 0, 4, 4))
	theme.set_stylebox("scroll", "HScrollBar", UiKit.panel_style(GamePalette.PANEL, 5, Color(0, 0, 0, 0), 0, 4, 4))
	theme.set_stylebox("grabber", "HScrollBar", UiKit.panel_style(GamePalette.STROKE, 5, Color(0, 0, 0, 0), 0, 4, 4))
	theme.set_stylebox("grabber_highlight", "HScrollBar", UiKit.panel_style(GamePalette.ACCENT_DARK, 5, Color(0, 0, 0, 0), 0, 4, 4))
	theme.set_stylebox("grabber_pressed", "HScrollBar", UiKit.panel_style(GamePalette.ACCENT, 5, Color(0, 0, 0, 0), 0, 4, 4))

	return theme
