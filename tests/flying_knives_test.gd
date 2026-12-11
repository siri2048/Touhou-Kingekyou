extends SceneTree
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
func run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false
	var actor := world.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.get_node("Sprite").flip_h = true
	var combat := actor.get_node("BasicAttack") as BasicAttack
	combat.set_physics_process(false)
	# 只固定当前测试所需时序，不依赖设计者对场景参数的调整。
	combat.attack_range_scale = 1.0
	combat.knife_distance_scale = 0.75
	combat.knife_scale = 0.55
	combat.knife_hold_duration = 0.1
	for node in world.find_children("*", "TileMapLayer", true, false):
		node.collision_enabled = false
	for shape in world.find_children("*", "CollisionShape2D", true, false):
		if shape.get_parent() is StaticBody2D:
			shape.disabled = true
	var wall := StaticBody2D.new()
	wall.position = Vector2(140,-28)
	var wall_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(20,200)
	wall_shape.shape = rectangle
	wall_shape.disabled = true
	wall.add_child(wall_shape)
	world.add_child(wall)
	await physics_frame
	await physics_frame
	combat._start_attack(3)
	var knife := combat.flying_knives
	knife.set_physics_process(false)
	check(not combat.knives_in_flight and not combat.is_attacking, "flying knives do not lock player attacks")
	check(knife.get_children().filter(func(n: Node): return n is Hitbox).size() == 2, "two blade hitboxes share one attack entity")
	check(knife._trails.size() == 2 and knife._blades.size() == 2, "two phase-offset blade visuals")
	check(knife._distortions.size() == 2, "both knife sweeps have refraction meshes")
	check(is_equal_approx(knife.hold_duration, 0.1), "default hold time is 0.1 seconds")
	check(is_equal_approx(knife.travel_distance, 240), "outbound target is 75 percent of half the playfield width")
	check(is_equal_approx(knife.knife_scale, 0.55), "the spawned knives use the configured blade and hitbox size")
	var start := knife.position
	var angle := knife.spin_angle
	knife.advance_attack(1.0 / 120.0)
	check(is_equal_approx(knife.spin_angle - angle, 0.41), "source rotation step preserved at 120 Hz")
	var a := knife._history[0][0].normalized()
	var b := knife._history[1][0].normalized()
	check(a.dot(b) < -0.999, "two blades differ only by 180 degree rotation phase")
	knife.advance_attack(0.0716666667)
	check(knife._distortions[0].mesh != null and knife._distortions[1].mesh != null,
		"both refraction meshes track rotating history")
	check(is_equal_approx(knife._distortions[0].material.get_shader_parameter("strength_px"),
		combat.distortion_strength * combat.effect_intensity), "refraction respects existing strength setting")
	var first_distance := knife.position.distance_to(start)
	knife.advance_attack(0.08)
	var second_distance := knife.position.distance_to(start) - first_distance
	check(first_distance > second_distance, "outbound motion decelerates")
	combat.request_attack()
	check(combat.flying_knives == knife, "attack input can proceed without destroying flying knives")
	combat.cancel_attack()
	knife.advance_attack(0.16)
	check(knife.state == FlyingKnives.State.HOLD, "knives stop at destination")
	check(absf(knife.position.x - start.x - 240) < 0.01, "outbound reaches the shorter target exactly")
	knife.advance_attack(0.09)
	check(knife.state == FlyingKnives.State.HOLD, "hold does not finish early")
	knife.advance_attack(0.02)
	check(knife.state == FlyingKnives.State.RETURN, "hold transitions to return")
	var old := knife.position
	knife.advance_attack(0.025)
	check(absf(knife.position.distance_to(old) - knife.return_speed * 0.025) < 0.02, "return uses constant linear speed")
	actor.position.x = -40
	knife.advance_attack(0.5)
	check(not combat.knives_in_flight and not combat.is_attacking, "arrival keeps attacks unlocked")
	check(knife.position.distance_to(actor.position + Vector2(0,-28)) < 0.01, "return tracks current player position")
	knife.queue_free()
	wall_shape.disabled = false
	await physics_frame
	await physics_frame
	combat._start_attack(3)
	knife = combat.flying_knives
	knife.set_physics_process(false)
	for i in range(60):
		knife.advance_attack(1.0 / 120.0)
		if knife.state != FlyingKnives.State.OUTBOUND:
			break
	check(knife.state == FlyingKnives.State.HOLD, "撞墙后进入原地旋转阶段")
	check(is_zero_approx(knife.state_time), "撞墙时重新开始停留计时")
	var wall_stop := knife.global_position
	var wall_spin := knife.spin_angle
	var particles_before := knife.emitted_particle_count
	knife.advance_attack(knife.hold_duration * 0.5)
	check(knife.state == FlyingKnives.State.HOLD and knife.global_position.is_equal_approx(wall_stop),
		"停留期间轴心固定在碰撞位置")
	check(not is_equal_approx(knife.spin_angle, wall_spin) and knife.hitboxes.all(func(box: Hitbox): return box.active),
		"撞墙停留时继续旋转并保持双刀伤害判定")
	check(knife.emitted_particle_count > particles_before, "撞墙停留期间继续生成路径粒子")
	knife.advance_attack(knife.hold_duration * 0.5 + 0.001)
	check(knife.state == FlyingKnives.State.RETURN or knife.state == FlyingKnives.State.CAUGHT,
		"停留时间结束后才进入回收阶段")
	knife.advance_attack(0.5)
	wall_shape.disabled = true
	var dummy := world.get_node("DummyEnemy") as Node2D
	dummy.position = actor.position + Vector2(125,0)
	await physics_frame
	await physics_frame
	combat._start_attack(3)
	knife = combat.flying_knives
	knife.set_physics_process(false)
	var count := [0]
	dummy.hit_received.connect(func(_d: AttackData, _a: Node2D): count[0] += 1)
	knife.advance_attack(0.08)
	check(count[0] > 0, "rotating source hitbox hits enemies along outbound route")
	check(knife.state == FlyingKnives.State.OUTBOUND, "enemy contact does not force return")
	knife.advance_attack(1)
	print("FLYING KNIVES: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
