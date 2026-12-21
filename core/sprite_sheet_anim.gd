class_name SpriteSheetAnim
extends RefCounted
## Общий построитель SpriteFrames из листа кадров и таблицы анимаций.

static func build_frames(sheet_path: String, frame_size: Vector2i, animations: Array, fallback_sheet_path: String = "") -> SpriteFrames:
	var frames: SpriteFrames = SpriteFrames.new()
	# Удаляем пустую анимацию "default", чтобы корректно определять отсутствие спрайта.
	if frames.has_animation("default"):
		frames.remove_animation("default")
	var primary_path: String = sheet_path
	var texture: Texture2D = SpriteLoader.load_texture(primary_path)
	# Если общий лист отсутствует, но анимации задают свои, продолжаем.
	var has_sheet_anim: bool = false
	for a in animations:
		if a is Dictionary and str((a as Dictionary).get("sheet", "")) != "":
			has_sheet_anim = true
			break
	if texture == null and not has_sheet_anim and fallback_sheet_path != "":
		texture = SpriteLoader.load_texture(fallback_sheet_path)
	if texture == null and not has_sheet_anim:
		return frames
	var anims: Array = animations
	if anims.is_empty():
		anims = [{"name": "idle", "first": 0, "count": 1, "fps": 8.0, "loop": true}]
	for anim in anims:
		if not (anim is Dictionary):
			continue
		var d: Dictionary = anim
		var name: String = str(d.get("name", "idle"))
		var anim_sheet_path: String = str(d.get("sheet", primary_path))
		if anim_sheet_path == "":
			anim_sheet_path = primary_path
		var anim_texture: Texture2D = SpriteLoader.load_texture(anim_sheet_path)
		if anim_texture == null:
			continue
		var anim_frame_size: Vector2i = frame_size
		if d.has("frame_size"):
			var afs: Variant = d.get("frame_size")
			if afs is Vector2i:
				anim_frame_size = afs
			elif afs is Array and afs.size() >= 2:
				anim_frame_size = Vector2i(int(afs[0]), int(afs[1]))
		var cols: int = maxi(1, int(anim_texture.get_width()) / maxi(1, anim_frame_size.x))
		var first: int = int(d.get("first", 0))
		var count: int = maxi(1, int(d.get("count", 1)))
		var fps: float = float(d.get("fps", 8.0))
		var loop: bool = bool(d.get("loop", true))
		if not frames.has_animation(name):
			frames.add_animation(name)
		frames.set_animation_speed(name, fps)
		frames.set_animation_loop(name, loop)
		for i in range(count):
			var index: int = first + i
			var x: int = (index % cols) * anim_frame_size.x
			var y: int = int(index / cols) * anim_frame_size.y
			var atlas: AtlasTexture = AtlasTexture.new()
			atlas.atlas = anim_texture
			atlas.region = Rect2(x, y, anim_frame_size.x, anim_frame_size.y)
			frames.add_frame(name, atlas)
	# Fallback animations.
	var names: PackedStringArray = frames.get_animation_names()
	if names.size() > 0:
		var fallback_name: String = "idle" if frames.has_animation("idle") else names[0]
		for required in ["idle", "move", "alert", "hurt", "death", "attack"]:
			if not frames.has_animation(required):
				frames.add_animation(required)
				frames.set_animation_speed(required, frames.get_animation_speed(fallback_name))
				frames.set_animation_loop(required, frames.get_animation_loop(fallback_name))
				for fi in range(frames.get_frame_count(fallback_name)):
					frames.add_frame(required, frames.get_frame_texture(fallback_name, fi))
	return frames