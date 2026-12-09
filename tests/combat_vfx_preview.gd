extends SceneTree

# 使用实际前向增强渲染与图形接口检查效果，并生成刀光生命周期对照图。
var world: Node2D
var player: CharacterBody2D
var combat: BasicAttack
var dummy: DummyEnemy
var output_dir := "res://.godot/vfx_previews"
var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("VFX FAIL: " + label)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(output_dir)
	world = load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false
	player = world.get_node("Player") as CharacterBody2D
	combat = player.get_node("BasicAttack") as BasicAttack
	dummy = world.get_node("DummyEnemy") as DummyEnemy
	player.set_physics_process(false)
	combat.set_physics_process(false)
	dummy.hurtbox.is_invincible = true
	await create_timer(0.25).timeout
	await _test_mirrored_color()
	player.position = Vector2(-100, 0)
	player.get_node("Sprite").flip_h = false
	var captions := CanvasLayer.new()
	world.add_child(captions)
	var caption := Label.new()
	caption.position = Vector2(40, 145)
	caption.add_theme_font_size_override("font_size", 13)
	captions.add_child(caption)
	var timeline := PackedFloat32Array([0.008, 0.04, 0.09, 0.175, 0.21, 0.27])
	var sheet := Image.create(1800, 580, false, Image.FORMAT_RGBA8)
	for step in [1, 2]:
		combat._start_attack(step)
		var effect := combat.visuals[step - 1]
		effect.set_physics_process(false)
		var elapsed := 0.0
		for i in range(timeline.size()):
			var target := timeline[i]
			if elapsed < combat.attack_duration():
				combat.advance_combat(minf(target, combat.attack_duration()) - elapsed)
			if target > combat.attack_duration():
				effect.advance_tail(target - maxf(elapsed, combat.attack_duration()))
			elapsed = target
			caption.text = "%s | %.3f s%s" % ["DOWN" if step == 1 else "UP", elapsed,
				" FADE" if effect.released else ""]
			var frame := await _capture("slash_%d_stage_%d" % [step, i])
			frame.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(frame, Rect2i(32, 140, 300, 290), Vector2i(i * 300, (step - 1) * 290))
		check(effect.released and effect.trail_opacity > 0.0 and effect.trail_opacity < 1.0,
			"unbuffered slash has a real post-attack fade")
		effect.advance_tail(0.5)
	caption.hide()
	sheet.save_png(output_dir.path_join("slash_progression.png"))
	dummy.hurtbox.is_invincible = false
	combat._start_attack(1)
	combat.advance_combat(0.06)
	await _capture("impact_start")
	await create_timer(0.065).timeout
	combat.advance_combat(0.065)
	await _capture("impact_particles")
	combat.advance_combat(0.2)
	var tail := combat.visuals[0]
	var frozen := tail.global_position
	player.position.x += 80.0
	await create_timer(0.035).timeout
	check(tail.global_position == frozen, "released tail stays anchored after player moves")
	await _capture("detached_tail")
	await create_timer(0.6).timeout
	player.position = Vector2(-200, 0)
	player.get_node("Sprite").flip_h = true
	await physics_frame
	await physics_frame
	combat._start_attack(2)
	combat.advance_combat(0.06)
	await create_timer(0.04).timeout
	combat.advance_combat(0.04)
	await _capture("impact_mirrored")
	combat.advance_combat(0.3)
	await create_timer(0.85).timeout
	check(get_nodes_in_group("slash_effects").is_empty(), "all slash instances and sweep emitters clean up")
	await _capture("effects_cleaned_up")
	await _capture_thrust()
	await _capture_afterimages()
	await _capture_dash_jet()
	print("VFX PREVIEW: %d render checks, %d failures; mirrored colors, sweep particles, independent fades, the layered thrust and the afterimage trail rendered" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _test_mirrored_color() -> void:
	var camera := world.get_node("Camera2D") as Camera2D
	# 隐藏背景与角色，只测量刀光本身。
	var hidden_nodes: Array[CanvasItem] = [player.get_node("Sprite"), dummy.sprite,
		world.get_node("BackgroundWall"), world.get_node("SolidBlocks")]
	for node in hidden_nodes:
		node.hide()
	player.position = Vector2.ZERO
	camera.position = Vector2(0, -28)
	camera.force_update_scroll()
	combat.sweep_particle_count = 0
	var counts: Array[int] = []
	for facing in [1.0, -1.0]:
		player.get_node("Sprite").flip_h = facing > 0.0
		combat._start_attack(1)
		var effect := combat.visuals[0]
		effect.set_physics_process(false)
		combat.advance_combat(0.06)
		# 直接验证此前的问题：将命中提亮设为最大，并隐藏接触闪光精灵，避免遮挡条带是否被泛白。
		effect.flash_hit()
		var frame := await _capture("color_right" if facing > 0.0 else "color_left")
		var blue := 0
		var bleached := 0
		for y in range(frame.get_height()):
			for x in range(frame.get_width()):
				var pixel := frame.get_pixel(x, y)
				# 共用调色盘采用蓝白色，冷色像素应占多数。
				if pixel.b > 0.2 and pixel.b > pixel.r * 1.25 and pixel.b > pixel.g * 1.05:
					blue += 1
				# 整条拖尾闪成纯白时，亮度虽高但会失去蓝色优势；将此类像素计为过曝泛白。
				if pixel.b > 0.55 and absf(pixel.b - pixel.r) < 0.05 and absf(pixel.b - pixel.g) < 0.05:
					bleached += 1
		counts.append(blue)
		check(blue > 250, "both facing directions retain the blue-white trail on hit")
		check(bleached < 900, "max hit flash keeps the palette instead of bleaching the strip")
		effect.queue_free()
	check(abs(counts[0] - counts[1]) < maxi(20, roundi(maxi(counts[0], counts[1]) * 0.03)),
		"mirrored trails have matching blue coverage")
	combat.sweep_particle_count = 112
	camera.position = Vector2.ZERO
	camera.force_update_scroll()
	for node in hidden_nodes:
		node.show()


func _capture_thrust() -> void:
	# 沿独立时间线渲染冲刺拖尾，同时移动角色，使条带锚定实际经过的路径。
	var thrust := player.get_node("DashThrust") as DashThrust
	var sheet := Image.create(1500, 340, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.02, 0.025, 0.04))
	var camera := world.get_node("Camera2D") as Camera2D
	var start := Vector2(50, -60)
	player.position = start
	player.get_node("Sprite").flip_h = true
	camera.position = Vector2(0, -40)
	camera.force_update_scroll()
	await physics_frame
	await physics_frame

	player.is_dashing = true
	player.dash_dir = Vector2.LEFT
	player.dash_timer = player.dash_duration
	player.dash_sequence += 1
	thrust.request_attack()
	check(thrust.active, "thrust fires for the render pass")
	check(is_instance_valid(thrust.visual), "thrust beam exists for the render pass")

	# 条带只覆盖实际冲刺距离，因此首张截图需要稍微推进时间，否则尚无可见内容。
	var timeline := [0.03, 0.06, 0.10, 0.14]
	for i in range(timeline.size()):
		var elapsed: float = timeline[i]
		player.position = start + Vector2.LEFT * player.dash_speed * elapsed
		if i > 0:
			thrust.visual.advance_active(elapsed - timeline[i - 1])
			await create_timer(elapsed - timeline[i - 1]).timeout
		var frame := await _capture("thrust_stage_%d" % i)
		frame.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(frame, Rect2i(90, 90, 300, 300), Vector2i(i * 375, 20))
	# 统计冷色光束像素：调色盘应呈蓝白色，而非绿色。
	var beam_frame := await _capture("thrust_beam")
	var blue := 0
	for y in range(beam_frame.get_height()):
		for x in range(beam_frame.get_width()):
			var pixel := beam_frame.get_pixel(x, y)
			if pixel.b > 0.25 and pixel.b > pixel.r * 1.2 and pixel.b > pixel.g * 1.02:
				blue += 1
	check(blue > 400, "thrust beam renders blue-white")
	sheet.save_png(output_dir.path_join("thrust_progression.png"))
	await _capture_thrust_intensity(thrust, camera)
	await _capture_thrust_length(thrust, camera)

	thrust.finish()
	player.is_dashing = false
	camera.position = Vector2.ZERO
	camera.force_update_scroll()
	await create_timer(0.7).timeout
	check(get_nodes_in_group("thrust_effects").is_empty(), "thrust beam frees itself after fading")


func _capture_thrust_intensity(thrust: DashThrust, camera: Camera2D) -> void:
	# 每种视觉总强度占一列，便于直接比较，无需为每个参数重新启动游戏。
	var levels := [0.5, 1.0, 1.5]
	var sheet := Image.create(levels.size() * 375, 340, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.02, 0.025, 0.04))
	var start := Vector2(50, -60)
	for i in range(levels.size()):
		thrust.effect_intensity = levels[i]
		player.is_dashing = true
		player.dash_dir = Vector2.LEFT
		player.dash_timer = player.dash_duration
		player.dash_sequence += 1
		player.position = start
		thrust.request_attack()
		thrust.visual.set_physics_process(false)
		# 推进到冲刺末尾，使每列都显示完整条带。
		player.position = start + Vector2.LEFT * player.dash_speed * player.dash_duration
		thrust.visual.advance_active(0.14)
		var frame := await _capture("thrust_intensity_%d" % roundi(levels[i] * 100.0))
		frame.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(frame, Rect2i(90, 90, 300, 300), Vector2i(i * 375, 20))
		thrust.finish()
		# 本轮禁用了特效自身的物理更新，因此需要手动推进淡出，否则释放后的光束不会回收。
		if is_instance_valid(thrust.visual):
			thrust.visual.advance_fade(0.6)
		player.is_dashing = false
		await process_frame
	sheet.save_png(output_dir.path_join("thrust_intensity.png"))
	thrust.effect_intensity = 1.0
	# 本轮手动推进特效，开始前先清除仍在淡出的残留。
	for node in get_nodes_in_group("thrust_effects"):
		node.queue_free()
	await process_frame


func _capture_thrust_length(thrust: DashThrust, camera: Camera2D) -> void:
	# 此前 length_per_dash 超过 1.0 后没有明显变化，因此保留并排对照，验证增大参数确实让条带越过角色。
	var levels := [1.0, 1.6]
	var sheet := Image.create(levels.size() * 375, 340, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.02, 0.025, 0.04))
	var start := Vector2(50, -60)
	for i in range(levels.size()):
		thrust.length_per_dash = levels[i]
		player.is_dashing = true
		player.dash_dir = Vector2.LEFT
		player.dash_timer = player.dash_duration
		player.dash_sequence += 1
		player.position = start
		thrust.request_attack()
		thrust.visual.set_physics_process(false)
		# 推进到冲刺末尾，确保两列条带都已完全展开。
		player.position = start + Vector2.LEFT * player.dash_speed * player.dash_duration
		thrust.visual.advance_active(0.14)
		check(is_equal_approx(thrust.visual.band_span(),
			player.dash_speed * player.dash_duration * levels[i]),
			"length_per_dash scales the whole band at %.1f" % levels[i])
		var frame := await _capture("thrust_length_%d" % roundi(levels[i] * 100.0))
		frame.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(frame, Rect2i(90, 90, 300, 300), Vector2i(i * 375, 20))
		thrust.finish()
		if is_instance_valid(thrust.visual):
			thrust.visual.advance_fade(0.6)
		player.is_dashing = false
		await process_frame
	sheet.save_png(output_dir.path_join("thrust_length.png"))
	thrust.length_per_dash = 1.0
	for node in get_nodes_in_group("thrust_effects"):
		node.queue_free()
	await process_frame


func _capture_afterimages() -> void:
	# 展示四个时刻的冲刺拖尾，便于在实际背景上观察蓝色残影，而不只依赖断言。
	var trail := player.get_node("AfterimageTrail") as AfterimageTrail
	var camera := world.get_node("Camera2D") as Camera2D
	var sheet := Image.create(1200, 300, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.02, 0.025, 0.04))
	var start := Vector2(-200, -60)
	player.position = start
	player.get_node("Sprite").flip_h = true
	camera.position = Vector2(0, -40)
	camera.force_update_scroll()
	await physics_frame
	await physics_frame

	trail.set_physics_process(false)
	player.is_dashing = true
	player.dash_dir = Vector2.RIGHT
	player.dash_timer = player.dash_duration
	player.dash_sequence += 1
	player.dash_started.emit(Vector2.RIGHT)
	var elapsed := 0.0
	for i in range(4):
		elapsed += 0.035
		player.position = start + Vector2.RIGHT * player.dash_speed * elapsed
		await process_frame
		trail._physics_process(0.035)
		var frame := await _capture("afterimages_%d" % i)
		frame.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(frame, Rect2i(60, 60, 300, 220), Vector2i(i * 300, 40))
	check(get_nodes_in_group("afterimages").size() >= 3, "the dash drops three or more afterimages")
	sheet.save_png(output_dir.path_join("afterimages.png"))

	# 最新残影在画面中应实际呈现蔚蓝风格的蓝色。
	var shot := await _capture("afterimage_tint")
	var cool := Color(0, 0, 0)
	for y in range(shot.get_height()):
		for x in range(shot.get_width()):
			var pixel := shot.get_pixel(x, y)
			if pixel.b > pixel.r * 1.02 and pixel.b > 0.1 and pixel.b > cool.b:
				cool = pixel
	check(cool.b > 0.6 and cool.g > 0.55 and cool.r < cool.g,
		"the afterimage renders as a light cyan-blue")
	player.is_dashing = false
	player.dash_timer = 0.0
	trail.set_physics_process(true)
	for ghost in get_nodes_in_group("afterimages"):
		ghost.queue_free()
	camera.position = Vector2.ZERO
	camera.force_update_scroll()
	await process_frame


func _capture_dash_jet() -> void:
	var jet := player.get_node("DashJet") as DashJet
	var camera := world.get_node("Camera2D") as Camera2D
	var sheet := Image.create(1200, 320, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.02, 0.025, 0.04))
	var start := Vector2(-220, -60)
	player.position = start
	player.get_node("Sprite").flip_h = true
	camera.position = Vector2(-150, -60)
	camera.force_update_scroll()
	await physics_frame
	await physics_frame

	player.is_dashing = true
	player.dash_dir = Vector2.RIGHT
	jet.fire(Vector2.RIGHT, true)
	jet.set_process(false)
	var elapsed := 0.0
	for i in range(4):
		elapsed += 0.035
		player.position = start + Vector2.RIGHT * player.dash_speed * elapsed
		await process_frame
		jet._process(0.035)
		var frame := await _capture("dash_jet_%d" % i)
		frame.convert(Image.FORMAT_RGBA8)
		# 按角色实际屏幕位置取景，避免裁剪掉空气波环。
		var screen := world.get_viewport().get_canvas_transform() * player.global_position
		var rect := Rect2i(Vector2i(screen) - Vector2i(150, 170), Vector2i(300, 300))
		rect = rect.intersection(Rect2i(Vector2i.ZERO, frame.get_size()))
		sheet.blit_rect(frame, rect, Vector2i(i * 300 + (300 - rect.size.x) / 2, 10))
	check(jet._rings.size() == 3, "the dash renders its three air-wave rings")
	sheet.save_png(output_dir.path_join("dash_jet.png"))

	player.is_dashing = false
	jet._finish()
	camera.position = Vector2.ZERO
	camera.force_update_scroll()
	await process_frame


func _capture(label: String) -> Image:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.save_png(output_dir.path_join(label + ".png"))
	return frame
