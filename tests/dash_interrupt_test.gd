extends SceneTree

var checks := 0
var failures := 0
var actor: CharacterBody2D
var enemy: EnemyBase
var inputs: Node


func _initialize() -> void:
	call_deferred(&"_run")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)


func start_dash(direction: Vector2, skip_dodge_iframes: bool = false) -> void:
	actor.get_node("BasicAttack").cancel_attack()
	actor.hurtbox.is_invincible = false
	actor.hurtbox.is_parrying = false
	actor._damage_protection_left = 0.0
	actor.is_dashing = false
	actor.dash_dir = direction
	actor.dash_time_left = actor.dash_capacity
	inputs.enqueue(actor, &"dash", 0.1, {"direction": direction})
	actor._try_start_dash()
	check(actor.is_dashing, "dash starts before testing a hit")
	if skip_dodge_iframes:
		actor.hurtbox.revoke_invincibility(Invincibility.SOURCE_DASH_DODGE)
	actor.velocity = direction * actor.dash_speed


func _run() -> void:
	change_scene_to_file("res://tests/practice_room.tscn")
	await scene_changed
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false
	actor = current_scene.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.position = Vector2(0, -1500)
	actor.life_count = 10
	actor.lives_left = 10
	actor.get_node("BasicAttack").set_physics_process(false)
	inputs = root.get_node("InputBuffer")
	enemy = load("res://enemies/enemy_melee.tscn").instantiate() as EnemyBase
	enemy.position = actor.position + Vector2(-40, 0)
	enemy.life_count = 2
	current_scene.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.weapon.set_physics_process(false)
	var weapon_half_extent: float = absf(enemy.weapon.position.x)
	enemy.weapon.position.x = weapon_half_extent
	enemy.weapon.attack_direction = Vector2.RIGHT
	await physics_frame
	await physics_frame

	# 使用敌人的真实攻击查询：冲刺开头 0.3s 内受击应被闪避无敌帧免疫，不掉血也不打断冲刺。
	start_dash(Vector2.RIGHT)
	Input.action_press(&"dash")
	await physics_frame
	await physics_frame
	var charge: float = actor.dash_time_left
	var lives: int = actor.lives_left
	check(actor.hurtbox.has_invincibility(Invincibility.SOURCE_DASH_DODGE),
		"dash opening grants dash_dodge invincibility source")
	enemy.weapon.activate()
	enemy.weapon._physics_process(0.0)
	enemy.weapon.deactivate()
	check(actor.lives_left == lives and actor.is_dashing,
		"enemy hit during opening 0.3s dodge window does not deal damage or interrupt dash")

	# 闪避无敌帧结束后，从身后打中仍在冲刺的玩家应扣命并立即打断冲刺。
	actor.hurtbox.tick_invincibility(actor.dash_dodge_invincibility_duration)
	check(not actor.hurtbox.has_invincibility(Invincibility.SOURCE_DASH_DODGE),
		"dash_dodge expires after 0.3s")
	enemy.weapon.activate()
	enemy.weapon._physics_process(0.0)
	enemy.weapon.deactivate()
	check(actor.lives_left == lives - 1 and not actor.is_dead, "enemy hit consumes a life without killing the test player")
	check(not actor.is_dashing and actor.velocity == Vector2.ZERO and actor.dash_timer == 0.0,
		"enemy hit immediately stops dash state, velocity and timer")
	check(actor.dash_time_left == charge, "interruption preserves unused dash resource")
	actor._tick_dash(0.1)
	check(actor.dash_time_left == charge and actor.velocity == Vector2.ZERO, "interrupted dash cannot keep moving or draining charge")
	actor._physics_process(1.0 / 60.0)
	check(not actor.is_dashing, "holding the original dash key cannot automatically restart an interrupted dash")
	Input.action_release(&"dash")
	await process_frame

	# 四向冲刺受击时都要清理预输入，避免在下一帧补出攻击。
	for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		enemy.position = actor.position + Vector2(300, 0)
		await physics_frame
		await physics_frame
		start_dash(direction, true)
		inputs.enqueue(actor, &"attack", 0.2, {"direction": direction})
		actor.dash_buffer_timer = 0.1
		actor.hurtbox.receive_hit(AttackData.new(), enemy, actor.hurtbox.global_position)
		check(not actor.is_dashing and actor.velocity == Vector2.ZERO, "damage stops dash direction %s" % direction)
		check(inputs.peek(actor).is_empty() and actor.dash_buffer_timer == 0.0,
			"interruption clears queued followup attacks and dashes")
		actor.get_node("BasicAttack").advance_combat(0.01)
		check(not actor.get_node("BasicAttack").is_attacking, "interrupted dash cannot produce a buffered followup slash")

	# 正面冲向敌人时仍会受到攻击，冲刺本身没有伤害。
	enemy.position = actor.position + Vector2(40, 0)
	enemy.weapon.position.x = -weapon_half_extent
	enemy.weapon.attack_direction = Vector2.LEFT
	await physics_frame
	await physics_frame
	start_dash(Vector2.RIGHT, true)
	lives = actor.lives_left
	var enemy_lives: int = enemy.lives_left
	enemy.weapon.activate()
	actor.get_node("BasicAttack").request_attack(Vector2.RIGHT)
	enemy.weapon._physics_process(0.0)
	check(actor.lives_left == lives - 1 and enemy.lives_left == enemy_lives and not actor.is_dashing,
		"an attack input during dash leaves the enemy unharmed and does not prevent interruption")
	enemy.weapon.deactivate()

	# 同样的敌人判定打中瞬步前摇时会扣命，但瞬步在存活时继续执行。
	actor.hurtbox.is_invincible = false
	actor._damage_protection_left = 0.0
	actor.get_node("Sprite").flip_h = true
	var origin := actor.global_position
	var arts: Node2D = actor.time_arts
	arts._start_step_cast()
	var step_left: float = arts.step_cast_left
	lives = actor.lives_left
	enemy.weapon.activate()
	enemy.weapon._physics_process(0.0)
	enemy.weapon.deactivate()
	check(actor.lives_left == lives - 1 and arts.step_cast_left == step_left and step_left > 0.0,
		"an enemy hit costs a life without canceling Time Step")
	arts._physics_process(step_left)
	check(actor.global_position.x > origin.x + 10.0 and arts.step_cast_left == 0.0,
		"Time Step still displaces the player after a nonfatal hit")

	start_dash(Vector2.RIGHT, true)
	actor._start_parry()
	lives = actor.lives_left
	actor.hurtbox.receive_hit(AttackData.new(), enemy, actor.hurtbox.global_position)
	check(actor.lives_left == lives and actor.is_dashing,
		"successful parry does not count as damage or interrupt dash")
	actor.hurtbox.is_parrying = false
	actor.hurtbox.is_invincible = true
	actor.hurtbox.receive_hit(AttackData.new(), enemy, actor.hurtbox.global_position)
	check(actor.lives_left == lives and actor.is_dashing,
		"an ignored hit during invulnerability does not interrupt dash")

	# 致命命中也要立即停止冲刺。
	actor.hurtbox.is_invincible = false
	actor.lives_left = 1
	actor.hurtbox.receive_hit(AttackData.new(), enemy, actor.hurtbox.global_position)
	check(actor.is_dead and not actor.is_dashing and actor.velocity == Vector2.ZERO,
		"fatal damage stops dash immediately")
	print("DASH INTERRUPT: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
