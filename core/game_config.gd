class_name GameConfig
extends RefCounted
## Центральные константы мира, слоёв и физики.
## Один источник чисел для редактора, генератора, игрока и проверки достижимости.

# --- Сетка и размеры ---
const CELL_SIZE: int = 48
const DEFAULT_ROOM_SIZE: Vector2i = Vector2i(16, 10)
const MIN_ROOM_SIZE: Vector2i = Vector2i(4, 4)
const MAX_ROOM_SIZE: Vector2i = Vector2i(128, 128)
const MAX_MAP_SIZE: int = 4096

# --- Слои комнаты (снизу вверх) ---
const LAYER_BACK: String = "back"
const LAYER_TERRAIN: String = "terrain"
const LAYER_OBJECTS: String = "objects"
const LAYERS: Array = ["back", "terrain", "objects"]
const LAYER_TITLES: Dictionary = {
	"back": "Фон",
	"terrain": "Платформы",
	"objects": "Объекты",
}

# --- Типы комнат ---
const ROOM_TYPES: Array = ["start", "combat", "trap", "treasure", "shop", "boss", "exit"]
const ROOM_TYPE_TITLES: Dictionary = {
	"start": "Старт",
	"combat": "Бой",
	"trap": "Ловушки",
	"treasure": "Сокровищница",
	"shop": "Магазин",
	"boss": "Босс",
	"exit": "Выход",
}

# --- Стороны коннекторов ---
const CONNECTOR_SIDES: Array = ["left", "right", "top", "bottom"]
const CONNECTOR_TITLES: Dictionary = {
	"left": "Влево",
	"right": "Вправо",
	"top": "Вверх",
	"bottom": "Вниз",
}

# --- Биты физических слоёв (collision_layer / collision_mask) ---
enum PhysicsLayer {
	WORLD = 1,
	PLAYER = 2,
	ENEMY = 4,
	HAZARD = 8,
	PICKUP = 16,
	INTERACT = 32,
	ROOM_AREA = 64,
}

# --- Игрок: размеры коллизии и спрайта ---
## Единственный источник размеров героя. Коллизия (физика) и спрайт (вид)
## независимы: PLAYER_SIZE задаёт тело, спрайт подгоняется отдельно.
const PLAYER_SIZE: Vector2 = Vector2(28.0, 60.0)
const PLAYER_SPRITE_FRAME_SIZE: Vector2i = Vector2i(96, 96)
const PLAYER_VISIBLE_HEIGHT_PX: float = 72.0

# --- Игрок: базовые параметры ---
## Эти числа использует и проверка достижимости, поэтому меняйте их только здесь.
const PLAYER_MAX_HP: int = 5
const MOVE_SPEED: float = 260.0
const ACCELERATION: float = 2400.0
const FRICTION: float = 2800.0
const JUMP_VELOCITY: float = 520.0
const GRAVITY: float = 1600.0
const MAX_FALL_SPEED: float = 900.0
const COYOTE_TIME: float = 0.10
const JUMP_BUFFER_TIME: float = 0.12
const JUMP_CUT_MULTIPLIER: float = 0.45
const DOUBLE_JUMP_FACTOR: float = 0.94

# --- Свойства материалов ---
## Вода: игрок тонет — гравитация и скорость падают, прыжок слабее.
const WATER_GRAVITY_SCALE: float = 0.35
const WATER_MAX_FALL_SPEED: float = 140.0
const WATER_SPEED_FACTOR: float = 0.65
const WATER_JUMP_FACTOR: float = 0.72
## Грязь: замедляет движение, пока игрок стоит на ней.
const MUD_SPEED_FACTOR: float = 0.45
const MUD_ACCEL_FACTOR: float = 0.6
## Лёд: слабое трение и разгон, игрок скользит.
const ICE_FRICTION: float = 90.0
const ICE_ACCELERATION: float = 320.0

# --- Визуальные эффекты ---
## Короткий hitstop и лёгкий толчок экрана при уроне/разрушении.
const FX_HITSTOP_SCALE: float = 0.05
const FX_HITSTOP_TIME: float = 0.05
const FX_SHAKE_WEAK: float = 4.0
const FX_SHAKE_STRONG: float = 7.0

# --- Рывок и урон ---
const DASH_SPEED: float = 620.0
const DASH_TIME: float = 0.14
const DASH_COOLDOWN: float = 0.55
const INVULNERABILITY_TIME: float = 1.0
const KNOCKBACK_X: float = 230.0
const KNOCKBACK_Y: float = 280.0
const STOMP_BOUNCE_VELOCITY: float = 380.0

# --- Расчётная дальность прыжка (для генератора и проверки достижимости) ---
const JUMP_HEIGHT_PX: float = JUMP_VELOCITY * JUMP_VELOCITY / (2.0 * GRAVITY)
const JUMP_AIR_TIME: float = 2.0 * JUMP_VELOCITY / GRAVITY
const JUMP_REACH_PX: float = MOVE_SPEED * JUMP_AIR_TIME
const JUMP_HEIGHT_CELLS: float = JUMP_HEIGHT_PX / float(CELL_SIZE)
const JUMP_DIST_CELLS: float = JUMP_REACH_PX / float(CELL_SIZE)


static func is_valid_room_type(room_type: String) -> bool:
	return ROOM_TYPES.has(room_type)


static func room_type_title(room_type: String) -> String:
	return str(ROOM_TYPE_TITLES.get(room_type, room_type))


static func is_valid_layer(layer: String) -> bool:
	return LAYERS.has(layer)


static func is_valid_connector_side(side: String) -> bool:
	return CONNECTOR_SIDES.has(side)


static func cell_to_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * float(CELL_SIZE)


static func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) * float(CELL_SIZE), Vector2(CELL_SIZE, CELL_SIZE))
