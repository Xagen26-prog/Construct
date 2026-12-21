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
var kind: String = "bolt"
var _life_left: float = 0.0
var _hit_count: int = 0
var ctx: Node = null
var owner_creature: Node = null
var _released: bool = false

var _shape_node: CollisionShape2D = null

func _ready() -> void:
	collision_layer = 0
	collision_mask = GameConfig.PhysicsLayer.PLAYER
	monitoring = true
	monitorable = false
	_shape_node = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = size.x * 0.5
	_shape_node.shape = circle
	add_child(_shape_node)
	body_entered.connect(_on_body_entered)
	_update_shape()

func setup(p_velocity: Vector2, p_damage: int, p_lifetime: float, p_gravity: float, p_pierce: int, p_color: Color = Color("#fb923c")) -> void:
	velocity = p_velocity
	damage = p_damage
	lifetime = p_lifetime
	gravity_accel = p_gravity
	pierce = p_pierce
	color = p_color
	_life_left = lifetime
	_hit_count = 0
	_released = false
	visible = true
	_update_shape()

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
		_release()
		return
	global_position = to
	_life_left -= delta
	if _life_left <= 0.0:
		_release()

func _on_body_entered(body: Node) -> void:
	if not (body is Player):
		return
	var player: Player = body
	player.take_damage(damage, global_position)
	_hit_count += 1
	if _hit_count > pierce:
		_release()

func _release() -> void:
	if _released:
		return
	_released = true
	visible = false
	set_deferred("monitoring", false)
	if owner_creature != null and is_instance_valid(owner_creature) and owner_creature.has_method("_release_projectile"):
		owner_creature._release_projectile(self)
	else:
		queue_free()

func _update_shape() -> void:
	if _shape_node == null or _shape_node.shape == null:
		return
	if _shape_node.shape is CircleShape2D:
		(_shape_node.shape as CircleShape2D).radius = maxf(2.0, size.x * 0.5)

func _draw() -> void:
	if kind == "wave":
		draw_rect(Rect2(-size.x * 0.5, -size.y * 0.5, size.x, size.y), Color(color, 0.85))
		draw_rect(Rect2(-size.x * 0.25, -size.y * 0.5, size.x * 0.5, size.y * 0.6), Color("#fef3c7"))
		return
	draw_circle(Vector2.ZERO, size.x * 0.5 + 3.0, Color(color, 0.25))
	draw_circle(Vector2.ZERO, size.x * 0.5, color)
	draw_circle(Vector2.ZERO, size.x * 0.25, Color("#fef3c7"))