extends SceneTree

var checks := 0
var failures := 0
var room: Node2D
var actor: CharacterBody2D


func _initialize() -> void:
	call_deferred(&"_run")


func check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error(label)


func frames(count: int) -> void:
	for _frame in range(count):
		await physics_frame


func _release_inputs() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "jump", "dash", "attack", "parry"]:
		Input.action_release(action)


func _make_box(center: Vector2, box_size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = box_size
	shape.shape = rect
	body.add_child(shape)
	body.position = center
	room.add_child(body)
	return body


func _clear_obstacles(obstacles: Array[Node]) -> void:
	for node in obstacles:
		if is_instance_valid(node):
			node.queue_free()
	obstacles.clear()
	await frames(2)


func _reset_actor(pos: Vector2, grounded: bool = true) -> void:
	_release_inputs()
	actor.global_position = pos
	actor.velocity = Vector2.ZERO
	actor.is_dashing = false
	actor.dash_timer = 0.0
	actor.dash_time_left = actor.dash_capacity
	actor.dash_buffer_timer = 0.0
	actor.jump_buffer_timer = 0.0
	actor._step_visual_offset_y = 0.0
	actor._step_visual_start_y = 0.0
	actor._step_visual_elapsed = 0.0
	actor.set_process(true)
	actor.set_physics_process(true)
	if grounded:
		await frames(4)


func _run() -> void:
	room = Node2D.new()
	root.add_child(room)
	current_scene = room

	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false

	# 基础地面：顶面在 y = 0，覆盖足够宽的水平范围。
	_make_box(Vector2(0.0, 32.0), Vector2(3000.0, 64.0))

	actor = preload("res://player/player.tscn").instantiate() as CharacterBody2D
	actor.use_classic_skin = false
	room.add_child(actor)
	actor.get_node("BasicAttack").set_physics_process(false)
	await frames(3)

	var obstacles: Array[Node] = []

	# 1. 小于半格（4px）台阶向右自动走上去。
	await _reset_actor(Vector2(-60.0, 0.0))
	obstacles.append(_make_box(Vector2(40.0, -2.0), Vector2(80.0, 4.0)))
	await frames(2)
	Input.action_press("move_right")
	await frames(20)
	_release_inputs()
	check(absf(actor.global_position.y - (-4.0)) < 0.1 and actor.global_position.x > 0.0 and actor.is_on_floor(),
		"4px small step to the right auto-climbs onto y = -4 (got pos=%s, floor=%s)" % [actor.global_position, actor.is_on_floor()])
	await _clear_obstacles(obstacles)

	# 2. 贴图碰撞差（10.67px）台阶向左自动走上去。
	await _reset_actor(Vector2(60.0, 0.0))
	obstacles.append(_make_box(Vector2(-40.0, -5.335), Vector2(80.0, 10.67)))
	await frames(2)
	Input.action_press("move_left")
	await frames(20)
	_release_inputs()
	check(absf(actor.global_position.y - (-10.67)) < 0.15 and actor.global_position.x < 0.0 and actor.is_on_floor(),
		"10.67px tileset gap step to the left auto-climbs onto y = -10.67")
	await _clear_obstacles(obstacles)

	# 3. 恰好半格高（16px）向右自动走上去：逻辑位置瞬移 + 视觉 1~2 帧线性插值。
	await _reset_actor(Vector2(-24.0, 0.0))
	obstacles.append(_make_box(Vector2(40.0, -8.0), Vector2(80.0, 16.0)))
	await frames(2)
	actor.set_process(false)
	actor._snap_sprite_to_pixel_grid()
	var sprite := actor.get_node("Sprite") as Sprite2D
	var pre_step_sprite_y := sprite.global_position.y + sprite.offset.y
	Input.action_press("move_right")
	var climbed_step := false
	for _tick in range(25):
		await physics_frame
		if actor.global_position.y <= -15.5:
			climbed_step = true
			break
	_release_inputs()
	check(climbed_step, "16px exact half-tile step climbs immediately on contact")
	check(absf(actor.global_position.y - (-16.0)) < 0.1,
		"logical global_position.y teleports immediately to -16.0 (got %.3f)" % actor.global_position.y)
	var expected_hurtbox_y: float = -16.0 + actor.hurtbox.position.y
	check(absf(actor.hurtbox.global_position.y - expected_hurtbox_y) < 0.1,
		"hurtbox.global_position.y teleports immediately with player (got %.3f)" % actor.hurtbox.global_position.y)
	check(actor.is_on_floor() and not actor.is_on_wall() and actor.velocity.x > 0.0,
		"player stays grounded, unblocked, and keeps horizontal velocity after step-up")
	check(absf(actor._step_visual_offset_y - 16.0) < 0.1 and absf(sprite.global_position.y + sprite.offset.y - pre_step_sprite_y) < 1.5,
		"immediately after logical teleport, sprite stays near pre-step visual height")

	var dt := 1.0 / 60.0
	var start_offset: float = actor._step_visual_offset_y
	actor._process(dt)
	var expected_f1 := lerpf(start_offset, 0.0, clampf(dt / actor.step_up_visual_duration, 0.0, 1.0))
	# 动画带有逐帧偏移，检查实际绘制位置。
	var drawn_y := sprite.global_position.y + sprite.offset.y
	var final_sprite_y: float = roundf(actor.global_position.y + actor._sprite_offset.y + sprite.offset.y)
	check(absf(actor._step_visual_offset_y - expected_f1) < 0.01
		and drawn_y > final_sprite_y and drawn_y < pre_step_sprite_y,
		"frame 1 interpolates sprite linearly upward")

	actor._process(dt)
	var expected_f2 := lerpf(start_offset, 0.0, clampf((dt * 2.0) / actor.step_up_visual_duration, 0.0, 1.0))
	check(absf(actor._step_visual_offset_y - expected_f2) < 0.01
		and actor._step_visual_offset_y < expected_f1 and actor._step_visual_offset_y > 0.0,
		"frame 2 continues linear interpolation before converging")

	actor._process(dt)
	drawn_y = sprite.global_position.y + sprite.offset.y
	check(is_zero_approx(actor._step_visual_offset_y) and is_equal_approx(drawn_y, final_sprite_y),
		"frame 3 completes visual interpolation onto %.1f (got %.3f)" % [final_sprite_y, drawn_y])
	await _clear_obstacles(obstacles)

	# 4. 大于半格高（17px、24px、32px）均不得自动走上去，必须跳跃。
	for tall_height in [17.0, 24.0, 32.0]:
		await _reset_actor(Vector2(-24.0, 0.0))
		obstacles.append(_make_box(Vector2(40.0, -tall_height * 0.5), Vector2(80.0, tall_height)))
		await frames(2)
		Input.action_press("move_right")
		await frames(20)
		_release_inputs()
		check(absf(actor.global_position.y) < 0.1 and actor.global_position.x < -7.5,
			"%.1fpx ledge (> 16px) does not auto-climb" % tall_height)
		await _clear_obstacles(obstacles)

	# 5. 低矮天花板阻挡上台阶（台阶顶面上方仅留 48px 净空，小于角色 56px 身高）。
	await _reset_actor(Vector2(-24.0, 0.0))
	obstacles.append(_make_box(Vector2(40.0, -8.0), Vector2(80.0, 16.0)))
	obstacles.append(_make_box(Vector2(40.0, -80.0), Vector2(80.0, 32.0))) # 底面在 y = -64，距台阶顶 y = -16 仅 48px。
	await frames(2)
	Input.action_press("move_right")
	await frames(20)
	_release_inputs()
	check(absf(actor.global_position.y) < 0.1 and actor.global_position.x < -7.5,
		"low ceiling with insufficient headroom blocks 16px step-up")
	await _clear_obstacles(obstacles)

	# 6. 空中水平移动碰撞 16px 台阶时不得瞬移走上去。
	await _reset_actor(Vector2(-24.0, -24.0), false)
	obstacles.append(_make_box(Vector2(40.0, -8.0), Vector2(80.0, 16.0)))
	await frames(1)
	actor.velocity = Vector2(340.0, 20.0)
	Input.action_press("move_right")
	await physics_frame
	_release_inputs()
	check(not actor.is_on_floor() and actor.global_position.y > -25.0 and actor.global_position.x < -7.5,
		"airborne player hitting a 16px step does not auto-step")
	await _clear_obstacles(obstacles)

	# 7. 地面水平冲刺直接跨过 16px 台阶不卡顿。
	await _reset_actor(Vector2(-32.0, 0.0))
	obstacles.append(_make_box(Vector2(40.0, -8.0), Vector2(80.0, 16.0)))
	await frames(2)
	Input.action_press("move_right")
	Input.action_press("dash")
	await frames(10)
	_release_inputs()
	check(absf(actor.global_position.y - (-16.0)) < 0.1 and actor.global_position.x > 0.0,
		"grounded horizontal dash crosses 16px step smoothly (got pos=%s)" % actor.global_position)
	await _clear_obstacles(obstacles)

	print("STEP UP TESTS: %d checks, %d failures" % [checks, failures])
	room.queue_free()
	await frames(1)
	quit(0 if failures == 0 else 1)
