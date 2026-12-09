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
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false
	var actor := world.get_node("Player") as CharacterBody2D
	actor.position = Vector2(0, -2000)
	actor.set_physics_process(false)
	var combat := actor.get_node("BasicAttack") as BasicAttack
	combat.set_physics_process(false)
	combat.knife_sweep_particle_rate = 480.0
	combat.knife_tip_glow_energy = 2.2
	for rate in [30, 60, 144]:
		combat._start_attack(3)
		var knife := combat.flying_knives
		knife.set_physics_process(false)
		check(knife._tip_glows.size() == 2, "两把刀均拥有刀尖星芒")
		for i in range(rate / 5):
			knife.advance_attack(1.0 / rate)
		# 144 帧率下按实际推进时间验证粒子预算。
		var expected := floori((float(rate / 5) / rate) * 120.0 + 0.000001) * 4
		check(knife.emitted_particle_count == expected, "粒子数量按游戏时间稳定结算")
		check(knife._particles.get_parent() == world and not knife._particles.local_coords,
			"粒子独立存在于世界空间")
		for i in range(2):
			var expected_tip := FlyingKnives.project_vector(knife.spin_angle + i * PI) * knife.knife_scale
			check(knife._tip_glows[i].position.is_equal_approx(expected_tip), "星芒准确跟随对应相位的刀尖")
			var sprite := knife._tip_glows[i].get_child(0) as Sprite2D
			check(is_equal_approx(sprite.material.get_shader_parameter("energy"), 2.2 * combat.effect_intensity),
				"刀尖亮度使用独立参数并响应总强度")
		var emitter := knife._particles
		knife.begin_return()
		knife.advance_attack(1.0)
		check(knife._tip_glows.all(func(glow: Node2D): return not glow.visible), "回收后关闭刀尖星芒")
		check(is_instance_valid(emitter) and knife._particles == null, "回收后保留已发出的粒子")
		knife.queue_free()
		await process_frame
		check(is_instance_valid(emitter), "飞刀释放不提前删除世界粒子")
		await create_timer(0.45).timeout
		check(not is_instance_valid(emitter), "残留粒子按生命周期回收")
	combat.effect_intensity = 0.0
	combat._start_attack(3)
	var knife := combat.flying_knives
	knife.set_physics_process(false)
	knife.advance_attack(0.05)
	check(knife.emitted_particle_count == 0, "总强度为零时不生成路径粒子")
	var sprite := knife._tip_glows[0].get_child(0) as Sprite2D
	check(sprite.material.get_shader_parameter("energy") == 0.0, "总强度为零时关闭刀尖闪光")
	print("飞刀新特效检查：%d 项，%d 项失败" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
