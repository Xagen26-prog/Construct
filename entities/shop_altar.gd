class_name ShopAltar
extends Area2D
## Алтарь торговца: при касании пытается списать монеты через ctx.try_buy().
## Props: price (1..10), loot_type (heal|relic|gear), gear_pool.

var price: int = 3
var loot_type: String = "heal"
var gear_pool: Array = ["melee", "ranged", "helmet", "chest", "gloves", "boots", "ring", "artifact"]
var sold: bool = false
var ctx: Node = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = GameConfig.PhysicsLayer.PLAYER
	monitoring = true
	monitorable = false
	var touch_shape: CollisionShape2D = CollisionShape2D.new()
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(40.0, 44.0)
	touch_shape.shape = rectangle
	touch_shape.position = Vector2(0.0, 4.0)
	add_child(touch_shape)
	body_entered.connect(_on_body_entered)
	queue_redraw()


func apply_props(props: Dictionary) -> void:
	price = clampi(int(props.get("price", 3)), 1, 10)
	var raw_type: String = str(props.get("loot_type", "heal"))
	if raw_type == "weapon":
		raw_type = "gear"
	loot_type = raw_type if raw_type in ["heal", "relic", "gear"] else "heal"
	gear_pool = GearDefs.normalize_pool(props.get("gear_pool", GearDefs.default_pool()))
	queue_redraw()


func bind_context(p_ctx: Node) -> void:
	ctx = p_ctx


func _on_body_entered(body: Node) -> void:
	if sold or not (body is Player):
		return
	var run_ctx: Node = ctx if ctx != null else body.ctx
	if run_ctx == null or not run_ctx.has_method("try_buy"):
		return
	if bool(run_ctx.try_buy(price, loot_type, position, gear_pool)):
		sold = true
		queue_redraw()


func _draw() -> void:
	var stone: Color = Color("#64748b")
	var stone_light: Color = Color("#94a3b8")
	# Постамент
	draw_rect(Rect2(-20.0, 12.0, 40.0, 10.0), stone)
	draw_rect(Rect2(-20.0, 12.0, 40.0, 3.0), stone_light)
	draw_rect(Rect2(-14.0, 2.0, 28.0, 10.0), stone.darkened(0.12))
	draw_rect(Rect2(-20.0, 12.0, 40.0, 10.0), Color("#334155"), false, 2.0)
	var gem: Color = Color("#c084fc") if loot_type == "relic" else Color("#f87171")
	if loot_type == "gear":
		gem = Color("#60a5fa")
	if sold:
		draw_circle(Vector2(0.0, -8.0), 12.0, Color(0.2, 0.25, 0.34, 0.55))
		return
	draw_circle(Vector2(0.0, -9.0), 20.0, Color(gem.r, gem.g, gem.b, 0.16))
	if loot_type == "gear":
		draw_line(Vector2(-10.0, 0.0), Vector2(9.0, -18.0), Color("#78350f"), 4.0)
		draw_line(Vector2(-8.0, -2.0), Vector2(10.0, -19.0), Color("#f8fafc"), 3.0)
		draw_line(Vector2(-8.0, -2.0), Vector2(10.0, -19.0), gem, 1.4)
		draw_line(Vector2(-14.0, -5.0), Vector2(-5.0, 4.0), Color("#f59e0b"), 3.0)
	elif loot_type == "relic":
		draw_colored_polygon(PackedVector2Array([Vector2(0.0, -24.0), Vector2(12.0, -10.0), Vector2(0.0, 2.0), Vector2(-12.0, -10.0)]), gem)
		draw_line(Vector2(-12.0, -10.0), Vector2(12.0, -10.0), Color("#f3e8ff"), 2.0)
		draw_line(Vector2(0.0, -24.0), Vector2(0.0, 2.0), Color("#f3e8ff"), 1.5)
	else:
		# Сердце на алтаре
		draw_circle(Vector2(-5.0, -12.0), 7.0, gem)
		draw_circle(Vector2(5.0, -12.0), 7.0, gem)
		draw_colored_polygon(PackedVector2Array([Vector2(-11.5, -8.0), Vector2(11.5, -8.0), Vector2(0.0, 3.0)]), gem)
		draw_circle(Vector2(-5.0, -13.0), 2.2, Color("#fecaca"))
