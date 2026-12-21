class_name AttackFx
extends Node2D
## Отрисовка телеграфа и активной фазы атаки существа. В простое ничего не рисует.

var creature: Node = null
var owner_creature: Node = null

var _was_active: bool = false

func _get_creature() -> Node:
	if creature != null and is_instance_valid(creature):
		return creature
	if owner_creature != null and is_instance_valid(owner_creature):
		return owner_creature
	return null

func _is_attack_active() -> bool:
	var c: Node = _get_creature()
	if c == null:
		return false
	var phase: String = str(c.get("_attack_phase"))
	return phase == "telegraph" or phase == "active"

func _process(_delta: float) -> void:
	var c: Node = _get_creature()
	if c == null:
		return
	var active: bool = _is_attack_active()
	if active:
		_was_active = true
		queue_redraw()
	elif _was_active:
		_was_active = false
		queue_redraw()

func _draw() -> void:
	var c: Node = _get_creature()
	if c == null:
		return
	var phase: String = str(c.get("_attack_phase"))
	if phase == "" or phase == "recovery":
		return
	var data: Variant = c.get("_attack_data")
	if not (data is Dictionary):
		return
	var ad: Dictionary = data
	if ad.is_empty():
		return
	var tel_var: Variant = ad.get("telegraph", {})
	var tel: Dictionary = tel_var if tel_var is Dictionary else {}
	var telegraph_color: Color = Color("#fbbf24")
	if tel.has("color"):
		telegraph_color = Color(str(tel.get("color", "#fbbf24")))
	var tel_time: float = float(tel.get("time", 0.45)) * float(c.get("_phase_telegraph_mult"))
	if tel_time < 0.25:
		tel_time = 0.25
	var active_time: float = float(ad.get("active_time", 0.15))
	var timer: float = float(c.get("_attack_timer"))
	var progress: float = 0.0
	if phase == "telegraph":
		progress = 1.0 - clampf(timer / maxf(tel_time, 0.01), 0.0, 1.0)
	else:
		progress = 1.0 - clampf(timer / maxf(active_time, 0.01), 0.0, 1.0)
	var atype: String = str(ad.get("type", "melee"))
	var facing: int = int(c.get("_facing"))
	if facing == 0:
		facing = 1
	var local: Callable = func(v: Vector2) -> Vector2:
		return (c as Node2D).to_local(v)
	if phase == "telegraph":
		var alpha: float = lerpf(0.10, 0.40, progress)
		var fill: Color = Color(telegraph_color.r, telegraph_color.g, telegraph_color.b, alpha)
		var outline: Color = Color(telegraph_color.r, telegraph_color.g, telegraph_color.b, 0.85)
		_draw_shape(c, ad, atype, facing, local, fill, outline, 2.0, progress, false)
	else:
		var alpha: float = 1.0 - progress
		var fill: Color = Color(telegraph_color.r, telegraph_color.g, telegraph_color.b, 0.5 * alpha)
		var outline: Color = Color(telegraph_color.r, telegraph_color.g, telegraph_color.b, alpha)
		_draw_shape(c, ad, atype, facing, local, fill, outline, 2.0, progress, true)

func _draw_shape(c: Node, ad: Dictionary, atype: String, facing: int, local: Callable, fill: Color, outline: Color, width: float, progress: float, active: bool) -> void:
	match atype:
		"melee":
			var shape: Variant = ad.get("shape", {})
			var offset: Vector2 = Vector2.ZERO
			var size: Vector2 = Vector2(32.0, 32.0)
			if shape is Dictionary:
				var sd: Dictionary = shape
				var off_arr: Variant = sd.get("offset", [0, 0])
				if off_arr is Array and off_arr.size() >= 2:
					offset = Vector2(float(off_arr[0]), float(off_arr[1]))
				var size_arr: Variant = sd.get("size", [32, 32])
				if size_arr is Array and size_arr.size() >= 2:
					size = Vector2(float(size_arr[0]), float(size_arr[1]))
			offset.x *= float(facing)
			var center: Vector2 = local.call(global_pos(c) + offset)
			var rect: Rect2 = Rect2(center - size * 0.5, size)
			draw_rect(rect, fill)
			draw_rect(rect, outline, false, width)
		"charge":
			var cfg: Dictionary = ad.get("charge", {}) if ad.get("charge", {}) is Dictionary else {}
			var max_dist: float = float(cfg.get("max_distance", ad.get("distance_max", 200.0)))
			var sz: Vector2 = c.call("_get_size") if c.has_method("_get_size") else Vector2(30.0, 44.0)
			var feet_y: float = sz.y * 0.5 - 4.0
			var tip_x: float = float(facing) * max_dist
			draw_line(Vector2(0.0, feet_y), Vector2(tip_x, feet_y), Color(fill, 0.6), 6.0)
			# arrow
			var tip: Vector2 = Vector2(tip_x, feet_y)
			draw_line(tip, tip + Vector2(-float(facing) * 18.0, -12.0), outline, 4.0)
			draw_line(tip, tip + Vector2(-float(facing) * 18.0, 12.0), outline, 4.0)
		"jump_slam":
			var shock: Variant = ad.get("shock", {})
			var radius: float = 64.0
			if shock is Dictionary:
				radius = float((shock as Dictionary).get("radius", 64.0))
			var landing: Vector2 = local.call(Vector2(float(c.get("_jump_target_x")), float(c.get("_jump_floor_y"))))
			draw_arc(landing, radius, 0.0, TAU, 32, outline, 3.0)
			draw_circle(landing, radius * (0.3 + 0.7 * progress), fill)
			# dashed trajectory
			var start: Vector2 = Vector2.ZERO
			var steps: int = 12
			for i in range(steps):
				var t0: float = float(i) / float(steps)
				var t1: float = float(i + 1) / float(steps)
				if i % 2 == 0:
					var p0: Vector2 = start.lerp(landing, t0) + Vector2(0.0, -sin(t0 * PI) * 60.0)
					var p1: Vector2 = start.lerp(landing, t1) + Vector2(0.0, -sin(t1 * PI) * 60.0)
					draw_line(p0, p1, outline, 2.0)
		"area":
			var center_mode: String = str(ad.get("center", "self"))
			var center: Vector2 = (c as Node2D).global_position
			if center_mode == "player_at_telegraph_start":
				center = Vector2(c.get("_area_center_fixed").x, c.get("_area_center_fixed").y)
			var shape: Variant = ad.get("shape", {})
			var stype: String = "circle"
			var radius: float = 48.0
			var size: Vector2 = Vector2(64.0, 64.0)
			var offset: Vector2 = Vector2.ZERO
			if shape is Dictionary:
				var sd: Dictionary = shape
				stype = str(sd.get("type", "circle"))
				if stype == "circle":
					radius = float(sd.get("radius", 48.0))
				else:
					var sarr: Variant = sd.get("size", [64, 64])
					if sarr is Array and sarr.size() >= 2:
						size = Vector2(float(sarr[0]), float(sarr[1]))
				var oarr: Variant = sd.get("offset", [0, 0])
				if oarr is Array and oarr.size() >= 2:
					offset = Vector2(float(oarr[0]), float(oarr[1]))
			offset.x *= float(facing)
			center += offset
			var lcenter: Vector2 = local.call(center)
			if stype == "circle":
				draw_arc(lcenter, radius, 0.0, TAU, 32, outline, 2.0)
				draw_circle(lcenter, radius, fill)
			else:
				var rect: Rect2 = Rect2(lcenter - size * 0.5, size)
				draw_rect(rect, fill)
				draw_rect(rect, outline, false, width)
		"projectile":
			var spawn_offset: Variant = ad.get("spawn_offset", [0, 0])
			var offset: Vector2 = Vector2.ZERO
			if spawn_offset is Array and spawn_offset.size() >= 2:
				offset = Vector2(float(spawn_offset[0]), float(spawn_offset[1]))
			offset.x *= float(facing)
			var count: int = int(ad.get("count", 1))
			var spread: float = float(ad.get("spread_deg", 0.0))
			var aim: String = str(ad.get("aim", "facing"))
			for i in range(count):
				var angle_deg: float = 0.0
				if aim == "at_player" and c.get("_player_ref") != null:
					var player: Node = c.get("_player_ref")
					if is_instance_valid(player):
						var to_player: Vector2 = player.global_position - ((c as Node2D).global_position + offset)
						angle_deg = rad_to_deg(to_player.angle())
				elif aim == "fixed_angle":
					angle_deg = float(ad.get("fixed_angle", 0.0))
				if count > 1:
					angle_deg += (float(i) - float(count - 1) * 0.5) * spread
				var vel: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(angle_deg))
				if aim == "facing":
					vel.x *= float(facing)
				var end: Vector2 = local.call((c as Node2D).global_position + offset + vel * 120.0)
				var start: Vector2 = local.call((c as Node2D).global_position + offset)
				draw_line(start, end, outline, 2.0)
		"summon":
			var offsets: Variant = ad.get("spawn_offsets", [])
			var t: float = float(Time.get_ticks_msec()) * 0.005
			var pulse: float = 0.5 + 0.5 * sin(t * 4.0)
			if offsets is Array:
				for off in offsets:
					if off is Array and off.size() >= 2:
						var p: Vector2 = Vector2(float(off[0]), float(off[1]))
						# absolute, not mirrored
						var lp: Vector2 = local.call((c as Node2D).global_position + p)
						draw_circle(lp, 8.0 + 4.0 * pulse, fill)
						draw_arc(lp, 12.0 + 2.0 * pulse, 0.0, TAU, 16, outline, 2.0)
		_:
			var center: Vector2 = local.call((c as Node2D).global_position)
			draw_arc(center, 24.0, 0.0, TAU, 24, outline, 2.0)

func global_pos(c: Node) -> Vector2:
	return (c as Node2D).global_position