extends SceneTree

const PLAYER := preload("res://player/player.tscn")
const SHIELD := preload("res://enemies/ruin_fighter.tscn")
const RUIN_FIGHTER := preload("res://enemies/ruin_fighter.gd")

var checks := 0
var failures := 0
var player: CharacterBody2D
var attack: BasicAttack
var animation: AnimationPlayer


func _initialize() -> void:
	call_deferred(&"run")


func run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false
	var arena := Node2D.new()
	root.add_child(arena)
	current_scene = arena
	var floor_body := StaticBody2D.new()
	floor_body.position.y = 16.0
	var floor_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(1600.0, 32.0)
	floor_shape.shape = rectangle
	floor_body.add_child(floor_shape)
	arena.add_child(floor_body)
	player = PLAYER.instantiate()
	player.use_classic_skin = false
	arena.add_child(player)
	player.lives_left = 10
	attack = player.get_node("BasicAttack")
	animation = player.get_node("AnimationPlayer")
	check(is_equal_approx(attack.attack_range_scale, 0.5), "actual player uses half size")
	check(is_equal_approx(attack.attack_windup, 0.1) and is_equal_approx(attack.attack_recovery, 0.15),
		"actual player inherits the exported phase durations")
	await frames(4)
	check(player.is_on_floor(), "player is grounded for the movement test")
	await check_movement_and_combo()
	await check_ground_momentum()
	await check_ground_up_attack()
	await check_interrupts(arena)
	await check_air_control()
	await check_enemy_guard(arena)
	print("BASIC ATTACK PHASES: %d checks, %d failures" % [checks, failures])
	arena.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func check_movement_and_combo() -> void:
	var starts: Array[int] = []
	var record_start := func(step: int): starts.append(step)
	attack.attack_started.connect(record_start)
	await tap_attack()
	check(await wait_for(attack.is_winding_up), "the attack enters windup")
	var x := player.position.x
	Input.action_press(&"move_right")
	check(not attack.hitboxes[0].active and animation.current_animation == &"attack_1"
		and is_zero_approx(animation.get_playing_speed()), "windup holds the starting pose without dealing damage")
	tap_key(KEY_SPACE)
	check(await wait_for(func(): return attack.is_attacking), "windup advances to an active attack")
	check(attack.hitboxes[0].active and animation.get_playing_speed() > 0.0,
		"active swing enables damage and plays the animation")
	check(await wait_for(attack.is_recovering), "the swing enters recovery")
	check(player.is_on_floor() and player.position.x > x and is_equal_approx(player.velocity.x, player.speed),
		"地面攻击可加速到正常跑速，攻击中按跳跃仍留在地面")
	check(not attack.hitboxes[0].active and is_zero_approx(animation.get_playing_speed()),
		"recovery disables damage and holds the finishing pose")
	check(await wait_for(func(): return not attack.is_recovering()), "recovery expires")
	check(await wait_for(func(): return player.position.x > x and animation.current_animation == &"run"),
		"后摇结束切回跑步动画")
	Input.action_release(&"move_right")
	for step in [2, 1, 2]:
		await tap_attack()
		check(await wait_for(func(): return attack.is_attacking and attack.current_step == step),
			"the normal combo reaches step %d" % step)
		check(animation.current_animation == StringName("attack_%d" % step),
			"the horizontal swing uses the matching combo animation")
		check(await wait_for(func(): return not attack.locks_movement()), "normal attack ends")
	check(starts == [1, 2, 1, 2] and not attack.knives_in_flight,
		"repeated ordinary attacks alternate without an automatic finisher")
	attack.attack_started.disconnect(record_start)


func check_ground_momentum() -> void:
	attack.cancel_attack()
	Input.action_press(&"move_right")
	check(await wait_for(func(): return is_equal_approx(player.velocity.x, player.speed)),
		"player reaches full run speed before swinging")
	await tap_attack()
	check(is_equal_approx(player.velocity.x, player.speed), "攻击缓冲期间保持完整跑速")
	check(await wait_for(func(): return attack.is_attacking) and is_equal_approx(player.velocity.x, player.speed),
		"挥砍期间保持完整跑速")
	check(await wait_for(attack.is_recovering), "moving attack enters recovery")
	check(is_equal_approx(player.velocity.x, player.speed), "后摇期间保持完整跑速")
	await tap_attack()
	check(await wait_for(attack.is_winding_up) and is_equal_approx(player.velocity.x, player.speed),
		"连段前摇期间保持完整跑速")
	Input.action_release(&"move_right")
	Input.action_press(&"move_left")
	await physics_frame
	check(player.velocity.x > 0.0 and player.velocity.x < player.speed, "反向输入先按正常加速度减速")
	var brake_step: float = player.friction / Engine.physics_ticks_per_second
	check(await wait_for(func(): return attack.is_attacking and player.velocity.x < -brake_step)
		and player.animated_sprite.flip_h and attack.attack_direction == Vector2.RIGHT, "挥砍时反向移动保留出刀朝向")
	var speed_before_release := player.velocity.x
	Input.action_release(&"move_left")
	await physics_frame
	check(is_equal_approx(player.velocity.x, move_toward(speed_before_release, 0.0, brake_step)),
		"挥砍时松键按正常摩擦减速")
	check(await wait_for(func(): return is_zero_approx(player.velocity.x)) and attack.locks_movement(),
		"releasing movement settles to a stop before the attack ends")
	await wait_for(func(): return not attack.locks_movement())


func check_ground_up_attack() -> void:
	attack.cancel_attack()
	check(player.is_on_floor(), "地面上挑测试从站立开始")
	set_key_pressed(KEY_W, true)
	await tap_attack()
	set_key_pressed(KEY_W, false)
	check(await wait_for(attack.is_winding_up) and animation.current_animation == &"attack_2",
		"地面 W 加攻击进入上挑前摇，松开 W 仍保留方向")
	Input.action_press(&"move_right")
	check(await wait_for(func(): return attack.is_attacking) and attack.attack_direction == Vector2.UP
		and attack.current_step == 1 and player.is_on_floor(), "原地上挑使用单段且无需跳跃")
	check(await wait_for(attack.is_recovering) and is_equal_approx(player.velocity.x, player.speed),
		"地面上挑可移动到正常跑速")
	Input.action_release(&"move_right")
	await wait_for(func(): return not attack.locks_movement())


func check_interrupts(attacker: Node2D) -> void:
	attack.cancel_attack()
	await tap_attack()
	check(await wait_for(attack.is_winding_up), "enemy hit scenario starts in windup")
	player.hurtbox.receive_hit(AttackData.new(), attacker, player.hurtbox.global_position)
	check(player.lives_left == 9 and not attack.locks_movement()
		and not animation.current_animation.begins_with("attack_"), "enemy damage cancels the windup and its animation")
	await frames(15)
	await tap_attack()
	check(await wait_for(attack.is_winding_up), "parry scenario starts in windup")
	tap_key(KEY_I)
	await frames(2)
	check(player.hurtbox.is_parrying and not attack.locks_movement(), "I starts parry and cancels the windup")
	await wait_for(func(): return player.parry_cooldown_left <= 0.0, 90)
	await tap_attack()
	check(await wait_for(attack.is_winding_up), "dash scenario starts in windup")
	Input.action_press(&"dash")
	await frames(2)
	Input.action_release(&"dash")
	check(player.is_dashing and not attack.locks_movement(),
		"K cancels the windup and begins a regular dash")
	await wait_for(func(): return not player.is_dashing)
	await tap_attack()
	check(await wait_for(func(): return attack.is_attacking), "active swing starts for interruption test")
	tap_key(KEY_I)
	Input.action_press(&"dash")
	await frames(2)
	Input.action_release(&"dash")
	check(attack.is_attacking and not player.is_dashing and not player.hurtbox.is_parrying,
		"dash and parry cannot interrupt an active swing")
	player.hurtbox.receive_hit(AttackData.new(), attacker, player.hurtbox.global_position)
	check(player.lives_left == 8 and attack.is_attacking and animation.current_animation == &"attack_1",
		"nonlethal enemy damage is applied without stopping the active swing")
	await wait_for(func(): return not attack.locks_movement())


func check_enemy_guard(arena: Node2D) -> void:
	attack.cancel_attack()
	player.velocity.x = 0.0
	player.animated_sprite.flip_h = true
	var enemy := SHIELD.instantiate() as RUIN_FIGHTER
	enemy.kind = RUIN_FIGHTER.Kind.SHIELD
	enemy.position = player.position + Vector2(20.0, 0.0)
	arena.add_child(enemy)
	enemy.set_physics_process(false)
	enemy._facing = -1.0
	enemy.hurtbox.is_invincible = true
	var defenses := [0]
	attack.attack_interrupted.connect(func(): defenses[0] += 1, CONNECT_ONE_SHOT)
	await frames(2)
	await tap_attack()
	check(await wait_for(func(): return attack.is_attacking and animation.get_playing_speed() > 0.0),
		"the attack animation is already playing before the shield receives the hit")
	enemy.hurtbox.is_invincible = false
	check(await wait_for(func(): return defenses[0] == 1), "actual shield blocks the frontal normal attack")
	check(enemy.state != EnemyBase.State.DEAD and not attack.is_attacking and attack.is_recovering(),
		"shield cancels the swing immediately and leaves its recovery")
	check(not attack.hitboxes[0].active and not animation.current_animation.begins_with("attack_"),
		"a blocked swing stops the hitbox and returns to the idle animation")


func check_air_control() -> void:
	attack.cancel_attack()
	player.position.y = -360.0
	player.velocity = Vector2.ZERO
	await frames(3)
	check(not player.is_on_floor(), "air attack scenario starts above the ground")
	attack.request_attack(Vector2.RIGHT)
	check(await wait_for(attack.is_winding_up), "air attack starts its windup")
	check(attack._windup_left <= attack.attack_windup * attack.air_attack_timing_scale + 0.000001,
		"the air windup uses the shorter timing")
	check(await wait_for(func(): return attack.is_attacking), "air windup reaches the swing")
	player.velocity = Vector2(175.0, 560.0)
	var start_position := player.position
	var expected_x: float = 175.0 - player.air_acceleration * 3.0 / Engine.physics_ticks_per_second
	Input.action_press(&"move_left")
	await frames(3)
	Input.action_release(&"move_left")
	check(player.position.x > start_position.x and is_equal_approx(player.velocity.x, expected_x),
		"空中挥砍沿用正常水平加速度")
	check(player.animated_sprite.flip_h and attack.attack_direction == Vector2.RIGHT,
		"steering during a swing preserves the attack facing")
	check(player.position.y > start_position.y and player.velocity.y > 560.0
		and player.velocity.y <= player.max_fall_speed, "挥砍期间不会压低已有的下坠速度")
	check(await wait_for(attack.is_recovering), "air attack enters recovery before landing")
	check(attack._recovery_left <= attack.attack_recovery * attack.air_attack_timing_scale + 0.000001,
		"air recovery uses the shorter timing")
	check(await wait_for(func(): return player.is_on_floor() and not attack.locks_movement()),
		"missing the attack still leads to a normal landing")
	attack.cancel_attack()
	Input.action_press(&"move_down")
	Input.action_press(&"attack")
	tap_key(KEY_SPACE)
	await frames(2)
	Input.action_release(&"attack")
	check(not player.is_on_floor() and attack.has_pending_attack(), "the player can jump and attack on the same input frame")
	check(await wait_for(func(): return attack.is_attacking and attack.attack_direction == Vector2.DOWN),
		"a simultaneous jump and attack uses the airborne aim")
	check(animation.current_animation == &"attack_1", "airborne down uses the downward swing")
	Input.action_release(&"move_down")
	await wait_for(func(): return player.is_on_floor() and not attack.locks_movement())

	attack.cancel_attack()
	player.position.y = -360.0
	player.velocity = Vector2.ZERO
	await frames(3)
	attack.request_attack(Vector2.UP)
	check(await wait_for(attack.is_winding_up) and animation.current_animation == &"attack_2",
		"airborne up starts from the low guard")
	check(await wait_for(func(): return attack.is_attacking) and attack.current_step == 1
		and animation.current_animation == &"attack_2", "airborne up uses the rising animation on a single strike")
	check(await wait_for(attack.is_recovering) and animation.current_animation == &"attack_2",
		"the rising strike holds its high finishing pose through recovery")
	await wait_for(func(): return player.is_on_floor() and not attack.locks_movement(), 90)


func tap_attack() -> void:
	Input.action_press(&"attack")
	await frames(2)
	Input.action_release(&"attack")


func tap_key(key: Key) -> void:
	set_key_pressed(key, true)
	set_key_pressed(key, false)


func set_key_pressed(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func frames(count: int) -> void:
	for _frame in range(count):
		await physics_frame


func wait_for(condition: Callable, timeout := 40) -> bool:
	for _frame in range(timeout):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
