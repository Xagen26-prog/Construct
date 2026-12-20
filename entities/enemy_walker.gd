class_name EnemyWalker
extends CharacterBody2D
## Патрульный враг. Ходит по полу в пределах range клеток от стартовой точки,
## разворачивается у стен, края платформы и границы патруля.
## Урон: касание сверху (отскок игрока), рывок или контакт сбоку.
## Props: speed, hp, damage, direction, range.

var speed: int = 70
var hp: int = 3
var max_hp: int = 3
var damage: int = 1
var direction: String = "left"
var patrol_range: int = 2
var ctx: Node = null
## Визуал из пресета: путь к спрайту, масштаб и цветовая замена.
var sprite_path: String = ""
var scale_multiplier: float = 1.0
var palette_override: String = ""
## Лут врага: шанс 0..1, вид (coin|heart|gear|none) и пул экипировки.
var drop_chance: float = 0.0
var drop_kind: String = "none"
var gear_pool: Array = ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring", "artifact"]
var _sprite: Sprite2D = null

var _dir: int = -1
var _base_x: float = 0.0
var _ledge_ray: RayCast2D
var _hitbox: Area2D
var _flash_left: float = 0.0
var _knockback_velocity: Vector2 = Vector2.ZERO
var _knockback_left: float = 0.0


func _ready() -> void:
	collision_layer = GameConfig.PhysicsLayer.ENEMY
	collision_mask = GameConfig.PhysicsLayer.WORLD
	floor_snap_length = 4.0

	var body_shape: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(30.0, 34.0)
	body_shape.shape = rectangle
	add_child(body_shape)

	_hitbox = Area2D.new()
	_hitbox.name = "Hitbox"
	_hitbox.collision_layer = 0
	_hitbox.collision_mask = GameConfig.PhysicsLayer.PLAYER
	_hitbox.monitoring = true
	_hitbox.monitorable = false
	var hit_shape: CollisionShape2D = CollisionShape2D.new()
	var hit_rectangle: RectangleShape2D = RectangleShape2D.new()
	hit_rectangle.size = Vector2(34.0, 34.0)
	hit_shape.shape = hit_rectangle
	_hitbox.add_child(hit_shape)
	add_child(_hitbox)
	_hitbox.body_entered.connect(_on_hitbox_body_entered)

	_ledge_ray = RayCast2D.new()
	_ledge_ray.name = "LedgeRay"
	_ledge_ray.position = Vector2(18.0, 10.0)
	_ledge_ray.target_position = Vector2(0.0, 26.0)
	_ledge_ray.collision_mask = GameConfig.PhysicsLayer.WORLD
	_ledge_ray.enabled = true
	add_child(_ledge_ray)

	_dir = -1 if direction == "left" else 1
	_base_x = position.x
	_apply_visual()
	queue_redraw()


func apply_props(props: Dictionary) -> void:
	speed = clampi(int(props.get("speed", 70)), 30, 220)
	max_hp = clampi(int(props.get("hp", 3)), 1, 10)
	hp = max_hp
	damage = clampi(int(props.get("damage", 1)), 1, 4)
	direction = "right" if str(props.get("direction", "left")) == "right" else "left"
	patrol_range = clampi(int(props.get("range", 2)), 1, 8)
	sprite_path = str(props.get("sprite_path", ""))
	scale_multiplier = clampf(float(props.get("scale_multiplier", 1.0)), 0.25, 4.0)
	palette_override = str(props.get("palette_override", ""))
	drop_chance = clampf(float(props.get("drop_chance", 0.0)), 0.0, 1.0)
	drop_kind = str(props.get("drop_kind", "none"))
	if drop_kind == "weapon":
		drop_kind = "gear"
	if drop_kind != "coin" and drop_kind != "heart" and drop_kind != "gear" and drop_kind != "none":
		drop_kind = "none"
	gear_pool = GearDefs.normalize_pool(props.get("gear_pool", GearDefs.default_pool()))
	_apply_visual()


func apply_knockback(impulse: Vector2) -> void:
	if hp <= 0:
		return
	_knockback_velocity = impulse
	_knockback_left = 0.16


func _apply_visual() -> void:
	## Спрайт из пресета через общий загрузчик; при ошибке — векторный фолбэк.
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "Sprite"
		add_child(_sprite)
	var texture: Texture2D = SpriteLoader.load_texture(sprite_path)
	if texture == null:
		_sprite.texture = null
		_sprite.visible = false
		return
	_sprite.texture = texture
	_sprite.visible = true
	_sprite.scale = Vector2(scale_multiplier, scale_multiplier)


func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx


func _physics_process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			modulate = Color.WHITE

	velocity.y = 0.0 if is_on_floor() else minf(velocity.y + 1200.0 * delta, 800.0)
	var knock_x: float = 0.0
	if _knockback_left > 0.0:
		_knockback_left = maxf(0.0, _knockback_left - delta)
		knock_x = _knockback_velocity.x * (_knockback_left / 0.16)
	_ledge_ray.position = Vector2(18.0 * float(_dir), 10.0)
	var left_limit: float = _base_x - float(patrol_range * GameConfig.CELL_SIZE)
	var right_limit: float = _base_x + float(patrol_range * GameConfig.CELL_SIZE)
	if position.x <= left_limit:
		_dir = 1
	elif position.x >= right_limit:
		_dir = -1
	velocity.x = float(_dir) * float(speed) + knock_x
	move_and_slide()
	if is_on_wall():
		_dir = -_dir
	elif is_on_floor() and not _ledge_ray.is_colliding():
		_dir = -_dir
	if position.y > 2000.0:
		queue_free()


func _on_hitbox_body_entered(body: Node) -> void:
	if hp <= 0 or not (body is Player):
		return
	var player: Player = body
	# Рывок разрушает врага без урона игроку.
	if player.is_dashing():
		take_damage(1, player.position)
		return
	# Прыжок сверху: враг получает урон, игрок отскакивает.
	if player.velocity.y > 40.0 and player.position.y < position.y - 8.0:
		take_damage(1, player.position)
		player.bounce(-GameConfig.STOMP_BOUNCE_VELOCITY)
		return
	var run_ctx: Node = ctx if ctx != null else player.ctx
	if run_ctx != null and run_ctx.has_method("on_player_hit"):
		run_ctx.on_player_hit(damage, position)
	else:
		player.take_damage(damage, position)


func take_damage(amount: int, _from_pos: Vector2 = Vector2.ZERO) -> void:
	if hp <= 0 or amount <= 0:
		return
	hp -= amount
	_flash_left = 0.12
	modulate = Color(1.0, 0.65, 0.65)
	if hp > 0:
		if ctx != null and ctx.has_method("fx_play"):
			ctx.fx_play("enemy_hit", position)
		queue_redraw()
		return
	if ctx != null and ctx.has_method("fx_play"):
		ctx.fx_play("enemy_death", position)
	elif ctx != null and ctx.has_method("fx_burst"):
		ctx.fx_burst(position, Color("#fb7185"), 10)
	if ctx != null and ctx.has_method("on_enemy_killed"):
		ctx.on_enemy_killed(position)
	if drop_chance > 0.0 and drop_kind != "none" and ctx != null and ctx.has_method("roll_enemy_loot"):
		ctx.roll_enemy_loot(drop_chance, drop_kind, gear_pool, position)
	queue_free()


func _draw() -> void:
	if _sprite != null and _sprite.visible:
		return
	var body_color: Color = Color("#fb7185")
	if palette_override != "" and Color.html_is_valid(palette_override):
		body_color = Color.html(palette_override)
	var dark: Color = body_color.darkened(0.55)
	# лапы
	draw_rect(Rect2(-13.0, 13.0, 8.0, 6.0), dark)
	draw_rect(Rect2(5.0, 13.0, 8.0, 6.0), dark)
	# тело
	draw_circle(Vector2.ZERO, 18.0, body_color)
	draw_arc(Vector2.ZERO, 18.0, 0.0, TAU, 28, dark, 2.5)
	draw_circle(Vector2(-6.0, -6.0), 5.0, body_color.lightened(0.25))
	# глаза смотрят по направлению движения
	var eye_shift: float = 3.0 * float(_dir)
	draw_circle(Vector2(-6.0 + eye_shift, -2.0), 5.0, Color("#fff1f2"))
	draw_circle(Vector2(7.0 + eye_shift, -2.0), 5.0, Color("#fff1f2"))
	draw_circle(Vector2(-5.0 + eye_shift * 1.5, -2.0), 2.2, Color("#1f2937"))
	draw_circle(Vector2(8.0 + eye_shift * 1.5, -2.0), 2.2, Color("#1f2937"))
	# брови и рот
	draw_line(Vector2(-11.0 + eye_shift, -8.0), Vector2(-2.0 + eye_shift, -6.0), dark, 2.5)
	draw_line(Vector2(12.0 + eye_shift, -8.0), Vector2(3.0 + eye_shift, -6.0), dark, 2.5)
	draw_line(Vector2(-5.0 + eye_shift, 8.0), Vector2(5.0 + eye_shift, 8.0), dark, 2.5)
	# полоска HP, если враг ранен
	if hp < max_hp:
		var ratio: float = clampf(float(hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
		draw_rect(Rect2(-17.0, -30.0, 34.0, 5.0), Color(0.05, 0.08, 0.14, 0.85))
		draw_rect(Rect2(-16.0, -29.0, 32.0 * ratio, 3.0), Color("#f87171"))
