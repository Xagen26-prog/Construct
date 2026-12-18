class_name FxPool
extends Node2D
## Пул частиц для контекстных, боевых и акцентных эффектов FxRegistry.
## Все частицы переиспользуются через ObjectPool; при возврате состояние
## сбрасывается (FxSpark.deactivate). Бюджет ограничен для GL Compatibility
## и мобильных экранов: при исчерпании пул отдаёт пустой/упрощённый эффект.
## Координаты play()/burst() — локальные координаты комнаты (как у FxPool).

const MAX_LIVE: int = FxRegistry.DESKTOP_PARTICLES

var _pool: ObjectPool
var _live: Array = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _cooldowns: Dictionary = {}
var _max_live: int = FxRegistry.DESKTOP_PARTICLES
var _mobile: bool = false
var _last_budget_hit: bool = false


func _ready() -> void:
	_mobile = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	_max_live = FxRegistry.MOBILE_PARTICLES if _mobile else FxRegistry.DESKTOP_PARTICLES
	_pool = ObjectPool.new(_create_spark)
	_rng.seed = 987654321
	set_process(true)


func _create_spark() -> FxSpark:
	var spark: FxSpark = FxSpark.new()
	spark.deactivate()
	add_child(spark)
	return spark


func _process(delta: float) -> void:
	_prune_dead()
	if not _cooldowns.is_empty():
		for key in _cooldowns.keys():
			var left: float = float(_cooldowns[key]) - delta
			if left <= 0.0:
				_cooldowns.erase(key)
			else:
				_cooldowns[key] = left


func play(preset_id: String, local_pos: Vector2, count_scale: float = 1.0) -> int:
	## Запускает пресет из FxRegistry с учётом кулдауна и бюджета частиц.
	## Возвращает число созданных частиц; 0 — упрощённый/пустой откат.
	if _pool == null:
		return 0
	var preset: Dictionary = FxRegistry.get_preset(preset_id)
	if preset.is_empty():
		FxRegistry.warn_unknown(preset_id, "FxPool")
		return 0
	if float(_cooldowns.get(preset_id, 0.0)) > 0.0:
		return 0
	_cooldowns[preset_id] = maxf(float(preset.get("cooldown", 0.0)), 0.0)
	_prune_dead()
	var base_count: int = maxi(int(preset.get("count", 3)), 1)
	var scaled: float = float(base_count) * clampf(count_scale, 0.35, 1.6)
	if _mobile:
		scaled *= 0.65
	var count: int = clampi(int(round(scaled)), 1, mini(FxRegistry.MAX_PARTICLES_PER_PLAY, base_count + 2))
	var remaining: int = _max_live - _live.size()
	if remaining <= 0:
		_last_budget_hit = true
		return 0
	count = mini(count, remaining)
	var colors: Array = preset.get("colors", ["#ffffff"])
	var shape: int = _shape_from_name(str(preset.get("shape", "spark")))
	var speed: float = float(preset.get("speed", 140.0))
	var life_range: Array = preset.get("life", [0.3, 0.5])
	var size_range: Array = preset.get("size", [2.0, 3.6])
	var gravity: float = float(preset.get("gravity", 420.0))
	var cone: String = str(preset.get("cone", "radial"))
	var end_scale: float = 1.55 if shape == FxSpark.SHAPE_PUFF else 0.25
	var spawned: int = 0
	for _index in range(count):
		var spark: FxSpark = _acquire_spark()
		if spark == null:
			_last_budget_hit = true
			break
		_live.append(spark)
		var angle: float = _pick_angle(cone)
		var direction: Vector2 = Vector2(cos(angle), sin(angle))
		var speed_value: float = _rng.randf_range(0.45, 1.0) * speed
		var base_color: Color = Color(str(colors[_rng.randi_range(0, colors.size() - 1)]))
		var life: float = _rng.randf_range(float(life_range[0]), float(life_range[1]))
		var size: float = _rng.randf_range(float(size_range[0]), float(size_range[1]))
		var spin: float = _rng.randf_range(-5.0, 5.0) if shape == FxSpark.SHAPE_SHARD else 0.0
		spark.launch_ex(
			local_pos + direction * _rng.randf_range(0.0, 6.0),
			direction * speed_value,
			base_color.lightened(_rng.randf_range(0.0, 0.18)),
			life,
			size,
			shape,
			gravity,
			0.975,
			end_scale,
			spin
		)
		spawned += 1
	return spawned


func burst(local_pos: Vector2, color: Color = Color("#fbbf24"), count: int = 8, power: float = 150.0) -> int:
	## Совместимый простой выброс искр (старые вызовы). Тоже под бюджетом пула.
	if _pool == null:
		return 0
	_prune_dead()
	var remaining: int = _max_live - _live.size()
	var wanted: int = clampi(count, 0, mini(FxRegistry.MAX_PARTICLES_PER_PLAY, maxi(count, 0)))
	var spawn_count: int = mini(wanted, maxi(remaining, 0))
	if spawn_count <= 0:
		_last_budget_hit = true
		return 0
	if _mobile:
		spawn_count = maxi(1, int(round(float(spawn_count) * 0.65)))
	var spawned: int = 0
	for _index in range(spawn_count):
		var spark: FxSpark = _acquire_spark()
		if spark == null:
			_last_budget_hit = true
			break
		_live.append(spark)
		var angle: float = _rng.randf_range(0.0, TAU)
		var speed_value: float = _rng.randf_range(0.35, 1.0) * power
		var direction: Vector2 = Vector2(cos(angle), sin(angle) * 0.7 - 0.45)
		spark.launch(
			local_pos,
			direction * speed_value,
			color.lightened(_rng.randf_range(0.0, 0.25)),
			_rng.randf_range(0.28, 0.55),
			_rng.randf_range(2.0, 3.6)
		)
		spawned += 1
	return spawned


func clear() -> void:
	## Сброс при смене комнаты, смерти игрока и рестарте.
	_prune_dead()
	for index in range(_live.size() - 1, -1, -1):
		var spark: FxSpark = _live[index]
		if is_instance_valid(spark):
			spark.deactivate()
			_pool.release(spark)
	_live.clear()
	_cooldowns.clear()
	_last_budget_hit = false


func live_count() -> int:
	_prune_dead()
	return _live.size()


func free_count() -> int:
	return _pool.free_count() if _pool != null else 0


func created_count() -> int:
	return _pool.created_count() if _pool != null else 0


func max_live() -> int:
	return _max_live


func is_mobile_budget() -> bool:
	return _mobile


func budget_exhausted() -> bool:
	return _last_budget_hit


func _acquire_spark() -> FxSpark:
	if _pool == null:
		return null
	if _pool.free_count() == 0 and _pool.created_count() >= FxRegistry.MAX_POOL_NODES:
		return null
	return _pool.acquire() as FxSpark


func _prune_dead() -> void:
	if _pool == null:
		return
	for index in range(_live.size() - 1, -1, -1):
		var finished: FxSpark = _live[index]
		if not is_instance_valid(finished) or not finished.active:
			_live.remove_at(index)
			if is_instance_valid(finished):
				finished.deactivate()
				_pool.release(finished)


func _pick_angle(cone: String) -> float:
	match cone:
		"up":
			return _rng.randf_range(-PI * 0.95, -PI * 0.05)
		"soft_up":
			return _rng.randf_range(-PI * 0.75, -PI * 0.25)
		_:
			return _rng.randf_range(0.0, TAU)


func _shape_from_name(shape_name: String) -> int:
	match shape_name:
		"puff":
			return FxSpark.SHAPE_PUFF
		"shard":
			return FxSpark.SHAPE_SHARD
		_:
			return FxSpark.SHAPE_SPARK
