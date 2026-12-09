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
	var hits := [0, 0]
	# 极小受击点能准确测出判定是否真的连到身体，而不是靠目标宽度掩盖空隙。
	var front := point_target(64, hits, 0)
	var rear := point_target(64, hits, 1)
	for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		for step in [1, 2]:
			for riposte in [false, true]:
				attack.cancel_attack()
				attack._vertical_recovery_left = 0.0
				front.position = actor.position + direction * 0.5
				rear.position = actor.position - direction * 0.5
				await physics_frame
				await physics_frame
				hits[0] = 0
				hits[1] = 0
				attack._start_attack(step, direction, riposte)
				var covered_every_pose := true
				var active_poses := 0
				for _sample in range(23):
					var box := attack.hitboxes[attack.current_step - 1]
					if box.active:
						active_poses += 1
						covered_every_pose = covered_every_pose and box._combat_overlaps().has(front.get_node("Hurtbox"))
					attack.advance_combat(1.0 / 120.0)
				check(active_poses > 0 and covered_every_pose and hits[0] == 1,
					"every active slash pose reaches the body: %s step=%d riposte=%s" % [direction, step, riposte])
				check(hits[1] == 0, "body coverage never hits behind the attack direction")
	attack.cancel_attack()
	var thrust := actor.get_node("DashThrust") as DashThrust
	thrust.set_physics_process(false)
	thrust.thrust_width = 8.0 # 最窄设置也应覆盖起手身体位置。
	for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		front.position = actor.position + direction * 0.5
		rear.position = actor.position - direction * 0.5
		await physics_frame
		await physics_frame
		hits[0] = 0
		hits[1] = 0
		actor.is_dashing = true
		actor.dash_dir = direction
		actor.dash_sequence += 1
		actor.dash_timer = actor.dash_duration
		actor.dash_started.emit(direction)
		thrust.request_attack()
		check(hits[0] == 1 and hits[1] == 0, "narrow thrust reaches the body in direction %s" % direction)
		thrust.finish()
		actor.is_dashing = false
	front.queue_free()
	rear.queue_free()
	await process_frame

	var enemy := load("res://enemies/enemy_melee.tscn").instantiate() as EnemyBase
	enemy.position = Vector2(200, -1500)
	current_scene.add_child(enemy)
	enemy.set_physics_process(false)
	front = point_target(32, hits, 0)
	rear = point_target(32, hits, 1)
	for direction in [Vector2.RIGHT, Vector2.LEFT]:
		front.position = enemy.position + direction * 0.5
		rear.position = enemy.position - direction * 0.5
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
		hits[0] = 0
		hits[1] = 0
		enemy._update_attack(0.29)
		check(not enemy.weapon.active, "attack stays inactive until the reduced windup finishes")
		enemy._update_attack(0.01)
		enemy.weapon._physics_process(0.0)
		check(hits[0] == 1 and hits[1] == 0, "enemy swing covers the body while remaining forward-only: %s" % direction)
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
	print("BODY ATTACK COVERAGE: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
