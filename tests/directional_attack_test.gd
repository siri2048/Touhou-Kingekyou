extends SceneTree

var checks := 0
var failures := 0
var actor: CharacterBody2D
var attack: BasicAttack

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func release_movement() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(action)

func reset() -> void:
	release_movement()
	actor.is_dashing = false
	attack.cancel_attack()
	attack._vertical_recovery_left = 0.0
	actor.get_node("Sprite").flip_h = true

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false
	var inputs := root.get_node("InputBuffer")
	inputs.preinput_window = 0.1
	actor = world.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.position = Vector2(0, -2000)
	attack = actor.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	attack.attack_buffer = 0.04
	attack.attack_windup = 0.0
	attack.attack_recovery = 0.0
	# 此文件专测方向，限频时序由独立测试覆盖。
	attack.vertical_attack_interval = 0.0
	# 空中横移时仍可瞄准上下，所有攻击记录按键时的方向。
	for direction in [Vector2.UP, Vector2.DOWN]:
		reset()
		Input.action_press("move_up" if direction.y < 0 else "move_down")
		attack.request_attack()
		release_movement()
		attack.advance_combat(0.041)
		check(attack.attack_direction == direction and attack.current_step == 1, "空中竖向输入在缓冲后正确出刀")
		for i in range(8):
			attack.advance_combat(attack.frame_duration * 3)
			Input.action_press("move_up" if direction.y < 0 else "move_down")
			attack.request_attack()
			release_movement()
			attack.advance_combat(attack.frame_duration * 2)
			check(attack.current_step == 1 and not attack.knives_in_flight, "竖向刷键始终重复第一段")
		Input.action_press("move_right")
		Input.action_press("move_up" if direction.y < 0 else "move_down")
		check(attack.capture_attack_direction() == direction, "空中横移时仍可向上或向下攻击")
		Input.action_release("move_up" if direction.y < 0 else "move_down")
		attack.advance_combat(attack.attack_duration())
		attack.request_attack()
		check(attack.attack_direction == Vector2.RIGHT and attack.current_step == 1, "竖向切回水平从第一段起手")
	# 四向使用相同半径和碰撞尺寸；竖向仅缩短收尾角度。
	reset()
	var reference: SlashVisual
	attack._start_attack(1, Vector2.RIGHT)
	reference = attack.visuals[0]
	reference.set_physics_process(false)
	var end := TerraBladeSwing.LAST_ACTIVE_TICK
	var first := TerraBladeSwing.FIRST_ACTIVE_TICK
	var base_first := reference.raw_vector_at(first)
	var base_end := reference.raw_vector_at(end)
	var base_radii: Array[float] = []
	for tick in range(first, end + 1):
		base_radii.append(reference.raw_vector_at(tick).length())
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		attack._start_attack(1, direction)
		var visual := attack.visuals[0]
		visual.set_physics_process(false)
		visual.phase = 0.4
		attack._update_sword_hitbox(0)
		var radii_match := true
		for tick in range(first, end + 1):
			radii_match = radii_match and is_equal_approx(visual.raw_vector_at(tick).length(), base_radii[tick - first])
		check(radii_match and visual.scale.abs() == Vector2.ONE, "四向轨迹保持同样半径与统一尺寸")
		var box := attack.hitboxes[0]
		var capsule := box.get_node("CollisionShape2D").shape as CapsuleShape2D
		check(is_equal_approx(capsule.radius, 11.25 * attack.slash_scale * attack.attack_range_scale / 1.2),
			"四向判定使用相同宽度")
		check(visual.raw_vector_at(first).is_equal_approx(base_first), "四向起手姿态的局部角度不变")
		if direction.y != 0.0:
			check(absf(visual.raw_vector_at(first).angle() + visual.raw_vector_at(end).angle()) < 0.00001,
				"竖向起手与收刀角度关于攻击方向对称")
		else:
			check(absf(base_end.angle_to(visual.raw_vector_at(end))) < 0.00001, "水平轨迹不变")
		var origin := actor.global_position + Vector2(0, -28)
		var axis := box.global_transform.y.normalized()
		var segment_half := maxf(0.0, capsule.height * 0.5 - capsule.radius)
		var blade_tip := visual.to_global(visual.center_offset + visual.main_vector * visual.slash_scale)
		check((box.global_position - axis * segment_half).is_equal_approx(origin)
			and (box.global_position + axis * segment_half).is_equal_approx(blade_tip)
			and visual.global_position.is_equal_approx(origin), "四向判定从躯干原点连续延伸到刀尖")
	# 空中命中保留水平动量，向下命中提供更强的反弹。
	for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		reset()
		attack._start_attack(1, direction)
		for vertical_speed in [-330.0, -140.0, 160.0]:
			actor.velocity = Vector2(80, vertical_speed)
			actor.dash_time_left = 0.0
			actor.can_cut_jump = true
			attack._on_hit_confirmed(attack.attack_data, world.get_node("DummyEnemy"), actor.global_position)
			var lift := attack.down_attack_bounce_speed if direction == Vector2.DOWN else attack.air_hit_lift_speed
			var expected_speed := minf(vertical_speed, -lift)
			check(actor.velocity == Vector2(80, expected_speed), "空中命中反弹保留横向与更强的上升惯性")
			check(is_equal_approx(actor.dash_time_left, actor.dash_hit_recovery)
				and actor.can_cut_jump == (expected_speed == vertical_speed),
				"命中恢复冲刺，新增的反弹速度不受跳跃松键截断")
	# 飞刀使用共享反馈，即使最近一次普攻向下，也不会触发反弹。
	actor.velocity = Vector2(40, 180)
	attack.play_hit_feedback(actor.global_position, Vector2.DOWN)
	check(actor.velocity == Vector2(40, 180), "共享反馈不继承向下普攻的反弹")
	actor._enemy_impulse_left = 0.1
	attack._on_hit_confirmed(attack.attack_data, world.get_node("DummyEnemy"), actor.global_position)
	check(actor.velocity == Vector2(40, 180), "空中普攻反弹不会覆盖敌人施加的反冲")
	actor._enemy_impulse_left = 0.0
	# 冲刺末尾预输入保存指令方向，松键或换向不会改变结果。
	for requested in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.ZERO]:
		reset()
		actor.is_dashing = true
		actor.dash_dir = Vector2.DOWN
		actor.dash_timer = 0.02
		var actions := {Vector2.RIGHT: "move_right", Vector2.LEFT: "move_left",
			Vector2.UP: "move_up", Vector2.DOWN: "move_down"}
		if requested != Vector2.ZERO:
			Input.action_press(actions[requested])
		attack.request_attack()
		var expected: Vector2 = requested if requested != Vector2.ZERO else Vector2.DOWN
		check(inputs.peek(actor).payload.direction == expected, "冲刺末尾缓存按键时的攻击方向，无输入时继承冲刺方向")
		release_movement()
		Input.action_press("move_left" if expected != Vector2.LEFT else "move_right")
		actor._tick_dash(0.03)
		attack.advance_combat(0.001)
		check(attack.attack_direction == expected, "冲刺结束使用快照，忽略后来移动方向")
	# 顿帧输入也在捕获时保存方向，而非冻结结束时读取。
	reset()
	actor.is_dashing = true
	actor.dash_dir = Vector2.DOWN
	actor.dash_timer = 0.02
	juice.hitstop_enabled = true
	juice._buffered.clear()
	juice._held.clear()
	juice.hitstop(0.03)
	Input.action_press("move_right")
	Input.action_press("attack")
	juice._poll_actions()
	Input.action_release("attack")
	release_movement()
	Input.action_press("move_up")
	juice._tick_hitstop(0.04)
	check(inputs.peek(actor).payload.direction == Vector2.RIGHT, "顿帧中按键方向不会被解冻前的换向覆盖")
	juice.hitstop_enabled = false
	actor._tick_dash(0.03)
	attack.advance_combat(0.001)
	check(attack.attack_direction == Vector2.RIGHT, "顿帧后正确执行已缓存的水平攻击")
	# 使用真实落地状态验证地面可上挑、下劈仅限空中。
	reset()
	var floor_body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(200, 10)
	shape.shape = rectangle
	floor_body.position = actor.global_position + Vector2(0, 5)
	floor_body.add_child(shape)
	world.add_child(floor_body)
	await physics_frame
	await physics_frame
	actor.velocity = Vector2(0, 10)
	actor.move_and_slide()
	check(actor.is_on_floor(), "地面输入测试确实处于落地状态")
	attack._start_attack(1, Vector2.RIGHT)
	attack._on_hit_confirmed(attack.attack_data, world.get_node("DummyEnemy"), actor.global_position)
	check(is_zero_approx(actor.velocity.y), "地面命中没有空中反弹")
	Input.action_press("move_right")
	Input.action_press("move_up")
	check(attack.capture_attack_direction() == Vector2.UP, "在地面按住右移与上键仍可上挑")
	Input.action_release("move_up")
	Input.action_press("move_down")
	check(attack.capture_attack_direction() == Vector2.RIGHT, "在地面按住右移与下键仍使出水平普攻")
	release_movement()
	print("方向普攻检查：%d 项，%d 项失败" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
