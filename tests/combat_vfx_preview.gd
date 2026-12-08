extends SceneTree

# Actual Forward+/D3D12 render checks and a contact sheet of slash lifetime.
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
	world = load("res://ui/main.tscn").instantiate() as Node2D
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
	print("VFX PREVIEW: %d render checks, %d failures; mirrored colors, sweep particles and independent fades rendered" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _test_mirrored_color() -> void:
	var camera := world.get_node("Camera2D") as Camera2D
	var hidden_nodes: Array[CanvasItem] = [player.get_node("Sprite"), dummy.sprite,
		world.get_node("Ground/Sprite2D"), world.get_node("Wall/Sprite2D")]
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
		# Test the reported failure directly: max hit flash, with no contact-star
		# sprite to obscure whether the strip itself has been whitened.
		effect.flash_hit()
		var frame := await _capture("color_right" if facing > 0.0 else "color_left")
		var green := 0
		var white := 0
		for y in range(frame.get_height()):
			for x in range(frame.get_width()):
				var pixel := frame.get_pixel(x, y)
				if pixel.g > 0.2 and pixel.g > pixel.r * 1.2 and pixel.g > pixel.b * 1.3:
					green += 1
				if pixel.r > 0.8 and pixel.g > 0.8 and pixel.b > 0.8:
					white += 1
		counts.append(green)
		check(green > 250, "both facing directions retain green trail on hit")
		check(white < 32, "max hit flash does not whiten entire trail")
		effect.queue_free()
	check(abs(counts[0] - counts[1]) < maxi(20, roundi(maxi(counts[0], counts[1]) * 0.03)),
		"mirrored trails have matching green coverage")
	combat.sweep_particle_count = 112
	camera.position = Vector2.ZERO
	camera.force_update_scroll()
	for node in hidden_nodes:
		node.show()


func _capture(label: String) -> Image:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.save_png(output_dir.path_join(label + ".png"))
	return frame
