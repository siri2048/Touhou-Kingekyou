extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	root.get_node("Juice").hitstop_enabled = false
	var player: CharacterBody2D = load("res://player/player.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	var attack := player.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	var shield: Node2D = load("res://enemies/ruin_fighter.tscn").instantiate()
	shield.kind = 1
	world.add_child(shield)
	shield.set_physics_process(false)
	shield._facing = 1.0
	player.position = Vector2(200, -1000)
	shield.position = Vector2(150, -1000)
	assert(not InputMap.has_action("guard"), "取消玩家防御按键")
	attack._start_attack(1, Vector2.LEFT)
	shield.hurtbox.receive_hit(attack.attack_data, player, shield.hurtbox.global_position, Vector2.LEFT, attack.hitboxes[0])
	assert(not attack.is_attacking and not attack.hitboxes[0].active, "敌人防御立即打断普攻")
	assert(shield._guard_flash > 0 and not shield.hurtbox.is_parrying, "敌人保持防御而非改成弹反")
	attack._start_attack(3, Vector2.LEFT)
	var knives := attack.flying_knives
	knives.set_physics_process(false)
	shield.hurtbox.receive_hit(attack.attack_data, player, shield.hurtbox.global_position, Vector2.LEFT, knives.hitboxes[0])
	assert(not attack.knives_in_flight and knives.is_queued_for_deletion(), "敌人防御立即打断双飞刀")
	assert(knives.hitboxes.all(func(box: Hitbox): return not box.active), "双刀两份判定同时关闭")
	print("玩家取消防御与敌人防御中断：5 项通过")
	world.queue_free()
	await process_frame
	quit()
