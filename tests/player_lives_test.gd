extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _run() -> void:
	var world := load("res://tests/duel_room.tscn").instantiate() as Node2D
	world.player_lives = 3
	root.add_child(world)
	current_scene = world
	var player := world.get_node("Player") as CharacterBody2D
	var enemy := world.get_node("MeleeEnemy") as EnemyBase
	enemy.set_physics_process(false)
	var died_count := [0]
	player.died.connect(func(): died_count[0] += 1)
	await process_frame
	await process_frame
	check(player.life_count == 3 and player.lives_left == 3, "test setting initializes three player lives")
	var life := world.get_node("ScreenLayout/Columns/RightHUD/Stats/Life")
	var life_status := life.get_node("StatusSlot/LifeStatus") as Label
	check(life_status.text == "生命  3 / 3", "HUD shows configured lives")
	var hearts := life.get_node("Hearts")
	check(hearts.get_child_count() == 3 and hearts.get_child(2).visible, "HUD shows one heart per life")
	var data := AttackData.new()
	data.damage = 1000
	var juice := root.get_node("Juice")
	player.hurtbox.receive_hit(data, enemy, player.position)
	check(juice.is_hitstopping(), "taking damage activates hitstop")
	check(player.lives_left == 2 and not player.is_dead, "one lethal hit consumes exactly one test life")
	check(life_status.get_parent() == world.get_node("DuelHUD/LifeFlight"), "life text moves into the playfield immediately")
	check(hearts.get_parent() == life and not hearts.get_child(2).visible, "hearts stay in the sidebar and update immediately")
	player.hurtbox.receive_hit(data, enemy, player.position)
	check(player.lives_left == 2, "same contact during protection does not consume extra lives")
	check(died_count[0] == 0 and not world.get_node("DuelHUD/Result").visible,
		"remaining lives keep the game running")
	juice.reset_feedback()
	for _frame in range(34):
		await physics_frame
	check(hearts.get_child(1).visible and not hearts.get_child(2).visible, "one point of damage removes one heart")
	check(not player.hurtbox.is_invincible, "hit protection expires")
	player._start_parry()
	player.hurtbox.receive_hit(data, enemy, player.position)
	check(player.lives_left == 2, "successful parry preserves player lives")
	root.get_node("Juice").reset_feedback()
	player.hurtbox.is_parrying = false
	player._parry_time = 0.0
	player.hurtbox.receive_hit(data, enemy, player.position)
	check(player.lives_left == 1 and not player.is_dead, "second hit leaves one life")
	juice.reset_feedback()
	for _frame in range(34):
		await physics_frame
	player.hurtbox.receive_hit(data, enemy, player.position)
	check(life_status.get_parent() == life.get_node("StatusSlot") and life_status.text == "生命  0 / 3",
		"last hit immediately cancels the life animation and shows zero in the sidebar")
	await process_frame
	check(player.lives_left == 0 and player.is_dead and died_count[0] == 1,
		"last life triggers death once")
	check(world.get_node("DuelHUD/Result").visible, "final death shows restart prompt")
	player.hurtbox.receive_hit(data, enemy, player.position)
	check(player.lives_left == 0 and died_count[0] == 1, "dead player cannot lose further lives")
	world.get_node("DuelHUD")._restart()
	await scene_changed
	check(not current_scene.get_node("Player").is_dead and current_scene.get_node("Player").lives_left == 1,
		"restart resets player lives to the scene configuration")
	print("PLAYER LIVES: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
