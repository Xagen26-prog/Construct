class_name CreatureProjectile
extends Area2D
## Снаряд существа. Движется по прямой, наносит урон игроку при касании.

var velocity: Vector2 = Vector2.ZERO
var damage: int = 1
var lifetime: float = 2.5
var gravity_accel: float = 0.0
var pierce: int = 0
var _life_left: float = 0.0
var _hit_count: int = 0
var ctx: Node = null

func _ready() -> void:
	collision_layer = 0
	collision_mask = GameConfig.PhysicsLayer.PLAYER
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)

func setup(p_velocity: Vector2, p_damage: int, p_lifetime: float, p_gravity: float, p_pierce: int) -> void:
	velocity = p_velocity
	damage = p_damage
	lifetime = p_lifetime
	gravity_accel = p_gravity
	pierce = p_pierce
	_life_left = lifetime
	_hit_count = 0

func _physics_process(delta: float) -> void:
	velocity.y += gravity_accel * delta
	position += velocity * delta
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