class_name UiTheme
extends RefCounted
## Общая тема приложения: тёмная палитра, крупные кнопки, читаемые поля.


static func build() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font_size = 15

	# --- Button ---
	theme.set_stylebox("normal", "Button", UiKit.panel_style(GamePalette.PANEL_ALT, 10, GamePalette.STROKE, 1, 14, 9))
	theme.set_stylebox("hover", "Button", UiKit.panel_style(GamePalette.PANEL_HOVER, 10, GamePalette.ACCENT.darkened(0.2), 1, 14, 9))
	theme.set_stylebox("pressed", "Button", UiKit.panel_style(GamePalette.STROKE, 10, GamePalette.ACCENT, 2, 14, 9))
	theme.set_stylebox("disabled", "Button", UiKit.panel_style(GamePalette.PANEL, 10, GamePalette.STROKE.darkened(0.2), 1, 14, 9))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_color", "Button", GamePalette.TEXT)
	theme.set_color("font_hover_color", "Button", GamePalette.TEXT)
	theme.set_color("font_pressed_color", "Button", GamePalette.ACCENT)
	theme.set_color("font_hover_pressed_color", "Button", GamePalette.ACCENT)
	theme.set_color("font_disabled_color", "Button", GamePalette.TEXT_MUTED.darkened(0.2))
	theme.set_color("font_focus_color", "Button", GamePalette.TEXT)
	theme.set_font_size("font_size", "Button", 15)

	# --- Label ---
	theme.set_color("font_color", "Label", GamePalette.TEXT)
	theme.set_font_size("font_size", "Label", 15)

	# --- Panels ---
	theme.set_stylebox("panel", "PanelContainer", UiKit.panel_style(GamePalette.PANEL, 12, GamePalette.STROKE, 1, 10, 10))
	theme.set_stylebox("panel", "Panel", UiKit.panel_style(GamePalette.PANEL, 12, GamePalette.STROKE, 1, 10, 10))

	# --- LineEdit ---
	var edit_normal: StyleBoxFlat = UiKit.panel_style(GamePalette.PANEL_ALT, 8, GamePalette.STROKE, 1, 12, 10)
	var edit_focus: StyleBoxFlat = UiKit.panel_style(GamePalette.PANEL_ALT, 8, GamePalette.ACCENT, 2, 12, 10)
	theme.set_stylebox("normal", "LineEdit", edit_normal)
	theme.set_stylebox("focus", "LineEdit", edit_focus)
	theme.set_stylebox("read_only", "LineEdit", UiKit.panel_style(GamePalette.PANEL, 8, GamePalette.STROKE, 1, 12, 10))
	theme.set_color("font_color", "LineEdit", GamePalette.TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", GamePalette.TEXT_MUTED)
	theme.set_color("font_selected_color", "LineEdit", GamePalette.BG)
	theme.set_color("selection_color", "LineEdit", GamePalette.ACCENT)
	theme.set_color("caret_color", "LineEdit", GamePalette.ACCENT)
	theme.set_font_size("font_size", "LineEdit", 16)

	# --- OptionButton ---
	theme.set_stylebox("normal", "OptionButton", UiKit.panel_style(GamePalette.PANEL_ALT, 10, GamePalette.STROKE, 1, 12, 9))
	theme.set_stylebox("hover", "OptionButton", UiKit.panel_style(GamePalette.PANEL_HOVER, 10, GamePalette.ACCENT.darkened(0.2), 1, 12, 9))
	theme.set_stylebox("pressed", "OptionButton", UiKit.panel_style(GamePalette.STROKE, 10, GamePalette.ACCENT, 2, 12, 9))
	theme.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	theme.set_color("font_color", "OptionButton", GamePalette.TEXT)
	theme.set_color("font_hover_color", "OptionButton", GamePalette.TEXT)
	theme.set_color("font_pressed_color", "OptionButton", GamePalette.ACCENT)
	theme.set_color("font_focus_color", "OptionButton", GamePalette.TEXT)
	theme.set_font_size("font_size", "OptionButton", 15)

	# --- PopupMenu (выпадающие списки) ---
	theme.set_stylebox("panel", "PopupMenu", UiKit.panel_style(GamePalette.PANEL_ALT, 10, GamePalette.STROKE, 1, 8, 8))
	theme.set_stylebox("hover", "PopupMenu", UiKit.panel_style(GamePalette.STROKE, 6, Color(0, 0, 0, 0), 0, 8, 7))
	theme.set_color("font_color", "PopupMenu", GamePalette.TEXT)
	theme.set_color("font_hover_color", "PopupMenu", GamePalette.ACCENT)
	theme.set_font_size("font_size", "PopupMenu", 16)

	# --- HSlider ---
	theme.set_stylebox("slider", "HSlider", UiKit.panel_style(GamePalette.PANEL_ALT, 4, GamePalette.STROKE, 1, 0, 4))
	theme.set_stylebox("grabber_area", "HSlider", UiKit.panel_style(GamePalette.ACCENT_DARK, 4, GamePalette.ACCENT_DARK, 0, 0, 4))
	theme.set_stylebox("grabber_area_highlight", "HSlider", UiKit.panel_style(GamePalette.ACCENT, 4, GamePalette.ACCENT, 0, 0, 4))
	theme.set_icon("grabber", "HSlider", UiKit.circle_texture(28, GamePalette.ACCENT, Color("#fff3d6"), 2.5))
	theme.set_icon("grabber_highlight", "HSlider", UiKit.circle_texture(30, GamePalette.ACCENT.lightened(0.2), Color("#fff7e6"), 3.0))
	theme.set_icon("grabber_disabled", "HSlider", UiKit.circle_texture(28, GamePalette.TEXT_MUTED.darkened(0.3), GamePalette.STROKE, 2.0))

	# --- CheckButton / CheckBox ---
	theme.set_color("font_color", "CheckButton", GamePalette.TEXT)
	theme.set_color("font_hover_color", "CheckButton", GamePalette.TEXT)
	theme.set_color("font_pressed_color", "CheckButton", GamePalette.TEXT)
	theme.set_color("font_focus_color", "CheckButton", GamePalette.TEXT)
	theme.set_color("font_hover_pressed_color", "CheckButton", GamePalette.TEXT)
	theme.set_font_size("font_size", "CheckButton", 15)
	theme.set_color("font_color", "CheckBox", GamePalette.TEXT)
	theme.set_font_size("font_size", "CheckBox", 15)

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
