class_name CreatureProjectile
extends Area2D
## Снаряд существа. Движется по прямой, наносит урон игроку при касании.

const MAX_SPEED: float = 2000.0

var velocity: Vector2 = Vector2.ZERO
var damage: int = 1
var lifetime: float = 2.5
var gravity_accel: float = 0.0
var pierce: int = 0
var color: Color = Color("#fb923c")
var size: Vector2 = Vector2(12.0, 12.0)
var _life_left: float = 0.0
var _hit_count: int = 0
var ctx: Node = null

func _ready() -> void:
	collision_layer = 0
	collision_mask = GameConfig.PhysicsLayer.PLAYER
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)

func setup(p_velocity: Vector2, p_damage: int, p_lifetime: float, p_gravity: float, p_pierce: int, p_color: Color = Color("#fb923c")) -> void:
	velocity = p_velocity
	damage = p_damage
	lifetime = p_lifetime
	gravity_accel = p_gravity
	pierce = p_pierce
	color = p_color
	_life_left = lifetime
	_hit_count = 0
	visible = true

func _physics_process(delta: float) -> void:
	var from: Vector2 = global_position
	velocity.y += gravity_accel * delta
	var to: Vector2 = from + velocity * delta
	# Wall collision via raycast.
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, to)
	q.collision_mask = GameConfig.PhysicsLayer.WORLD
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		queue_free()
		return
	global_position = to
	_life_left -= delta
	if _life_left <= 0.0:
		queue_free()

func _on_body_entered(body: Node) -> void:
	if not (body is Player):
		return
	var player: Player = body
	player.take_damage(damage, global_position)
	_hit_count += 1
	if _hit_count > pierce:
		queue_free()

func _draw() -> void:
	draw_circle(Vector2.ZERO, size.x * 0.5 + 3.0, Color(color, 0.25))
	draw_circle(Vector2.ZERO, size.x * 0.5, color)
	draw_circle(Vector2.ZERO, size.x * 0.25, Color("#fef3c7"))