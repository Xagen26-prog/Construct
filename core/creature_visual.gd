class_name CreatureVisual
extends Node2D
## Внешний вид существа: спрайт-лист, фолбэк, телеграф, полоска HP.

const TINT_DURATION: float = 0.4

var owner_creature: Node = null
var body_sprite: AnimatedSprite2D = null
var _telegraph_color: Color = Color("#fbbf24")
var _telegraph_time: float = 0.0
var _flash: float = 0.0
var _offset: Vector2 = Vector2.ZERO
var _scale: float = 1.0
var _size_mult: float = 1.0
var _frame_size: Vector2i = Vector2i(96, 96)
var _feet_row: int = 0
## Последняя запрошенная атака attack_<id> для отката charge_run, jump, land.
var _attack_anim: String = ""
var _tint_tween: Tween = null
## Процедурная анимация-обёртка (если есть).
var proc_anim: ProcAnim = null

func bind_proc_anim(proc: ProcAnim) -> void:
	proc_anim = proc
	if proc != null:
		proc.bind_sprite(body_sprite)

func setup(creature: Node) -> void:
	owner_creature = creature
	if body_sprite == null:
		body_sprite = AnimatedSprite2D.new()
		body_sprite.name = "Body"
		add_child(body_sprite)
	_apply_from_def()
	if owner_creature != null and "_phase_tint" in owner_creature:
		set_tint(Color(owner_creature._phase_tint), 0.0)
	queue_redraw()

func _apply_from_def() -> void:
	if owner_creature == null:
		return
	var visual: Variant = owner_creature.def.get("visual", {})
	var sheet: String = ""
	var frame_size: Vector2i = Vector2i(96, 96)
	var animations: Array = []
	var smoothing: String = "nearest"
	_offset = Vector2.ZERO
	_scale = 1.0
	if visual is Dictionary:
		var vd: Dictionary = visual
		sheet = str(vd.get("sheet", ""))
		var fs: Variant = vd.get("frame", [96, 96])
		if fs is Array and fs.size() >= 2:
			frame_size = Vector2i(int(fs[0]), int(fs[1]))
		_frame_size = frame_size
		var fr: Variant = vd.get("feet_row", 0)
		if fr is int or fr is float:
			_feet_row = int(fr)
		var off: Variant = vd.get("offset", [0, 0])
		if off is Array and off.size() >= 2:
			_offset = Vector2(float(off[0]), float(off[1]))
		var sc: Variant = vd.get("scale", 1.0)
		if sc is float or sc is int:
			_scale = float(sc)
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
	if owner_creature != null and owner_creature.has_method("get_size_mult"):
		_size_mult = float(owner_creature.get_size_mult())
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
	_sync_body_transform()
	queue_redraw()

func _sync_body_transform() -> void:
	if body_sprite == null:
		return
	if owner_creature != null and owner_creature.has_method("get_size_mult"):
		_size_mult = float(owner_creature.get_size_mult())
	var facing: float = -1.0
	if owner_creature != null and "_facing" in owner_creature:
		facing = float(owner_creature._facing)
	var facing_left: bool = facing < 0.0
	body_sprite.flip_h = facing_left
	var effective_scale: float = _scale * _size_mult
	var frame_h: float = float(_frame_size.y) if _frame_size.y > 0 else 96.0
	var feet_row: float = float(_feet_row) if _feet_row > 0 else frame_h
	var hitbox_h: float = 44.0
	if owner_creature != null and owner_creature.has_method("_get_size"):
		hitbox_h = float(owner_creature._get_size().y)
	var y_pos: float = hitbox_h / 2.0 - (feet_row - frame_h / 2.0) * effective_scale + _offset.y
	body_sprite.position = Vector2(-_offset.x if facing_left else _offset.x, y_pos)
	body_sprite.scale = Vector2(effective_scale, effective_scale)

func play_animation(name: String) -> void:
	if body_sprite == null or body_sprite.sprite_frames == null:
		return
	var frames: SpriteFrames = body_sprite.sprite_frames
	if name.begins_with("attack"):
		_attack_anim = name
	var candidates: Array = [name]
	if name in ["charge_run", "jump", "land"] and _attack_anim != "" and not candidates.has(_attack_anim):
		candidates.append(_attack_anim)
	if not candidates.has("attack"):
		candidates.append("attack")
	if not candidates.has("idle"):
		candidates.append("idle")
	for candidate in candidates:
		var anim_name: String = str(candidate)
		if frames.has_animation(anim_name):
			body_sprite.play(anim_name)
			return

func play_recovery() -> void:
	## В recovery: остановить нецикличную анимацию на последнем кадре, иначе включить idle.
	if body_sprite == null or body_sprite.sprite_frames == null:
		return
	var frames: SpriteFrames = body_sprite.sprite_frames
	var current: String = body_sprite.animation
	if current != "" and frames.has_animation(current) and frames.get_frame_count(current) > 0 and not frames.get_animation_loop(current):
		body_sprite.stop()
		body_sprite.animation = current
		body_sprite.frame = frames.get_frame_count(current) - 1
		return
	play_animation("idle")

func set_tint(color: Color, duration: float = TINT_DURATION) -> void:
	if body_sprite == null:
		return
	if _tint_tween != null and _tint_tween.is_valid():
		_tint_tween.kill()
		_tint_tween = null
	if duration <= 0.0 or not is_inside_tree():
		body_sprite.modulate = color
		return
	_tint_tween = create_tween()
	_tint_tween.tween_property(body_sprite, "modulate", color, duration)

func set_telegraph(time: float, color: Color) -> void:
	_telegraph_time = time
	_telegraph_color = color

func _process(delta: float) -> void:
	_sync_body_transform()
	var needs_redraw: bool = false
	if _telegraph_time > 0.0:
		_telegraph_time = maxf(0.0, _telegraph_time - delta)
		needs_redraw = true
	_flash = maxf(0.0, _flash - delta)
	if _flash > 0.0:
		needs_redraw = true
	if needs_redraw:
		queue_redraw()

func _draw() -> void:
	if owner_creature == null:
		return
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
		var hb: Vector2 = Vector2(30.0, 44.0)
		if owner_creature != null and owner_creature.has_method("_get_size"):
			hb = owner_creature._get_size()
		draw_rect(Rect2(-hb * 0.5, hb), color)
		draw_rect(Rect2(-hb * 0.5, hb), dark, false, 2.0)
