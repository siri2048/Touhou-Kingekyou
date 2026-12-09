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


func _run() -> void:
	change_scene_to_file("res://tests/practice_room.tscn")
	await scene_changed
	var actor := current_scene.get_node(^"Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.position = Vector2(0, -1500)
	var attack := actor.get_node(^"BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false
	var front := current_scene.get_node(^"DummyEnemy") as DummyEnemy
	var behind := load("res://enemies/dummy_enemy.tscn").instantiate() as DummyEnemy
	current_scene.add_child(behind)
	var hits := [0, 0]
	front.hit_received.connect(func(_data: AttackData, _actor: Node2D): hits[0] += 1)
	behind.hit_received.connect(func(_data: AttackData, _actor: Node2D): hits[1] += 1)
	for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		for step in [1, 2]:
			attack.cancel_attack()
			attack._vertical_recovery_left = 0.0
			front.position = actor.position + direction * 50.0
			behind.position = actor.position - direction * 22.0
			await physics_frame
			await physics_frame
			hits[0] = 0
			hits[1] = 0
			attack._start_attack(step, direction)
			# 换朝向不会改变已经挥出的这一刀。
			actor.get_node("Sprite").flip_h = direction.x < 0.0
			for sample in range(23):
				attack.advance_combat(1.0 / 120.0)
			check(hits[0] == 1, "swing hits forward target %s step %s" % [direction, step])
			check(hits[1] == 0, "swing rejects rear target %s step %s" % [direction, step])
	attack.cancel_attack()
	for direction in [Vector2.RIGHT, Vector2.LEFT]:
		front.position = actor.position + direction * 40.0
		behind.position = actor.position - direction * 4.0
		await physics_frame
		await physics_frame
		hits[0] = 0
		hits[1] = 0
		actor.is_dashing = true
		actor.dash_dir = direction
		actor.dash_sequence += 1
		actor.dash_timer = actor.dash_duration
		actor.dash_started.emit(direction)
		var thrust := actor.get_node(^"DashThrust") as DashThrust
		thrust.request_attack()
		check(hits[0] == 1 and hits[1] == 0, "thrust rejects rear target %s" % direction)
		thrust.finish()
		actor.is_dashing = false
		front.position = actor.position + direction * 48.0
		behind.position = actor.position - direction * 4.0
		await physics_frame
		await physics_frame
		hits[0] = 0
		hits[1] = 0
		actor.get_node("Sprite").flip_h = direction.x > 0.0
		attack._start_attack(3, direction)
		var knives := attack.flying_knives
		knives.set_physics_process(false)
		knives._update_hitbox()
		check(hits[0] > 0 and hits[1] == 0, "flying knives reject rear target %s" % direction)
		knives.begin_return()
		knives.advance_attack(1.0)
		attack.cancel_attack()
		await process_frame
	print("FORWARD ATTACKS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
