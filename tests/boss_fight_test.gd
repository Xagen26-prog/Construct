extends SceneTree
## Регрессия: босс не стан-локится, преследует игрока, атакует и проходит фазы.
## Запуск: godot --headless --path . --script tests/boss_fight_test.gd
var _checks: int = 0
var _failures: int = 0
func _check(c: bool, m: String) -> void:
	_checks += 1
	if not c:
		_failures += 1
		print("FAIL: %s" % m)
class Ctx extends Node:
	var _player: Player = null
	func start_boss_intro(b, d, n): pass
	func on_boss_killed(b): print("ctx boss killed")
	func on_enemy_killed(p): pass
	func fx_play(i, p): pass
	func fx_burst(p, c, n): pass
	func on_player_hit(a, s): pass
	func on_weapon_hit(p): pass
	func roll_enemy_loot(a, b, c, d): pass
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	App.register_input_actions()
	await process_frame
	var room: RoomData = RoomData.new(16, 10, "boss")
	room.floor_layer.set_base_floor_enabled(true)
	room.floor_layer.set_base_floor_y(8)
	room.set_entry("objects", Vector2i(8, 6), {"id": "creature", "props": {"creature_id": "boss"}})
	var runtime := RoomRuntime.new()
	get_root().add_child(runtime)
	var ctx := Ctx.new()
	get_root().add_child(ctx)
	var player := Player.new()
	player.position = GameConfig.cell_to_center(Vector2i(6, 6))
	get_root().add_child(player)
	ctx._player = player
	player.bind_context(ctx)
	runtime.build(room, ctx, false)
	var boss: Creature = null
	for c in runtime.get_children():
		if c is Creature: boss = c
	player.equip_weapon(WeaponDefs.make_weapon("sword"))
	player.max_hp = 9999
	player.hp = 9999
	var start_hp: int = player.hp
	var last_phase := ""
	var phases: Array = []
	var last_hp := boss._hp
	for i in range(1500):
		await physics_frame
		if not is_instance_valid(boss) or boss._hp <= 0:
			break
		var dx: float = boss.global_position.x - player.global_position.x
		player.facing = 1 if dx > 0 else -1
		player._attack_buffer_left = 0.2
		if false:
			print("t=%.2f boss hp %d -> %d (state=%d phase=%s inv=%s intro=%.2f trans=%.2f dist=%.0f)" % [i/60.0, last_hp, boss._hp, boss._state, boss._current_phase_id, str(boss._invulnerable), boss._intro_timer, boss._transition_timer, absf(dx)])
		if boss._current_phase_id != last_phase:
			phases.append(boss._current_phase_id)
			last_phase = boss._current_phase_id
		if not is_instance_valid(boss) or boss._hp <= 0:
			break
	_check(player.hp < start_hp, "boss damages the player")
	_check(phases.has("rage"), "boss enters phase rage")
	_check(phases.has("ash_storm"), "boss enters phase ash_storm")
	print("BOSS FIGHT CHECKS: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)