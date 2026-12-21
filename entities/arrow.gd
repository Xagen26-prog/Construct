class_name Arrow
extends Area2D
## Стрела лука: лёгкая гравитация, исчезает при попадании в стену или врага.
## Объекты стрел переиспользуются через ObjectPool (владелец — RunScreen).

const GRAVITY: float = 260.0
const LIFETIME: float = 3.5

var ctx: Node = null
var velocity: Vector2 = Vector2.ZERO
var damage: int = 1
var knockback: float = 120.0
var pierce: int = 1
var crit_chance: float = 0.0
var glow_color: Color = Color("#cbd5e1")
var active: bool = false
var _crit_rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _life: float = 0.0
var _hit_ids: Dictionary = {}
var _hit_count: int = 0


func _ready() -> void:
	_crit_rng.seed = 918273
	collision_layer = 0
	collision_mask = GameConfig.PhysicsLayer.ENEMY | GameConfig.PhysicsLayer.WORLD
	monitoring = false
	monitorable = false
	var shape_node: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(18.0, 4.0)
	shape_node.shape = rectangle
	add_child(shape_node)
	body_entered.connect(_on_body_entered)
	visible = false
	set_physics_process(false)


func launch(pos: Vector2, direction: Vector2, weapon: Dictionary, p_ctx: Node) -> void:
	ctx = p_ctx
	position = pos
	var speed: float = maxf(float(weapon.get("arrow_speed", 620.0)), 80.0)
	var dir: Vector2 = direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	velocity = dir * speed
	rotation = dir.angle()
	damage = maxi(1, int(weapon.get("damage", 1)))
	knockback = maxf(float(weapon.get("knockback", 120.0)), 0.0)
	pierce = maxi(1, int(weapon.get("pierce", 1)))
	crit_chance = clampf(float(weapon.get("crit_chance", 0.0)), 0.0, 1.0)
	glow_color = weapon.get("color", Color("#cbd5e1")) if weapon.get("color", null) is Color else Color("#cbd5e1")
	_life = 0.0
	_hit_ids.clear()
	_hit_count = 0
	active = true
	visible = true
	monitoring = true
	set_physics_process(true)
	queue_redraw()


func deactivate() -> void:
	active = false
	visible = false
	monitoring = false
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if not active:
		return
	_life += delta
	velocity.y += GRAVITY * delta
	var step: Vector2 = velocity * delta
	# Свип-луч ловит стену и врагов даже на большой скорости.
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space != null:
		var from: Vector2 = global_position
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, from + step, collision_mask)
		query.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var collider: Variant = hit.get("collider", null)
			if _is_enemy_target(collider):
				_hit_enemy(collider)
				if not active:
					return
			elif collider is StaticBody2D or collider is TileMapLayer:
				_finish()
				return
	position += step
	rotation = velocity.angle()
	if _life >= LIFETIME or position.y > 2400.0:
		_finish()


func _on_body_entered(body: Node) -> void:
	if not active or body == null:
		return
	if _is_enemy_target(body):
		_hit_enemy(body)
		return
	if body is StaticBody2D or body is TileMapLayer:
		_finish()


func _is_enemy_target(body: Variant) -> bool:
	if not (body is Node):
		return false
	if not body.has_method("take_damage"):
		return false
	if body.is_in_group("enemies"):
		return true
	if body is CollisionObject2D:
		return (body.collision_layer & GameConfig.PhysicsLayer.ENEMY) != 0
	return false

func _call_take_damage(target: Node, amount: int, from_pos: Vector2, kind: String) -> void:
	var method_info: Dictionary = {}
	for m in target.get_method_list():
		if str(m.get("name", "")) == "take_damage":
			method_info = m
			break
	var args: Array = method_info.get("args", [])
	var max_args: int = args.size()
	if max_args >= 3:
		target.take_damage(amount, from_pos, kind)
	elif max_args >= 2:
		target.take_damage(amount, from_pos)
	else:
		target.take_damage(amount)

func _hit_enemy(enemy: Node) -> void:
	if not active or enemy == null or not is_instance_valid(enemy):
		return
	var id: int = enemy.get_instance_id()
	if _hit_ids.has(id):
		return
	_hit_ids[id] = true
	_hit_count += 1
	var hit_damage: int = damage
	var is_crit: bool = _crit_rng.randf() < crit_chance
	if is_crit:
		hit_damage = maxi(hit_damage + 1, int(ceil(float(hit_damage) * 1.5)))
	_call_take_damage(enemy, hit_damage, position, "ranged")
	if is_crit and ctx != null and ctx.has_method("on_weapon_crit"):
		ctx.on_weapon_crit(enemy.position)
	if is_instance_valid(enemy) and enemy.has_method("apply_knockback"):
		enemy.apply_knockback(Vector2(signf(velocity.x) * knockback, -knockback * 0.2))
	if ctx != null and ctx.has_method("on_weapon_hit"):
		ctx.on_weapon_hit(enemy.position)
	if _hit_count >= pierce:
		_finish()


func _finish() -> void:
	if not active:
		return
	deactivate()
	if ctx != null and ctx.has_method("release_arrow"):
		ctx.release_arrow(self)


func _draw() -> void:
	# Стрела нарисована вдоль локальной оси +X.
	draw_line(Vector2(-15.0, 0.0), Vector2(10.0, 0.0), glow_color, 5.0)
	draw_line(Vector2(-15.0, 0.0), Vector2(10.0, 0.0), Color("#f8fafc"), 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(16.0, 0.0), Vector2(8.0, -4.0), Vector2(8.0, 4.0)]), Color("#e2e8f0"))
	draw_line(Vector2(-15.0, 0.0), Vector2(-10.0, -4.0), Color("#f59e0b"), 2.0)
	draw_line(Vector2(-15.0, 0.0), Vector2(-10.0, 4.0), Color("#f59e0b"), 2.0)
