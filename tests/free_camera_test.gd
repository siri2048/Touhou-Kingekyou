extends SceneTree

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


func _run() -> void:
	var world := preload("res://ui/main.tscn").instantiate() as Node2D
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

	print("FREE CAMERA: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
