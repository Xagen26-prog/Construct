class_name App
extends Control
## Точка входа: тема, фон, SafeArea и EditorScreen.
## RunScreen добавляется в content как сосед EditorScreen и закрывает его на время теста.

var safe_area: SafeArea
var content: Control
var editor: EditorScreen


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	register_input_actions()
	theme = UiTheme.build()

	var background: ColorRect = ColorRect.new()
	background.name = "Background"
	background.color = GamePalette.BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	safe_area = SafeArea.new()
	safe_area.name = "SafeArea"
	safe_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(safe_area)

	content = Control.new()
	content.name = "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.clip_contents = true
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_area.add_child(content)

	editor = EditorScreen.new()
	editor.name = "EditorScreen"
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.add_child(editor)


static func register_input_actions() -> void:
	## Input Map задаётся кодом, чтобы не зависеть от ручного текста project.godot.
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("jump", [KEY_SPACE, KEY_W, KEY_UP, KEY_Z])
	_add_key_action("dash", [KEY_SHIFT, KEY_X, KEY_K])
	_add_key_action("attack", [KEY_J])
	if InputMap.has_action("attack"):
		var attack_mouse: InputEventMouseButton = InputEventMouseButton.new()
		attack_mouse.button_index = MOUSE_BUTTON_LEFT
		if not InputMap.action_has_event("attack", attack_mouse):
			InputMap.action_add_event("attack", attack_mouse)
	_add_key_action("pause", [KEY_ESCAPE, KEY_P])
	_add_key_action("restart", [KEY_R])


static func _add_key_action(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = int(key)
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)
