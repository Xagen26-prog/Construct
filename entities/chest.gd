class_name Chest
extends Area2D
## Сундук: открывается при касании игроком и выбрасывает лут через RoomRuntime.
## Props: loot_type (coin|heart|relic|gear|random), amount (1..10), gear_pool.

var loot_type: String = "coin"
var amount: int = 3
var gear_pool: Array = ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring", "artifact"]
var opened: bool = false
var ctx: Node = null


func _ready() -> void:
	collision_layer = GameConfig.PhysicsLayer.PICKUP
	collision_mask = GameConfig.PhysicsLayer.PLAYER
	monitoring = true
	monitorable = false
	var touch_shape: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(42.0, 40.0)
	touch_shape.shape = rectangle
	touch_shape.position = Vector2(0.0, 4.0)
	add_child(touch_shape)
	body_entered.connect(_on_body_entered)
	queue_redraw()


func apply_props(props: Dictionary) -> void:
	var raw_type: String = str(props.get("loot_type", "coin"))
	if raw_type == "heal":
		raw_type = "heart"
	if raw_type == "weapon":
		raw_type = "gear"
	loot_type = raw_type if raw_type in ["coin", "heart", "relic", "gear", "random"] else "coin"
	amount = clampi(int(props.get("amount", 3)), 1, 10)
	gear_pool = GearDefs.normalize_pool(props.get("gear_pool", GearDefs.default_pool()))
	queue_redraw()


func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx


func _on_body_entered(body: Node) -> void:
	if opened or not (body is Player):
		return
	opened = true
	queue_redraw()
	var drop_origin: Vector2 = position + Vector2(0.0, -8.0)
	var runtime: Node = get_parent()
	if runtime != null and runtime.has_method("drop_loot"):
		runtime.drop_loot(loot_type, amount, drop_origin, gear_pool)
	if ctx != null and ctx.has_method("fx_play"):
		ctx.fx_play("chest_open", drop_origin)
	elif ctx != null and ctx.has_method("fx_burst"):
		ctx.fx_burst(drop_origin, Color("#fbbf24"), 10)
	if ctx != null and ctx.has_method("notify"):
		ctx.notify("Сундук открыт")


func _draw() -> void:
	var wood: Color = Color("#b45309")
	var gold: Color = Color("#fbbf24")
	var outline: Color = Color("#78350f")
	if opened:
		# Открытая крышка и тёмное нутро.
		draw_rect(Rect2(-20.0, -6.0, 40.0, 24.0), wood.darkened(0.2))
		draw_rect(Rect2(-18.0, -4.0, 36.0, 8.0), Color("#1c1917"))
		draw_rect(Rect2(-20.0, -6.0, 40.0, 24.0), outline, false, 2.5)
		draw_rect(Rect2(-21.0, -20.0, 42.0, 9.0), wood.lightened(0.15))
		draw_rect(Rect2(-21.0, -20.0, 42.0, 9.0), outline, false, 2.5)
		draw_rect(Rect2(-3.0, -20.0, 6.0, 7.0), gold)
	else:
		# Закрытый сундук: крышка, корпус, замок.
		draw_rect(Rect2(-20.0, -14.0, 40.0, 13.0), wood.lightened(0.12))
		draw_rect(Rect2(-20.0, 0.0, 40.0, 18.0), wood)
		draw_rect(Rect2(-20.0, -14.0, 40.0, 32.0), outline, false, 2.5)
		draw_line(Vector2(-20.0, 0.0), Vector2(20.0, 0.0), outline, 2.5)
		draw_rect(Rect2(-20.0, 9.0, 40.0, 4.0), gold.darkened(0.15))
		draw_rect(Rect2(-5.0, -5.0, 10.0, 11.0), gold)
		draw_rect(Rect2(-5.0, -5.0, 10.0, 11.0), outline, false, 2.0)
		draw_circle(Vector2(0.0, 1.0), 2.0, outline)
