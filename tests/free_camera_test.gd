extends SceneTree

const CampaignSave := preload("res://common/campaign_save.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _send_key(keycode: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _send_mouse_button(button: MouseButton, pressed: bool, pos: Vector2 = Vector2(320, 320)) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = pos
	root.push_input(ev, true)


func _send_mouse_motion(relative: Vector2, pos: Vector2 = Vector2(320, 320)) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = relative
	ev.position = pos
	root.push_input(ev, true)


func _visible_playfield(world: Node2D) -> Rect2:
	var frame := world.get_node("ScreenLayout/Columns/Playfield") as Control
	var rect := root.get_visible_rect()
	if frame.is_visible_in_tree():
		rect = rect.intersection(frame.get_global_rect())
	return root.get_canvas_transform().affine_inverse() * rect


func _wall_rect(world: Node2D, path: NodePath) -> Rect2:
	var collider := world.get_node(path) as CollisionShape2D
	return collider.global_transform * collider.shape.get_rect()


func _check_follow_bounds(world: Node2D, camera: Camera2D, player: CharacterBody2D) -> void:
	player.set_physics_process(false)
	var right_wall := world.get_node("StaticBody2D2/CollisionShape2D") as CollisionShape2D
	right_wall.position.x = 640.0
	var start_y := _visible_playfield(world).get_center().y
	var half_zone := camera.get_viewport_rect().size.y * 0.1 / camera.zoom.y
	player.position = Vector2(190.0, start_y - half_zone * 0.75)
	camera._process(0.15)
	var center := _visible_playfield(world).get_center()
	check(is_equal_approx(center.x, player.position.x) and is_equal_approx(center.y, start_y),
		"camera centers horizontally and holds Y inside the vertical dead zone")

	player.position.y = start_y - half_zone - 100.0
	camera._process(0.05)
	var moving_y := _visible_playfield(world).get_center().y
	check(moving_y < start_y and moving_y > start_y - 100.0, "camera eases upward outside the dead zone")
	for _frame in range(60):
		camera._process(1.0 / 60.0)
	check(is_equal_approx(_visible_playfield(world).get_center().y, start_y - 100.0),
		"vertical easing settles at the dead zone edge")
	player.position.y = start_y + half_zone + 100.0
	camera._process(0.05)
	moving_y = _visible_playfield(world).get_center().y
	check(moving_y > start_y - 100.0 and moving_y < start_y + 100.0,
		"camera eases downward outside the dead zone")

	player.position.x = -300.0
	camera._process(0.0)
	check(is_equal_approx(_visible_playfield(world).position.x, -320.0),
		"left air wall limits the visible edge")
	player.position.x = 940.0
	camera._process(0.0)
	check(is_equal_approx(_visible_playfield(world).end.x, 960.0),
		"moving the right air wall moves the visible limit")
	var juice := root.get_node("Juice")
	paused = true
	juice.shake(12.0, 0.2, Vector2.RIGHT)
	juice._tick_shake(0.012)
	check(camera.offset.x > 0.0 and _visible_playfield(world).end.x <= 960.001,
		"outward shake keeps the view inside the right wall during hitstop")
	juice.reset_feedback()
	paused = false

	# 等宽固定房间（如 640px 宽主场景与 Boss 房）应保留横向震屏，不被边界限位抵消。
	right_wall.position.x = 0.0
	player.position.x = 0.0
	camera._process(0.0)
	var fixed_center_x := _visible_playfield(world).get_center().x
	juice.shake(5.8, 0.24, Vector2.RIGHT)
	juice._tick_shake(0.012)
	var shaken_center_x := _visible_playfield(world).get_center().x
	check(absf(shaken_center_x - fixed_center_x) > 2.5,
		"horizontal shake visibly shifts the view inside fixed-width arenas (delta=%.2f)" % (shaken_center_x - fixed_center_x))
	juice.reset_feedback()

	right_wall.position.x = -192.0
	player.position.x = 100.0
	camera._process(0.0)
	var screen_layout := world.get_node("ScreenLayout") as CanvasLayer
	screen_layout.hide()
	var rect := _visible_playfield(world)
	check(camera.zoom.x > 1.0 and is_equal_approx(rect.position.x, -320.0)
		and is_equal_approx(rect.end.x, 128.0), "narrow walls fit the full view with the HUD hidden")


func _check_guarded_door() -> void:
	CampaignSave.open_stage(self, 0)
	await scene_changed
	var world: Node2D = current_scene.active_stage
	await process_frame
	var camera := world.get_node("Camera2D") as Camera2D
	var player := world.get_node("Player") as CharacterBody2D
	player.set_physics_process(false)
	var shaft_rect := _visible_playfield(world)
	var shaft_left := _wall_rect(world, ^"StaticBody2D/CollisionShape2D").end.x
	var shaft_right := _wall_rect(world, ^"StaticBody2D2/CollisionShape2D").position.x
	check(shaft_rect.position.x >= shaft_left - 0.001 and is_equal_approx(shaft_rect.end.x, shaft_right),
		"level one's right wall bounds the initial shaft")
	world.set("_door_guards_remaining", 0)
	player.global_position = world.get_node("GuardedDoor").global_position
	check(world._can_use_door(), "the guarded door is available once its guards are defeated")
	world._teleport_player(world.get_node("GuardedDoorArrival").global_position)
	var arrival_rect := _visible_playfield(world)
	var arrival_left := _wall_rect(world, ^"StaticBody2D6/CollisionShape2D").end.x
	check(is_equal_approx(arrival_rect.position.x, arrival_left)
		and is_equal_approx(arrival_rect.get_center().y, player.global_position.y),
		"teleport immediately applies the arrival room framing")
	player.position = Vector2(3900.0, 1120.0)
	camera._process(0.0)
	check(is_equal_approx(_visible_playfield(world).get_center().x, player.position.x),
		"camera follows the east passage past the room's wall opening")
	player.position.x = 4220.0
	camera._process(0.0)
	var right_edge := _visible_playfield(world).end.x
	var east_wall := _wall_rect(world, ^"StaticBody2D5/CollisionShape2D").position.x
	check(is_equal_approx(right_edge, east_wall), "the east passage camera stops at StaticBody2D5")
	var wall := StaticBody2D.new()
	wall.position = Vector2(4310.0, 1120.0)
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(20.0, 200.0)
	collider.shape = shape
	wall.add_child(collider)
	world.add_child(wall)
	camera._process(0.0)
	check(is_equal_approx(_visible_playfield(world).end.x, 4300.0),
		"a newly added static body becomes the nearest wall automatically")
	collider.disabled = true
	camera._process(0.0)
	check(is_equal_approx(_visible_playfield(world).end.x, east_wall),
		"a disabled collision shape releases the camera limit")
	collider.disabled = false
	wall.free()
	camera._process(0.0)
	check(is_equal_approx(_visible_playfield(world).end.x, east_wall),
		"removing the static body restores the original wall limit")
	player.position = Vector2(3800.0, 350.0)
	camera._process(0.0)
	var high_wall := _wall_rect(world, ^"StaticBody2D4/CollisionShape2D").position.x
	check(is_equal_approx(_visible_playfield(world).end.x, high_wall),
		"the higher passage uses its nearer static wall")
	_check_lower_passage(world, camera, player)
	await _check_shaft_opening(world, camera, player)


func _check_shaft_opening(world: Node2D, camera: Camera2D, player: CharacterBody2D) -> void:
	# 从第二根竖井右侧落向火把通道，使用实际碰撞确认落地。
	world.set_process(false)
	world._teleport_player(Vector2(3796, 350))
	player.set_physics_process(true)
	player.velocity.y = player.max_fall_speed
	var shaft := _visible_playfield(world)
	var drift := 0.0
	for frame in range(120):
		await physics_frame
		camera._process(0.0)
		var view := _visible_playfield(world)
		drift = maxf(drift, absf(view.get_center().x - shaft.get_center().x))
		if player.is_on_floor() and player.position.y > 1000.0:
			break
	player.set_physics_process(false)
	check(player.is_on_floor() and player.position.y > 1000.0 and drift < 0.01,
		"the shaft holds horizontal framing through landing (drift %.1f)" % drift)
	for frame in range(30):
		camera._process(1.0 / 60.0)
	check(is_equal_approx(_visible_playfield(world).get_center().x, shaft.get_center().x),
		"standing at the landing point does not start a camera pan")

	var previous_x := shaft.get_center().x
	var east_wall := _wall_rect(world, ^"StaticBody2D5/CollisionShape2D").position.x
	var largest_step := 0.0
	var reversed := false
	for distance: int in [96, -96, 320, -320]:
		var step := 4 * signi(distance)
		for frame in range(0, absi(distance), 4):
			player.position.x += step
			camera._process(1.0 / 60.0)
			var center_x := _visible_playfield(world).get_center().x
			largest_step = maxf(largest_step, absf(center_x - previous_x))
			reversed = reversed or (center_x - previous_x) * step < -0.01
			previous_x = center_x
		if distance == 320:
			check(is_equal_approx(_visible_playfield(world).end.x, east_wall), "the passage still reaches the east wall")
		elif step < 0:
			check(is_equal_approx(previous_x, shaft.get_center().x), "walking back restores the landing view")
		else:
			check(previous_x > shaft.get_center().x, "walking right opens the corridor after landing")
	check(not reversed and largest_step <= 9.0,
		"horizontal motion pans toward the passage without snapping (largest step %.1f)" % largest_step)
	world._teleport_player(Vector2(3900, 1120))
	check(is_equal_approx(_visible_playfield(world).get_center().x, player.position.x),
		"teleporting clears the previous landing point")


func _check_lower_passage(world: Node2D, camera: Camera2D, player: CharacterBody2D) -> void:
	var tile_center := Vector2(114.5, 151.5) * 32.0
	world._teleport_player(tile_center)
	var previous_x := _visible_playfield(world).get_center().x
	var largest_step := 0.0
	var tracking_error := 0.0
	for x in range(int(tile_center.x), 3100, -8):
		player.position.x = x
		camera._process(0.0)
		var center_x := _visible_playfield(world).get_center().x
		largest_step = maxf(largest_step, absf(center_x - previous_x))
		tracking_error = maxf(tracking_error, absf(center_x - player.position.x))
		previous_x = center_x
	check(tracking_error < 0.01 and largest_step <= 8.01,
		"lower passage tracks left from tile (114, 151) (error %.1f, largest step %.1f)"
		% [tracking_error, largest_step])

	player.position.x = 2020.0
	camera._process(0.0)
	var lower_left := _wall_rect(world, ^"StaticBody2D9/CollisionShape2D").end.x
	check(is_equal_approx(_visible_playfield(world).position.x, lower_left),
		"lower passage camera still stops at the actual left wall")
	player.position.x = 4520.0
	camera._process(0.0)
	var lower_right := _wall_rect(world, ^"StaticBody2D7/CollisionShape2D").position.x
	check(is_equal_approx(_visible_playfield(world).end.x, lower_right),
		"lower passage camera still stops at the actual right wall")

	world._teleport_player(Vector2(112.5, 149.5) * 32.0)
	var ceiling := _wall_rect(world, ^"StaticBody2D8/CollisionShape2D").end.y
	var top := _visible_playfield(world).position.y
	check(is_equal_approx(top, ceiling),
		"the view at tile (112, 149) stops at the lower passage ceiling (top %.1f, wall %.1f)" % [top, ceiling])
	camera.set_feedback_offset(Vector2(0.0, -12.0))
	check(is_equal_approx(_visible_playfield(world).position.y, ceiling),
		"upward shake keeps the view below the lower passage ceiling")
	camera.set_feedback_offset(Vector2.ZERO)
	player.position.y += 700.0
	camera._process(0.2)
	check(_visible_playfield(world).position.y > ceiling + 100.0,
		"the camera follows the player down into the lower passage")


func _check_level_two_camera() -> void:
	CampaignSave.open_stage(self, 1)
	await scene_changed
	var world: Node2D = current_scene.active_stage
	var camera := world.get_node(^"Camera2D") as Camera2D
	var player := world.get_node(^"Player") as CharacterBody2D
	var spawn_y := player.position.y
	player.set_physics_process(false)
	await process_frame

	var left := _wall_rect(world, ^"StaticBody2D3/CollisionShape2D").end.x
	var right := _wall_rect(world, ^"StaticBody2D9/StaticBody2D/CollisionShape2D").position.x
	var ceiling := _wall_rect(world, ^"StaticBody2D2/CollisionShape2D").end.y
	var floor := _wall_rect(world, ^"StaticBody2D4/CollisionShape2D").position.y
	var view := _visible_playfield(world)
	check(is_equal_approx(view.get_center().y, spawn_y),
		"level two centers Y on its start position (center %.1f, spawn %.1f)" % [view.get_center().y, spawn_y])
	check(is_equal_approx(view.end.x, right) and view.position.y > ceiling,
		"level two starts inside the right wall with space below the ceiling limit")

	player.position = Vector2(5104.0, 720.0)
	camera._process(0.5)
	view = _visible_playfield(world)
	check(is_equal_approx(view.get_center().x, player.global_position.x) and view.has_point(player.global_position),
		"level two follows into the right-hand shaft")

	player.position = Vector2(3800.0, 1370.0)
	camera._process(0.5)
	view = _visible_playfield(world)
	check(is_equal_approx(view.get_center().x, player.global_position.x) and view.has_point(player.global_position),
		"level two follows across the middle passage")

	player.position = Vector2(2380.0, -780.0)
	camera._snap_follow_y()
	view = _visible_playfield(world)
	check(is_equal_approx(view.position.x, left) and is_equal_approx(view.position.y, ceiling),
		"level two honors the left wall and ceiling in the upper room")

	player.position = Vector2(2440.0, 3640.0)
	camera._snap_follow_y()
	view = _visible_playfield(world)
	check(is_equal_approx(view.end.y, floor),
		"level two stops at the lower air wall (edge %.1f, wall %.1f)" % [view.end.y, floor])
	camera.set_feedback_offset(Vector2(0.0, 12.0))
	check(is_equal_approx(_visible_playfield(world).end.y, floor),
		"level two stays above the lower air wall during downward shake")
	camera.set_feedback_offset(Vector2.ZERO)


func _run() -> void:
	var world := preload("res://ui/main.tscn").instantiate() as Node2D
	# 纵向死区和自由视角的通用测试在顶墙限位之外运行。
	var ceiling := world.get_node(^"CeilingBoundary") as StaticBody2D
	ceiling.position.y -= 900.0
	root.add_child(world)
	current_scene = world
	await physics_frame
	await process_frame

	var camera := world.get_node("Camera2D") as Camera2D
	var player := world.get_node("Player") as CharacterBody2D
	var basic_attack := player.get_node("BasicAttack")
	var time_arts := player.get_node("TimeArts")

	check(not camera.is_free_camera, "starts in player follow mode")
	check(camera._hint_layer != null and not camera._hint_layer.visible, "free camera hint is hidden initially")
	check(player.is_physics_processing() and player.is_processing_input()
		and basic_attack.is_physics_processing() and time_arts.is_physics_processing(),
		"player controls are active initially")

	var start_cam_y := camera.global_position.y
	player.position.y = -240.0
	camera._process(0.2)
	check(camera.global_position.y < start_cam_y - 20.0, "follow mode tracks player vertically")

	_send_key(KEY_9, true)
	_send_key(KEY_9, false)
	await process_frame
	check(camera.is_free_camera, "key 9 switches to free camera")
	check(camera._hint_layer.visible, "free camera hint shows when active")
	check(not player.is_physics_processing() and not player.is_processing_input()
		and not basic_attack.is_physics_processing() and not time_arts.is_physics_processing(),
		"player controls are suspended in free camera mode")

	var cam_before_player_move := camera.global_position
	player.position.y = -400.0
	camera._process(0.2)
	check(camera.global_position.is_equal_approx(cam_before_player_move),
		"free camera ignores target movement")

	var drag_start := camera.global_position
	_send_mouse_button(MOUSE_BUTTON_LEFT, true, Vector2(320.0, 320.0))
	_send_mouse_motion(Vector2(40.0, -24.0), Vector2(360.0, 296.0))
	_send_mouse_button(MOUSE_BUTTON_LEFT, false, Vector2(360.0, 296.0))
	check(camera.global_position.is_equal_approx(drag_start - Vector2(40.0, -24.0) / camera.zoom),
		"mouse drag pans free camera (got %s expected %s)" % [camera.global_position, drag_start - Vector2(40.0, -24.0) / camera.zoom])

	_send_mouse_button(MOUSE_BUTTON_WHEEL_UP, true)
	check(camera.zoom.x > 1.0, "mouse wheel up zooms in")
	for _i in range(40):
		_send_mouse_button(MOUSE_BUTTON_WHEEL_UP, true)
	check(is_equal_approx(camera.zoom.x, camera.max_zoom), "zoom in clamps to max_zoom")
	for _i in range(60):
		_send_mouse_button(MOUSE_BUTTON_WHEEL_DOWN, true)
	check(is_equal_approx(camera.zoom.x, camera.min_zoom), "zoom out clamps to min_zoom")

	var pan_start := camera.global_position
	var player_pos := player.global_position
	_send_key(KEY_D, true)
	_send_key(KEY_W, true)
	camera._process(0.2)
	_send_key(KEY_D, false)
	_send_key(KEY_W, false)
	check(camera.global_position.x > pan_start.x + 10.0 and camera.global_position.y < pan_start.y - 10.0,
		"WASD pans free camera")
	check(player.global_position.is_equal_approx(player_pos),
		"WASD panning in free camera does not move player")

	_send_key(KEY_KP_9, true)
	_send_key(KEY_KP_9, false)
	check(not camera.is_free_camera, "numpad 9 switches back to follow mode")
	check(not camera._hint_layer.visible, "free camera hint hides on exit")
	check(camera.zoom.is_equal_approx(Vector2.ONE), "follow zoom is restored")
	check(is_equal_approx(camera.global_position.x, 0.0)
		and is_equal_approx(camera.global_position.y, roundf(player.global_position.y)),
		"camera snaps back to player follow coordinates")
	check(player.is_physics_processing() and player.is_processing_input()
		and basic_attack.is_physics_processing() and time_arts.is_physics_processing(),
		"player controls are restored after exiting free camera")

	_check_follow_bounds(world, camera, player)
	world.queue_free()
	await process_frame
	await _check_guarded_door()
	await _check_level_two_camera()
	print("FREE CAMERA: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
