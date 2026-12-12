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


func _max_rgb(c: Color) -> float:
	return maxf(c.r, maxf(c.g, c.b))


func _run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	await physics_frame
	await process_frame

	var enemy := load("res://enemies/enemy_melee.tscn").instantiate() as EnemyBase
	world.add_child(enemy)
	enemy.set_physics_process(false)
	await process_frame

	var clock: StaggerClock = enemy.stagger_clock
	check(clock != null and clock.get_parent() == enemy, "enemy mounts StaggerClock child")
	clock.set_process(false)
	check(not clock.visible and is_zero_approx(clock.alpha), "stagger clock is hidden before stagger")

	# 关闭 Bloom 验证：UNSHADED 材质 + 所有颜色 RGB <= 1.0。
	var mat := clock.material as CanvasItemMaterial
	check(mat != null and mat.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED,
		"stagger clock uses UNSHADED material so scene lights cannot push it into bloom")
	check(_max_rgb(StaggerClock.OUTER_RING_COLOR) <= 1.0
		and _max_rgb(StaggerClock.INNER_RING_COLOR) <= 1.0
		and _max_rgb(StaggerClock.HAND_COLOR) <= 1.0,
		"all stagger clock colors stay <= 1.0 RGB to disable bloom")

	# 触发弹反失衡：起始分针在 12 点 (0.0)，时针在 11 点 (-TAU/12)，快速淡入。
	enemy.on_parried(world)
	var total: float = enemy.stagger_time_left
	check(enemy.state == EnemyBase.State.STAGGERED and total > 0.0, "enemy enters STAGGERED on parry")
	clock.step(0.0)
	check(clock.visible and is_zero_approx(clock.progress), "clock appears at progress 0 on stagger start")
	check(is_zero_approx(clock.minute_angle) and is_equal_approx(clock.hour_angle, -TAU / 12.0),
		"at start minute hand points to 12 o'clock (0) and hour hand points to 11 o'clock (-TAU/12)")

	# 推进淡入一半与淡入完成。
	clock.step(clock.fade_in_duration * 0.5)
	check(clock.alpha > 0.4 and clock.alpha < 0.6, "clock fades in smoothly")
	clock.step(clock.fade_in_duration * 0.6)
	check(is_equal_approx(clock.alpha, 1.0), "clock reaches full alpha after quick fade-in")

	# 推进到失衡 50%：分针指 6 点 (PI)，时针指 11:30 (-TAU/24)。
	enemy.stagger_time_left = total * 0.5
	clock.step(0.016)
	check(is_equal_approx(clock.progress, 0.5), "clock progress tracks half stagger duration")
	check(is_equal_approx(clock.minute_angle, PI) and is_equal_approx(clock.hour_angle, -TAU / 24.0),
		"at 50% stagger minute hand points to 6 o'clock and hour hand points to 11:30")

	# 推进到失衡 100% 恢复：双针恰好同时指向 12 点，并开始快速淡出。
	enemy.stagger_time_left = 0.0
	enemy.state = EnemyBase.State.IDLE
	clock.step(clock.fade_out_duration * 0.5)
	check(clock.is_fading_out and clock.visible, "clock starts fading out upon stagger recovery")
	check(is_equal_approx(clock.minute_angle, TAU) and is_zero_approx(clock.hour_angle),
		"at recovery both minute and hour hands align at 12 o'clock")
	check(clock.alpha > 0.3 and clock.alpha < 0.7, "clock alpha decreases during fade-out")

	# 淡出完成后隐藏。
	clock.step(clock.fade_out_duration * 0.6)
	check(not clock.visible and not clock.is_fading_out and is_zero_approx(clock.alpha),
		"clock hides cleanly once fade-out completes")

	print("STAGGER CLOCK: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
