extends SceneTree

const ENEMY := preload("res://enemies/enemy_melee.tscn")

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
	change_scene_to_file("res://tests/practice_room.tscn")
	await scene_changed
	var actor := current_scene.get_node("Player") as CharacterBody2D
	actor.position = Vector2(0, -1500)
	actor.set_physics_process(false)
	actor.get_node("BasicAttack").set_physics_process(false)
	var juice := root.get_node("Juice")
	juice.screen_shake_enabled = false
	var enemies: Array[EnemyBase] = []
	for x in [-40, 40, -50, 42, 100, -200, 14]:
		var enemy := ENEMY.instantiate() as EnemyBase
		enemy.position = actor.position + Vector2(x, 0)
		current_scene.add_child(enemy)
		enemy.set_physics_process(false)
		enemy.weapon.set_physics_process(false)
		enemy.weapon.position.x = -signf(x) * 36.0
		enemy.weapon.attack_direction = Vector2(-signf(x), 0)
		enemies.append(enemy)
	# 这只敌人背对玩家，刀刃碰不到玩家，只有身体会与玩家重叠。
	enemies[6].weapon.position.x = 44.0
	enemies[6].weapon.attack_direction = Vector2.RIGHT
	var wall := StaticBody2D.new()
	wall.position = actor.position + Vector2(70, -28)
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(8, 100)
	collision.shape = rectangle
	wall.add_child(collision)
	current_scene.add_child(wall)
	var blocked_shape := enemies[4].weapon.get_node("CollisionShape2D") as CollisionShape2D
	blocked_shape.shape = blocked_shape.shape.duplicate()
	(blocked_shape.shape as RectangleShape2D).size.x = 220.0
	await physics_frame
	await physics_frame
	var parries := [0]
	actor.hurtbox.parried.connect(func(_data: AttackData, _attacker: Node2D, _point: Vector2):
		parries[0] += 1)
	for index in [0, 1, 2, 4, 5, 6]:
		enemies[index].weapon.activate()
	actor._start_parry()
	var window: float = actor._parry_time
	# 只推进第一把武器，同一帧另外两把必须已经完成弹反，不能等待顿帧恢复。
	enemies[0].weapon._physics_process(0.0)
	check(paused, "first parry triggers real hitstop")
	check(parries[0] == 4, "one parry immediately resolves all four attacks, including a body-only hit")
	for index in [0, 1, 2, 6]:
		check(enemies[index].state == EnemyBase.State.STAGGERED and not enemies[index].weapon.active,
			"attacker %d is staggered and its attack is cancelled" % index)
		check(enemies[index].lives_left == 1, "parry consumes no enemy lives")
	check(actor.hurtbox.is_parrying and actor._parry_time == window,
		"batch success preserves the original remaining window")
	check(not actor.is_dead and actor.parry_cooldown_left == 0.0 and actor.get_node("BasicAttack")._parry_followup_left > 0.0,
		"multiple parries protect player, reset cooldown and grant parry followup")
	check(enemies[4].state != EnemyBase.State.STAGGERED and enemies[4].weapon.active,
		"batch parry cannot reach through terrain")
	check(enemies[5].state != EnemyBase.State.STAGGERED and enemies[5].weapon.active,
		"batch parry cannot reach distant attacks")
	juice.reset_feedback()
	actor._physics_process(0.02)
	enemies[3].weapon.activate()
	enemies[3].weapon._physics_process(0.0)
	check(parries[0] == 5 and enemies[3].state == EnemyBase.State.STAGGERED,
		"same window parries a later fourth attack without pressing again")
	juice.reset_feedback()
	check(is_equal_approx(actor.auto_parry_window, 0.2), "auto_parry_window defaults to 0.2s")
	actor._physics_process(0.18)
	check(actor._parry_time == 0.0 and actor._auto_parry_time > 0.0 and actor.hurtbox.is_parrying,
		"after manual parry window ends, silent auto-parry stays active within 0.2s")
	enemies[3].weapon.activate()
	enemies[3].weapon._physics_process(0.0)
	check(parries[0] == 6 and enemies[3].state == EnemyBase.State.STAGGERED
		and is_equal_approx(actor._auto_parry_time, actor.auto_parry_window),
		"auto-parry triggers on hit and resets the 0.2s timer")
	juice.reset_feedback()
	actor._physics_process(0.15)
	enemies[3].weapon.activate()
	enemies[3].weapon._physics_process(0.0)
	check(parries[0] == 7 and enemies[3].state == EnemyBase.State.STAGGERED
		and is_equal_approx(actor._auto_parry_time, actor.auto_parry_window),
		"chained hits keep resetting auto-parry continuously")
	juice.reset_feedback()
	actor._physics_process(actor.auto_parry_window)
	check(actor._auto_parry_time == 0.0 and not actor.hurtbox.is_parrying,
		"auto-parry expires after 0.2s without attacks")
	enemies[3].weapon.activate()
	enemies[3].weapon._physics_process(0.0)
	check(actor.is_dead, "attack after auto-parry expiry still deals lethal damage")
	print("MULTI PARRY: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
