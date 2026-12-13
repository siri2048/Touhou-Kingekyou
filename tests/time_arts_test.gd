extends SceneTree

const Knife := preload("res://player/suspended_knife.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	event = InputEventKey.new()
	event.physical_keycode = code
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame


func wait_for_knife_phase(knife: Knife, phase: Knife.Phase, max_frames: int) -> bool:
	for _frame in range(max_frames):
		if knife.phase == phase:
			return true
		await physics_frame
	return knife.phase == phase


func _run() -> void:
	change_scene_to_file("res://tests/practice_room.tscn")
	await scene_changed
	root.get_node("Juice").hitstop_enabled = false
	var player := current_scene.get_node("Player") as CharacterBody2D
	player.set_physics_process(false)
	player.position = Vector2(-100, -1500)
	player.get_node("Sprite").flip_h = true
	var arts: Node2D = player.time_arts
	var camera := current_scene.get_node("Camera2D") as Camera2D
	camera.set_process(false)
	camera.position.y = player.position.y
	camera.force_update_scroll()
	var dummy := current_scene.get_node("DummyEnemy") as EnemyBase
	dummy.position = player.position + Vector2(95, 0)
	var farther := preload("res://enemies/dummy_enemy.tscn").instantiate() as EnemyBase
	farther.position = player.position + Vector2(153, 0)
	current_scene.add_child(farther)
	dummy.set_physics_process(false)
	farther.set_physics_process(false)
	var hits: Array[int] = [0, 0]
	dummy.hit_received.connect(func(_data: AttackData, _actor: Node2D): hits[0] += 1)
	farther.hit_received.connect(func(_data: AttackData, _actor: Node2D): hits[1] += 1)
	var wall := StaticBody2D.new()
	wall.position = player.position + Vector2(64, -28)
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(8, 120)
	collision.shape = rectangle
	wall.add_child(collision)
	current_scene.add_child(wall)
	await physics_frame
	await physics_frame

	var center: Vector2 = player.hurtbox.global_position
	# A real camera-based 1.5x playfield, not a map-wide target list.
	var screen := dummy._screen_rect()
	var original_far_position := farther.global_position
	farther.global_position += screen.get_center() + Vector2(screen.size.x * 0.8, 0) - farther.hurtbox.global_position
	check(not arts._is_lockable_enemy(farther), "enemy beyond the expanded playfield cannot be locked")
	farther.global_position += screen.get_center() + Vector2(screen.size.x * 0.7, 0) - farther.hurtbox.global_position
	check(arts._is_lockable_enemy(farther), "enemy just outside visible playfield but within 1.5x can be locked")
	farther.global_position = original_far_position
	var inactive := preload("res://enemies/enemy_melee.tscn").instantiate()
	inactive.position = player.position + Vector2(20, 0)
	current_scene.add_child(inactive)
	inactive.set_physics_process(false)
	check(not arts._is_lockable_enemy(inactive), "untriggered melee AI cannot be locked")
	inactive._engaged = true
	check(arts._find_nearest_enemy(center) == inactive, "triggered nearby melee AI can be locked")
	inactive.hurtbox.is_invincible = true
	check(arts._find_nearest_enemy(center) == dummy, "invincible enemy is skipped")
	var sword := preload("res://enemies/ruin_sword.tscn").instantiate()
	sword.position = player.position + Vector2(30, 0)
	current_scene.add_child(sword)
	sword.set_physics_process(false)
	check(not arts._is_lockable_enemy(sword), "idle ancient sword is skipped")
	sword.phase = sword.Phase.DASH
	sword.hurtbox.is_invincible = false
	check(arts._is_lockable_enemy(sword), "vulnerable attacking ancient sword can be locked")
	sword.hurtbox.is_invincible = true
	arts._knife_target_enemy = sword
	arts._resolve_knife_target()
	check(arts._knife_target_enemy == dummy, "invalidated tracking target reacquires a valid enemy")
	var wisp := preload("res://enemies/ruin_hazard.tscn").instantiate()
	wisp.kind = wisp.Kind.WISP
	wisp.position = player.position + Vector2(130, 0)
	current_scene.add_child(wisp)
	wisp.set_physics_process(false)
	check(not arts._is_lockable_enemy(wisp), "invulnerable wisp is never locked")
	var red := preload("res://enemies/kedama.tscn").instantiate()
	red.kind = red.Kind.RED
	red.position = player.position + Vector2(55, 0)
	current_scene.add_child(red)
	red.set_physics_process(false)
	check(not arts._is_lockable_enemy(red), "unalerted red kedama is skipped")
	red._red_alerted = true
	check(arts._is_lockable_enemy(red), "alerted red kedama can be locked")
	arts._knife_target_enemy = red
	red.global_position += screen.size * 2.0
	arts._resolve_knife_target()
	check(arts._knife_target_enemy == dummy, "tracking target leaving search range is replaced")
	wisp.queue_free()
	red.queue_free()
	inactive.queue_free()
	sword.queue_free()
	await physics_frame
	await key(KEY_E)
	check(arts.has_node("KnifePlaceWindup") and arts.knife_cast_left > 0.0 and arts.energy == 100.0,
		"E telegraphs placement before any knife appears")
	for _frame in range(12):
		if arts.has_active_knives():
			break
		await physics_frame
	var blades: Array[Knife] = arts._knives.duplicate()
	check(blades.size() == 3 and arts.energy == 80.0, "E creates three knives and spends its cost once")
	if blades.size() != 3:
		quit(1)
		return
	for index in range(blades.size()):
		var blade := blades[index]
		var angle := rad_to_deg(Vector2.LEFT.angle_to(blade.rear_offset))
		check(blade._origin == center and is_equal_approx(blade.rear_offset.length(), 96.0)
			and angle >= -45.0 + index * 30.0 and angle <= -15.0 + index * 30.0,
			"each blade departs from the body center and lands in its rear sector")
	var first := blades[0]
	var rotation_at_spawn := first.rotation
	await physics_frame
	var initial_spin := absf(angle_difference(rotation_at_spawn, first.rotation))
	for _frame in range(12):
		await physics_frame
	var late_rotation := first.rotation
	await physics_frame
	check(absf(angle_difference(late_rotation, first.rotation)) < initial_spin and initial_spin > 0.0,
		"deployment spin decelerates")
	check(await wait_for_knife_phase(first, Knife.Phase.PULLBACK, 25), "the knives aim automatically")
	for blade in blades:
		check(blade.global_position.is_equal_approx(center + blade.rear_offset)
			and blade.target_point.is_equal_approx(dummy.hurtbox.global_position)
			and absf(angle_difference(blade.global_rotation, blade.direction.angle())) < 0.001,
			"the knives reach their offsets, lock the closest enemy, and stop spinning already facing it")
	var rest := first.global_position
	for _frame in range(29):
		await physics_frame
	check(first.phase == Knife.Phase.PULLBACK and not first._hitbox.active and hits == [0, 0]
		and absf((rest - first.global_position).dot(first.direction) - Knife.PULLBACK_DISTANCE) < 0.1,
		"the knives spend half a second pulling back harmlessly before the flash")
	check(await wait_for_knife_phase(first, Knife.Phase.FLASH, 2), "charge flashes before thrust")
	check(await wait_for_knife_phase(first, Knife.Phase.THRUST, 5) and first._tip_glow.visible,
		"the flash leads into a tipped thrust")
	var visible_tail_after_exit := false
	for _frame in range(120):
		await physics_frame
		for blade in blades:
			if not is_instance_valid(blade):
				continue
			var canvas := blade.get_canvas_transform()
			var view := blade.get_viewport_rect()
			var tail_x := Knife.BLADE_REAR - minf(blade._travelled, Knife.TRAIL_LENGTH)
			if not view.has_point(canvas * blade.global_position) \
					and view.has_point(canvas * blade.to_global(Vector2(tail_x, 0))):
				visible_tail_after_exit = true
		if not arts.has_active_knives():
			break
	check(hits == [1, 1], "knives pierce the wall and both enemies, sharing hit tracking")
	check(visible_tail_after_exit and not arts.has_active_knives(),
		"the trail stays after the blade exits and the knives eventually free")

	for remaining_enemy in get_nodes_in_group(&"enemies"):
		remaining_enemy.queue_free()
	await key(KEY_E)
	for _frame in range(36):
		await physics_frame
	check(arts._knife_target.is_equal_approx(center + Vector2(48, 0)) and arts.energy == 60.0,
		"without an enemy the knives aim 1.5 tiles ahead")
	for _frame in range(120):
		if not arts.has_active_knives():
			break
		await physics_frame
	check(not arts.has_active_knives(), "the fallback shot also clears the screen")

	var charge: float = player.dash_time_left
	var step_origin := player.global_position
	await key(KEY_Q)
	check(arts.has_node("TimeStepWindup") and player.global_position == step_origin,
		"Q charges before moving the player")
	for i in range(8):
		await physics_frame
	check(player.position.x > -60.0 and player.position.x <= -48.0 and not player.is_dashing,
		"Q moves the body up to the first wall")
	check(is_equal_approx(player.dash_time_left, charge - arts.step_dash_cost), "step spends the specified dash charge")
	var trail := arts.get_node_or_null("TimeStepTrail") as Node2D
	check(trail != null and (trail.get_child(0) as Line2D).points[-1].is_equal_approx(player.global_position - step_origin),
		"step trail ends at actual collision-limited destination")
	await key(KEY_Q)
	for i in range(8):
		await physics_frame
	check(is_equal_approx(player.dash_time_left, charge - arts.step_dash_cost), "blocked step leaves remaining charge intact")
	wall.queue_free()
	await physics_frame
	player.dash_time_left = 0.299
	var previous_position := player.global_position
	await key(KEY_Q)
	check(player.global_position == previous_position, "Q respects dash start threshold")

	var enemy := load("res://enemies/enemy_melee.tscn").instantiate() as EnemyBase
	enemy.position = player.position + Vector2(70, 0)
	current_scene.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.weapon.set_physics_process(false)
	var victim := preload("res://enemies/kedama.tscn").instantiate() as EnemyBase
	victim.position = enemy.position
	current_scene.add_child(victim)
	victim.set_physics_process(false)
	await physics_frame
	var cast_origin := player.global_position
	await key(KEY_F)
	var cue := arts.get_node_or_null("PrivateSquareWindup") as Node2D
	check(cue != null and cue.global_position.is_equal_approx(cast_origin), "F previews the cast position")
	check(arts.field_left == 0.0 and arts.field_cast_left > 0.0 and enemy._time_rate() == 1.0,
		"the preview plays before enemies are slowed")
	check(arts.energy == 0.0, "a spell reserves its charge when the windup starts")
	var cast_time_left: float = arts.field_cast_left
	player.position += Vector2(-24, 0)
	await key(KEY_F)
	check(arts.field_cast_left < cast_time_left and arts.field_cast_left > 0.0,
		"pressing F again does not restart the windup")
	for _frame in range(ceili(arts.field_windup * Engine.physics_ticks_per_second) + 2):
		await physics_frame
	check(arts.energy == 0.0 and arts.field_left > 0.0, "F spends 60 energy on global time stop")
	check(enemy.process_mode == Node.PROCESS_MODE_DISABLED and player.can_process(),
		"the enemy freezes while the player remains active")
	check(player.hurtbox.is_invincible, "the player is invincible during time stop")
	enemy.position.x += 220.0
	check(enemy._time_rate() == 0.0, "distant enemies also freeze")
	victim.hurtbox.receive_hit(AttackData.new(), player, victim.hurtbox.global_position, Vector2.RIGHT)
	var pose := get_first_node_in_group(&"enemy_defeat_poses") as Sprite2D
	check(victim.is_queued_for_deletion() and pose != null, "a frozen enemy leaves a defeat pose on death")
	await create_timer(0.30).timeout
	check(arts.field_left > 0.0 and not is_instance_valid(pose),
		"the defeat pose fades and is freed before time resumes")
	arts._physics_process(2.0)
	check(arts.field_left == 0.0 and arts.rate_at(player.position) == 1.0 and not player.hurtbox.is_invincible and enemy.process_mode != Node.PROCESS_MODE_DISABLED, "field expiry restores time rate")
	await key(KEY_F)
	check(arts.energy == 0.0 and arts.field_left == 0.0 and arts.field_cast_left == 0.0,
		"F cannot start a windup without sufficient energy")

	await key(KEY_I)
	check(arts.has_node("PerfectMaidWindup") and player.hurtbox.is_parrying,
		"I opens the parry window while its gold cue is playing")
	enemy = load("res://enemies/enemy_melee.tscn").instantiate() as EnemyBase
	enemy.position = player.position + Vector2(40, 0)
	current_scene.add_child(enemy)
	enemy.set_physics_process(false)
	check(player.hurtbox.is_parrying, "I opens Perfect Maid's parry window")
	player.hurtbox.receive_hit(AttackData.new(), enemy, player.hurtbox.global_position)
	player.hurtbox.receive_hit(AttackData.new(), enemy, player.hurtbox.global_position)
	check(arts.energy == 15.0 and player.get_node("BasicAttack")._parry_followup_left > 0.0 and player.parry_cooldown_left == 0.0,
		"Perfect Maid grants the parry followup and rewards one active parry window once")

	for leftover in get_nodes_in_group(&"enemies"):
		leftover.queue_free()
	await physics_frame
	await physics_frame
	arts.energy = 100.0
	player.get_node("Sprite").flip_h = true
	var tracked := preload("res://enemies/dummy_enemy.tscn").instantiate() as EnemyBase
	tracked.position = player.position + Vector2(120, 0)
	current_scene.add_child(tracked)
	tracked.set_physics_process(false)
	await physics_frame

	await key(KEY_E)
	for _frame in range(15):
		if arts.has_active_knives():
			break
		await physics_frame
	var tracked_blades: Array[Knife] = arts._knives.duplicate()
	check(tracked_blades.size() == 3 and await wait_for_knife_phase(tracked_blades[0], Knife.Phase.PULLBACK, 25),
		"tracked volley deploys and enters pullback")
	var immediate_aim_ok := true
	for blade in tracked_blades:
		if absf(angle_difference(blade.global_rotation, blade.direction.angle())) >= 0.001:
			immediate_aim_ok = false
	check(immediate_aim_ok, "tracked knives stop spinning already facing their locked enemy")

	tracked.position += Vector2(24, -48)
	await physics_frame
	var pullback_track_ok := true
	for blade in tracked_blades:
		var expected_angle := blade._rest_position.direction_to(tracked.hurtbox.global_position).angle()
		if not blade.target_point.is_equal_approx(tracked.hurtbox.global_position) \
				or absf(angle_difference(blade.global_rotation, expected_angle)) >= 0.001:
			pullback_track_ok = false
	check(pullback_track_ok, "knives keep aiming at the moving enemy during pullback")

	check(await wait_for_knife_phase(tracked_blades[0], Knife.Phase.FLASH, 35), "tracked volley enters flash")
	tracked.position += Vector2(16, -24)
	await physics_frame
	var flash_track_ok := true
	for blade in tracked_blades:
		var expected_angle := blade._rest_position.direction_to(tracked.hurtbox.global_position).angle()
		if not blade.target_point.is_equal_approx(tracked.hurtbox.global_position) \
				or absf(angle_difference(blade.global_rotation, expected_angle)) >= 0.001:
			flash_track_ok = false
	check(flash_track_ok, "knives keep aiming at the moving enemy during flash")

	check(await wait_for_knife_phase(tracked_blades[0], Knife.Phase.THRUST, 6), "tracked volley launches thrust")
	var launch_dirs: Array[Vector2] = []
	var launch_rots: Array[float] = []
	var launch_pos: Array[Vector2] = []
	for blade in tracked_blades:
		launch_dirs.append(blade.direction)
		launch_rots.append(blade.global_rotation)
		launch_pos.append(blade.global_position)
	tracked.position += Vector2(0, 140)
	for _frame in range(3):
		await physics_frame
	var straight_thrust_ok := true
	for index in range(tracked_blades.size()):
		var blade := tracked_blades[index]
		if not is_instance_valid(blade):
			continue
		var delta_pos := blade.global_position - launch_pos[index]
		if not blade.direction.is_equal_approx(launch_dirs[index]) \
				or absf(angle_difference(blade.global_rotation, launch_rots[index])) >= 0.0001 \
				or delta_pos.length() < 1.0 \
				or not delta_pos.normalized().is_equal_approx(launch_dirs[index]):
			straight_thrust_ok = false
	check(straight_thrust_ok, "after thrust starts, knives fly straight without changing direction")
	for _frame in range(120):
		if not arts.has_active_knives():
			break
		await physics_frame

	await key(KEY_E)
	for _frame in range(15):
		if arts.has_active_knives():
			break
		await physics_frame
	var fallback_blades: Array[Knife] = arts._knives.duplicate()
	check(fallback_blades.size() == 3 and await wait_for_knife_phase(fallback_blades[0], Knife.Phase.PULLBACK, 25),
		"fallback volley deploys and enters pullback")
	tracked.queue_free()
	await physics_frame
	await physics_frame
	var expected_right: Vector2 = player.hurtbox.global_position + Vector2(48, 0)
	var fallback_right_ok := true
	for blade in fallback_blades:
		var expected_angle := blade._rest_position.direction_to(expected_right).angle()
		if not blade.target_point.is_equal_approx(expected_right) \
				or absf(angle_difference(blade.global_rotation, expected_angle)) >= 0.001:
			fallback_right_ok = false
	check(fallback_right_ok, "when locked enemy is gone, knives fall back to 1.5 tiles ahead")

	player.position += Vector2(-20, -12)
	player.get_node("Sprite").flip_h = false
	await physics_frame
	var expected_left: Vector2 = player.hurtbox.global_position + Vector2(-48, 0)
	var fallback_left_ok := true
	for blade in fallback_blades:
		var expected_angle := blade._rest_position.direction_to(expected_left).angle()
		if not blade.target_point.is_equal_approx(expected_left) \
				or absf(angle_difference(blade.global_rotation, expected_angle)) >= 0.001:
			fallback_left_ok = false
	check(fallback_left_ok, "fallback aim tracks player movement and facing until thrust")

	check(await wait_for_knife_phase(fallback_blades[0], Knife.Phase.THRUST, 35), "fallback volley enters thrust")
	var fb_dirs: Array[Vector2] = []
	var fb_rots: Array[float] = []
	for blade in fallback_blades:
		fb_dirs.append(blade.direction)
		fb_rots.append(blade.global_rotation)
	player.get_node("Sprite").flip_h = true
	for _frame in range(2):
		await physics_frame
	var fb_straight_ok := true
	for index in range(fallback_blades.size()):
		var blade := fallback_blades[index]
		if not is_instance_valid(blade):
			continue
		if not blade.direction.is_equal_approx(fb_dirs[index]) \
				or absf(angle_difference(blade.global_rotation, fb_rots[index])) >= 0.0001:
			fb_straight_ok = false
	check(fb_straight_ok, "fallback thrust ignores player facing changes after launch")

	print("TIME ARTS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
