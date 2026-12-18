class_name FxPool
extends Node2D
## Пул частиц для вспышек урона, подбора и разрушения.
## Живых частиц не больше MAX_LIVE; отработавшие возвращаются в ObjectPool
## и переиспользуются, поэтому новые узлы не создаются каждый кадр.
## Координаты burst() — локальные координаты комнаты (как у FxPool).

const MAX_LIVE: int = 48

var _pool: ObjectPool
var _live: Array = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_pool = ObjectPool.new(_create_spark)
	_rng.seed = 987654321


func _create_spark() -> FxSpark:
	var spark: FxSpark = FxSpark.new()
	spark.deactivate()
	add_child(spark)
	return spark


func burst(local_pos: Vector2, color: Color = Color("#fbbf24"), count: int = 8, power: float = 150.0) -> void:
	if _pool == null:
		return
	# Вернуть в пул уже погасшие частицы.
	for index in range(_live.size() - 1, -1, -1):
		var finished: FxSpark = _live[index]
		if not is_instance_valid(finished) or not finished.active:
			_live.remove_at(index)
			if is_instance_valid(finished):
				_pool.release(finished)
	for _index in range(maxi(count, 0)):
		if _live.size() >= MAX_LIVE:
			var oldest: FxSpark = _live.pop_front()
			if is_instance_valid(oldest):
				oldest.deactivate()
				_pool.release(oldest)
		var spark: FxSpark = _pool.acquire()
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


func clear() -> void:
	if _pool == null:
		return
	for index in range(_live.size() - 1, -1, -1):
		var spark: FxSpark = _live[index]
		if is_instance_valid(spark):
			spark.deactivate()
			_pool.release(spark)
	_live.clear()
