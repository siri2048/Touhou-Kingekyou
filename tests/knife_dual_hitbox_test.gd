extends SceneTree
var checks := 0
var failures := 0

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false
	for node in world.find_children("*", "TileMapLayer", true, false):
		node.collision_enabled = false
	for shape in world.find_children("*", "CollisionShape2D", true, false):
		if shape.get_parent() is StaticBody2D:
			shape.disabled = true
	var actor := world.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.position = Vector2(0, -2000)
	var combat := actor.get_node("BasicAttack") as BasicAttack
	combat.set_physics_process(false)
	var wall := StaticBody2D.new()
	var wall_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(20, 200)
	wall_shape.shape = rectangle
	wall.add_child(wall_shape)
	world.add_child(wall)
	for scale_value in [0.35, 0.6, 2.0]:
		for facing in [-1.0, 1.0]:
			combat.knife_scale = scale_value
			actor.get_node("Sprite").flip_h = facing > 0
			# 墙面贴住玩家 16 像素宽物理碰撞体的后边缘。
			wall.position = actor.position + Vector2(-18 * facing, -28)
			await physics_frame
			await physics_frame
			combat._start_attack(3)
			var knife := combat.flying_knives
			knife.set_physics_process(false)
			check((knife.position.x - actor.position.x) * facing > knife.terrain_radius(),
				"spawn clears rear wall at scale %s facing %s" % [scale_value, facing])
			knife.advance_attack(1.0 / 120.0)
			check(knife.state == FlyingKnives.State.OUTBOUND, "rear wall cannot force immediate return")
			knife.begin_return()
			knife.advance_attack(1.0)
			check(knife.hitboxes.all(func(box: Hitbox): return not box.active), "catch disables both hitboxes")
			knife.queue_free()
	wall.queue_free()
	combat.knife_scale = 0.6
	actor.get_node("Sprite").flip_h = true
	combat._start_attack(3)
	var knife := combat.flying_knives
	knife.set_physics_process(false)
	# 第二把刀的内侧测试点仍须在玩家前方，背后目标由单向攻击测试覆盖。
	knife.global_position.x += 120.0
	knife.spin_angle = 0.0
	knife._update_hitbox(false)
	var dummy := world.get_node("DummyEnemy") as Node2D
	var hurtbox := dummy.get_node("Hurtbox") as Hurtbox
	var target := knife.global_position + FlyingKnives.project_vector(PI) * knife.knife_scale * 0.8
	dummy.global_position = target - hurtbox.position
	await physics_frame
	await physics_frame
	check(not knife.hitboxes[0]._combat_overlaps().has(hurtbox), "opposite target outside first blade")
	check(knife.hitboxes[1]._combat_overlaps().has(hurtbox), "second blade covers its own PI-phase target")
	var hits := [0]
	dummy.hit_received.connect(func(_data: AttackData, _actor: Node2D): hits[0] += 1)
	knife._update_hitbox()
	check(hits[0] == 1, "opposite blade actually deals damage")
	knife.hitboxes[0]._hit_targets.clear()
	check(knife.hitboxes[1]._hit_targets.is_empty(), "hit cooldown registry is shared")
	dummy.global_position = knife.global_position - hurtbox.position
	await physics_frame
	await physics_frame
	check(knife.hitboxes[0]._combat_overlaps().has(hurtbox)
		and knife.hitboxes[1]._combat_overlaps().has(hurtbox), "target overlaps both capsules for dedup test")
	var before: int = hits[0]
	knife._update_hitbox()
	knife._update_hitbox()
	check(hits[0] == before + 1, "overlapping blades and repeated queries cannot double-hit")
	# Both blades share a lifetime cap even across repeated cooldown windows.
	for i in range(6):
		knife._shared_hit_targets.clear()
		knife._update_hitbox()
	check(hits[0] == 3, "one throw damages each enemy at most three times")
	var another := preload("res://enemies/dummy_enemy.tscn").instantiate() as EnemyBase
	world.add_child(another)
	another.global_position = dummy.global_position
	another.set_physics_process(false)
	var other_hits := [0]
	another.hit_received.connect(func(_data: AttackData, _actor: Node2D): other_hits[0] += 1)
	await physics_frame
	await physics_frame
	another.hurtbox.is_invincible = true
	knife._shared_hit_targets.clear()
	knife._update_hitbox()
	check(other_hits[0] == 0, "invincible target consumes no successful hits")
	another.hurtbox.is_invincible = false
	for i in range(5):
		knife._shared_hit_targets.clear()
		knife._update_hitbox()
	check(hits[0] == 3 and other_hits[0] == 3, "different enemies have independent three-hit caps")
	check(knife.state == FlyingKnives.State.OUTBOUND, "second-blade hits do not trigger return")
	knife.begin_return()
	knife.advance_attack(1.0)
	combat._start_attack(3)
	var next_knife := combat.flying_knives
	next_knife.set_physics_process(false)
	next_knife.global_position = dummy.hurtbox.global_position
	next_knife.spin_angle = 0.0
	next_knife._update_hitbox()
	check(hits[0] == 4 and other_hits[0] == 4, "a new throw resets each enemy's hit budget")
	print("KNIFE DUAL HITBOX: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
