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

func _run() -> void:
	var world := load("res://tests/duel_room.tscn").instantiate() as Node2D
	world.enemy_count = 3
	world.enemy_lives = 2
	root.add_child(world)
	current_scene = world
	var player := world.get_node("Player") as CharacterBody2D
	player.set_physics_process(false)
	var attack := player.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	# 只测试本轮对手，排除底场景的训练木桩和预摆骷髅。
	var enemies: Array = world._opponents.duplicate()
	check(enemies.size() == 3 and world.enemies_remaining == 3, "configured enemy count is spawned")
	for enemy in enemies:
		enemy.set_physics_process(false)
		check(enemy.lives_left == 2 and enemy.life_count == 2, "each enemy has the configured life bars")
	var target := enemies[0] as EnemyBase
	target.on_parried(player)
	check(target.state == EnemyBase.State.STAGGERED and target.lives_left == 2,
		"parry does not consume a life")
	target._physics_process(1.21)
	check(target.state == EnemyBase.State.IDLE, "stagger expires and enemy becomes active again")
	target.take_damage(AttackData.new(), player)
	check(target.lives_left == 1 and target.state != EnemyBase.State.DEAD,
		"one attack consumes exactly one life regardless of damage")
	check(world.enemies_remaining == 3, "losing one life does not count as defeating the enemy")
	target._physics_process(0.36)
	target.take_damage(AttackData.new(), player)
	check(target.state == EnemyBase.State.DEAD and world.enemies_remaining == 2,
		"last life triggers death once")
	await process_frame
	check(not world.get_node("DuelHUD/Result").visible, "partial enemy defeat does not end the encounter")
	for index in [1, 2]:
		enemies[index].take_damage(AttackData.new(), player)
		enemies[index]._physics_process(0.36)
		enemies[index].take_damage(AttackData.new(), player)
	await process_frame
	check(world.enemies_remaining == 0 and world.get_node("DuelHUD/Result").visible,
		"encounter ends after every enemy loses their final life")
	world.get_node("DuelHUD/Result").hide()
	player.position = Vector2(0, -1500)
	attack.notify_parry_success()
	attack.request_attack(Vector2.RIGHT)
	check(is_zero_approx(attack._parry_followup_left) and is_instance_valid(attack.flying_knives) and not attack.is_attacking,
		"parry followup consumes window and launches FlyingKnives without locking attacks")
	if is_instance_valid(attack.flying_knives):
		attack.flying_knives.abort_attack()
		attack.flying_knives = null
	attack.request_attack(Vector2.RIGHT)
	check(attack._pending_attack > 0.0, "normal attack can still be requested immediately")
	print("ENEMY LIVES: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
