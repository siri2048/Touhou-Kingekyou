extends SceneTree

var world: Node2D
var output_dir := "res://.godot/vfx_previews"
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("PLAYER NORMAL TEST FAIL: " + label)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(output_dir)
	var packed := load("res://tests/normal-map-test.tscn") as PackedScene
	check(packed != null, "normal-map-test.tscn loads")
	if packed == null:
		quit(1)
		return

	world = packed.instantiate() as Node2D
	root.add_child(world)
	current_scene = world

	var player := world.get_node_or_null("Player") as CharacterBody2D
	var sprite := player.get_node_or_null("Sprite") as Sprite2D if player != null else null
	var anim_player := player.get_node_or_null("AnimationPlayer") as AnimationPlayer if player != null else null
	var phys_box := player.get_node_or_null("PhysicsBox") as CollisionShape2D if player != null else null
	var hurt_box := player.get_node_or_null("Hurtbox") as Area2D if player != null else null
	var hurt_shape := hurt_box.get_node_or_null("CollisionShape2D") as CollisionShape2D if hurt_box != null else null

	check(player != null, "Player node exists in normal-map-test.tscn")
	check(sprite != null and sprite.texture is CanvasTexture, "Player/Sprite uses CanvasTexture")
	var ctex := sprite.texture as CanvasTexture if sprite != null else null
	check(ctex != null and ctex.diffuse_texture != null and ctex.normal_texture != null,
		"Player CanvasTexture has diffuse_texture and normal_texture")

	var smat := sprite.material as ShaderMaterial if sprite != null else null
	check(smat != null and smat.shader != null and smat.shader.resource_path.ends_with("pixel_outline.gdshader"),
		"Player/Sprite uses ShaderMaterial with pixel_outline.gdshader")

	var phys_rect := phys_box.shape as RectangleShape2D if phys_box != null else null
	var hurt_rect := hurt_shape.shape as RectangleShape2D if hurt_shape != null else null
	check(phys_rect != null and phys_rect.size.is_equal_approx(Vector2(16, 56)) and phys_box.position.is_equal_approx(Vector2(0, -28)),
		"PhysicsBox matches 64px character (16x56 at y=-28)")
	check(hurt_rect != null and hurt_rect.size.is_equal_approx(Vector2(16, 56)) and hurt_box.position.is_equal_approx(Vector2(0, -28)),
		"Hurtbox matches 64px character (16x56 at y=-28)")

	var expected_anims := {
		&"idle": {"frames": 167, "loop": Animation.LOOP_LINEAR, "fps": 20.0},
		&"run": {"frames": 16, "loop": Animation.LOOP_LINEAR, "fps": 22.86},
		&"walk": {"frames": 24, "loop": Animation.LOOP_LINEAR, "fps": 24.0},
		&"idle_to_run": {"frames": 4, "loop": Animation.LOOP_NONE, "fps": 20.0},
		&"run_to_idle": {"frames": 4, "loop": Animation.LOOP_NONE, "fps": 20.0},
		&"jump_start": {"frames": 4, "loop": Animation.LOOP_NONE, "fps": 20.0},
		&"jump_rise": {"frames": 8, "loop": Animation.LOOP_LINEAR, "fps": 20.0},
		&"jump_apex": {"frames": 4, "loop": Animation.LOOP_NONE, "fps": 20.0},
		&"jump_fall": {"frames": 8, "loop": Animation.LOOP_LINEAR, "fps": 20.0},
		&"jump_land": {"frames": 5, "loop": Animation.LOOP_NONE, "fps": 20.0},
		&"attack_1": {"frames": 4, "loop": Animation.LOOP_NONE, "fps": 22.86},
		&"attack_2": {"frames": 4, "loop": Animation.LOOP_NONE, "fps": 22.86},
		&"attack_3": {"frames": 6, "loop": Animation.LOOP_NONE, "fps": 20.0},
	}
	check(anim_player != null, "Player/AnimationPlayer exists")
	if anim_player != null:
		for anim_name in expected_anims.keys():
			var spec: Dictionary = expected_anims[anim_name]
			var a := anim_player.get_animation(anim_name) if anim_player.has_animation(anim_name) else null
			check(a != null, "AnimationPlayer has '%s'" % String(anim_name))
			if a != null:
				check(a.get_track_count() >= 4 and a.track_get_key_count(2) == int(spec.frames),
					"'%s' has %d discrete region_rect frames" % [String(anim_name), int(spec.frames)])
				check(a.loop_mode == int(spec.loop),
					"'%s' has expected loop_mode (%d)" % [String(anim_name), int(spec.loop)])
				check(is_equal_approx(a.step, 1.0 / float(spec.fps)),
					"'%s' uses expected %.2f fps frame step (%.5f)" % [String(anim_name), float(spec.fps), a.step])

	var run_anim := anim_player.get_animation(&"run") if anim_player != null else null
	var idle_anim := anim_player.get_animation(&"idle") if anim_player != null else null

	if anim_player != null and run_anim != null and idle_anim != null:
		anim_player.play(&"run")
		anim_player.seek(0.0, true)
		var rect0 := sprite.region_rect
		var off0 := sprite.offset
		anim_player.seek(run_anim.step * 3.0, true)
		var rect3 := sprite.region_rect
		var off3 := sprite.offset
		check(rect0 != rect3 or off0 != off3, "run animation advances region_rect/offset across frames")

		anim_player.play(&"idle")
		anim_player.seek(0.0, true)
		var irect0 := sprite.region_rect
		var ioff0 := sprite.offset
		anim_player.seek(idle_anim.step * 60.0, true)
		var irect60 := sprite.region_rect
		var ioff60 := sprite.offset
		check(irect0 != irect60 or ioff0 != ioff60, "idle animation advances region_rect/offset across frames")

		# Live physics-driven state-machine transition verification in normal-map-test.tscn.
		var start_pos := player.global_position
		# Settle onto floor first (player spawns at y=0 just above tiles or finishes falling).
		for _i in range(20):
			await physics_frame
			if player.is_on_floor() and anim_player.current_animation == &"idle":
				break
		player.velocity = Vector2.ZERO
		player.set("_anim_transition", &"")
		player.set("_was_rising_airborne", false)
		anim_player.play(&"idle")
		await _physics_steps(4)
		var settled_pos: Vector2 = player.global_position
		check(anim_player.current_animation == &"idle", "Grounded stationary starts in 'idle'")

		var run_seq: Array[StringName] = []
		Input.action_press("move_right")
		for _i in range(20):
			await physics_frame
			var cur := anim_player.current_animation
			if run_seq.is_empty() or run_seq[-1] != cur:
				run_seq.append(cur)
		Input.action_release("move_right")
		check(run_seq.has(&"idle_to_run") and run_seq.has(&"run") and run_seq.find(&"idle_to_run") < run_seq.find(&"run"),
			"Starting move_right transitions idle_to_run -> run (seq=%s)" % [run_seq])

		var stop_seq: Array[StringName] = []
		for _i in range(25):
			await physics_frame
			var cur := anim_player.current_animation
			if stop_seq.is_empty() or stop_seq[-1] != cur:
				stop_seq.append(cur)
		check(stop_seq.has(&"run_to_idle") and stop_seq.has(&"idle") and stop_seq.find(&"run_to_idle") < stop_seq.find(&"idle"),
			"Stopping movement transitions run_to_idle -> idle (seq=%s)" % [stop_seq])
		check(is_equal_approx(anim_player.speed_scale, 1.0),
			"Idle resets AnimationPlayer speed_scale to 1.0 (got %.3f)" % anim_player.speed_scale)

		# Verify horizontal speed -> animation speed_scale anti-slide & slow walk switching.
		player.global_position = settled_pos
		player.velocity = Vector2.ZERO
		await _physics_steps(2)
		var orig_speed: float = player.speed
		Input.action_press("move_right")
		await _physics_steps(25)
		var expected_full_scale := clampf(orig_speed / 160.0, 0.45, 2.5)
		check(anim_player.current_animation == &"run" and is_equal_approx(anim_player.speed_scale, expected_full_scale),
			"Full-speed run plays 'run' at speed-matched scale %.3f (anim=%s, scale=%.3f)" % [expected_full_scale, anim_player.current_animation, anim_player.speed_scale])

		player.global_position = settled_pos
		player.speed = 95.0
		await _physics_steps(12)
		check(anim_player.current_animation == &"run" and is_equal_approx(anim_player.speed_scale, 95.0 / 160.0),
			"Reduced run speed scales 'run' speed_scale proportionally (scale=%.3f)" % anim_player.speed_scale)

		player.global_position = settled_pos
		player.speed = 55.0
		await _physics_steps(12)
		check(anim_player.current_animation == &"walk" and is_equal_approx(anim_player.speed_scale, 55.0 / 65.0),
			"Slow steady speed switches to 'walk' and scales speed_scale proportionally (anim=%s, scale=%.3f)" % [anim_player.current_animation, anim_player.speed_scale])

		Input.action_release("move_right")
		player.speed = orig_speed
		await _physics_steps(25)
		check(anim_player.current_animation == &"idle" and is_equal_approx(anim_player.speed_scale, 1.0),
			"Stopping after walk/run restores idle with speed_scale=1.0 (anim=%s, scale=%.3f)" % [anim_player.current_animation, anim_player.speed_scale])
		player.global_position = settled_pos
		player.velocity = Vector2.ZERO
		await _physics_steps(2)

		# Trigger full jump cycle (hold jump briefly so it reaches rising loop cleanly) and land back onto floor.
		var jump_seq: Array[StringName] = []
		_send_key_action(&"jump", KEY_SPACE, true)
		for _i in range(15):
			await physics_frame
			var cur := anim_player.current_animation
			if jump_seq.is_empty() or jump_seq[-1] != cur:
				jump_seq.append(cur)
		_send_key_action(&"jump", KEY_SPACE, false)
		for _i in range(85):
			await physics_frame
			var cur := anim_player.current_animation
			if jump_seq.is_empty() or jump_seq[-1] != cur:
				jump_seq.append(cur)
			if player.is_on_floor() and cur == &"idle" and jump_seq.has(&"jump_land"):
				break
		check(jump_seq.has(&"jump_start") and jump_seq.has(&"jump_rise") and jump_seq.has(&"jump_apex")
			and jump_seq.has(&"jump_fall") and jump_seq.has(&"jump_land") and jump_seq[-1] == &"idle",
			"Full jump executes jump_start -> jump_rise -> jump_apex -> jump_fall -> jump_land -> idle (seq=%s)" % [jump_seq])

		# Press Space again during a fall to verify the flight pose and control separately from takeoff.
		_send_key_action(&"jump", KEY_SPACE, true)
		await _physics_steps(10)
		_send_key_action(&"jump", KEY_SPACE, false)
		for _i in range(60):
			await physics_frame
			if not player.is_on_floor() and anim_player.current_animation == &"jump_fall":
				break
		check(not player.is_on_floor() and anim_player.current_animation == &"jump_fall",
			"Re-pressing Space for flight starts from the airborne falling pose")
		var flight_origin_y := player.global_position.y
		var fuel_before_flight: float = player.flight_time_left
		_send_key_action(&"jump", KEY_SPACE, true)
		var held_flight_pose := true
		for _i in range(12):
			await physics_frame
			held_flight_pose = held_flight_pose and anim_player.current_animation == &"idle"
		_send_key_action(&"jump", KEY_SPACE, false)
		check(held_flight_pose and not player.is_on_floor() and player.global_position.y < flight_origin_y
			and player.flight_time_left < fuel_before_flight,
			"Airborne Space spends flight time and rises in the idle pose without a jump animation")
		for _i in range(90):
			await physics_frame
			if player.is_on_floor() and anim_player.current_animation == &"idle":
				break
		check(player.is_on_floor() and anim_player.current_animation == &"idle",
			"Releasing flight allows normal landing and returns to idle")

		# Trigger 3-hit basic attack combo (attack_1 -> attack_2 -> attack_3) and verify recovery to idle.
		var basic_attack := player.get_node_or_null("BasicAttack") as BasicAttack
		if basic_attack != null:
			var atk_seq: Array[StringName] = []
			for step_idx in range(3):
				basic_attack.request_attack(Vector2.LEFT)
				for _i in range(25):
					await physics_frame
					var cur := anim_player.current_animation
					if atk_seq.is_empty() or atk_seq[-1] != cur:
						atk_seq.append(cur)
					if step_idx < 2 and not basic_attack.is_attacking and not basic_attack.has_pending_attack():
						break
					if step_idx == 2 and not basic_attack.knives_in_flight and not basic_attack.has_pending_attack() and cur == &"idle":
						break
				if step_idx == 2:
					for _w in range(60):
						await physics_frame
						var cur := anim_player.current_animation
						if atk_seq.is_empty() or atk_seq[-1] != cur:
							atk_seq.append(cur)
						if not basic_attack.knives_in_flight and cur == &"idle":
							break
			check(atk_seq.has(&"attack_1") and atk_seq.has(&"attack_2") and atk_seq.has(&"attack_3")
				and atk_seq.find(&"attack_1") < atk_seq.find(&"attack_2")
				and atk_seq.find(&"attack_2") < atk_seq.find(&"attack_3")
				and atk_seq[-1] == &"idle",
				"3-hit combo plays attack_1 -> attack_2 -> attack_3 -> idle (seq=%s)" % [atk_seq])
			basic_attack.cancel_attack()
			for child in world.get_children():
				if child is SlashVisual or child is FlyingKnives:
					child.queue_free()

		# Reset player cleanly to spawn point for zoomed lighting polarity checks.
		player.global_position = start_pos
		player.velocity = Vector2.ZERO
		player.set("_anim_transition", &"")
		player.set("_was_rising_airborne", false)
		sprite.flip_h = false
		await _physics_steps(2)
		player.call("_snap_sprite_to_pixel_grid")

	# Prepare zoomed light-polarity test on Player inside normal-map-test.tscn.
	var camera := world.get_node_or_null("Camera2D") as Camera2D
	var fixed_torches := world.get_node_or_null("FixedTorches") as Node2D
	var cursor_torch := world.get_node_or_null("CursorTorch") as Node2D
	var overlay := world.get_node_or_null("Overlay") as CanvasLayer
	if overlay != null:
		overlay.visible = false
	world.set_flicker_enabled(false)
	world.cursor_torch_follows_mouse = false
	world.camera_follows_player = false
	player.set_physics_process(false)
	fixed_torches.visible = false
	cursor_torch.get_node("TorchSprite").visible = false
	anim_player.stop()

	# Reset sprite.position after physics settle so _test_pose tests exact origin-relative rects.
	player.global_position = Vector2.ZERO
	player.call("_snap_sprite_to_pixel_grid")
	camera.position = Vector2(0, -32)
	camera.zoom = Vector2(3.0, 3.0)
	camera.force_update_scroll()

	# --- 1) RUN ANIMATION NORMAL & FLIP POLARITY ---
	await _test_pose(
		"run",
		anim_player,
		player,
		sprite,
		smat,
		cursor_torch,
		"player_normal_test_compare.png",
		false
	)

	# --- 2) IDLE ANIMATION NORMAL, FLIP & OUTLINE SHADER ---
	await _test_pose(
		"idle",
		anim_player,
		player,
		sprite,
		smat,
		cursor_torch,
		"player_idle_normal_compare.png",
		true
	)

	# --- 3) JUMP RISE LOOP NORMAL & FLIP POLARITY ---
	await _test_pose(
		"jump_rise",
		anim_player,
		player,
		sprite,
		smat,
		cursor_torch,
		"player_jump_rise_normal_compare.png",
		false
	)

	# Restore shared normal texture and shader state before exit.
	if smat != null:
		smat.set_shader_parameter("outline_enabled", true)
	world.set_normal_map_enabled(true)
	print("Player normal run checks: %d, failures: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _test_pose(
	anim_name: StringName,
	anim_player: AnimationPlayer,
	player: CharacterBody2D,
	sprite: Sprite2D,
	smat: ShaderMaterial,
	cursor_torch: Node2D,
	out_filename: String,
	check_outline_diff: bool
) -> void:
	anim_player.play(anim_name)
	anim_player.seek(0.0, true)
	if smat != null:
		smat.set_shader_parameter("outline_enabled", true)

	# Test A: flip_h = false (facing left) - left torch vs right torch.
	sprite.flip_h = false
	player.call("_snap_sprite_to_pixel_grid")
	world.set_normal_map_enabled(true)
	var body_hw := 7.0
	var limb_band := 14.0
	var sprite_cx: float = sprite.position.x + sprite.offset.x

	cursor_torch.position = Vector2(sprite_cx - 48.0, -32)
	await _settle()
	var img_left := await _capture()

	cursor_torch.position = Vector2(sprite_cx + 48.0, -32)
	await _settle()
	var img_right := await _capture()

	world.set_normal_map_enabled(false)
	cursor_torch.position = Vector2(sprite_cx - 48.0, -32)
	await _settle()
	var img_off := await _capture()

	var l_half_under_left := _sample_lum(img_left, Rect2(sprite_cx - limb_band, -64, limb_band, 62))
	var r_half_under_left := _sample_lum(img_left, Rect2(sprite_cx, -64, limb_band, 62))
	var l_half_under_right := _sample_lum(img_right, Rect2(sprite_cx - limb_band, -64, limb_band, 62))
	var r_half_under_right := _sample_lum(img_right, Rect2(sprite_cx, -64, limb_band, 62))
	var l_edge_under_left := _sample_lum(img_left, Rect2(sprite_cx - body_hw, -60, 4.0, 48.0))
	var l_edge_under_right := _sample_lum(img_right, Rect2(sprite_cx - body_hw, -60, 4.0, 48.0))
	var r_edge_under_left := _sample_lum(img_left, Rect2(sprite_cx + body_hw - 4.0, -60, 4.0, 48.0))
	var r_edge_under_right := _sample_lum(img_right, Rect2(sprite_cx + body_hw - 4.0, -60, 4.0, 48.0))
	print("[%s] flip_h=false: left_torch(L=%.4f, R=%.4f | edge L=%.4f, R=%.4f) | right_torch(L=%.4f, R=%.4f | edge L=%.4f, R=%.4f)" % [
		anim_name,
		l_half_under_left, r_half_under_left, l_edge_under_left, r_edge_under_left,
		l_half_under_right, r_half_under_right, l_edge_under_right, r_edge_under_right
	])
	var contrast_left := l_half_under_left - r_half_under_left
	var contrast_right := l_half_under_right - r_half_under_right
	var rim_left_win := l_edge_under_left > r_edge_under_left
	check(contrast_left > 0.0 and rim_left_win,
		"[%s] flip_h=false: left torch strongly lights left-facing surface (L=%.4f, R=%.4f | edge L=%.4f > R=%.4f)" % [
			anim_name, l_half_under_left, r_half_under_left, l_edge_under_left, r_edge_under_left
		])
	var right_torch_rel_shift := (r_half_under_right - l_half_under_right) >= (r_half_under_left - l_half_under_left) - 0.05
	var right_edge_stays_lit := r_edge_under_right > 0.08
	check(right_torch_rel_shift and right_edge_stays_lit,
		"[%s] flip_h=false: right torch maintains right-side shading without inverting contrast" % anim_name)

	var diff_on_off := _mean_abs_diff(img_left, img_off, Rect2(-26, -68, 52, 68))
	print("[%s] Player normal ON vs OFF mean diff: %.4f" % [anim_name, diff_on_off])
	check(diff_on_off > 0.004, "[%s] Normal map alters lighting on Sakuya (diff=%.4f)" % [anim_name, diff_on_off])

	# Test B: Upper vs Lower torch Y polarity on Sakuya.
	world.set_normal_map_enabled(true)
	cursor_torch.position = Vector2(sprite_cx, -90)
	await _settle()
	var img_up := await _capture()
	cursor_torch.position = Vector2(sprite_cx, 14)
	await _settle()
	var img_down := await _capture()
	var top_lum_up := _sample_lum(img_up, Rect2(sprite_cx - 14.0, -64, 28, 26))
	var top_lum_down := _sample_lum(img_down, Rect2(sprite_cx - 14.0, -64, 28, 26))
	print("[%s] Y polarity: upper_torch(top=%.4f) vs lower_torch(top=%.4f)" % [anim_name, top_lum_up, top_lum_down])
	check(top_lum_up > top_lum_down,
		"[%s] Upper half brighter with upper torch (%.4f > %.4f)" % [anim_name, top_lum_up, top_lum_down])

	# Test C: flip_h = true (facing right) mirror consistency check:
	# Under mirror symmetry, (flip_h=false with left torch vs right torch) matches
	# (flip_h=true with right torch vs left torch) within tolerance!
	sprite.flip_h = true
	player.call("_snap_sprite_to_pixel_grid")
	var flip_cx: float = sprite.position.x - sprite.offset.x
	cursor_torch.position = Vector2(flip_cx - 48.0, -32)
	await _settle()
	var img_flip_left := await _capture()
	cursor_torch.position = Vector2(flip_cx + 48.0, -32)
	await _settle()
	var img_flip_right := await _capture()
	var unflip_l := _sample_lum(img_left, Rect2(sprite_cx - 18.0, -64, 36, 62))
	var unflip_r := _sample_lum(img_right, Rect2(sprite_cx - 18.0, -64, 36, 62))
	var flip_l := _sample_lum(img_flip_left, Rect2(flip_cx - 18.0, -64, 36, 62))
	var flip_r := _sample_lum(img_flip_right, Rect2(flip_cx - 18.0, -64, 36, 62))
	var unflip_delta := unflip_l - unflip_r
	var flip_delta := flip_r - flip_l
	print("[%s] Mirror symmetry test: unflip(L-R=%.4f, %s) vs flip(R-L=%.4f, %s)" % [
		anim_name, unflip_delta, "left>right" if unflip_delta > 0.0 else "right>left",
		flip_delta, "right>left" if flip_delta > 0.0 else "left>right"
	])
	check(absf(unflip_delta - flip_delta) < 0.065 and (unflip_delta * flip_delta > 0.0 or absf(unflip_delta) < 0.02),
		"[%s] Normal X lighting reverses symmetrically under flip_h (unflip L-R=%.4f, flip R-L=%.4f)" % [
			anim_name, unflip_delta, flip_delta
		])

	var fourth_panel: Image = img_flip_right
	if check_outline_diff and smat != null:
		sprite.flip_h = false
		player.call("_snap_sprite_to_pixel_grid")
		cursor_torch.position = Vector2(-48, -32)
		smat.set_shader_parameter("outline_enabled", false)
		await _settle()
		var img_no_outline := await _capture()
		var outline_diff := _mean_abs_diff(img_left, img_no_outline, Rect2(-26, -68, 52, 68))
		print("[%s] Outline shader ON vs OFF mean diff: %.4f" % [anim_name, outline_diff])
		check(outline_diff > 0.001, "[%s] Godot outline shader draws silhouette outline (diff=%.4f)" % [anim_name, outline_diff])
		smat.set_shader_parameter("outline_enabled", true)
		fourth_panel = img_no_outline

	# Save 4-panel comparison image.
	var w := img_left.get_width()
	var h := img_left.get_height()
	var cx := w / 2
	var cy := h / 2
	var cw := mini(260, w)
	var ch := mini(260, h)
	var crop_rect := Rect2i(cx - cw / 2, cy - ch / 2, cw, ch)
	var panels := [img_left, img_right, img_off, fourth_panel]
	var out_img := Image.create(cw * panels.size(), ch, false, Image.FORMAT_RGBA8)
	for idx in range(panels.size()):
		var pimg: Image = panels[idx]
		pimg.convert(Image.FORMAT_RGBA8)
		out_img.blit_rect(pimg, crop_rect, Vector2i(idx * cw, 0))
	out_img.save_png(output_dir.path_join(out_filename))


func _physics_steps(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _send_key_action(action_name: StringName, keycode: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	if pressed:
		Input.action_press(action_name)
	else:
		Input.action_release(action_name)


func _settle() -> void:
	for _i in range(4):
		await process_frame


func _capture() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _world_rect_to_screen(rect_world: Rect2) -> Rect2i:
	var xform := world.get_viewport().get_canvas_transform()
	var tl := xform * rect_world.position
	var br := xform * (rect_world.position + rect_world.size)
	var vp := root.size
	var x0 := clampi(int(floor(minf(tl.x, br.x))), 0, vp.x - 1)
	var y0 := clampi(int(floor(minf(tl.y, br.y))), 0, vp.y - 1)
	var x1 := clampi(int(ceil(maxf(tl.x, br.x))), x0 + 1, vp.x)
	var y1 := clampi(int(ceil(maxf(tl.y, br.y))), y0 + 1, vp.y)
	return Rect2i(x0, y0, x1 - x0, y1 - y0)


func _sample_lum(img: Image, rect_world: Rect2) -> float:
	var r := _world_rect_to_screen(rect_world)
	var total := 0.0
	var count := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := img.get_pixel(x, y)
			total += 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			count += 1
	return total / maxf(float(count), 1.0)


func _mean_abs_diff(a: Image, b: Image, rect_world: Rect2) -> float:
	var r := _world_rect_to_screen(rect_world)
	var total := 0.0
	var count := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			total += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0
			count += 1
	return total / maxf(float(count), 1.0)
