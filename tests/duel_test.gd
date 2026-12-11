extends SceneTree

const MAIN := "res://tests/duel_room.tscn"
const TITLE := "DuelHUD/Result/Center/Card/Copy/Title"
const MeleeEnemy := preload("res://enemies/enemy_melee.gd")

var checks := 0
var failures := 0
var actor: CharacterBody2D
var enemy: MeleeEnemy


func _initialize() -> void:
	call_deferred(&"_run")


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _bind_duel() -> void:
	actor = current_scene.get_node(^"Player")
	enemy = current_scene.get_node(^"MeleeEnemy")
	actor.get_node(^"Sprite").flip_h = enemy.position.x > actor.position.x


func _wait_for_windup(time_left: float) -> void:
	for _frame in range(180):
		if not is_instance_valid(enemy) or actor.is_dead:
			break
		if enemy.phase == MeleeEnemy.AttackPhase.WINDUP and enemy._phase_time <= time_left + 0.000001:
			return
		await physics_frame
	_check(false, "enemy should reach the requested windup")


func _wait_for_result(expected: String) -> void:
	var title := current_scene.get_node(TITLE) as Label
	for _frame in range(120):
		if title.is_visible_in_tree():
			break
		await physics_frame
	_check(title.is_visible_in_tree() and title.text == expected,
		"expected result %s, got %s" % [expected, title.text])


func _restart() -> void:
	if current_scene.get_node(^"DuelHUD/Result").visible:
		_key(KEY_R, true)
	else:
		change_scene_to_file(MAIN)
	await scene_changed
	_key(KEY_R, false)
	_bind_duel()
	_check(not actor.is_dead and not current_scene.get_node(^"DuelHUD/Result").visible,
		"R loads a fresh player, opponent and result display")


func _run() -> void:
	change_scene_to_file(MAIN)
	await scene_changed
	_bind_duel()
	var starting_x := enemy.position.x
	await _wait_for_windup(enemy.windup_time)
	_check(enemy.position.x > starting_x + 70.0, "enemy moves toward the player before striking")
	await _wait_for_result("你已倒下")
	_check(actor.is_dead and is_instance_valid(enemy), "one enemy hit defeats the player")
	await _restart()

	await _wait_for_windup(enemy.windup_time)
	_key(KEY_J, true)
	await physics_frame
	await physics_frame
	_key(KEY_J, false)
	await _wait_for_result("敌人已击败")
	_check(not actor.is_dead and (not is_instance_valid(enemy) or enemy.state == EnemyBase.State.DEAD),
		"one player hit defeats the enemy")
	await _restart()

	_key(KEY_I, true)
	_key(KEY_I, false)
	await _wait_for_windup(0.12)
	_check(is_instance_valid(enemy) and not actor.hurtbox.is_parrying,
		"an early parry expires without defeating the enemy")
	_check(get_nodes_in_group(&"parry_effects").is_empty(), "failed parry creates no success flash")
	_key(KEY_I, true)
	_key(KEY_I, false)
	for _frame in range(30):
		if enemy.state == EnemyBase.State.STAGGERED:
			break
		await physics_frame
	_check(not actor.is_dead and enemy.state == EnemyBase.State.STAGGERED and enemy.lives_left == 1,
		"timed parry staggers attacker without consuming a life")
	_check(not enemy.weapon.active and actor.get_node("BasicAttack")._parry_followup_left > 0.0, "parry interrupts attack and grants parry followup")
	_check(get_nodes_in_group(&"parry_effects").size() == 1, "successful parry creates its own flash")
	_check(actor.parry_cooldown_left == 0.0, "real enemy parry immediately clears cooldown")
	if DisplayServer.get_name() != "headless":
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/codex-parry-success.png")
	await create_timer(0.8).timeout
	_check(get_nodes_in_group(&"parry_effects").is_empty(), "parry flash cleans itself up")
	_key(KEY_J, true)
	await physics_frame
	await physics_frame
	_key(KEY_J, false)
	await _wait_for_result("敌人已击败")
	_check(not actor.is_dead and is_zero_approx(actor.get_node("BasicAttack")._parry_followup_left), "parry followup consumes window and defeats the enemy")
	await _restart()

	var basic_attack := actor.get_node(^"BasicAttack") as BasicAttack
	# 从敌人的出刀时刻倒推，给玩家留出输入缓冲、前摇和首拍触及对手的时间。
	var trade_lead := basic_attack.attack_buffer + basic_attack.attack_windup + basic_attack.frame_duration
	await _wait_for_windup(trade_lead)
	_key(KEY_J, true)
	await physics_frame
	await physics_frame
	_key(KEY_J, false)
	await _wait_for_result("同归于尽")
	_check(actor.is_dead and (not is_instance_valid(enemy) or enemy.state == EnemyBase.State.DEAD),
		"overlapping strikes resolve both deaths despite hitstop")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/codex-duel-result.png")
	await _restart()
	print("DUEL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
