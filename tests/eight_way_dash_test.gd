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
func release_keys() -> void:
	for key in ["move_left", "move_right", "move_up", "move_down", "jump"]:
		Input.action_release(key)
func run() -> void:
	var world: Node2D = load("res://tests/practice_room.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	root.get_node("Juice").hitstop_enabled = false
	var actor := world.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.position = Vector2(0, -1500)
	var attack := actor.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	actor.get_node("DashThrust").set_physics_process(false)
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			if x == 0 and y == 0:
				continue
			release_keys()
			if x != 0: Input.action_press("move_left" if x < 0 else "move_right")
			if y != 0: Input.action_press("move_up" if y < 0 else "move_down")
			var expected := Vector2(x, y).normalized()
			check(actor._get_dash_direction().is_equal_approx(expected), "八方向输入正确")
			actor.is_dashing = false
			actor._set_dash_time(actor.dash_capacity)
			actor.dash_buffer_timer = 0.1
			actor._try_start_dash()
			actor.dash_buffer_timer = 0.0
			check(actor.is_dashing and actor.dash_dir.is_equal_approx(expected), "实际冲刺使用归一化方向")
			actor._tick_dash(0.01)
			check(is_equal_approx(actor.velocity.length(), actor.dash_speed), "斜向总速度与轴向相同")
			if x != 0 and y != 0:
				actor.get_node("DashThrust").last_dash_sequence = -1
				attack.request_attack()
				var thrust := actor.get_node("DashThrust")
				check(thrust.active and thrust.direction.is_equal_approx(expected), "突刺沿斜向冲刺方向释放")
				thrust.finish()
	actor.is_dashing = false
	attack.cancel_attack()
	release_keys()
	actor.get_node("Sprite").flip_h = false
	check(actor._get_dash_direction() == Vector2.LEFT, "无输入沿朝向冲刺")
	Input.action_press("move_right")
	Input.action_press("jump")
	check(actor._get_dash_direction().is_equal_approx(Vector2(1, -1).normalized()), "空格与水平键可瞄准斜上方")
	release_keys()
	actor._set_dash_time(actor.dash_capacity)
	attack._start_attack(1)
	attack.advance_combat(attack.chain_time() - 0.01)
	Input.action_press("move_left")
	Input.action_press("move_down")
	actor.dash_buffer_timer = 0.1
	actor._try_start_dash()
	actor.dash_buffer_timer = 0
	release_keys()
	check(not actor.is_dashing, "挥砍时只缓存冲刺")
	attack.advance_combat(attack.attack_duration() - attack._elapsed + attack.attack_recovery + 0.001)
	actor._try_start_dash()
	check(actor.is_dashing and actor.dash_dir.is_equal_approx(Vector2(-1, 1).normalized()), "冲刺预输入保存斜向快照，松键后不变")
	print("八方向冲刺：%d 项，%d 项失败" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
