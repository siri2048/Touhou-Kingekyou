extends SceneTree

var checks: int = 0

func check(condition: bool, message: String) -> void:
	assert(condition, message)
	checks += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false
	var actor := world.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.position = Vector2(0, -2000)
	var attack := actor.get_node("BasicAttack") as BasicAttack
	attack.dash_end_attack_buffer_window = 0.1
	attack.set_physics_process(false)
	attack.attack_windup = 0.0
	attack.effect_intensity = 0.0
	var starts: Array[int] = []
	attack.attack_started.connect(func(step: int): starts.append(step))
	# 冲刺前半段的攻击按键会忽略，末尾的按键可以预输入。
	actor.dash_duration = 0.3
	actor.is_dashing = true
	actor.dash_timer = actor.dash_duration
	attack.request_attack()
	attack.advance_combat(0.01)
	check(actor.is_dashing and not attack.locks_movement() and not attack._dash_end_attack_queued,
		"pressing attack at dash startup never produces damage")
	check(attack.hitboxes.all(func(box: Hitbox): return not box.active), "a dash has no active player attack hitboxes")
	actor.dash_timer = 0.101
	attack.request_attack()
	check(not attack._dash_end_attack_queued, "outside last 0.1 seconds is ignored")
	actor.dash_timer = 0.1
	attack.request_attack()
	check(attack._dash_end_attack_queued, "exact 0.1 second boundary is accepted")
	attack.advance_combat(0.04)
	check(not attack.is_attacking and starts.is_empty(), "no slash during dash")
	for i in range(100):
		attack.request_attack()
	actor.is_dashing = false
	attack.request_attack() # 冲刺结束这一帧的新按键不应再增加第二份缓存。
	attack.advance_combat(0.001)
	check(attack.is_attacking and starts == [1], "one immediate slash after plain dash")
	check(attack._pending_attack == 0.0 and not attack._dash_end_attack_queued,
		"buffer is consumed once without an additional pre-swing delay")
	check(not actor.is_dashing, "attack buffer never starts another dash")
	attack.cancel_attack()
	# 弹反后的飞刀派生也必须等冲刺结束。
	actor.is_dashing = true
	actor.dash_timer = 0.08
	attack.notify_parry_success()
	attack._on_actions_flushed([&"attack"])
	check(attack._dash_end_attack_queued, "hitstop-flushed attack also buffers")
	attack.advance_combat(0.01)
	check(actor.is_dashing and attack.flying_knives == null and attack._parry_followup_left > 0.0,
		"parry followup waits for the dash to end")
	actor.is_dashing = false
	attack.advance_combat(0.001)
	check(is_instance_valid(attack.flying_knives) and is_zero_approx(attack._parry_followup_left),
		"the buffered parry followup launches FlyingKnives after the dash")
	if is_instance_valid(attack.flying_knives):
		attack.flying_knives.abort_attack()
		attack.flying_knives = null
	check(starts == [1, 3], "buffered parry followup emits flying knives step 3 after dash")
	attack.cancel_attack()
	actor.is_dashing = true
	actor.dash_timer = 0.05
	attack.request_attack()
	attack.cancel_attack()
	actor.is_dashing = false
	attack.advance_combat(0.001)
	check(not attack.is_attacking, "cancellation clears buffered attack")
	actor.is_dashing = true
	actor.dash_timer = 0.08
	attack.dash_end_attack_buffer_window = 0.05
	attack.request_attack()
	check(not attack._dash_end_attack_queued, "exported window controls acceptance")
	actor.dash_timer = 0.03
	attack.knives_in_flight = true
	attack.request_attack()
	check(attack._dash_end_attack_queued, "flying knives do not block dash-end attack buffer")
	attack.cancel_attack()
	attack.knives_in_flight = false
	attack.dash_end_attack_buffer_window = 0.0
	attack.request_attack()
	check(not attack._dash_end_attack_queued, "zero disables buffer")
	actor.is_dashing = false
	print("DASH ATTACK BUFFER: %d checks passed" % checks)
	world.queue_free()
	await process_frame
	quit()
