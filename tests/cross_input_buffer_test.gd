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
	var inputs := root.get_node("InputBuffer")
	inputs.preinput_window = 0.1 # 固定边界测试参数，避免场景调参影响预期结果。
	var actor := world.get_node("Player") as CharacterBody2D
	actor.position = Vector2(0, -2000)
	actor.set_physics_process(false)
	var attack := actor.get_node("BasicAttack") as BasicAttack
	var thrust := actor.get_node("DashThrust") as DashThrust
	attack.set_physics_process(false)
	thrust.set_physics_process(false)
	attack.effect_intensity = 0.0
	thrust.effect_intensity = 0.0
	actor.dash_duration = 0.14
	var starts: Array[int] = []
	attack.attack_started.connect(func(step: int): starts.append(step))
	# 起步转换窗口与末尾预输入窗口之外的冲刺输入应丢弃。
	attack._start_attack(1)
	attack.advance_combat(0.06)
	actor.dash_buffer_timer = 0.001
	actor._try_start_dash()
	actor.dash_buffer_timer = 0.0
	check(not inputs.has_action(actor, &"dash"), "outside ending window cannot queue dash")
	attack.advance_combat(0.03)
	actor.dash_buffer_timer = 0.001
	actor._try_start_dash()
	check(inputs.has_action(actor, &"dash") and not actor.is_dashing,
		"late dash waits instead of interrupting slash")
	check(inputs.peek(actor).payload.combo_offset == 1, "dash stores first combo offset")
	var lifetime: float = inputs.peek(actor).left
	for i in range(100):
		actor.dash_buffer_timer = 0.001
		actor._try_start_dash()
	actor.dash_buffer_timer = 0.0
	check(inputs.peek(actor).left == lifetime, "dash spam never refreshes queue")
	# 第一段挥砍结束前，后续冲刺与攻击都可以先后进入缓存。
	attack.request_attack()
	check(inputs.peek(actor).action == &"dash" and inputs.has_action(actor, &"attack"),
		"attack stays behind queued dash")
	for i in range(100):
		attack.request_attack()
	attack.advance_combat(0.1)
	check(not attack.is_attacking and starts == [1], "queued attack cannot skip ahead of dash")
	actor.dash_time_left = actor.dash_capacity
	actor._try_start_dash()
	check(actor.is_dashing and not thrust.active, "buffered dash is a plain dash")
	check(actor.dash_combo_offset == 1 and inputs.peek(actor).action == &"attack",
		"dash consumes only itself and retains attack offset")
	inputs.tick(actor, actor.dash_capacity)
	check(inputs.has_action(actor, &"attack"), "held dash preserves its queued followup")
	attack.advance_combat(0.08)
	check(starts == [1], "followup waits until dash ends")
	actor._tick_dash(0.15)
	attack.advance_combat(0.001)
	check(starts == [1, 2] and attack.current_step == 2, "attack-dash-attack continues second slash")
	check(inputs.peek(actor).is_empty(), "both commands consumed exactly once")
	attack.cancel_attack()
	# 第二次攻击改在冲刺期间输入时，也应保持相同的连段结果。
	attack._start_attack(2)
	attack.advance_combat(0.09)
	actor.dash_buffer_timer = 0.001
	actor._try_start_dash()
	actor.dash_buffer_timer = 0.0
	attack.advance_combat(0.09)
	actor.dash_time_left = actor.dash_capacity
	actor._try_start_dash()
	check(actor.is_dashing and actor.dash_combo_offset == 2, "second swing stores second offset")
	actor.dash_timer = 0.06
	attack.request_attack()
	actor._tick_dash(0.07)
	attack.advance_combat(0.001)
	check(attack.knives_in_flight and attack.current_step == 3,
		"second slash-dash-attack continues knife finisher")
	attack.flying_knives.set_physics_process(false)
	attack.flying_knives.begin_return()
	attack.flying_knives.advance_attack(1.0)
	attack.cancel_attack()
	# 缓存仍受剩余冲刺时间限制；过期的依赖指令应一起清除。
	attack._start_attack(1)
	attack.advance_combat(0.09)
	actor.dash_time_left = 0.0
	actor.dash_buffer_timer = 0.001
	actor._try_start_dash()
	actor.dash_buffer_timer = 0.0
	attack.request_attack()
	attack.advance_combat(0.09)
	actor._try_start_dash()
	check(not actor.is_dashing, "buffer cannot trigger a dash without charge")
	inputs.tick(actor, 0.3)
	check(inputs.peek(actor).is_empty(), "expired dash also drops its dependent attack")
	actor.dash_time_left = actor.dash_capacity
	actor._try_start_dash()
	check(not actor.is_dashing, "expired input cannot trigger a delayed dash")
	attack.cancel_attack()
	# 保留同帧输入与起步阶段转为突刺的原有行为。
	attack.request_attack()
	actor.dash_buffer_timer = 0.001
	actor._try_start_dash()
	check(thrust.active, "opening attack-dash still converts to thrust")
	thrust.finish()
	actor.is_dashing = false
	attack.cancel_attack()
	attack._start_attack(1)
	attack.advance_combat(0.09)
	actor.dash_time_left = actor.dash_capacity
	inputs._on_actions_flushed([&"dash", &"attack"])
	check(inputs.peek(actor).action == &"dash" and inputs.has_action(actor, &"attack"),
		"hitstop batch preserves dash-before-attack order")
	attack.advance_combat(0.09)
	actor._try_start_dash()
	actor._tick_dash(0.15)
	attack.advance_combat(0.001)
	check(attack.current_step == 2 and not thrust.active, "hitstop sequence also preserves combo offset")
	attack.cancel_attack()
	# 通过实际 Juice 信号验证输入分发，而非直接调用路由方法。
	attack._start_attack(1)
	attack.advance_combat(0.09)
	actor.dash_time_left = actor.dash_capacity
	juice.hitstop_enabled = true
	juice.hitstop(0.03)
	Input.action_press("dash")
	juice._poll_actions()
	Input.action_release("dash")
	Input.action_press("attack")
	juice._poll_actions()
	Input.action_release("attack")
	check(paused, "real input is captured while gameplay is frozen")
	juice._tick_hitstop(0.04)
	check(not paused and inputs.peek(actor).action == &"dash"
		and inputs.has_action(actor, &"attack"), "unfreeze routes both commands in order")
	juice.hitstop_enabled = false
	attack.advance_combat(0.09)
	actor._try_start_dash()
	actor._tick_dash(0.15)
	attack.advance_combat(0.001)
	check(attack.current_step == 2, "real hitstop inputs continue second combo step")
	attack.cancel_attack()
	print("CROSS INPUT BUFFER: %d checks passed" % checks)
	world.queue_free()
	await process_frame
	quit()
