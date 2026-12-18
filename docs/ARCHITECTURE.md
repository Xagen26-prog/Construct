# Архитектура Rogue Platformer Kit

Документ описывает готовый проект (этапы 1 и 2): границы модулей, контракты
данных, формат JSON, UI и результаты проверки в Godot 4.4.1.

## 1. Принципы

- **Данные отдельно от логики, логика отдельно от отрисовки.**
  `RoomData` — чистые данные. `EditorController` меняет данные и ничего не знает
  о `Control`. `EditorCanvas` и `RunScreen` только рисуют и передают ввод.
- **Реестр — единственный источник деталей.** Категории, сцены, иконки и схемы
  props описаны в `ItemDefs.ITEMS`. Палитра, инспектор, загрузчик и runtime
  строятся по реестру.
- **Один путь изменения данных.** Редактор меняет комнату только через
  `EditorController`, который выполняет `EditorCommand`. Undo/Redo покрывает
  все инструменты, свойства и метаданные.
- **Генератор не работает с файлами и UI.** Он получает `options` и словарь
  шаблонов `{room_type: [RoomData]}` и возвращает план забега.
- **Файловый ввод-вывод — только в `SaveSystem`.** `RoomData.to_dict/from_dict`
  преобразуют словарь и JSON-данные, но не открывают файлы.
- **Мобильный ввод — первичный.** Цели нажатия не меньше 48 px, крупные
  отступы, высокий контраст; мышь и клавиатура поддерживаются как второй способ.

## 2. Карта модулей и зависимости

```
data/rooms/*.json ──► SaveSystem ──► RoomData
                             ▲
registry/* ──► EditorController ──► EditorCanvas / PalettePanel / InspectorPanel
     │                │
     │                └──► EditorCommand (Undo/Redo)
     ▼
RunGenerator ◄── Reachability
     │
     ▼
RunPlan { rooms, links, options } ──► RunScreen / RoomRuntime / TouchControls
                                               ▲
entities/*.gd (Player, враги, ловушки, лут) ───┘
```

| Модуль | Зависит от | Не зависит от |
|---|---|---|
| `registry/` | `GameConfig`, `GamePalette` | UI, сцены, файлы |
| `core/room_data.gd` | `GameConfig`, `Registry` | сцены, UI, файловый ввод-вывод |
| `core/save_system.gd` | `RoomData`, `GameConfig` | UI, сцены |
| `editor/` | `RoomData`, `Registry`, команды, `RoomRenderer`, `ItemVisuals` | `RunGenerator`, `RunScreen` |
| `rooms/` | `RoomData`, `Registry`, `GameConfig`, `GamePalette` | UI, файлы, `EditorController` |
| `entities/` | `GameConfig`, сигналы и ctx-протокол | редактор, генератор, UI-ноды |
| `ui/` | все модули через публичные API | прямые правки `RoomData` в обход контроллера |

## 3. Дерево проекта

```
.
├── project.godot            GL Compatibility, 1152x648, canvas_items/expand, main_scene=ui/main.tscn
├── README.md
├── .gitignore
├── docs/ARCHITECTURE.md
├── core/
│   ├── game_config.gd       сетка, слои, типы комнат, физические слои, параметры игрока
│   ├── game_palette.gd      цвета UI и биомы (forest, cave, foundry)
│   ├── room_data.gd         модель комнаты + to_dict/from_dict
│   ├── save_system.gd       JSON-файлы user:// и res://, список, автосейв
│   ├── room_renderer.gd     фон, сетка, платформы, автотайл по битовой маске
│   ├── item_visuals.gd      векторные изображения деталей для редактора
│   ├── room_runtime.gd      коллизии, сущности из реестра, двери, лут
│   ├── object_pool.gd       общий пул объектов
│   └── fx_pool.gd           пул частиц (не более 48 живых)
├── registry/
│   ├── item_defs.gd         24 детали, 8 категорий
│   ├── registry.gd          API реестра и нормализация props
│   └── icons/*.svg          24 иконки 48x48 (+ .import от Godot)
├── editor/
│   ├── editor_controller.gd инструменты, выделение, история
│   ├── editor_canvas.gd     отрисовка, ghost, pan/zoom, ввод
│   └── commands/{command,batch_command,meta_command}.gd
├── rooms/
│   ├── reachability.gd      BFS по стоячим клеткам с учётом прыжка
│   └── run_generator.gd     детерминированный забег
├── entities/
│   ├── player.gd/.tscn      контроллер игрока
│   ├── enemy_walker.*, spike.*, breakable_tile.*, moving_platform.*
│   ├── pickup.gd, coin.*, heart.*, relic.*, chest.*
│   ├── checkpoint.*, shop_altar.*, exit_portal.*
│   ├── connector_marker.*, spawn_marker.*
│   └── decor_prop.*, terrain_cell.*, fx_spark.*
├── data/rooms/              start/combat/trap/treasure/shop/boss/exit.json
└── ui/
    ├── main.tscn, app.gd    точка входа, тема, Input Map, SafeArea, Content
    ├── ui_kit.gd, ui_theme.gd, safe_area.gd
    ├── editor_screen.gd     верхняя панель, раскладка, диалоги, тест
    ├── palette_panel.gd, inspector_panel.gd
    ├── files_dialog.gd, generator_dialog.gd
    └── run_screen.gd, touch_controls.gd
```

Сцены сущностей минимальны: корневой узел и скрипт; коллизии, дочерние
`Area2D` и отрисовка создаются кодом в `_ready()`. Исключение — `player.tscn`,
`terrain_cell.tscn` и другие общие сцены из реестра.

## 4. Контракт реестра деталей

Запись `ItemDefs.ITEMS`:

```gdscript
{
    "id": "walker",
    "name": "Патрульный",
    "category": "enemies",
    "layer": "objects",
    "scene": "res://entities/enemy_walker.tscn",
    "icon": "res://registry/icons/walker.svg",
    "color": "#fb7185",
    "props": [
        {"key": "speed", "label": "Скорость", "type": "int",
         "min": 30, "max": 220, "step": 5, "default": 70},
        {"key": "direction", "label": "Направление", "type": "enum",
         "options": [{"value": "left", "label": "Влево"},
                     {"value": "right", "label": "Вправо"}],
         "default": "left"},
    ],
}
```

| Поле | Смысл |
|---|---|
| `id` | Уникальный ключ в JSON и клетках. |
| `category` | `platforms`, `one_way`, `traps`, `enemies`, `interactive`, `connectors`, `loot_spawners`, `decor`. |
| `layer` | `terrain` (платформы), `objects` (сущности, маркеры, лут), `back` (декор). |
| `scene` | Сцена для `RoomRuntime`. Для тайлов и декора — общая сцена. |
| `autotile` | Необязательно. Группа твёрдых плиток для битовой маски N/E/S/W. |
| `fillable` | Необязательно. Разрешена прямоугольная заливка. |
| `single` | Необязательно. Маркер, допустимый только в одном экземпляре. |
| `props` | Схемы параметров: `int`/`float` (`min`, `max`, `step`, `default`), `enum` (`options`, `default`), `bool`, `string` (`max_len`). |

`Registry.sanitize_props(id, raw)` возвращает `{props, warnings}`: дополняет
пропущенные параметры значениями по умолчанию, отбрасывает неизвестные ключи,
ограничивает диапазон, выравнивает по шагу и пишет предупреждения. Это
единственное место приведения props.

| Категория | Детали |
|---|---|
| `platforms` | `stone`, `dirt`, `metal` |
| `one_way` | `plank`, `grate` |
| `traps` | `spikes`, `breakable`, `moving_platform` |
| `enemies` | `walker` |
| `interactive` | `checkpoint`, `shop_altar`, `exit_portal` |
| `connectors` | `door_left`, `door_right`, `door_top`, `door_bottom` |
| `loot_spawners` | `player_spawn`, `coin`, `heart`, `relic`, `chest` |
| `decor` | `torch`, `banner`, `crystal` |

## 5. Модель комнаты и JSON

```gdscript
RoomData:
    id: String
    name: String
    room_type: String            # start | combat | trap | treasure | shop | boss | exit
    biome: String                # forest | cave | foundry
    width: int                   # клетки, 4..64
    height: int                  # клетки, 4..64
    layers: Dictionary           # "back"|"terrain"|"objects" -> {Vector2i: {id, props}}
```

- Одна клетка слоя хранит одну деталь: `{"id": String, "props": Dictionary}`.
- `get_top_entry(cell)` возвращает верхнюю видимую деталь в порядке
  `objects → terrain → back`. По нему работают ластик, пипетка и выделение.
- Маркеры (`door_*`, `player_spawn`) лежат в `objects`. Коннекторы и spawn
  выводятся из маркеров: `get_connectors()`, `get_connector_cell(side)`,
  `get_spawn_cell()`.
- `to_dict()` выдаёт детерминированный словарь: клетки отсортированы по
  `(y, x)`, ключи — `"x,y"`, `meta.connectors` и `meta.spawn` заполняются по
  маркерам. `from_dict(data, source)` возвращает
  `{ok, room, errors, warnings, source}`.

Формат `version: 1`:

```json
{
  "version": 1,
  "meta": {
    "id": "start", "name": "Вход в подземелье", "room_type": "start", "biome": "cave",
    "size": [16, 10],
    "connectors": [{"side": "right", "x": 15, "y": 8}],
    "spawn": {"x": 2, "y": 8}
  },
  "layers": {
    "back":    {"2,4": {"id": "torch", "props": {"lit": true}}},
    "terrain": {"0,9": {"id": "stone", "props": {}}},
    "objects": {"2,8": {"id": "player_spawn", "props": {}}}
  }
}
```

Проверки при загрузке:

- **Фатальные ошибки** (`ok=false`, `room=null`): корень не объект, версия не
  `1`, нет `meta` или `layers`, неверный `size` или размер вне `4..64`.
- **Ошибки клеток** (`ok=true`, но текст в `errors`): ключ не `x,y`, клетка вне
  комнаты, запись не объект, неизвестная деталь, деталь не для этого слоя,
  повторный маркер `single` (лишний удаляется). Такие клетки пропускаются.
- **Предупреждения**: неизвестный тип комнаты (берётся `combat`), неизвестный
  биом, отсутствующий слой, некорректные props, расхождение `meta.connectors`
  или `meta.spawn` с маркерами. Целые координаты из JSON (`8.0`)
  нормализуются перед сравнением, поэтому корректные файлы не дают ложных
  предупреждений.

`SaveSystem`:

- `resolve_save_path(raw)`: имя → `user://rooms/<имя>.json`; путь `user://…`
  или `res://…` используется как есть (добавляется `.json`, если нужно).
- `save_room(room, raw_path) -> {ok, errors, warnings, path}` — ошибки
  возвращаются, исключения не выбрасываются.
- `load_room(path) -> {ok, room, errors, warnings, source}`.
- `autosave(room)` — перед тестом: `user://backups/autosave_last.json` и
  копия с меткой времени; хранится не более 9 копий, старые удаляются.
- `list_rooms()` — `res://data/rooms`, `user://rooms`, `user://backups` с
  краткими метаданными для диалога загрузки.

## 6. Редактор, инструменты и Undo/Redo

`EditorController` — единственная точка изменения комнаты в редакторе.

| Инструмент | Поведение |
|---|---|
| `brush` | Кладёт `active_item_id` в слой детали. Маркеры `single` переносятся. Повторное попадание той же деталью команду не создаёт. |
| `eraser` | Удаляет верхнюю деталь клетки. |
| `rect` | Заливает прямоугольник от начальной до конечной клетки. Только для `fillable`-деталей (платформы, односторонние). |
| `picker` | Берёт верхнюю деталь, делает её активной и возвращает `brush`. |
| `select` | Выбирает верхнюю деталь; повторное нажатие перебирает слои клетки. `move_selected(to)` переносит выбранную деталь. |
| `hand` | Панорамирование canvas; повторное нажатие кнопки «Ладонь» возвращает кисть. |

Команды:

- `BatchCommand(room, changes, label)`: `changes[i] = {layer, cell, before, after}`;
  `execute()` применяет `after`, `undo()` возвращает `before` в обратном порядке.
- `MetaCommand(room, field, before, after)`: `room_type`, `biome`, `name`, `id`.
- Свойства: `change_prop(key, value)` создаёт одну команду; перетаскивание
  слайдера идёт через `begin_prop_preview(key)` → `preview_prop(key, value)`
  (без записи в историю) → `commit_prop_preview()` (одна команда) или
  `cancel_prop_preview()`.
- История ограничена 100 командами; после `replace_room(...)` очищается.
- Сигналы: `data_changed`, `selection_changed`, `history_changed`,
  `tool_changed(tool)`, `active_item_changed(id)`, `room_replaced`,
  `room_type_changed(type)`, `status_message(text)`.

`EditorCanvas` рисует через `RoomRenderer` и `ItemVisuals`: фон, сетку,
платформы, декор, объекты, подсветку выделения, «призрак» активной детали,
рамку заливки и цель переноса. Ввод: мышь (ЛКМ — инструмент, СКМ — панорама,
колесо — зум), касания (одиночные как мышь, два пальца — пинч), «Ладонь».
Каждый жест отпускания превращается в вызов контроллера; во время пинча
одиночный жест отменяется.

## 7. Генератор забега

```gdscript
RunGenerator.generate(options: Dictionary, templates_by_type: Dictionary) -> Dictionary
```

`options`: `seed` (строка/число), `biome`, `difficulty` (`easy|normal|hard`),
`length` (`5..12`), `double_jump`, `dash`. `templates_by_type` — словарь
`{room_type: [RoomData]}`; шаблоны загружает UI, генератор файлы не читает.
Результат: `{ok, errors, warnings, options, seed_value, sequence, rooms, links,
report}`; `rooms` — готовые к игре копии, `links` — логические стыки
`right → left`.

- **Seed**: FNV-1a (32 бита) → 31-битное положительное число; `RandomNumberGenerator`
  с этим seed. Одинаковые опции и шаблоны дают одинаковый забег.
- **Последовательность**: `start`, затем `length - 3` средних комнат, затем
  `boss`, `exit`. При `length >= 7` в середине гарантированно есть `combat`,
  `trap`, `treasure`, `shop`; при `length = 5..6` — `combat` и `trap`;
  остальные слоты по весам `combat:4, trap:3, treasure:2, shop:1` и
  перемешиваются. Старт всегда получает коннектор `right`, выход — `left`.
- **Зеркало**: только комнаты с обоими коннекторами `left`/`right`; меняются
  местами `door_left ↔ door_right`, направление патруля; зеркало принимается,
  если не нарушает правило входа.
- **Сшивка**: для каждой пары `i → i+1` проверяется наличие `right` у `i` и
  `left` у `i+1`; иначе `ok=false` с ошибкой. Комнаты играются как отдельные
  экраны; вход слева ставит игрока в `left_marker + (2, 0)`, вход справа — в
  `right_marker + (-2, 0)`. Коннекторы `top`/`bottom` хранятся в JSON, но
  цепочка генератора горизонтальная.
- **Доп. сущности** (не в `start`/`exit`) добавляются в слоты пола
  `y = height - 2`: количество `EXTRA_COUNTS[сложность][тип]` + случайное
  `0..1`, выбор по `WEIGHTS[сложность][тип]`.
- **Правило входа**: враг `walker` должен стоять так, чтобы
  `cell.x - range - left_door.x >= 4`; шипы — `cell.x - left_door.x >= 4`.
  Доп. слоты начинаются с `left_door.x + 6` и заканчиваются за 3 клетки до
  правой двери.
- **Свободный слот**: под клеткой твёрдая плитка; клетка и клетка над ней
  свободны от платформ и объектов. `NEEDS_CLEARANCE = ["walker", "shop_altar"]`:
  этим двум нужен свободный «пятачок» 3×3 от других не-маркеров. Шипы,
  хрупкие плитки, монеты и сердца могут стоять рядом.
- **Сложность**: существующим врагам `hp += diff_index`,
  `speed *= 1 + 0.1 * diff_index`; доп. враги получают `hp = 3 + diff_index`,
  `speed = 70 + 8 * diff_index`, `range = 2`; шипы на `hard` — урон 2;
  хрупкие плитки — `hp = 2 + diff_index`.
- **Достижимость**: `Reachability.validate_room(room)` для каждой комнаты;
  ошибка → `ok=false`. Строятся стоячие клетки (не твёрдая, под ней твёрдая
  или односторонняя опора), переходы: шаг, прыжок через разрыв (горизонталь
  не дальше `floor(JUMP_DIST_CELLS) = 3`, подъём не выше
  `floor(JUMP_HEIGHT_CELLS) = 1`; для подъёма на клетку вверх лимит по
  баллистике — 2), падение вниз до 6 клеток, прыжок вверх на одностороннюю
  платформу. Дуга должна быть свободна от твёрдых клеток на высоте вершины.
  Старт — `player_spawn` или ближайшая стоячая клетка; проверяется достижимость
  каждого коннектора и `exit_portal` (в окрестности 1 клетки). Двойной прыжок и
  рывок в проверке не учитываются.

## 8. Игрок и протокол `ctx`

`entities/player.gd` — `CharacterBody2D`, форма `26 x 42` создаётся в `_ready()`.
Слои столкновений: игрок сталкивается только с `WORLD`; урон наносят `Area2D`.

- Разгон/торможение: `ACCELERATION`, `FRICTION`, `MOVE_SPEED`.
- Прыжок: `JUMP_VELOCITY`, `GRAVITY`, `MAX_FALL_SPEED`; койот-тайм `0.10 с`,
  буфер `0.12 с`, переменная высота (`JUMP_CUT_MULTIPLIER`).
- Двойной прыжок (1 в воздухе, обновляется на полу и при отскоке) и рывок
  (`DASH_SPEED`, `DASH_TIME`, `DASH_COOLDOWN`) отключаются опциями
  `configure({double_jump, dash})`.
- `take_damage(amount, source_pos)` даёт отбрасывание и i-frames
  `INVULNERABILITY_TIME` с миганием; при `hp <= 0` — `died` и
  `ctx.on_player_died()`. `heal`, `bounce`, `reset_for_room`, `revive`,
  `grant_iframes`, `is_dashing`, `can_dash`, `get_dash_cooldown_ratio`.
- `RunScreen` вызывает `_player.bind_context(self)` при создании; без ctx
  падение и смерть не доходили бы до экрана.

Методы `ctx` (реализует `RunScreen`), все позиции — локальные пиксели комнаты:

| Метод | Когда вызывается |
|---|---|
| `is_below_room(local_y)` / `on_player_fell()` | Игрок ниже комнаты на 120 px: урон 1, возрождение в `_respawn_pos` с i-frames |
| `on_player_hit(amount, source_pos)` | Шипы и враг наносят урон |
| `on_player_died()` | HP достигло нуля → финал «Поражение» |
| `on_pickup(pickup, local_pos)` | Монета (+`value`), реликвия (+1), сердце (`heal`, но не выше максимума) |
| `try_transition(side)` | Вход в дверь `left`/`right` (не в одиночном тесте) |
| `on_checkpoint(local_pos)` | Костёр: точка возрождения, +1 HP |
| `try_buy(price, loot_type, local_pos)` | Алтарь: списывает монеты; `heal` (+2 HP, не при полном HP) или `relic` |
| `on_exit_reached()` | Портал выхода → «Комната пройдена!» / «Забег пройден!» |
| `on_enemy_killed`, `on_breakable_broken` | Счётчик убийств; событие разрушения |
| `fx_burst(local_pos, color, count)` | Вспышка частиц из `FxPool` |
| `notify(text)` | Короткое сообщение внизу HUD |

## 9. Runtime и сущности

- `RoomRuntime.build(room, ctx, enable_transitions)`:
  - статика: твёрдые плитки объединяются в горизонтальные сегменты (один
    `CollisionShape2D` на серию), односторонние — тонкие формы
    `one_way_collision = true`; всё в одном `StaticBody2D` слоя `WORLD`;
  - сущности: слои `back` и `objects` из реестра; маркеры пропускаются; для
    каждой сцены вызываются `set_item_id`, `apply_props`, `bind_context`;
  - двери: `Area2D` на маркерах `door_*` (высота 2 клетки для боковых),
    `body_entered` → `ctx.try_transition(side)`; в одиночном тесте вместо зон
    ставятся боковые стены;
  - `drop_loot(kind, amount, origin)` / `spawn_pickup_at(kind, pos, overrides)`
    для сундуков; позиции лута ограничены границами комнаты.
- `RoomRenderer` рисует фон биома, полосы, сетку (редактор), твёрдые плитки с
  автотайлом (4-битная маска N/E/S/W, узоры metal/dirt/stone, кромки) и
  односторонние платформы. Вызывается из `_draw()` редактора и `RunScreen`.
- `ItemVisuals` рисует детали в редакторе (иконки/векторные формы, для новых
  деталей — цветной ромб), `FxPool` — до 48 частиц через `ObjectPool`.
- `RunScreen`: `_draw()` рисует фон и платформы с масштабом под экран; узлы
  `Runtime`, `Actors` (игрок), `Fx` — соседние `Node2D` с тем же
  `position/scale`. Масштаб = `min(доступная ширина / ширина комнаты,
  доступная высота / высота комнаты)`, сверху резервируется HUD (58 px), при
  включённых экранных кнопках — ещё 116 px снизу.
- Переходы: `right → следующая комната (вход слева)`, `left → предыдущая
  (вход справа)`; блокировка 0.35 с; HP и статистика сохраняются. HP и
  способности настраиваются из `options`; рестарт тем же seed пересоздаёт
  комнаты из `_single_source` (одиночный тест) или из плана, сбрасывает
  статистику, HP и комнату; «Новый seed» загружает шаблоны через `SaveSystem`
  и вызывает `RunGenerator.generate`.
- `RunScreen` работает с `PROCESS_MODE_ALWAYS`; `Runtime`, `Actors`, `Fx`,
  `TouchControls` — `PAUSABLE`. Пауза и финал ставят `get_tree().paused = true`;
  оверлеи — `ALWAYS`. При рестарте, выходе и `_exit_tree` дерево обязательно
  возвращается в `paused = false`.
- HUD: HP, монеты, реликвии, номер комнаты (в `ScrollContainer`, чтобы
  помещаться на узком экране), кнопки «Пауза» (44 px) и «Заново» (44 px).
  Экранные кнопки — «влево», «вправо», «прыжок», «рывок» (34–46 px радиус,
  зоны не пересекаются, на узком экране рывок поднят над прыжком).

## 10. UI и адаптация

- **Точка входа:** `ui/main.tscn` (`App`). `App.register_input_actions()`
  создаёт действия `move_left`, `move_right`, `jump`, `dash`, `pause`,
  `restart`. Дерево: `Background` → `SafeArea` (`MarginContainer`, на mobile
  учитывает `DisplayServer.get_display_safe_area()`) → `Content` →
  `EditorScreen`. `RunScreen` добавляется в `Content` соседом и скрывает
  редактор на время теста.
- **Верхняя панель редактора:** две строки в `ScrollContainer` с
  горизонтальной прокруткой. Строка 1: `Тест`/`Тест забега`, `Сохранить`,
  `Загрузить`, `Отмена`, `Повтор`, `Сетка: вкл/выкл`, `Забег`. Строка 2:
  кнопки инструментов `Кисть`, `Ластик`, `Заливка`, `Пипетка`, `Выделение`,
  `Ладонь` (активная подсвечена), тип комнаты, `−`, масштаб, `+`,
  `Показать всё`. Кнопки — не ниже 44–48 px, `focus_mode = NONE`.
- **Раскладка:** при `width >= 900` и `height >= 540` — три колонки: палитра
  (мин. 236 px), canvas + строка состояния, инспектор (мин. 280 px). Иначе —
  узкий режим: canvas сверху, снизу панель с вкладками «Детали» / «Свойства»
  и одна из панелей внутри. Панели переносятся через `reparent`, после смены
  раскладки canvas получает `fit_view()`. Строка состояния показывает
  инструмент, активную деталь, тип/размер/биом комнаты, статус, клетку под
  курсором или ожидающий забег.
- **Палитра:** вкладки из `Registry.categories()` (2 колонки), плитки из
  `Registry.by_category()` (высота 56 px, иконка 38×38 + название + слой).
  Активная вкладка и деталь подсвечены. `setup()` строит узлы сам, если вызван
  до `_ready()`.
- **Инспектор:** заголовок «СВОЙСТВА»; без выделения — подсказка. Для
  выбранной детали: имя, слой и клетка, затем строки по `props`. Числа —
  `−` (44×44), `HSlider` (`min`/`max`/`step`), значение, `+` (44×44); при
  перетаскивании слайдера — живой предпросмотр, по отпусканию — одна команда.
  `enum` — `OptionButton` (48 px), `bool` — `CheckButton` (44 px). Инспектор
  перестраивается по `selection_changed` (отложенно) и не перестраивается во
  время перетаскивания.
- **Диалоги:** `FilesDialog` и `GeneratorDialog` — полноэкранный слой
  `EditorScreen.modal_layer` (`z_index = 100`, `mouse_filter = STOP`,
  затемнение `GamePalette.SCRIM`). Пока слой виден, `EditorCanvas` и горячие
  клавиши не получают ввод. `FilesDialog`: имя/путь + «Сохранить», список
  файлов с группировкой по источнику, отчёт об ошибках (до 8 строк),
  «Закрыть». `GeneratorDialog`: seed + «Новый seed», биом, сложность, длина
  `HSlider` 5..12 с `−`/`+` и подписью «N комнат», `CheckButton` для двойного
  прыжка и рывка, отчёт об ошибках. Пустой seed заменяется новым.
- **Тест из редактора:** `_on_test_pressed()` делает `SaveSystem.autosave`,
  затем запускает `RunScreen` с `{plan, room: null}` (если есть ожидающий
  план) или `{plan: null, room: controller.room.clone()}`. Ошибка автосейва не
  блокирует тест, а попадает в строку состояния. По `closed` экран забега
  освобождается, редактор снова виден; если использовался план, он очищается
  и кнопка возвращается к «Тест». Комната редактора при тесте не меняется.
- **Кадр одиночного теста:** `_single_mode = true`, `RunScreen` работает с
  одной комнатой, боковыми стенами вместо дверей; финал — «Комната
  пройдена!», кнопка «Новый seed» скрыта.
- **RunScreen:** HUD, `TouchControls` (`z_index = 30`), `_toast_label`
  (`z_index = 40`), оверлей паузы/финала (`z_index = 50`). Один оверлей
  переключается между режимами `paused` и `finish`; в паузе — «Продолжить»,
  «Заново», «Новый seed» (в забеге), «Экранные кнопки: вкл/выкл», «Стоп · в
  редактор»; в финале — статистика (монеты, реликвии, убийства, время, seed),
  без «Продолжить». Переключатель экранных кнопок сохраняется и при возврате
  в игру; на mobile кнопки включены по умолчанию
  (`OS.has_feature("mobile")` или `DisplayServer.is_touchscreen_available()`).
- **TouchControls:** `Control` поверх игры, обрабатывает `_input()` вручную:
  `InputEventScreenTouch` по кругам кнопок (мультитач по `index` пальца) и
  `InputEventMouseButton` для проверки мышью на ПК. Нажатие вызывает
  `Input.action_press(action)`, отпускание — `Input.action_release(action)`;
  при скрытии/паузе все удерживаемые действия отпускаются. Рисует круги и
  стрелки/молнию векторно, без шрифтов.
- **Горячие клавиши редактора:** `Ctrl+Z`, `Ctrl+Y`/`Ctrl+Shift+Z`, `Delete`/
  `Backspace`, `G`, `T`, `Esc`, `1..5`, `+`/`−`, `F`. Игнорируются при
  открытом модальном окне, во время теста и когда фокус в `LineEdit`/
  `TextEdit`.
- **Цвета:** фон `#0b1220`, панели `#141f33`, акцент `#f59e0b`, второй акцент
  `#2dd4bf`, опасность `#f87171`; биомы `forest`, `cave`, `foundry`
  (`core/game_palette.gd`).

## 11. Производительность

- Статическая геометрия рисуется в `_draw()` только по `queue_redraw()`:
  редактор — при изменении комнаты, выделения, наведения или вида; игра — при
  загрузке комнаты и изменении размера. Каждый кадр статика не пересчитывается.
- Коллизии твёрдых плиток объединены в горизонтальные сегменты; односторонние
  платформы — отдельные тонкие формы.
- При переходе комнаты дочерние узлы `RoomRuntime` снимаются с дерева и
  освобождаются; маркеры в runtime не создаются.
- Частицы — через `FxPool` (`ObjectPool`, не более 48 живых); после вспышки
  искры возвращаются в пул и переиспользуются.
- Игрок, враги и предметы перерисовывают себя только при смене состояния
  (`queue_redraw()`), а не каждый кадр. Круглые текстуры `UiKit.circle_texture`
  кэшируются.

## 12. Проверка и известные ограничения

Проверено в Godot 4.4.1 в режиме `--headless` (без окна и GPU):

- `--import` и запуск `ui/main.tscn` с `--quit-after` — без ошибок скриптов;
- 350 проверок ядра: реестр, round-trip всех 7 шаблонов JSON, сохранение,
  загрузка, автосейв, список файлов, отчёты об ошибках и предупреждения,
  12 сценариев генератора (3 сложности, длины 5–12, разные seed): сшивка,
  правило входа, достижимость, детерминизм; все команды `EditorController`;
- 161 проверка UI в дереве сцены: палитра, инспектор (слайдер, `±`, `enum`,
  `bool`), кнопки инструментов, Undo/Redo, диалоги, генератор, тест забега и
  одиночный тест, физика игрока (ходьба, прыжок, рывок), урон и i-frames,
  подбор, покупка, чекпоинт, падение и возрождение, переходы, финал, пауза,
  рестарт с тем же и новым seed, возврат в редактор, экранные кнопки через
  `InputEventScreenTouch`, узкая раскладка.

Исправлено по результатам запуска в Godot:

- `RoomData._check_meta_consistency`: целые координаты из JSON (`8.0`)
  сравниваются как `8` — шаблоны больше не дают ложных предупреждений;
- `PalettePanel` и `InspectorPanel`: `setup()` до `_ready()` теперь строит
  узлы (раньше палитра оставалась пустой при первом открытии);
- `RunScreen`: игроку вызывается `bind_context(self)` — иначе смерть и падение
  не доходили до экрана;
- `EditorScreen`: добавлены экранные кнопки всех шести инструментов (раньше
  ластик, заливка, пипетка и выделение были доступны только с клавиатуры);
- `EditorCanvas`: убрана несуществующая константа `GamePalette.BLUE`.

Не проверялось: визуальный вид окна и отрисовка (headless не выполняет
растеризацию), ручной ввод мышью и пальцем на реальном экране, Android-
устройство и вырезы экрана, реальное окно 1152×648 на GPU.
