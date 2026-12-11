extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)


func point_target(layer: int, hits: Array, index: int) -> Node2D:
	var target := Node2D.new()
	var hurtbox := Hurtbox.new()
	hurtbox.name = "Hurtbox"
	hurtbox.position = Vector2(0, -28)
	hurtbox.collision_layer = layer
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	hurtbox.owner_actor = target
	var collider := CollisionShape2D.new()
	collider.name = "CollisionShape2D"
	var circle := CircleShape2D.new()
	circle.radius = 0.1
	collider.shape = circle
	hurtbox.add_child(collider)
	target.add_child(hurtbox)
	hurtbox.damaged.connect(func(_data: AttackData, _attacker: Node2D, _pos: Vector2): hits[index] += 1)
	current_scene.add_child(target)
	return target


func _run() -> void:
	change_scene_to_file("res://tests/practice_room.tscn")
	await scene_changed
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false
	var actor := current_scene.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.position = Vector2(0, -1500)
	var attack := actor.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	var hits := [0, 0, 0]
	# 极小受击点能准确测出判定是否真的连到身体，而不是靠目标宽度掩盖空隙。
	var front := point_target(64, hits, 0)
	var rear := point_target(64, hits, 1)
	var outside_rear := point_target(64, hits, 2)
	for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		for step in [1, 2]:
			attack.cancel_attack()
			attack._vertical_recovery_left = 0.0
			front.position = actor.position + direction * 0.5
			rear.position = actor.position - direction * 0.5
			outside_rear.position = actor.position - direction * (9.0 if direction.x != 0.0 else 29.0)
			await physics_frame
			await physics_frame
			hits.fill(0)
			attack._start_attack(step, direction)
			var covered_every_pose := true
			var active_poses := 0
			for _sample in range(23):
				var box := attack.hitboxes[attack.current_step - 1]
				if box.active:
					active_poses += 1
					covered_every_pose = covered_every_pose and box._combat_overlaps().has(front.get_node("Hurtbox"))
				attack.advance_combat(1.0 / 120.0)
			check(active_poses > 0 and covered_every_pose and hits[0] == 1,
				"every active slash pose reaches the body: %s step=%d" % [direction, step])
			check(hits[1] == 1 and hits[2] == 0, "rear coverage is limited to the physical body")
			attack.cancel_attack()
			attack.advance_combat(0.035)
			check(hits == [1, 1, 0], "the body stops attacking when the swing is cancelled")
	attack.cancel_attack()
	front.queue_free()
	rear.queue_free()
	outside_rear.queue_free()
	await process_frame

	var enemy := load("res://enemies/enemy_melee.tscn").instantiate() as EnemyBase
	enemy.position = Vector2(200, -1500)
	current_scene.add_child(enemy)
	enemy.set_physics_process(false)
	front = point_target(32, hits, 0)
	rear = point_target(32, hits, 1)
	outside_rear = point_target(32, hits, 2)
	for direction in [Vector2.RIGHT, Vector2.LEFT]:
		front.position = enemy.position + direction * 0.5
		rear.position = enemy.position - direction * 0.5
		outside_rear.position = enemy.position - direction * 9.0
		# 走真实的起手流程，检验运行时朝向与场景里的武器形状配套。
		enemy.target_player = actor
		actor.position = enemy.position + direction * 60.0
		actor.hurtbox.is_invincible = true
		enemy.phase = enemy.AttackPhase.CHASE
		enemy._update_attack(0.0)
		check(enemy.phase == enemy.AttackPhase.WINDUP and not enemy.weapon.active,
			"enemy winds up at 60 pixels before dealing damage")
		await physics_frame
		await physics_frame
		hits.fill(0)
		enemy._update_attack(0.29)
		check(not enemy.weapon.active, "attack stays inactive until the reduced windup finishes")
		enemy._update_attack(0.01)
		enemy.weapon._physics_process(0.0)
		check(hits == [1, 1, 0], "enemy swing covers both sides of its physical body: %s" % direction)
		front.position = enemy.position + direction * 82.0
		rear.position = enemy.position + direction * 94.0
		await physics_frame
		await physics_frame
		enemy.weapon.activate()
		hits[0] = 0
		hits[1] = 0
		enemy.weapon._physics_process(0.0)
		check(hits[0] == 1 and hits[1] == 0, "enemy hits at 82 pixels and misses beyond its new range")
		enemy.weapon.deactivate()
	front.queue_free()
	rear.queue_free()
	outside_rear.queue_free()
	await process_frame
	await _check_ruins_body_attacks()
	print("BODY ATTACK COVERAGE: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check_ruins_body_attacks() -> void:
	var hits := [0]
	var target := point_target(32, hits, 0)
	var fighter_scene := preload("res://enemies/ruin_fighter.tscn")
	for kind in [0, 1, 2]:
		var fighter := fighter_scene.instantiate() as EnemyBase
		fighter.kind = kind
		fighter.position = Vector2(-170, -1500)
		current_scene.add_child(fighter)
		fighter.set_physics_process(false)
		fighter._facing = 1.0
		fighter._begin_windup(fighter.Strike.RUSH)
		target.position = fighter.hurtbox.global_position + Vector2(-8.0, 28.0)
		await physics_frame
		await physics_frame
		hits[0] = 0
		fighter.weapon._physics_process(0.0)
		check(hits[0] == 0, "ruin fighter %d has no body damage during windup" % kind)
		fighter._begin_swing()
		fighter.weapon._physics_process(0.0)
		fighter.weapon._physics_process(0.0)
		check(hits[0] == 1, "ruin fighter %d lands one rear body hit during the swing" % kind)
		fighter.queue_free()
		await process_frame

	var sword := preload("res://enemies/ruin_sword.tscn").instantiate() as EnemyBase
	sword.position = Vector2(-150, -1500)
	current_scene.add_child(sword)
	sword.set_physics_process(false)
	target.position = sword.position + Vector2(0.0, 6.5)
	await physics_frame
	await physics_frame
	hits[0] = 0
	sword._begin_dash()
	sword._strike._physics_process(0.0)
	check(hits[0] == 1, "the ancient sword hits with its body outside the thrust rectangle")
