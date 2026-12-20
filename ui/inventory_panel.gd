class_name InventoryPanel
extends Control
## Общая панель «Персонаж» и «Сумка». Игра не ставится на паузу.
## Слева 9 слотов экипировки, справа сетка сумки 4 в ряд, карточка предмета
## с сравнением и итоговые характеристики. На узком экране части — вкладками.

signal drop_requested(item_id: int, from_equip: bool, slot: String)
signal quick_slot_requested(item_id: int, number: int)

const PANEL_MAX_WIDTH: float = 920.0
const PANEL_MAX_HEIGHT: float = 560.0
const TOP_OFFSET: float = 66.0
const NARROW_WIDTH: float = 760.0
const COLOR_BETTER: Color = Color("#4ade80")
const COLOR_WORSE: Color = Color("#f87171")

var player: Player = null

var _panel: PanelContainer = null
var _body: HBoxContainer = null
var _left_panel: VBoxContainer = null
var _right_panel: VBoxContainer = null
var _slots_grid: GridContainer = null
var _bag_grid: GridContainer = null
var _bag_count_label: Label = null
var _card_box: VBoxContainer = null
var _summary_label: Label = null
var _tab_character: Button = null
var _tab_bag: Button = null
var _narrow: bool = false
var _active_tab: String = "character"

var _selected_source: String = ""
var _selected_id: int = -1
var _selected_slot: String = ""
var _ring_choice_mode: bool = false
var _quick_choice_mode: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	z_index = 35
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)


func setup(p_player: Player) -> void:
	player = p_player
	if player == null:
		return
	if not player.bag.changed.is_connected(_on_inventory_changed):
		player.bag.changed.connect(_on_inventory_changed)
	if not player.equipment.changed.is_connected(_on_inventory_changed):
		player.equipment.changed.connect(_on_inventory_changed)
	if not player.inventory_changed.is_connected(_on_inventory_changed):
		player.inventory_changed.connect(_on_inventory_changed)
	if not player.stats_changed.is_connected(_on_stats_changed):
		player.stats_changed.connect(_on_stats_changed)
	if _panel == null:
		_build_shell()
	_refresh()


func _on_inventory_changed() -> void:
	if visible:
		_refresh()


func _on_stats_changed(_stats: Dictionary) -> void:
	if visible:
		_refresh()


func _build_shell() -> void:
	_panel = PanelContainer.new()
	_panel.name = "InventoryPanelBox"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.06, 0.09, 0.15, 0.98), 14, GamePalette.STROKE, 1, 12, 10))
	add_child(_panel)
	var panel_scroll: ScrollContainer = ScrollContainer.new()
	panel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(panel_scroll)
	var root_box: VBoxContainer = VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 6)
	root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_scroll.add_child(root_box)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root_box.add_child(header)
	var title: Label = UiKit.label("Персонаж и сумка", 18, GamePalette.TEXT)
	header.add_child(title)
	header.add_child(UiKit.spacer())
	_tab_character = UiKit.button("Персонаж", true, 44, 108)
	_tab_character.toggle_mode = true
	_tab_character.button_pressed = true
	_tab_character.pressed.connect(_on_tab_pressed.bind("character"))
	header.add_child(_tab_character)
	_tab_bag = UiKit.button("Сумка", false, 44, 92)
	_tab_bag.toggle_mode = true
	_tab_bag.pressed.connect(_on_tab_pressed.bind("bag"))
	header.add_child(_tab_bag)
	var close_button: Button = UiKit.button("Закрыть", false, 44, 100)
	close_button.pressed.connect(_on_close_pressed)
	header.add_child(close_button)

	_body = HBoxContainer.new()
	_body.add_theme_constant_override("separation", 12)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(_body)

	_left_panel = VBoxContainer.new()
	_left_panel.add_theme_constant_override("separation", 6)
	_left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_panel.size_flags_stretch_ratio = 1.1
	_body.add_child(_left_panel)
	_left_panel.add_child(UiKit.label("ПЕРСОНАЖ", 13, GamePalette.TEXT_MUTED))
	_slots_grid = GridContainer.new()
	_slots_grid.columns = 3
	_slots_grid.add_theme_constant_override("h_separation", 6)
	_slots_grid.add_theme_constant_override("v_separation", 6)
	_slots_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_panel.add_child(_slots_grid)

	_right_panel = VBoxContainer.new()
	_right_panel.add_theme_constant_override("separation", 6)
	_right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(_right_panel)
	var bag_header: HBoxContainer = HBoxContainer.new()
	_right_panel.add_child(bag_header)
	bag_header.add_child(UiKit.label("СУМКА", 13, GamePalette.TEXT_MUTED))
	bag_header.add_child(UiKit.spacer())
	_bag_count_label = UiKit.label("0/16", 14, GamePalette.TEXT)
	bag_header.add_child(_bag_count_label)
	var bag_scroll: ScrollContainer = ScrollContainer.new()
	bag_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bag_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_scroll.custom_minimum_size = Vector2(0.0, 110.0)
	bag_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right_panel.add_child(bag_scroll)
	_bag_grid = GridContainer.new()
	_bag_grid.columns = 4
	_bag_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bag_grid.add_theme_constant_override("h_separation", 6)
	_bag_grid.add_theme_constant_override("v_separation", 6)
	bag_scroll.add_child(_bag_grid)

	var card_panel: PanelContainer = PanelContainer.new()
	card_panel.add_theme_stylebox_override("panel", UiKit.panel_style(GamePalette.PANEL_ALT, 10, GamePalette.STROKE, 1, 10, 8))
	root_box.add_child(card_panel)
	var card_scroll: ScrollContainer = ScrollContainer.new()
	card_scroll.custom_minimum_size = Vector2(0.0, 104.0)
	card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card_panel.add_child(card_scroll)
	_card_box = VBoxContainer.new()
	_card_box.add_theme_constant_override("separation", 4)
	_card_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_scroll.add_child(_card_box)

	_summary_label = UiKit.label("", 12, GamePalette.TEXT_MUTED, true)
	root_box.add_child(_summary_label)
	_on_resized()


func _on_resized() -> void:
	if _panel == null:
		return
	var view_size: Vector2 = size
	if view_size.x < 4.0 or view_size.y < 4.0:
		view_size = get_viewport_rect().size
	var bottom_reserve: float = 10.0
	var ctx: Object = player.ctx if player != null else null
	if ctx != null and ctx.has_method("get_inventory_bottom_reserve"):
		bottom_reserve = float(ctx.call("get_inventory_bottom_reserve"))
	var max_height: float = maxf(180.0, view_size.y - TOP_OFFSET - bottom_reserve)
	var panel_width: float = minf(maxf(view_size.x - 16.0, 280.0), PANEL_MAX_WIDTH)
	var panel_height: float = minf(max_height, PANEL_MAX_HEIGHT)
	_panel.position = Vector2((view_size.x - panel_width) * 0.5, TOP_OFFSET)
	_panel.size = Vector2(panel_width, panel_height)
	_narrow = view_size.x < NARROW_WIDTH
	_apply_tab_visibility()


func _apply_tab_visibility() -> void:
	if _tab_character == null or _tab_bag == null:
		return
	_tab_character.visible = _narrow
	_tab_bag.visible = _narrow
	_tab_character.set_pressed_no_signal(_active_tab == "character")
	_tab_bag.set_pressed_no_signal(_active_tab == "bag")
	if _left_panel != null:
		_left_panel.visible = (not _narrow) or _active_tab == "character"
	if _right_panel != null:
		_right_panel.visible = (not _narrow) or _active_tab == "bag"


func _on_tab_pressed(tab: String) -> void:
	_active_tab = tab
	_apply_tab_visibility()
	_refresh()


func _on_close_pressed() -> void:
	visible = false


func _selected_item() -> Dictionary:
	if player == null:
		return {}
	if _selected_source == "bag":
		return player.bag.get_item(_selected_id)
	if _selected_source == "equip":
		return player.equipment.get_slot(_selected_slot)
	return {}


func _validate_selection() -> void:
	if player == null or _selected_source == "":
		return
	if _selected_source == "bag":
		if not player.bag.has_item(_selected_id):
			var slot: String = player.equipment.slot_of_item(_selected_id)
			if slot != "":
				_selected_source = "equip"
				_selected_slot = slot
			else:
				_clear_selection()
	elif _selected_source == "equip":
		var item: Dictionary = player.equipment.get_slot(_selected_slot)
		if item.is_empty():
			_clear_selection()
		else:
			_selected_id = int(item.get("id", -1))


func _clear_selection() -> void:
	_selected_source = ""
	_selected_id = -1
	_selected_slot = ""
	_ring_choice_mode = false
	_quick_choice_mode = false


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _refresh() -> void:
	if player == null or _panel == null:
		return
	_validate_selection()
	_narrow = size.x > 4.0 and size.x < NARROW_WIDTH
	_apply_tab_visibility()
	_rebuild_slots()
	_rebuild_bag()
	_rebuild_card()
	_refresh_summary()


func _rebuild_slots() -> void:
	_clear_children(_slots_grid)
	for raw_slot in Equipment.SLOTS:
		var slot: String = str(raw_slot)
		var item: Dictionary = player.equipment.get_slot(slot)
		var button: GearIconButton = GearIconButton.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 66.0)
		var number_text: String = ""
		if slot == "melee":
			number_text = "1"
		elif slot == "ranged":
			number_text = "2"
		button.set_item_data(item, GearDefs.slot_title(slot), number_text, "")
		button.selected = _selected_source == "equip" and _selected_slot == slot and not item.is_empty()
		button.pressed.connect(_on_slot_pressed.bind(slot))
		_slots_grid.add_child(button)


func _rebuild_bag() -> void:
	_clear_children(_bag_grid)
	var items: Array = player.bag.items()
	_bag_count_label.text = "%d/%d" % [player.bag.count(), player.bag.capacity()]
	if items.is_empty():
		var empty_label: Label = UiKit.label("Сумка пуста", 13, GamePalette.TEXT_MUTED)
		_bag_grid.add_child(empty_label)
		return
	for raw_item in items:
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = raw_item
		var id: int = int(item.get("id", -1))
		var button: GearIconButton = GearIconButton.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 68.0)
		button.set_item_data(item, "", "", str(item.get("name", "")))
		button.selected = _selected_source == "bag" and _selected_id == id
		button.pressed.connect(_on_bag_item_pressed.bind(id))
		_bag_grid.add_child(button)


func _on_slot_pressed(slot: String) -> void:
	_ring_choice_mode = false
	_quick_choice_mode = false
	var item: Dictionary = player.equipment.get_slot(slot)
	if item.is_empty():
		_clear_selection()
		_refresh()
		return
	_selected_source = "equip"
	_selected_slot = slot
	_selected_id = int(item.get("id", -1))
	_refresh()


func _on_bag_item_pressed(id: int) -> void:
	_ring_choice_mode = false
	_quick_choice_mode = false
	if not player.bag.has_item(id):
		return
	_selected_source = "bag"
	_selected_id = id
	_selected_slot = ""
	_refresh()


func _comparison_slot(item: Dictionary) -> String:
	var slot_type: String = str(item.get("slot_type", ""))
	if slot_type == "ring":
		if not player.equipment.get_slot("ring1").is_empty():
			return "ring1"
		if not player.equipment.get_slot("ring2").is_empty():
			return "ring2"
		return ""
	if GearDefs.is_equip_slot(slot_type):
		return slot_type
	return ""


func _stat_value_text(key: String, value: Variant) -> String:
	var number: float = float(value)
	match key:
		"damage_pct", "attack_speed_pct", "move_speed_pct", "jump_pct":
			return "+%d%%" % int(round(number))
		"max_hp":
			return "+%d" % int(round(number))
		"block_chance", "crit_chance", "knockback_resist":
			return "%d%%" % int(round(number * 100.0))
		"damage", "max_arrows", "pierce":
			return str(int(round(number)))
		"cooldown":
			return "%.2f с" % number
		"reach", "knockback", "arrow_speed":
			return str(int(round(number)))
	return str(value)


func _stat_display(key: String) -> String:
	match key:
		"damage_pct":
			return "Урон"
		"attack_speed_pct":
			return "Скорость атаки"
		"max_hp":
			return "Макс. HP"
		"block_chance":
			return "Шанс блока"
		"move_speed_pct":
			return "Скорость ходьбы"
		"jump_pct":
			return "Высота прыжка"
		"crit_chance":
			return "Шанс крита"
		"knockback_resist":
			return "Сопротивление отбрасыванию"
		"damage":
			return "Урон оружия"
		"cooldown":
			return "Перезарядка"
		"reach":
			return "Дальность"
		"knockback":
			return "Отбрасывание"
		"arrow_speed":
			return "Скорость стрелы"
		"max_arrows":
			return "Лимит стрел"
		"pierce":
			return "Пробитие"
	return key


func _rebuild_card() -> void:
	_clear_children(_card_box)
	var item: Dictionary = _selected_item()
	if item.is_empty():
		_card_box.add_child(UiKit.label("Выберите предмет в слоте или в сумке.", 13, GamePalette.TEXT_MUTED, true))
		return
	var rarity_id: String = str(item.get("rarity", "common"))
	var rarity_color: Color = GearDefs.rarity_color(rarity_id)
	var source_bag: bool = _selected_source == "bag"
	var equipped_item: Dictionary = {}
	if source_bag:
		var compare_slot: String = _comparison_slot(item)
		if compare_slot != "":
			equipped_item = player.equipment.get_slot(compare_slot)
	else:
		var own_slot: String = player.equipment.slot_of_item(int(item.get("id", -1)))
		if own_slot != "":
			equipped_item = item
	_card_box.add_child(UiKit.label(str(item.get("name", "")), 16, rarity_color.lightened(0.2)))
	_card_box.add_child(UiKit.label("%s · %s" % [GearDefs.rarity_title(rarity_id), GearDefs.slot_title(str(item.get("slot_type", "")))], 12, GamePalette.TEXT_MUTED))
	var stats: Dictionary = item.get("stats", {}) if item.get("stats", {}) is Dictionary else {}
	var equipped_stats: Dictionary = equipped_item.get("stats", {}) if (not equipped_item.is_empty() and equipped_item.get("stats", {}) is Dictionary) else {}
	var keys: Array = GearDefs.STAT_KEYS.duplicate()
	if str(item.get("slot_type", "")) == "melee" or str(item.get("slot_type", "")) == "ranged":
		for key in ["damage", "cooldown", "reach", "knockback"]:
			keys.append(key)
		if str(item.get("subtype", "")) == "bow":
			keys.append("arrow_speed")
			keys.append("max_arrows")
		keys.append("pierce")
	for raw_key in keys:
		var key: String = str(raw_key)
		var value: Variant = stats.get(key, 0)
		var line_text: String = "%s: %s" % [_stat_display(key), _stat_value_text(key, value)]
		var line_color: Color = GamePalette.TEXT
		if source_bag and not equipped_item.is_empty():
			var old_value: float = float(equipped_stats.get(key, 0.0))
			var new_value: float = float(value)
			var delta: float = new_value - old_value
			line_text += "  (сейчас %s)" % _stat_value_text(key, old_value)
			if delta > 0.0001:
				line_color = COLOR_BETTER
			elif delta < -0.0001:
				line_color = COLOR_WORSE
			else:
				line_color = GamePalette.TEXT_MUTED
		_card_box.add_child(UiKit.label(line_text, 12, line_color))
	if str(item.get("slot_type", "")) == "artifact":
		var effect_id: String = str(item.get("effect", "double_jump"))
		var effect_color: Color = GamePalette.TEXT
		if source_bag and not equipped_item.is_empty():
			var old_effect: String = str(equipped_item.get("effect", ""))
			if old_effect != effect_id:
				effect_color = COLOR_BETTER if effect_id != "" else COLOR_WORSE
		_card_box.add_child(UiKit.label("Эффект: %s" % GearDefs.effect_title(effect_id), 12, effect_color))

	var buttons: HFlowContainer = HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 6)
	buttons.add_theme_constant_override("v_separation", 6)
	_card_box.add_child(buttons)
	var item_id: int = int(item.get("id", -1))
	var is_weapon: bool = GearDefs.is_weapon_slot(str(item.get("slot_type", "")))
	if source_bag:
		var equip_button: Button = UiKit.button("Надеть", true, 44, 88)
		equip_button.pressed.connect(_on_equip_pressed)
		buttons.add_child(equip_button)
		var drop_button: Button = UiKit.button("Выбросить", false, 44, 104, true)
		drop_button.pressed.connect(_on_drop_pressed)
		buttons.add_child(drop_button)
	else:
		var can_unequip: bool = not player.bag.is_full()
		var unequip_button: Button = UiKit.button("Снять" if can_unequip else "Снять (сумка полна)", false, 44, 120)
		unequip_button.disabled = not can_unequip
		unequip_button.pressed.connect(_on_unequip_pressed)
		buttons.add_child(unequip_button)
		var equip_drop_button: Button = UiKit.button("Выбросить", false, 44, 104, true)
		equip_drop_button.pressed.connect(_on_drop_pressed)
		buttons.add_child(equip_drop_button)
	if is_weapon:
		var quick_button: Button = UiKit.button("В быстрый слот", false, 44, 140, false, true)
		quick_button.pressed.connect(_on_quick_toggle_pressed)
		buttons.add_child(quick_button)

	if source_bag and _ring_choice_mode and str(item.get("slot_type", "")) == "ring":
		_card_box.add_child(UiKit.label("Оба слота колец заняты. Какой заменить?", 12, GamePalette.ACCENT))
		var ring_row: HBoxContainer = HBoxContainer.new()
		ring_row.add_theme_constant_override("separation", 6)
		_card_box.add_child(ring_row)
		var ring1_button: Button = UiKit.button("Заменить Кольцо 1", false, 44, 140)
		ring1_button.pressed.connect(_on_equip_ring_pressed.bind("ring1"))
		ring_row.add_child(ring1_button)
		var ring2_button: Button = UiKit.button("Заменить Кольцо 2", false, 44, 140)
		ring2_button.pressed.connect(_on_equip_ring_pressed.bind("ring2"))
		ring_row.add_child(ring2_button)

	if is_weapon and _quick_choice_mode:
		_card_box.add_child(UiKit.label("Выберите быстрый слот (3–9):", 12, GamePalette.ACCENT))
		var quick_row: HBoxContainer = HBoxContainer.new()
		quick_row.add_theme_constant_override("separation", 4)
		_card_box.add_child(quick_row)
		for number in range(3, 10):
			var number_button: Button = UiKit.button(str(number), int(player.quick_slots.get(number, -1)) == item_id, 44, 44, false, true)
			number_button.pressed.connect(_on_quick_number_pressed.bind(number, item_id))
			quick_row.add_child(number_button)


func _refresh_summary() -> void:
	if _summary_label == null or player == null:
		return
	var stats: Dictionary = player.get_stats()
	var lines: Array = []
	lines.append("Итог: HP %d/%d · Урон +%d%% · Скорость атаки +%d%%" % [
		player.hp, player.max_hp, int(round(float(stats.get("damage_pct", 0.0)))), int(round(float(stats.get("attack_speed_pct", 0.0)))),
	])
	lines.append("Блок %d%% · Крит %d%% · Ходьба +%d%% · Прыжок +%d%% · Отбрасывание −%d%%" % [
		int(round(float(stats.get("block_chance", 0.0)) * 100.0)),
		int(round(float(stats.get("crit_chance", 0.0)) * 100.0)),
		int(round(float(stats.get("move_speed_pct", 0.0)))),
		int(round(float(stats.get("jump_pct", 0.0)))),
		int(round(float(stats.get("knockback_resist", 0.0)) * 100.0)),
	])
	var effects: Array = []
	if bool(stats.get("double_jump_effect", false)):
		effects.append("Двойной прыжок")
	if bool(stats.get("dash_effect", false)):
		effects.append("Рывок")
	if bool(stats.get("coin_magnet", false)):
		effects.append("Магнит монет")
	if bool(stats.get("heal_on_kill", false)):
		effects.append("Лечение за убийство")
	if not effects.is_empty():
		lines.append("Эффекты: %s" % ", ".join(PackedStringArray(effects)))
	_summary_label.text = "\n".join(PackedStringArray(lines))


func _notify(text: String) -> void:
	if player != null and player.ctx != null and player.ctx.has_method("notify"):
		player.ctx.notify(text)


func _on_equip_pressed() -> void:
	if player == null or _selected_source != "bag":
		return
	var item: Dictionary = player.bag.get_item(_selected_id)
	if item.is_empty():
		return
	if str(item.get("slot_type", "")) == "ring":
		if not player.equipment.get_slot("ring1").is_empty() and not player.equipment.get_slot("ring2").is_empty():
			_ring_choice_mode = true
			_refresh()
			return
	if player.equipment.equip(_selected_id):
		var slot: String = player.equipment.slot_of_item(_selected_id)
		_selected_source = "equip" if slot != "" else ""
		_selected_slot = slot
		_selected_id = int(item.get("id", -1)) if slot != "" else -1
		_ring_choice_mode = false
		_quick_choice_mode = false
		_notify("Надето: %s" % str(item.get("name", "")))
	_refresh()


func _on_equip_ring_pressed(ring_slot: String) -> void:
	if player == null or _selected_source != "bag":
		return
	var item: Dictionary = player.bag.get_item(_selected_id)
	if item.is_empty():
		return
	if player.equipment.equip(_selected_id, ring_slot):
		_selected_source = "equip"
		_selected_slot = ring_slot
		_selected_id = int(item.get("id", -1))
		_ring_choice_mode = false
		_notify("Надето: %s" % str(item.get("name", "")))
	_refresh()


func _on_unequip_pressed() -> void:
	if player == null or _selected_source != "equip":
		return
	var item: Dictionary = player.equipment.get_slot(_selected_slot)
	if item.is_empty():
		return
	if player.equipment.unequip(_selected_slot):
		_selected_source = "bag"
		_selected_id = int(item.get("id", -1))
		_selected_slot = ""
		_quick_choice_mode = false
		_notify("Снято в сумку: %s" % str(item.get("name", "")))
	else:
		_notify("Сумка полна")
	_refresh()


func _on_drop_pressed() -> void:
	if player == null:
		return
	var item: Dictionary = _selected_item()
	if item.is_empty():
		return
	var item_id: int = int(item.get("id", -1))
	var from_equip: bool = _selected_source == "equip"
	var slot: String = _selected_slot if from_equip else ""
	drop_requested.emit(item_id, from_equip, slot)
	_refresh()


func _on_quick_toggle_pressed() -> void:
	_quick_choice_mode = not _quick_choice_mode
	_refresh()


func _on_quick_number_pressed(number: int, item_id: int) -> void:
	_quick_choice_mode = false
	quick_slot_requested.emit(item_id, number)
	_refresh()
