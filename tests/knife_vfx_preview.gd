extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func differences(first: Image, second: Image) -> int:
	var count := 0
	for y in range(first.get_height()):
		for x in range(first.get_width()):
			var a := first.get_pixel(x, y)
			var b := second.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.04:
				count += 1
	return count

func run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false
	var actor := world.get_node("Player") as CharacterBody2D
	actor.position = Vector2(-180, -40)
	actor.set_physics_process(false)
	actor.get_node("Sprite").flip_h = true
	world.get_node("DummyEnemy/Hurtbox").is_invincible = true
	for node in world.find_children("*", "TileMapLayer", true, false):
		node.collision_enabled = false
	for shape in world.find_children("*", "CollisionShape2D", true, false):
		if shape.get_parent() is StaticBody2D:
			shape.disabled = true
	var combat := actor.get_node("BasicAttack") as BasicAttack
	combat.set_physics_process(false)
	combat.knife_outbound_duration = 0.5
	await physics_frame
	await physics_frame
	# 冷启动可能在同一渲染帧补跑多个物理步，先等渲染器完成预热。
	await create_timer(0.15).timeout
	combat._start_attack(3)
	var knife := combat.flying_knives
	knife.set_physics_process(false)
	for i in range(12):
		knife.advance_attack(1.0 / 60.0)
		await create_timer(1.0 / 60.0).timeout
		await RenderingServer.frame_post_draw
	await create_timer(0.05).timeout
	# 固定同一个姿态，对比星芒和粒子各自对真实画面的贡献。
	print("粒子诊断：发射 %d，实际范围 %s，绘制 %s" % [knife.emitted_particle_count,
		knife._particles.capture_rect(), knife._particles.is_visible_in_tree()])
	paused = true
	await RenderingServer.frame_post_draw
	var full := root.get_texture().get_image()
	full.save_png("res://.godot/knife_vfx_full.png")
	for glow in knife._tip_glows:
		glow.hide()
	await RenderingServer.frame_post_draw
	var particles_only := root.get_texture().get_image()
	particles_only.save_png("res://.godot/knife_vfx_no_tip.png")
	knife._particles.hide()
	await RenderingServer.frame_post_draw
	var trail_only := root.get_texture().get_image()
	trail_only.save_png("res://.godot/knife_vfx_trail_only.png")
	var glow_pixels := differences(full, particles_only)
	var particle_pixels := differences(particles_only, trail_only)
	print("真实渲染差异：刀尖闪光 %d 像素，路径粒子 %d 像素" % [glow_pixels, particle_pixels])
	paused = false
	quit(0 if glow_pixels > 20 and particle_pixels > 20 else 1)
