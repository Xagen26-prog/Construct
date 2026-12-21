class_name CreatureVisual
extends Node2D
## Внешний вид существа: спрайт-лист, фолбэк, телеграф, полоска HP.

var owner_creature: Node = null
var body_sprite: AnimatedSprite2D = null
var _telegraph_color: Color = Color("#fbbf24")
var _telegraph_time: float = 0.0
var _flash: float = 0.0

func setup(creature: Node) -> void:
	owner_creature = creature
	if body_sprite == null:
		body_sprite = AnimatedSprite2D.new()
		body_sprite.name = "Body"
		add_child(body_sprite)
	_apply_from_def()
	queue_redraw()

func _apply_from_def() -> void:
	if owner_creature == null:
		return
	var visual: Variant = owner_creature.def.get("visual", {})
	var sheet: String = ""
	var frame_size: Vector2i = Vector2i(96, 96)
	var animations: Array = []
	var smoothing: String = "nearest"
	if visual is Dictionary:
		var vd: Dictionary = visual
		sheet = str(vd.get("sheet", ""))
		var fs: Variant = vd.get("frame", [96, 96])
		if fs is Array and fs.size() >= 2:
			frame_size = Vector2i(int(fs[0]), int(fs[1]))
		var anims: Variant = vd.get("animations", {})
		if anims is Dictionary:
			# Convert dict of name -> {first,count,fps,loop} to array.
			for k in (anims as Dictionary).keys():
				var entry: Variant = (anims as Dictionary)[k]
				if entry is Dictionary:
					var ed: Dictionary = (entry as Dictionary).duplicate()
					ed["name"] = str(k)
					animations.append(ed)
		elif anims is Array:
			animations = anims
		smoothing = str(vd.get("smoothing", "nearest"))
	var frames: SpriteFrames = SpriteSheetAnim.build_frames(sheet, frame_size, animations, "")
	# SpriteFrames always contains an empty "default" animation, so check frame counts.
	var has_sprite: bool = false
	if frames != null:
		for anim_name in frames.get_animation_names():
			if frames.get_frame_count(anim_name) > 0:
				has_sprite = true
				break
	if not has_sprite:
		if body_sprite != null:
			body_sprite.sprite_frames = null
			body_sprite.visible = false
	else:
		if body_sprite != null:
			body_sprite.sprite_frames = frames
			body_sprite.visible = true
			body_sprite.texture_filter = (CanvasItem.TEXTURE_FILTER_LINEAR if smoothing == "linear" else CanvasItem.TEXTURE_FILTER_NEAREST)
			if frames.has_animation("idle") and frames.get_frame_count("idle") > 0:
				body_sprite.play("idle")
	queue_redraw()

func play_animation(name: String) -> void:
	if body_sprite == null or body_sprite.sprite_frames == null:
		return
	var anim_name: String = name
	if not body_sprite.sprite_frames.has_animation(anim_name):
		if body_sprite.sprite_frames.has_animation("attack"):
			anim_name = "attack"
		elif body_sprite.sprite_frames.has_animation("idle"):
			anim_name = "idle"
	if body_sprite.sprite_frames.has_animation(anim_name):
		body_sprite.play(anim_name)

func set_telegraph(time: float, color: Color) -> void:
	_telegraph_time = time
	_telegraph_color = color

func _process(delta: float) -> void:
	if _telegraph_time > 0.0:
		_telegraph_time = maxf(0.0, _telegraph_time - delta)
	_flash = maxf(0.0, _flash - delta)
	queue_redraw()

func _draw() -> void:
	if owner_creature == null:
		return
	# Telegraph marker on floor.
	if _telegraph_time > 0.0:
		draw_circle(Vector2(0.0, 16.0), 24.0, Color(_telegraph_color.r, _telegraph_color.g, _telegraph_color.b, 0.35))
	# Fallback shape if no sprite: draw a creature by code.
	if body_sprite == null or not body_sprite.visible:
		var color: Color = Color("#fb7185")
		var visual: Variant = owner_creature.def.get("visual", {})
		if visual is Dictionary:
			var fb: Variant = (visual as Dictionary).get("fallback", {})
			if fb is Dictionary:
				color = Color(str((fb as Dictionary).get("color", "#fb7185")))
		var facing: float = -1.0
		if owner_creature != null and "_facing" in owner_creature:
			facing = float(owner_creature._facing)
		var dark: Color = color.darkened(0.45)
		draw_circle(Vector2.ZERO, 18.0, color)
		draw_arc(Vector2.ZERO, 18.0, 0.0, TAU, 32, dark, 2.0)
		# Eyes.
		var eye_shift: float = 3.0 * facing
		draw_circle(Vector2(-5.0 + eye_shift, -2.0), 4.0, Color("#fff1f2"))
		draw_circle(Vector2(6.0 + eye_shift, -2.0), 4.0, Color("#fff1f2"))
		draw_circle(Vector2(-4.0 + eye_shift * 1.5, -2.0), 1.8, Color("#1f2937"))
		draw_circle(Vector2(7.0 + eye_shift * 1.5, -2.0), 1.8, Color("#1f2937"))
		# Legs.
		draw_rect(Rect2(Vector2(-12.0, 13.0), Vector2(7.0, 6.0)), dark)
		draw_rect(Rect2(Vector2(5.0, 13.0), Vector2(7.0, 6.0)), dark)