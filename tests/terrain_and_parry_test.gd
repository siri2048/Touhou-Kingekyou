extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error(label)


func frames(count: int) -> void:
	for _frame in range(count):
		await physics_frame


func parry() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_I
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _run() -> void:
	change_scene_to_file("res://tests/practice_room.tscn")
	await scene_changed
	var actor := current_scene.get_node("Player") as CharacterBody2D
	var attack := actor.get_node("BasicAttack") as BasicAttack
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	await frames(3)
	parry()
	check(actor.hurtbox.is_parrying and actor.parry_cooldown_left == actor.parry_cooldown,
		"real parry press starts both the window and cooldown")
	await frames(15)
	check(not actor.hurtbox.is_parrying and actor.parry_cooldown_left > 0.0, "window closes before cooldown")
	var before: float = actor.parry_cooldown_left
	parry()
	check(not actor.hurtbox.is_parrying and actor.parry_cooldown_left <= before,
		"spam during cooldown cannot reopen or refresh the window")
	await frames(30)
	parry()
	check(actor.hurtbox.is_parrying, "parry becomes available again")
	for repeat in range(3):
		actor.hurtbox.receive_hit(AttackData.new(), current_scene.get_node("DummyEnemy"),
			actor.hurtbox.global_position)
		check(not actor.is_dead and actor.parry_cooldown_left == 0.0,
			"successful parry %d clears cooldown immediately" % repeat)
		parry()
		check(actor.hurtbox.is_parrying and actor.parry_cooldown_left == actor.parry_cooldown,
			"success permits an immediate new parry %d" % repeat)
	actor.set_physics_process(false)
	attack.set_physics_process(false)
	actor.hurtbox.is_parrying = false
	actor.position = Vector2(0, -1500)
	var dummy := current_scene.get_node("DummyEnemy") as DummyEnemy
	var hits := [0]
	dummy.hit_received.connect(func(_data: AttackData, _owner: Node2D): hits[0] += 1)
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(8, 160)
	shape.shape = rectangle
	wall.add_child(shape)
	current_scene.add_child(wall)
	for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		dummy.position = actor.position + direction * 50.0
		wall.position = (actor.hurtbox.global_position + dummy.hurtbox.global_position) * 0.5
		rectangle.size = Vector2(8, 160) if direction.y == 0.0 else Vector2(160, 8)
		await frames(2)
		attack._vertical_recovery_left = 0.0
		attack._start_attack(1, direction)
		attack.advance_combat(0.18)
		check(hits[0] == 0, "terrain blocks damage in direction %s" % direction)
		attack.cancel_attack()
	wall.position = actor.position + Vector2(25, -28)
	rectangle.size = Vector2(8, 160)
	dummy.position = actor.position + Vector2(50, 0)
	actor.is_dashing = true
	actor.dash_sequence += 1
	actor.dash_dir = Vector2.RIGHT
	actor.dash_timer = actor.dash_duration
	actor.dash_started.emit(Vector2.RIGHT)
	await frames(2)
	var thrust := actor.get_node("DashThrust") as DashThrust
	thrust.request_attack()
	check(hits[0] == 0, "thrust cannot damage through terrain")
	thrust.finish()
	actor.is_dashing = false
	actor.get_node("Sprite").flip_h = true
	attack._start_attack(3, Vector2.RIGHT)
	var knives := attack.flying_knives
	knives.set_physics_process(false)
	knives.global_position = actor.position + Vector2(50, -28)
	knives._update_hitbox()
	check(hits[0] == 0, "a returning projectile beyond a wall cannot damage through it")
	knives.begin_return()
	knives.advance_attack(1.0)
	attack.cancel_attack()
	var enemy := load("res://enemies/enemy_melee.tscn").instantiate() as EnemyBase
	enemy.position = actor.position + Vector2(50, 0)
	current_scene.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.weapon.position.x = -36.0
	enemy.weapon.attack_direction = Vector2.LEFT
	actor.hurtbox.is_parrying = true
	await frames(2)
	enemy.weapon.activate()
	enemy.weapon._physics_process(0.0)
	check(not actor.is_dead and enemy.state != EnemyBase.State.DEAD,
		"terrain blocks both enemy damage and parries through the wall")
	enemy.weapon.deactivate()
	actor.hurtbox.is_parrying = false
	enemy.queue_free()
	wall.queue_free()
	dummy.position = actor.position + Vector2(50, 0)
	await frames(2)
	attack._start_attack(1, Vector2.RIGHT)
	attack.advance_combat(0.18)
	check(hits[0] == 1, "removing obstruction restores normal damage")
	print("TERRAIN AND PARRY: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
