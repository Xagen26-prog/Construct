class_name ItemDefs
extends RefCounted
## Единый словарь деталей конструктора.
##
## Чтобы добавить деталь: создайте сцену, положите иконку и допишите запись сюда.
## Палитра, инспектор, генератор и загрузчик строятся по этим данным.
##
## Поля записи:
##   id, name, category, layer, scene, icon, color
##   autotile (необязательно) — группа связных твёрдых плиток для битовой маски
##   fillable (необязательно) — разрешена прямоугольная заливка
##   single (необязательно) — маркер, допустим только один на комнату
##   props — массив схем: key, label, type + min/max/step/default | options | max_len

const CATEGORIES: Array = [
	{"id": "platforms", "title": "Платформы"},
	{"id": "liquids", "title": "Жидкости"},
	{"id": "one_way", "title": "Односторонние"},
	{"id": "traps", "title": "Ловушки"},
	{"id": "enemies", "title": "Враги"},
	{"id": "interactive", "title": "Интерактив"},
	{"id": "connectors", "title": "Двери"},
	{"id": "loot_spawners", "title": "Лут и спавн"},
	{"id": "items", "title": "Предметы"},
	{"id": "decor", "title": "Декор"},
	{"id": "map", "title": "Карта мира"},
]

const ITEMS: Array = [
	# ======================= ПЛАТФОРМЫ =======================
	{
		"id": "stone", "name": "Гора", "category": "platforms", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/stone.svg",
		"color": "#6b7a99", "autotile": "stone", "fillable": true, "props": [],
	},
	{
		"id": "dirt", "name": "Земля", "category": "platforms", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/dirt.svg",
		"color": "#8b6a4a", "autotile": "dirt", "fillable": true, "props": [],
	},
	{
		"id": "metal", "name": "Сталь", "category": "platforms", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/metal.svg",
		"color": "#7d8ca3", "autotile": "metal", "fillable": true, "props": [],
	},
	{
		"id": "mud", "name": "Грязь", "category": "platforms", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/mud.svg",
		"color": "#6b4f35", "autotile": "mud", "effect": "mud", "fillable": true, "props": [],
	},
	{
		"id": "ice", "name": "Лёд", "category": "platforms", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/ice.svg",
		"color": "#93c5fd", "autotile": "ice", "effect": "ice", "fillable": true, "props": [],
	},
	{
		"id": "snow", "name": "Снег", "category": "platforms", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/snow.svg",
		"color": "#e2e8f0", "autotile": "snow", "fillable": true, "props": [],
	},
	{
		"id": "grass", "name": "Трава", "category": "platforms", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/grass.svg",
		"color": "#4ade80", "autotile": "grass", "fillable": true, "props": [],
	},

	# ======================= ЖИДКОСТИ =======================
	{
		"id": "water", "name": "Вода", "category": "liquids", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/water.svg",
		"color": "#3b82f6", "effect": "water", "liquid": true, "fillable": true, "props": [],
	},
	{
		"id": "lava", "name": "Лава", "category": "liquids", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/lava.svg",
		"color": "#f97316", "effect": "lava", "liquid": true, "fillable": true, "props": [],
	},
	{
		"id": "acid", "name": "Кислота", "category": "liquids", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/acid.svg",
		"color": "#84cc16", "effect": "acid", "liquid": true, "fillable": true, "props": [],
	},

	# ======================= ОДНОСТОРОННИЕ ПЛАТФОРМЫ =======================
	{
		"id": "plank", "name": "Доска", "category": "one_way", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/plank.svg",
		"color": "#c28b4e", "fillable": true, "props": [],
	},
	{
		"id": "grate", "name": "Решётка", "category": "one_way", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/grate.svg",
		"color": "#8aa0b8", "fillable": true, "props": [],
	},

	# ======================= ЛОВУШКИ =======================
	{
		"id": "spikes", "name": "Шипы", "category": "traps", "layer": "objects",
		"scene": "res://entities/spike.tscn", "icon": "res://registry/icons/spikes.svg",
		"color": "#f87171",
		"props": [
			{"key": "damage", "label": "Урон", "type": "int", "min": 1, "max": 5, "step": 1, "default": 1},
		],
	},
	{
		"id": "breakable", "name": "Хрупкая плитка", "category": "traps", "layer": "objects",
		"scene": "res://entities/breakable_tile.tscn", "icon": "res://registry/icons/breakable.svg",
		"color": "#d6a45f",
		"props": [
			{"key": "hp", "label": "Прочность", "type": "int", "min": 1, "max": 6, "step": 1, "default": 2},
		],
	},
	{
		"id": "moving_platform", "name": "Движущаяся плитка", "category": "traps", "layer": "objects",
		"scene": "res://entities/moving_platform.tscn", "icon": "res://registry/icons/moving_platform.svg",
		"color": "#38bdf8",
		"props": [
			{"key": "distance", "label": "Ход, клеток", "type": "int", "min": 1, "max": 4, "step": 1, "default": 2},
			{"key": "speed", "label": "Скорость", "type": "int", "min": 30, "max": 160, "step": 5, "default": 70},
			{
				"key": "axis", "label": "Ось", "type": "enum", "default": "horizontal",
				"options": [
					{"value": "horizontal", "label": "Горизонтально"},
					{"value": "vertical", "label": "Вертикально"},
				],
			},
		],
	},

	# ======================= ВРАГИ =======================
	{
		"id": "walker", "name": "Патрульный", "category": "enemies", "layer": "objects",
		"scene": "res://entities/enemy_walker.tscn", "icon": "res://registry/icons/walker.svg",
		"color": "#fb7185",
		# В комнате у врага хранятся только preset_id и оверрайды экземпляра.
		# Поля пресета (visual, physics, combat, ai, ...) живут в EnemyPresets.
		"props": [
			{"key": "preset_id", "label": "Пресет", "type": "string", "max_len": 128, "default": "patrol_default"},
			{
				"key": "facing", "label": "Направление", "type": "enum", "default": "left",
				"options": [
					{"value": "left", "label": "Влево"},
					{"value": "right", "label": "Вправо"},
				],
			},
			{"key": "wave_index", "label": "Волна", "type": "int", "min": 0, "max": 99, "step": 1, "default": 0},
			{"key": "spawn_delay", "label": "Задержка спавна", "type": "float", "min": 0.0, "max": 60.0, "step": 0.1, "default": 0.0},
			{"key": "patrol_points", "label": "Точки патруля (JSON)", "type": "array", "default": []},
			{"key": "override_stats", "label": "Оверрайды (JSON)", "type": "dict", "default": {}},
			{"key": "drop_override", "label": "Дроп (id)", "type": "string", "max_len": 64, "default": ""},
			{"key": "drop_chance", "label": "Шанс дропа", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
			{
				"key": "drop_kind", "label": "Вид дропа", "type": "enum", "default": "none",
				"options": [
					{"value": "none", "label": "Нет"},
					{"value": "coin", "label": "Монета"},
					{"value": "heart", "label": "Сердце"},
					{"value": "gear", "label": "Экипировка"},
				],
			},
			{"key": "gear_pool", "label": "Пул экипировки (слоты)", "type": "array", "default": ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring", "artifact"]},
			{"key": "weapon_pool", "label": "Пул оружия (устар.)", "type": "array", "default": ["sword", "spear", "bow"]},
		],
	},
	{
		"id": "creature", "name": "Существо", "category": "enemies", "layer": "objects",
		"scene": "res://entities/creature.tscn", "icon": "res://registry/icons/walker.svg",
		"color": "#a78bfa",
		"props": [
			{"key": "creature_id", "label": "Существо", "type": "string", "max_len": 64, "default": "walker"},
			{
				"key": "facing", "label": "Направление", "type": "enum", "default": "auto",
				"options": [
					{"value": "auto", "label": "Авто"},
					{"value": "left", "label": "Влево"},
					{"value": "right", "label": "Вправо"},
				],
			},
			{"key": "hp_mult", "label": "Множитель HP", "type": "float", "min": 0.1, "max": 10.0, "step": 0.1, "default": 1.0},
			{"key": "damage_mult", "label": "Множитель урона", "type": "float", "min": 0.1, "max": 10.0, "step": 0.1, "default": 1.0},
			{"key": "patrol_cells_override", "label": "Патруль (клеток, -1=по умолч.)", "type": "int", "min": -1, "max": 16, "step": 1, "default": -1},
			{
				"key": "activate", "label": "Активация", "type": "enum", "default": "always",
				"options": [
					{"value": "always", "label": "Всегда"},
					{"value": "on_screen", "label": "На экране"},
					{"value": "near", "label": "Рядом"},
			],
			},
			{"key": "must_kill", "label": "Нужно убить", "type": "bool", "default": false},
			{
				"key": "elite", "label": "Элита", "type": "enum", "default": "none",
				"options": [
					{"value": "none", "label": "Нет"},
					{"value": "fast", "label": "Быстрый"},
					{"value": "armored", "label": "Бронированный"},
				],
			},
		],
	},

	# ======================= ИНТЕРАКТИВ =======================
	{
		"id": "checkpoint", "name": "Костёр", "category": "interactive", "layer": "objects",
		"scene": "res://entities/checkpoint.tscn", "icon": "res://registry/icons/checkpoint.svg",
		"color": "#fb923c", "props": [],
	},
	{
		"id": "shop_altar", "name": "Алтарь торговца", "category": "interactive", "layer": "objects",
		"scene": "res://entities/shop_altar.tscn", "icon": "res://registry/icons/shop_altar.svg",
		"color": "#facc15",
		"props": [
			{"key": "price", "label": "Цена, монет", "type": "int", "min": 1, "max": 10, "step": 1, "default": 3},
			{
				"key": "loot_type", "label": "Товар", "type": "enum", "default": "heal",
				"options": [
					{"value": "heal", "label": "Лечение"},
					{"value": "relic", "label": "Реликвия"},
					{"value": "gear", "label": "Экипировка"},
				],
			},
			{"key": "gear_pool", "label": "Пул экипировки (слоты)", "type": "array", "default": ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring", "artifact"]},
			{"key": "weapon_pool", "label": "Пул оружия (устар.)", "type": "array", "default": ["sword", "spear", "bow"]},
		],
	},
	{
		"id": "exit_portal", "name": "Портал выхода", "category": "interactive", "layer": "objects",
		"scene": "res://entities/exit_portal.tscn", "icon": "res://registry/icons/exit_portal.svg",
		"color": "#2dd4bf", "props": [
			{"key": "target_type", "label": "Цель", "type": "enum", "default": "next",
				"options": [
					{"value": "next", "label": "Следующая"},
					{"value": "room", "label": "Комната"},
					{"value": "map", "label": "Карта"},
					{"value": "generated_run", "label": "Забег"},
					{"value": "ending", "label": "Победа"},
				]},
			{"key": "target_file", "label": "Цель: файл или #номер", "type": "string", "max_len": 260, "default": ""},
			{"key": "entry_point", "label": "Точка входа", "type": "string", "max_len": 40, "default": ""},
			{"key": "completes", "label": "Отметить пройденной", "type": "bool", "default": true},
		],
	},

	# ======================= ДВЕРИ / КОННЕКТОРЫ =======================
	{
		"id": "door_left", "name": "Дверь влево", "category": "connectors", "layer": "objects",
		"scene": "res://entities/connector_marker.tscn", "icon": "res://registry/icons/door_left.svg",
		"color": "#60a5fa", "single": true, "modes": ["side", "map"], "props": [],
	},
	{
		"id": "door_right", "name": "Дверь вправо", "category": "connectors", "layer": "objects",
		"scene": "res://entities/connector_marker.tscn", "icon": "res://registry/icons/door_right.svg",
		"color": "#60a5fa", "single": true, "modes": ["side", "map"], "props": [],
	},
	{
		"id": "door_top", "name": "Дверь вверх", "category": "connectors", "layer": "objects",
		"scene": "res://entities/connector_marker.tscn", "icon": "res://registry/icons/door_top.svg",
		"color": "#60a5fa", "single": true, "modes": ["side", "map"], "props": [],
	},
	{
		"id": "door_bottom", "name": "Дверь вниз", "category": "connectors", "layer": "objects",
		"scene": "res://entities/connector_marker.tscn", "icon": "res://registry/icons/door_bottom.svg",
		"color": "#60a5fa", "single": true, "modes": ["side", "map"], "props": [],
	},

	# ======================= ЛУТ И СПАВН =======================
	{
		"id": "player_spawn", "name": "Спавн игрока", "category": "loot_spawners", "layer": "objects",
		"scene": "res://entities/spawn_marker.tscn", "icon": "res://registry/icons/player_spawn.svg",
		"color": "#4ade80", "single": true, "props": [
			{"key": "walk_speed", "label": "Скорость ходьбы", "type": "float", "min": 50.0, "max": 600.0, "step": 10.0, "default": 260.0},
			{"key": "jump_height", "label": "Высота прыжка", "type": "float", "min": 20.0, "max": 250.0, "step": 5.0, "default": 85.0},
			{"key": "double_jump", "label": "Двойной прыжок", "type": "bool", "default": true},
			{"key": "dash", "label": "Рывок", "type": "bool", "default": true},
		],
	},
	{
		"id": "coin", "name": "Монета", "category": "loot_spawners", "layer": "objects",
		"scene": "res://entities/coin.tscn", "icon": "res://registry/icons/coin.svg",
		"color": "#fbbf24",
		"props": [
			{"key": "value", "label": "Ценность", "type": "int", "min": 1, "max": 20, "step": 1, "default": 1},
		],
	},
	{
		"id": "heart", "name": "Сердце", "category": "loot_spawners", "layer": "objects",
		"scene": "res://entities/heart.tscn", "icon": "res://registry/icons/heart.svg",
		"color": "#f87171",
		"props": [
			{"key": "heal", "label": "Лечение, HP", "type": "int", "min": 1, "max": 5, "step": 1, "default": 1},
		],
	},
	{
		"id": "relic", "name": "Реликвия", "category": "loot_spawners", "layer": "objects",
		"scene": "res://entities/relic.tscn", "icon": "res://registry/icons/relic.svg",
		"color": "#c084fc", "props": [],
	},
	{
		"id": "chest", "name": "Сундук", "category": "loot_spawners", "layer": "objects",
		"scene": "res://entities/chest.tscn", "icon": "res://registry/icons/chest.svg",
		"color": "#d97706",
		"props": [
			{"key": "amount", "label": "Количество", "type": "int", "min": 1, "max": 10, "step": 1, "default": 3},
			{
				"key": "loot_type", "label": "Тип лута", "type": "enum", "default": "coin",
				"options": [
					{"value": "coin", "label": "Монеты"},
					{"value": "heart", "label": "Сердце"},
					{"value": "relic", "label": "Реликвия"},
					{"value": "gear", "label": "Экипировка"},
					{"value": "random", "label": "Экипировка или монеты"},
				],
			},
			{"key": "gear_pool", "label": "Пул экипировки (слоты)", "type": "array", "default": ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring", "artifact"]},
			{"key": "weapon_pool", "label": "Пул оружия (устар.)", "type": "array", "default": ["sword", "spear", "bow"]},
		],
	},
	{
		"id": "gear_pickup", "name": "Экипировка", "category": "items", "layer": "objects",
		"scene": "res://entities/gear_pickup.tscn", "icon": "res://registry/icons/gear.svg",
		"color": "#c084fc",
		"props": [
			{
				"key": "slot_type", "label": "Слот", "type": "enum", "default": "melee",
				"options": [
					{"value": "melee", "label": "Ближнее оружие"},
					{"value": "ranged", "label": "Дальнее оружие"},
					{"value": "helmet", "label": "Шлем"},
					{"value": "chest", "label": "Нагрудник"},
					{"value": "gloves", "label": "Перчатки"},
					{"value": "boots", "label": "Сапоги"},
					{"value": "ring", "label": "Кольцо"},
					{"value": "artifact", "label": "Артефакт"},
				],
			},
			{
				"key": "subtype", "label": "Подтип оружия", "type": "enum", "default": "",
				"options": [
					{"value": "", "label": "Авто"},
					{"value": "sword", "label": "Меч"},
					{"value": "spear", "label": "Копьё"},
					{"value": "bow", "label": "Лук"},
				],
			},
			{
				"key": "rarity", "label": "Редкость", "type": "enum", "default": "common",
				"options": [
					{"value": "common", "label": "Обычное"},
					{"value": "rare", "label": "Редкое"},
					{"value": "epic", "label": "Эпическое"},
				],
			},
			{"key": "name", "label": "Название (пусто = авто)", "type": "string", "max_len": 48, "default": ""},
			{"key": "damage_pct", "label": "Урон, % (0 = авто)", "type": "float", "min": 0.0, "max": 300.0, "step": 1.0, "default": 0.0},
			{"key": "attack_speed_pct", "label": "Скорость атаки, % (0 = авто)", "type": "float", "min": 0.0, "max": 200.0, "step": 1.0, "default": 0.0},
			{"key": "max_hp", "label": "Макс. HP (0 = авто)", "type": "int", "min": 0, "max": 20, "step": 1, "default": 0},
			{"key": "block_chance", "label": "Шанс блока 0..0.6 (0 = авто)", "type": "float", "min": 0.0, "max": 0.6, "step": 0.01, "default": 0.0},
			{"key": "move_speed_pct", "label": "Скорость ходьбы, % (0 = авто)", "type": "float", "min": 0.0, "max": 100.0, "step": 1.0, "default": 0.0},
			{"key": "jump_pct", "label": "Высота прыжка, % (0 = авто)", "type": "float", "min": 0.0, "max": 100.0, "step": 1.0, "default": 0.0},
			{"key": "crit_chance", "label": "Шанс крита 0..1 (0 = авто)", "type": "float", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.0},
			{"key": "knockback_resist", "label": "Сопротивление отбрасыванию 0..1", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0},
			{
				"key": "effect", "label": "Эффект артефакта", "type": "enum", "default": "",
				"options": [
					{"value": "", "label": "Авто (двойной прыжок)"},
					{"value": "double_jump", "label": "Двойной прыжок"},
					{"value": "dash", "label": "Рывок"},
					{"value": "coin_magnet", "label": "Магнит монет"},
					{"value": "heal_on_kill", "label": "Лечение за убийство"},
				],
			},
			{"key": "damage", "label": "Урон оружия (0 = авто)", "type": "float", "min": 0.0, "max": 20.0, "step": 0.5, "default": 0.0},
			{"key": "cooldown", "label": "Перезарядка, с (0 = авто)", "type": "float", "min": 0.0, "max": 3.0, "step": 0.02, "default": 0.0},
			{"key": "reach", "label": "Дальность (0 = авто)", "type": "float", "min": 0.0, "max": 800.0, "step": 2.0, "default": 0.0},
			{"key": "knockback", "label": "Отбрасывание (0 = авто)", "type": "float", "min": 0.0, "max": 600.0, "step": 10.0, "default": 0.0},
			{"key": "arrow_speed", "label": "Скорость стрелы (0 = авто)", "type": "float", "min": 0.0, "max": 1200.0, "step": 20.0, "default": 0.0},
			{"key": "max_arrows", "label": "Лимит стрел (0 = авто)", "type": "int", "min": 0, "max": 12, "step": 1, "default": 0},
		],
	},
	{
		"id": "weapon_pickup", "name": "Оружие (устар.)", "category": "items", "layer": "objects",
		"scene": "res://entities/weapon_pickup.tscn", "icon": "res://registry/icons/weapon.svg",
		"color": "#60a5fa",
		"props": [
			{
				"key": "weapon_type", "label": "Тип оружия", "type": "enum", "default": "sword",
				"options": [
					{"value": "sword", "label": "Меч"},
					{"value": "spear", "label": "Копьё"},
					{"value": "bow", "label": "Лук"},
				],
			},
			{
				"key": "rarity", "label": "Редкость", "type": "enum", "default": "common",
				"options": [
					{"value": "common", "label": "Обычное"},
					{"value": "rare", "label": "Редкое"},
					{"value": "epic", "label": "Эпическое"},
				],
			},
			{"key": "damage", "label": "Урон (0 = авто)", "type": "float", "min": 0.0, "max": 20.0, "step": 0.5, "default": 0.0},
			{"key": "cooldown", "label": "Перезарядка, с (0 = авто)", "type": "float", "min": 0.0, "max": 3.0, "step": 0.02, "default": 0.0},
			{"key": "reach", "label": "Дальность (0 = авто)", "type": "float", "min": 0.0, "max": 800.0, "step": 2.0, "default": 0.0},
			{"key": "knockback", "label": "Отбрасывание (0 = авто)", "type": "float", "min": 0.0, "max": 600.0, "step": 10.0, "default": 0.0},
			{"key": "arrow_speed", "label": "Скорость стрелы (0 = авто)", "type": "float", "min": 0.0, "max": 1200.0, "step": 20.0, "default": 0.0},
			{"key": "max_arrows", "label": "Лимит стрел (0 = авто)", "type": "int", "min": 0, "max": 12, "step": 1, "default": 0},
		],
	},

	# ======================= ДЕКОР =======================
	{
		"id": "torch", "name": "Факел", "category": "decor", "layer": "back",
		"scene": "res://entities/decor_prop.tscn", "icon": "res://registry/icons/torch.svg",
		"color": "#fb923c", "modes": ["side", "map"],
		"props": [
			{"key": "lit", "label": "Горит", "type": "bool", "default": true},
		],
	},
	{
		"id": "banner", "name": "Знамя", "category": "decor", "layer": "back",
		"scene": "res://entities/decor_prop.tscn", "icon": "res://registry/icons/banner.svg",
		"color": "#a855f7", "modes": ["side", "map"],
		"props": [
			{
				"key": "color", "label": "Цвет", "type": "enum", "default": "crimson",
				"options": [
					{"value": "crimson", "label": "Багровое"},
					{"value": "azure", "label": "Лазурное"},
					{"value": "emerald", "label": "Изумрудное"},
				],
			},
		],
	},
	{
		"id": "crystal", "name": "Кристалл", "category": "decor", "layer": "back",
		"scene": "res://entities/decor_prop.tscn", "icon": "res://registry/icons/crystal.svg",
		"color": "#38bdf8",
		"props": [
			{
				"key": "color", "label": "Цвет", "type": "enum", "default": "cyan",
				"options": [
					{"value": "cyan", "label": "Голубой"},
					{"value": "violet", "label": "Фиолетовый"},
					{"value": "amber", "label": "Янтарный"},
				],
			},
		],
	},

	# ======================= КАРТА МИРА =======================
	{
		"id": "map_grass", "name": "Трава", "category": "map", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/grass.svg",
		"color": "#4ade80", "autotile": "grass", "fillable": true, "modes": ["map"], "props": [],
	},
	{
		"id": "map_road", "name": "Дорога", "category": "map", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/stone.svg",
		"color": "#a3a3a3", "autotile": "stone", "fillable": true, "modes": ["map"], "props": [],
	},
	{
		"id": "map_sand", "name": "Песок", "category": "map", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/dirt.svg",
		"color": "#eab308", "autotile": "dirt", "fillable": true, "modes": ["map"], "props": [],
	},
	{
		"id": "map_water", "name": "Вода", "category": "map", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/water.svg",
		"color": "#3b82f6", "solid": true, "modes": ["map"], "props": [],
	},
	{
		"id": "map_mountain", "name": "Гора", "category": "map", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/stone.svg",
		"color": "#6b7a99", "solid": true, "modes": ["map"], "props": [],
	},
	{
		"id": "map_forest", "name": "Лес", "category": "map", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/grass.svg",
		"color": "#166534", "solid": true, "modes": ["map"], "props": [],
	},
	{
		"id": "map_swamp", "name": "Болото", "category": "map", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/mud.svg",
		"color": "#6b4f35", "autotile": "mud", "effect": "slow", "fillable": true, "modes": ["map"],
		"props": [
			{"key": "speed_factor", "label": "Коэффициент скорости", "type": "float", "min": 0.1, "max": 1.0, "step": 0.05, "default": 0.6},
		],
	},
	{
		"id": "map_snow", "name": "Снег", "category": "map", "layer": "terrain",
		"scene": "res://entities/terrain_cell.tscn", "icon": "res://registry/icons/snow.svg",
		"color": "#e2e8f0", "autotile": "snow", "effect": "slow", "fillable": true, "modes": ["map"],
		"props": [
			{"key": "speed_factor", "label": "Коэффициент скорости", "type": "float", "min": 0.1, "max": 1.0, "step": 0.05, "default": 0.6},
		],
	},
	{
		"id": "map_start", "name": "Точка старта", "category": "map", "layer": "objects",
		"scene": "res://entities/spawn_marker.tscn", "icon": "res://registry/icons/player_spawn.svg",
		"color": "#22c55e", "single": false, "modes": ["map"],
		"props": [
			{"key": "id", "label": "ID", "type": "string", "max_len": 40, "default": ""},
		],
	},
	{
		"id": "map_location", "name": "Локация", "category": "map", "layer": "objects",
		"scene": "res://entities/connector_marker.tscn", "icon": "res://registry/icons/exit_portal.svg",
		"color": "#f59e0b", "modes": ["map"],
		"props": [
			{"key": "id", "label": "ID", "type": "string", "max_len": 40, "default": ""},
			{"key": "name", "label": "Название", "type": "string", "max_len": 60, "default": "Локация"},
			{"key": "kind", "label": "Тип", "type": "enum", "default": "level",
				"options": [
					{"value": "level", "label": "Уровень"},
					{"value": "boss", "label": "Босс"},
					{"value": "shop", "label": "Магазин"},
					{"value": "camp", "label": "Лагерь"},
					{"value": "finale", "label": "Финал"},
				]},
			{"key": "target_type", "label": "Цель", "type": "enum", "default": "room",
				"options": [
					{"value": "next", "label": "Следующая"},
					{"value": "room", "label": "Комната"},
					{"value": "map", "label": "Карта"},
					{"value": "generated_run", "label": "Забег"},
					{"value": "ending", "label": "Победа"},
				]},
			{"key": "target_file", "label": "Цель: файл или #номер", "type": "string", "max_len": 260, "default": ""},
			{"key": "entry_point", "label": "Точка входа", "type": "string", "max_len": 40, "default": ""},
			{"key": "requires", "label": "Требует", "type": "array", "default": []},
			{"key": "once", "label": "Один раз", "type": "bool", "default": false},
			{"key": "reward_coins", "label": "Награда", "type": "int", "min": 0, "max": 9999, "step": 1, "default": 0},
		],
	},
	{
		"id": "map_decor", "name": "Декор карты", "category": "map", "layer": "back",
		"scene": "res://entities/decor_prop.tscn", "icon": "res://registry/icons/crystal.svg",
		"color": "#38bdf8", "modes": ["map"],
		"props": [
			{"key": "image", "label": "Картинка (из библиотеки фона)", "type": "string", "asset": true, "max_len": 260, "default": ""},
			{"key": "size", "label": "Размер, px", "type": "int", "min": 16, "max": 1024, "step": 8, "default": 96},
			{"key": "tint", "label": "Оттенок (#rrggbb)", "type": "string", "max_len": 9, "default": "#ffffff"},
		],
	},
	{
		"id": "map_ground", "name": "Покрытие карты", "category": "map", "layer": "back",
		"scene": "res://entities/decor_prop.tscn", "icon": "res://registry/icons/crystal.svg",
		"color": "#a78bfa", "modes": ["map"], "fillable": true,
		"props": [
			{"key": "texture", "label": "Текстура (плиткой)", "type": "string", "asset": true, "max_len": 260, "default": ""},
			{"key": "tile_size", "label": "Размер картинки, px (48 = 1 клетка)", "type": "int", "min": 48, "max": 1536, "step": 48, "default": 48},
			{"key": "autotile", "label": "Набор переходов (автотайл 4x3)", "type": "string", "asset": true, "max_len": 260, "default": ""},
			{"key": "layer", "label": "Слой (верхний рисуется поверх нижнего)", "type": "int", "min": 1, "max": 9, "step": 1, "default": 1},
			{"key": "under", "label": "under", "type": "string", "hidden": true, "max_len": 8000, "default": ""},
			{"key": "soft", "label": "Мягкость границы (0 = острая)", "type": "float", "min": 0.0, "max": 1.0, "step": 0.25, "default": 1.0},
			{"key": "rot", "label": "Поворот (×90° по часовой)", "type": "int", "min": 0, "max": 3, "step": 1, "default": 0},
			{"key": "flip_x", "label": "Отразить по горизонтали", "type": "bool", "default": false},
			{"key": "flip_y", "label": "Отразить по вертикали", "type": "bool", "default": false},
			{"key": "tint", "label": "Оттенок (#rrggbb)", "type": "string", "max_len": 9, "default": "#ffffff"},
			{"key": "opacity", "label": "Непрозрачность", "type": "float", "min": 0.1, "max": 1.0, "step": 0.05, "default": 1.0},
			{"key": "tile_atlas", "label": "Атлас кисти тайлов", "type": "string", "asset": true, "max_len": 260, "default": ""},
			{"key": "tile", "label": "Тайл [col, row]", "type": "array", "default": []},
			{"key": "flip_h", "label": "Отразить тайл по горизонтали", "type": "bool", "default": false},
			{"key": "flip_v", "label": "Отразить тайл по вертикали", "type": "bool", "default": false},
			{"key": "rot", "label": "Поворот тайла (×90° по часовой)", "type": "int", "min": 0, "max": 3, "step": 1, "default": 0},
			{"key": "transpose", "label": "Транспонировать тайл (поменять оси)", "type": "bool", "default": false},
			{"key": "tile_solid", "label": "Физ. слой тайла: твёрдая клетка", "type": "bool", "default": false},
			{"key": "tile_nav", "label": "Навигация: клетка проходима", "type": "bool", "default": false},
			{"key": "tile_occluder", "label": "Окклюзия: закрывает обзор", "type": "bool", "default": false},
			{"key": "terrain", "label": "Автотайл (блок 4x4)", "type": "string", "max_len": 32, "default": ""},
			{"key": "terrain_corners", "label": "Автотайл: внутренние углы", "type": "bool", "default": false},
			{"key": "terrain_marked", "label": "Автотайл: разметка стрелками (как в Godot)", "type": "bool", "default": false},
			{"key": "terrain_match", "label": "Автотайл: режим разметки (0 — стороны и углы, 1 — стороны, 2 — углы)", "type": "int", "min": 0, "max": 2, "step": 1, "default": 0},
			{"key": "terrain_prio", "label": "Автотайл: приоритет территории", "type": "int", "min": 1, "max": 9, "step": 1, "default": 1},
		],
	},
]
