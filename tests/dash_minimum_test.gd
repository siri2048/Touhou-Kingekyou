extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)


func request_dash(actor: CharacterBody2D) -> void:
	actor.dash_buffer_timer = 0.1
	actor._try_start_dash()
	actor.dash_buffer_timer = 0.0


func _run() -> void:
	change_scene_to_file("res://tests/practice_room.tscn")
	await scene_changed
	var actor := current_scene.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	var ground_pos := actor.position
	actor.position = Vector2(0, -1500)
	actor.get_node("BasicAttack").set_physics_process(false)
	root.get_node("Juice").hitstop_enabled = false
	var inputs := root.get_node("InputBuffer")
	var meters := current_scene.get_node("ScreenLayout/Columns/RightHUD/Stats/Meters")
	var dash_bar := meters.get_node("DashHUD/TimeBar") as ProgressBar
	check(not meters.has_node("FlightHUD"), "the sidebar only shows the remaining resources")
	check(is_equal_approx(dash_bar.value, actor.dash_capacity), "the dash meter initializes at full charge")
	var starts: Array[Vector2] = []
	actor.dash_started.connect(func(direction: Vector2): starts.append(direction))
	check(is_equal_approx(actor.dash_min_start_time, 0.3), "minimum dash charge defaults to 0.3 seconds")
	for charge in [0.0, 0.12, 0.299]:
		actor._set_dash_time(charge)
		request_dash(actor)
		check(not actor.is_dashing and starts.is_empty() and is_equal_approx(actor.dash_time_left, charge),
			"insufficient charge cannot start or consume a dash: %s" % charge)

	actor._set_dash_time(0.3)
	check(is_equal_approx(dash_bar.value, 0.3), "the dash meter tracks changes to dash charge")
	request_dash(actor)
	check(actor.is_dashing and starts.size() == 1, "exactly 0.3 seconds starts a dash")
	Input.action_press(&"dash")
	actor._tick_dash(0.16)
	check(actor.is_dashing and actor.dash_time_left < 0.3 and actor.velocity.length() > 0.0,
		"a held dash continues below the start threshold")
	actor._tick_dash(0.14)
	actor._tick_dash(0.001)
	check(not actor.is_dashing and actor.dash_time_left == 0.0, "held dash can consume the entire bar")
	Input.action_release(&"dash")
	await process_frame

	actor._set_dash_time(0.299)
	inputs.enqueue(actor, &"dash", 1.0, {"direction": Vector2.RIGHT})
	actor._try_start_dash()
	check(not actor.is_dashing and inputs.has_action(actor, &"dash"),
		"a queued dash also respects the minimum charge")
	actor._set_dash_time(0.3)
	actor._try_start_dash()
	check(actor.is_dashing and starts.size() == 2 and not inputs.has_action(actor, &"dash"),
		"queued dash starts once charge reaches the exact threshold")
	actor.is_dashing = false
	actor.velocity = Vector2.ZERO

	# 先在空中位置验证滞空慢速自然恢复。
	actor._set_dash_time(0.2)
	actor._physics_process(0.4)
	check(not actor.is_on_floor() and not actor._can_dash()
		and is_equal_approx(actor.dash_time_left, 0.2 + 0.4 * actor.dash_air_recovery_rate),
		"airborne natural recovery uses the reduced dash_air_recovery_rate")

	# 回到地面位置并贴地后再验证地面自然恢复。
	actor.position = ground_pos
	actor.velocity = Vector2.ZERO
	# 练习室出生点在地面上方，等待角色落地再开始测量。
	for frame in 60:
		actor._physics_process(1.0 / 60.0)
		if actor.is_on_floor():
			break
	check(actor.is_on_floor(), "ground recovery test starts on the floor")
	actor._set_dash_time(0.2)
	actor._physics_process(0.4)
	check(actor.is_on_floor() and not actor._can_dash() and is_equal_approx(actor.dash_time_left, 0.296),
		"natural recovery below 0.3 seconds does not unlock dash")
	actor._physics_process(0.02)
	check(actor._can_dash(), "natural recovery crossing 0.3 seconds unlocks dash")
	request_dash(actor)
	check(actor.is_dashing and starts.size() == 3, "a new dash can start after sufficient recovery")
	actor.is_dashing = false

	actor._set_dash_time(0.17)
	actor.restore_dash_on_hit()
	check(not actor._can_dash(), "hit recovery below the threshold does not unlock dash")
	actor.restore_dash_on_hit()
	check(actor._can_dash(), "hit recovery crossing the threshold unlocks dash")
	actor.dash_min_start_time = 0.45
	actor._set_dash_time(0.4)
	check(not actor._can_dash(), "exported minimum controls dash eligibility")
	actor._set_dash_time(0.45)
	check(actor._can_dash(), "custom minimum remains inclusive")
	actor.dash_min_start_time = 0.0
	actor._set_dash_time(0.0)
	check(not actor._can_dash(), "zero minimum never permits dashing with an empty bar")
	print("DASH MINIMUM: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
