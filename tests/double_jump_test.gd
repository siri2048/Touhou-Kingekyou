extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _send_jump(pressed: bool, echo: bool = false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_SPACE
	ev.physical_keycode = KEY_SPACE
	ev.pressed = pressed
	ev.echo = echo
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	if pressed:
		Input.action_press(&"jump")
	else:
		Input.action_release(&"jump")


func run() -> void:
	await _test_skin(false)
	await _test_skin(true)
	print("DOUBLE JUMP: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _test_skin(classic: bool) -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	var player := world.get_node("Player") as CharacterBody2D
	player.use_classic_skin = classic
	root.add_child(world)
	current_scene = world
	root.get_node("Juice").hitstop_enabled = false

	var anim_player := player.get_node("AnimationPlayer") as AnimationPlayer
	anim_player.play(&"idle")
	anim_player.advance(0.0)
	player._snap_sprite_to_pixel_grid()
	var sprite := player.get_node("Sprite") as Sprite2D
	var texture := sprite.texture as CanvasTexture
	var visible_pixels := texture.diffuse_texture.get_image().get_region(Rect2i(sprite.region_rect)).get_used_rect()
	var local_bottom := sprite.offset.y + visible_pixels.end.y - sprite.region_rect.size.y * 0.5
	var feet_y := sprite.to_global(Vector2(0.0, local_bottom)).y
	check(absf(visible_pixels.size.y * sprite.global_scale.y - 64.0) < 0.01
		and absf(feet_y - player.global_position.y) <= 0.5,
		"standing skin has 64px visible height and aligned feet (classic=%s, clip=%s, pixels=%s, scale=%s, foot offset=%s)"
		% [classic, anim_player.current_animation, visible_pixels, sprite.global_scale, feet_y - player.global_position.y])
	check(player.get_node("LifeHudAnchor").position.y == -68.0,
		"life indicator fits the standing height (classic=%s)" % classic)
	await physics_frame
	await physics_frame
	for _i in range(20):
		if player.is_on_floor():
			break
		await physics_frame

	check(player.is_on_floor() and player.air_jumps_left == player.max_air_jumps,
		"player starts grounded with full air_jumps_left")

	# 1. 地面起跳保留 1 次二段跳
	_send_jump(true)
	await physics_frame
	check(not player.is_on_floor() and player.velocity.y < 0.0 and player.air_jumps_left == 1,
		"ground jump launches upward and keeps air_jumps_left == 1")

	# 按住不放时的 echo 事件不能消耗二段跳
	_send_jump(true, true)
	await physics_frame
	check(player.air_jumps_left == 1, "echo jump event does not consume double jump")

	# 提前松键触发一次跳跃截断，进入下落
	_send_jump(false)
	for _i in range(30):
		await physics_frame
		if player.velocity.y > 40.0:
			break
	check(not player.is_on_floor() and player.velocity.y > 0.0 and player.air_jumps_left == 1,
		"player falls with double jump still available")

	# 2. 空中二段跳：速度、动画与次数扣减
	_send_jump(true)
	await physics_frame
	var expected_vy: float = player.jump_velocity * player.double_jump_velocity_scale
	check(player.air_jumps_left == 0 and player.velocity.y < 0.0
		and absf(player.velocity.y - expected_vy) < 40.0 and player.can_cut_jump,
		"midair jump applies double_jump_velocity_scale, enables cut, and consumes air jump")
	var expected_clip := &"jump_start" if classic else &"jump_rise"
	check(anim_player.current_animation == expected_clip,
		"double jump uses %s (classic=%s)" % [expected_clip, classic])

	# 3. 二段跳同样支持提前松键截断
	var pre_cut_vy := player.velocity.y
	var rel := InputEventKey.new()
	rel.keycode = KEY_SPACE
	rel.physical_keycode = KEY_SPACE
	rel.pressed = false
	Input.parse_input_event(rel)
	await physics_frame
	await physics_frame
	Input.action_release(&"jump")
	check(player.velocity.y > pre_cut_vy * player.jump_cut - 30.0 and not player.can_cut_jump,
		"early release cuts double jump upward velocity")

	# 4. 次数耗尽后空中再按跳跃不能触发三段跳
	for _i in range(30):
		await physics_frame
		if player.velocity.y > 40.0:
			break
	var vy_before_third := player.velocity.y
	_send_jump(true)
	await physics_frame
	_send_jump(false)
	check(player.velocity.y >= vy_before_third and player.air_jumps_left == 0,
		"cannot triple jump once air_jumps_left reaches 0")

	# 5. 落地后重置二段跳次数
	for _i in range(120):
		await physics_frame
		if player.is_on_floor():
			break
	check(player.is_on_floor() and player.air_jumps_left == player.max_air_jumps,
		"landing restores air_jumps_left")

	# 6. max_air_jumps = 0 禁用空中跳
	player.max_air_jumps = 0
	_send_jump(true)
	await physics_frame
	_send_jump(false)
	for _i in range(30):
		await physics_frame
		if player.velocity.y > 40.0:
			break
	var vy_no_air := player.velocity.y
	_send_jump(true)
	await physics_frame
	_send_jump(false)
	check(player.velocity.y >= vy_no_air and player.air_jumps_left == 0,
		"max_air_jumps = 0 disables double jump")

	world.queue_free()
	await process_frame
