extends SceneTree

var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	event = InputEventKey.new()
	event.physical_keycode = code
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame


func _run() -> void:
	change_scene_to_file("res://tests/practice_room.tscn")
	await scene_changed
	root.get_node("Juice").hitstop_enabled = false
	var player := current_scene.get_node("Player") as CharacterBody2D
	player.set_physics_process(false)
	player.position = Vector2(-100, -1500)
	player.get_node("Sprite").flip_h = true
	var arts: Node2D = player.time_arts
	var dummy := current_scene.get_node("DummyEnemy") as EnemyBase
	dummy.position = player.position + Vector2(95, 0)
	var hits: Array[int] = [0]
	dummy.hit_received.connect(func(_data: AttackData, _actor: Node2D): hits[0] += 1)
	await physics_frame
	await key(KEY_E)
	check(arts.get_child_count() == 3 and hits[0] == 0 and arts.energy == 80.0,
		"E places three harmless knives and charges once")
	player.position.x += 140.0
	player.get_node("Sprite").flip_h = false
	await key(KEY_E)
	for i in range(14):
		await physics_frame
	check(hits[0] == 1 and arts.energy == 80.0, "released knives preserve placement and direction and share hit tracking")

	player.position = Vector2(-100, -1500)
	player.get_node("Sprite").flip_h = true
	var wall := StaticBody2D.new()
	wall.position = player.position + Vector2(64, -28)
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(8, 120)
	collision.shape = rectangle
	wall.add_child(collision)
	current_scene.add_child(wall)
	await physics_frame
	await physics_frame
	arts.knife_hold_time = 0.2
	await key(KEY_E)
	for i in range(40):
		await physics_frame
	check(arts.get_child_count() == 0 and hits[0] == 1 and arts.energy == 60.0,
		"knives release on timeout and stop at solid terrain")

	var charge: float = player.dash_time_left
	await key(KEY_Q)
	check(player.position.x > -60.0 and player.position.x <= -48.0 and not player.is_dashing,
		"Q moves the body up to the first wall")
	check(is_equal_approx(player.dash_time_left, charge - arts.step_dash_cost), "step spends the specified dash charge")
	await key(KEY_Q)
	check(is_equal_approx(player.dash_time_left, charge - arts.step_dash_cost), "blocked step leaves remaining charge intact")
	wall.queue_free()
	await physics_frame
	player.dash_time_left = 0.299
	var previous_position := player.global_position
	await key(KEY_Q)
	check(player.global_position == previous_position, "Q respects dash start threshold")

	var enemy := load("res://enemies/enemy_melee.tscn").instantiate() as EnemyBase
	enemy.position = player.position + Vector2(70, 0)
	current_scene.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.weapon.set_physics_process(false)
	await physics_frame
	await key(KEY_F)
	check(arts.energy == 0.0 and arts.field_left > 0.0, "F spends 60 energy on a timed local field")
	check(is_equal_approx(enemy._time_rate(), 0.35), "enemy in the field uses 35 percent speed")
	enemy.phase = enemy.AttackPhase.WINDUP
	enemy._phase_time = 0.4
	enemy.velocity = Vector2(100.0, 0.0)
	var enemy_x := enemy.position.x
	enemy._physics_process(0.2)
	check(is_equal_approx(enemy._phase_time, 0.33), "field slows enemy attack timing")
	check(absf(enemy.position.x - enemy_x - 35.0 / 60.0) < 0.05 and enemy.velocity.x == 100.0,
		"field scales displacement without permanently reducing the enemy's velocity")
	enemy.position.x += 220.0
	check(enemy._time_rate() == 1.0, "enemy outside the field acts at its regular speed")
	arts._physics_process(2.0)
	check(arts.field_left == 0.0 and arts.rate_at(player.position) == 1.0, "field expiry restores time rate")
	await key(KEY_F)
	check(arts.energy == 0.0 and arts.field_left == 0.0, "F cannot cast without sufficient energy")

	await key(KEY_I)
	enemy = load("res://enemies/enemy_melee.tscn").instantiate() as EnemyBase
	enemy.position = player.position + Vector2(40, 0)
	current_scene.add_child(enemy)
	enemy.set_physics_process(false)
	check(player.hurtbox.is_parrying, "I opens Perfect Maid's parry window")
	player.hurtbox.receive_hit(AttackData.new(), enemy, player.hurtbox.global_position)
	player.hurtbox.receive_hit(AttackData.new(), enemy, player.hurtbox.global_position)
	check(arts.energy == 15.0 and player.riposte_ready and player.parry_cooldown_left == 0.0,
		"Perfect Maid grants the existing riposte and rewards one active parry window once")
	print("TIME ARTS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
