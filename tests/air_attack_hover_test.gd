extends SceneTree

const PLAYER := preload("res://player/player.tscn")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false

	var arena := Node2D.new()
	root.add_child(arena)
	current_scene = arena

	var player := PLAYER.instantiate() as CharacterBody2D
	arena.add_child(player)
	var attack := player.get_node("BasicAttack") as BasicAttack
	await physics_frame

	var cases := [
		{"name": "right", "action": &"move_right"},
		{"name": "left", "action": &"move_left"},
		{"name": "up", "action": &"move_up"},
		{"name": "down", "action": &"move_down"},
	]

	for entry in cases:
		attack.cancel_attack()
		attack._vertical_recovery_left = 0.0
		attack._followup_left = 0.0
		player.position = Vector2(0.0, -500.0)
		player.velocity = Vector2(0.0, 180.0)
		await physics_frame

		var idle_y := player.global_position.y
		var idle_speed := player.velocity.y
		await physics_frame
		var normal_fall_step := player.velocity.y - idle_speed
		check(player.global_position.y > idle_y and player.velocity.y > 0.0,
			"%s: player falls when not attacking (y=%s->%s, vy=%s)" % [entry.name, idle_y, player.global_position.y, player.velocity.y])

		Input.action_press(entry.action)
		Input.action_press(&"attack")
		await physics_frame
		await physics_frame
		Input.action_release(&"attack")

		var hover_start_y := player.global_position.y
		var previous_speed := player.velocity.y
		var windup_frames := 0
		var swing_frames := 0
		var windup_fall_slowed := true
		var swing_fall_slowed := true

		for _i in range(40):
			if attack.is_recovering() or not attack.locks_movement():
				break
			var fall_slowed := player.velocity.y > 0.0 \
				and player.velocity.y - previous_speed < normal_fall_step - 0.001
			if attack.has_pending_attack():
				windup_frames += 1
				windup_fall_slowed = windup_fall_slowed and fall_slowed
			elif attack.is_attacking:
				swing_frames += 1
				swing_fall_slowed = swing_fall_slowed and fall_slowed
			previous_speed = player.velocity.y
			await physics_frame

		Input.action_release(entry.action)
		check(windup_frames > 0 and windup_fall_slowed,
			"%s: the player falls with reduced acceleration during windup" % entry.name)
		check(swing_frames > 0 and swing_fall_slowed and player.global_position.y > hover_start_y,
			"%s: the player keeps falling with reduced acceleration during swing" % entry.name)
		check(attack.is_recovering(), "%s: attack enters recovery" % entry.name)

		var recovery_start_y := player.global_position.y
		var recovery_frames := 0
		while attack.is_recovering() and recovery_frames < 30:
			recovery_frames += 1
			await physics_frame
		check(recovery_frames > 0 and player.global_position.y > recovery_start_y and player.velocity.y > 0.0,
			"%s: player falls during recovery" % entry.name)

	# 向下攻击反弹的上升速度在挥舞期间保留，且不会在挥舞结束前变成下落。
	attack.cancel_attack()
	attack._vertical_recovery_left = 0.0
	player.position = Vector2(0.0, -500.0)
	player.velocity = Vector2(0.0, 120.0)
	attack._start_attack(1, Vector2.DOWN)
	player.velocity.y = -220.0
	var bounce_start_y := player.global_position.y
	await physics_frame
	check(player.global_position.y < bounce_start_y and player.velocity.y < 0.0,
		"downward attack bounce rises during swing")

	print("AIR ATTACK HOVER: %d checks, %d failures" % [checks, failures])
	arena.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
