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

func sample(attack: BasicAttack, step: int, facing: float, size: float) -> Dictionary:
	attack.cancel_attack()
	attack.body_sprite.flip_h = facing > 0
	attack.slash_scale = size
	attack._start_attack(step)
	var visual := attack.visuals[step - 1]
	visual.set_physics_process(false)
	visual.phase = 0.4
	attack._update_sword_hitbox(step - 1)
	var box := attack.hitboxes[step - 1]
	var capsule := box.get_node("CollisionShape2D").shape as CapsuleShape2D
	var particle := visual.get_node("SweepParticles") as GPUParticles2D
	var particle_material := particle.process_material as ParticleProcessMaterial
	return {"vertices": visual.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
		"warp": visual.distortion.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
		"center": box.global_position - (attack.actor.global_position + Vector2(0, -28)),
		"radius": capsule.radius, "height": capsule.height,
		"particle_size": particle_material.scale_max, "visual": visual}

func scaled_points(small: Variant, large: Variant) -> bool:
	if small.size() != large.size():
		return false
	for i in range(small.size()):
		if (small[i] * 2.0).distance_to(large[i]) > 0.001:
			return false
	return true

func run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false
	var actor := world.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.position = Vector2(0, -2000)
	var attack := actor.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	var live_scale := attack.slash_scale
	check(is_equal_approx(attack.attack_range_scale, 0.5), "实际玩家的伤害判定和刀光总倍率为一半")
	attack.attack_range_scale = 1.0
	for step in [1, 2]:
		for facing in [-1.0, 1.0]:
			var small := sample(attack, step, facing, 1.2)
			var large := sample(attack, step, facing, 2.4)
			check(scaled_points(small.vertices, large.vertices), "刀光整体尺寸翻倍，包括轨迹中心")
			check(scaled_points(small.warp, large.warp), "扰动覆盖区域同步翻倍")
			check((small.center * 2.0).distance_to(large.center) < 0.001, "碰撞箱相对躯干的位置同步翻倍")
			check(is_equal_approx(large.radius, small.radius * 2.0)
				and is_equal_approx(large.height, small.height * 2.0), "碰撞箱宽度与长度同步翻倍")
			check(is_equal_approx(large.particle_size, small.particle_size * 2.0), "路径粒子尺寸同步翻倍")
			check(is_equal_approx(small.radius, 11.25), "默认尺寸保留原有碰撞宽度")
			# 旧刀光独立淡出时，其尺寸不能被下一刀的调参改变。
			check(is_equal_approx(small.visual.slash_scale, 1.2), "上一刀保留生成时的尺寸")
	# 使用真实物理查询，验证增大的判定确实能命中原范围外的目标。
	var dummy := world.get_node("DummyEnemy") as Node2D
	var hurtbox := dummy.get_node("Hurtbox") as Hurtbox
	sample(attack, 1, 1, 2.4)
	var box := attack.hitboxes[0]
	var capsule := box.get_node("CollisionShape2D").shape as CapsuleShape2D
	var point := box.global_position + Vector2.DOWN.rotated(box.global_rotation) * (capsule.height * 0.5 - capsule.radius)
	dummy.global_position = point - hurtbox.position
	await physics_frame
	await physics_frame
	check(box._combat_overlaps().has(hurtbox), "增大后的碰撞箱覆盖远端目标")
	sample(attack, 1, 1, 1.2)
	check(not box._combat_overlaps().has(hurtbox), "默认尺寸不能命中扩大范围内的远端目标")
	var normal := sample(attack, 1, 1, live_scale)
	attack.attack_range_scale = 2.0
	attack._update_sword_hitbox(0)
	check(is_equal_approx(normal.visual.slash_scale, live_scale) and is_equal_approx(capsule.radius, normal.radius),
		"调总倍率时当前刀光和命中判定保留本次出刀的尺寸")
	var larger := sample(attack, 1, 1, live_scale)
	check(scaled_points(normal.vertices, larger.vertices) and scaled_points(normal.warp, larger.warp)
		and is_equal_approx(larger.radius, normal.radius * 2.0)
		and is_equal_approx(larger.height, normal.height * 2.0),
		"总倍率让下一刀的刀光、扰动和命中范围同步翻倍")
	attack.attack_range_scale = 1.0
	var knife_size := attack.knife_scale
	attack.cancel_attack()
	attack.slash_scale = 2.4
	attack._start_attack(3)
	attack.flying_knives.set_physics_process(false)
	check(is_equal_approx(attack.flying_knives.knife_scale, knife_size), "普攻尺寸不会改变第三段飞刀尺寸")
	var throw_distance := attack.flying_knives.travel_distance
	var terrain_radius := attack.flying_knives.terrain_radius()
	var knife_capsule := attack.flying_knives.hitboxes[0].get_node("CollisionShape2D").shape as CapsuleShape2D
	var knife_radius := knife_capsule.radius
	attack.attack_range_scale = 2.0
	check(is_equal_approx(attack.flying_knives.knife_scale, knife_size)
		and is_equal_approx(attack.flying_knives.travel_distance, throw_distance),
		"飞行中的双刀保留投掷时的尺寸和距离")
	attack.flying_knives.begin_return()
	attack.flying_knives.advance_attack(1.0)
	attack._start_attack(3)
	attack.flying_knives.set_physics_process(false)
	knife_capsule = attack.flying_knives.hitboxes[0].get_node("CollisionShape2D").shape as CapsuleShape2D
	check(is_equal_approx(attack.flying_knives.knife_scale, knife_size * 2.0)
		and is_equal_approx(attack.flying_knives.travel_distance, throw_distance * 2.0)
		and is_equal_approx(attack.flying_knives.terrain_radius(), terrain_radius * 2.0)
		and is_equal_approx(knife_capsule.radius, knife_radius * 2.0),
		"总倍率同步缩放下一组飞刀的刀光尺寸、命中判定、撞墙判定和投掷距离")
	attack.flying_knives.begin_return()
	attack.flying_knives.advance_attack(1.0)
	print("普攻尺寸检查：%d 项，%d 项失败" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
