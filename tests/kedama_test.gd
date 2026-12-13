extends SceneTree

const MOB := preload("res://enemies/kedama.tscn")
const PLAYER := preload("res://player/player.tscn")
const CampaignSave := preload("res://common/campaign_save.gd")

var checks := 0
var failures := 0
var arena: Node2D
var player: CharacterBody2D


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	await _check_debug_panel()
	await _check_level_debug_panel()
	arena = Node2D.new()
	root.add_child(arena)
	current_scene = arena
	player = PLAYER.instantiate() as CharacterBody2D
	arena.add_child(player)
	player.life_count = 20
	player.lives_left = 20
	player.set_physics_process(false)

	_add_solid(Vector2(-200, 10), Vector2(700, 20))
	_add_solid(Vector2(0, 170), Vector2(1000, 20))
	player.position = Vector2(330, -260)
	var white := _spawn(Kedama.Kind.WHITE, Vector2(-120, -1))
	var spiked := _spawn(Kedama.Kind.SPIKED, Vector2(-200, -1))
	var red := _spawn(Kedama.Kind.RED, Vector2(-25, -1))
	var rolling := _spawn(Kedama.Kind.ROLLING, Vector2(90, -1))
	await _frames(12)
	check(absf(red.velocity.x) > absf(white.velocity.x), "red patrols faster than white")
	check(absf(rolling.position.x - 90.0) < 0.1, "rolling waits for a player on its level")
	check(red.get_node("Flame").visible and not white.get_node("Flame").visible, "only red has a flame")
	await _frames(105)
	check(white.velocity.x < 0.0 and absf(white.position.x + 120.0) <= Kedama.PATROL_RADIUS + 1.0,
		"white turns around on a fixed patrol")
	check(white.position.y < -20.0 and spiked.position.y < -20.0
		and not white.is_on_floor() and not spiked.is_on_floor(),
		"white and spiked patrol while hovering")
	check(not spiked.is_in_group(&"stompable") and not red.is_in_group(&"stompable"),
		"spiked and red cannot be stomped")
	player.position = Vector2(126, 0)
	var red_jumped := false
	for _i in range(35):
		await physics_frame
		red_jumped = red_jumped or (red.velocity.y < -150.0 and red.velocity.x > 0.0)
	check(red_jumped, "red jumps toward the distant player")
	check(rolling._roll_started, "rolling starts when the player is at the same height")
	var approach := rolling._direction
	player.position = Vector2(rolling.position.x - approach * 120.0, 0)
	for _frame in range(24):
		await physics_frame
		if rolling._direction != approach:
			break
	check(rolling._direction != approach and rolling._turn_left > 0.0
		and is_zero_approx(rolling.velocity.x), "changing direction pauses rolling")
	await _frames(int(ceili(rolling.roll_turn_pause * 60.0)) + 6)
	check(rolling.velocity.x * approach < 0.0, "rolling resumes in the new direction")

	rolling.position = Vector2(-100.0, -0.01)
	player.position = Vector2(-200.0, -120.0)
	var roll_ground_y := rolling.position.y
	await _frames(40)
	check(rolling._roll_flying and rolling.position.y < roll_ground_y - 50.0,
		"an alerted roller takes off to follow a player above it")
	player.position.y = roll_ground_y
	await _frames(60)
	check(not rolling._roll_flying and rolling.is_on_floor(),
		"a roller returns to the ground when the player comes down")

	red.position = Vector2(-100.0, -28.0)
	red.velocity = Vector2.ZERO
	red._red_leaping = false
	red._wall_retreat_left = 0.0
	red._air_nav.clear()
	var red_start_y := red.position.y
	player.position = red.position + Vector2(75.0, -150.0)
	await _frames(84)
	check(red.position.y < red_start_y - 75.0 and not red.is_on_floor(),
		"red climbs after a visibly higher player")

	for enemy in [white, spiked, red, rolling]:
		enemy.queue_free()
	await process_frame
	player.position = Vector2(-400, 0)
	var ledge_roll := _spawn(Kedama.Kind.ROLLING, Vector2(80, -1))
	await _frames(8)
	player.position = Vector2(244, 0)
	await _frames(65)
	check(is_instance_valid(ledge_roll) and ledge_roll.position.y > 0.0
		and ledge_roll.state != EnemyBase.State.DEAD, "rolling drops off ledges and survives")
	ledge_roll.queue_free()
	await process_frame

	var rising := _spawn(Kedama.Kind.WHITE, Vector2(-130, -40))
	player.position = Vector2(-130, -67)
	player.velocity = Vector2(0, 75)
	player.set_physics_process(true)
	await _frames(8)
	check(not is_instance_valid(rising) and player.velocity.y < 0.0, "descending feet can stomp a rising enemy")
	player.set_physics_process(false)

	for kind in [Kedama.Kind.WHITE, Kedama.Kind.ROLLING, Kedama.Kind.SPIKED, Kedama.Kind.RED]:
		var mob := _spawn(kind, Vector2(-50, 0))
		mob.set_physics_process(false)
		player.position = Vector2(-50, -60)
		player.velocity = Vector2(0, 260)
		player.hurtbox.is_invincible = false
		player._damage_protection_left = 0.0
		var lives: int = player.lives_left
		player.set_physics_process(true)
		var stomped := false
		for _frame in range(20):
			await physics_frame
			if not is_instance_valid(mob):
				stomped = player.velocity.y < 0.0
				break
		player.set_physics_process(false)
		if kind == Kedama.Kind.WHITE or kind == Kedama.Kind.ROLLING:
			check(stomped and player.lives_left == lives, "descending feet kill a stompable mob and bounce")
		else:
			check(not stomped and is_instance_valid(mob) and player.lives_left == lives - 1,
				"descending onto a dangerous mob hurts the player without stomping it")
			mob.queue_free()
		await process_frame

	player.position = Vector2(-30, 0)
	player.hurtbox.is_invincible = false
	player._damage_protection_left = 0.0
	var attacker := _spawn(Kedama.Kind.ROLLING, Vector2(-115, -1))
	var lives_before_roll: int = player.lives_left
	await _frames(34)
	check(is_instance_valid(attacker) and player.lives_left < lives_before_roll,
		"rolling contact damages the player")
	attacker.queue_free()
	await process_frame
	player.hurtbox.is_invincible = false
	player._damage_protection_left = 0.0
	var parried := _spawn(Kedama.Kind.ROLLING, Vector2(-64, -1))
	await _frames(2)
	player._start_parry()
	var parry_lives: int = player.lives_left
	await _frames(9)
	check(not is_instance_valid(parried) and player.lives_left == parry_lives
		and player.parry_cooldown_left == 0.0, "contact parry kills the roller and rewards the player")

	await _check_wall_contact()
	await _check_platform_routes()
	await _check_distant_pursuit()
	await _check_moving_search_target()
	await _check_contact_next_to_wall()
	await _check_corner_attack()

	for kind in [Kedama.Kind.WHITE, Kedama.Kind.ROLLING, Kedama.Kind.SPIKED, Kedama.Kind.RED]:
		var mob := _spawn(kind, Vector2(20, -1))
		mob.hurtbox.receive_hit(AttackData.new(), player, mob.global_position)
		check(mob.state == EnemyBase.State.DEAD, "one player hit kills variant %d" % kind)
	print("KEDAMA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check_debug_panel() -> void:
	change_scene_to_file("res://ui/main.tscn")
	await scene_changed
	await _frames(3)
	var world := current_scene
	var debug := world.get_node("KedamaDebug")
	var preset_opponents: int = world.enemy_count
	check(world._kedama.size() == 5 and world.enemies_remaining == preset_opponents + 5,
		"main spawns the configured variants alongside the preset opponents")
	_open_debug_panel()
	check(paused and debug.get_node("Overlay").visible, "F3 opens the debug controls and pauses combat")
	var inputs: Array[SpinBox] = debug._fields
	for index in range(inputs.size()):
		inputs[index].get_line_edit().text = str([0, 3, 0, 2][index])
	debug.get_node("%Apply").pressed.emit()
	await _frames(3)
	var counts := PackedInt32Array([0, 0, 0, 0])
	for mob: Kedama in world._kedama:
		counts[mob.kind] += 1
	check(not paused and counts == PackedInt32Array([0, 3, 0, 2])
		and world.enemies_remaining == preset_opponents + 5,
		"typed values apply independently, replace the old mobs and resume combat")
	world.set_kedama_counts(PackedInt32Array([20, 20, 20, 20]))
	await _frames(3)
	check(world._kedama.size() == 20 and world.enemies_remaining == preset_opponents + 20,
		"maximum counts fill every spawn slot")
	var actor := world.get_node("Player") as CharacterBody2D
	var player_position := actor.position
	actor.set_physics_process(false)
	actor.position.y = -286.0
	world.set_kedama_counts(PackedInt32Array([5, 5, 5, 5]))
	await _frames(1)
	var query := PhysicsShapeQueryParameters2D.new()
	query.collision_mask = 1
	var clear_spawns: bool = world._kedama.size() == 20
	for mob: Kedama in world._kedama:
		var body := mob.get_node(^"Body") as CollisionShape2D
		query.shape = body.shape
		query.transform = body.global_transform
		clear_spawns = clear_spawns and mob.position.y < -130.0 \
			and mob.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()
	check(clear_spawns, "spawning near the ceiling gives every enemy room for its entire body")
	actor.position = player_position
	actor.set_physics_process(true)
	world.set_kedama_counts(PackedInt32Array([0, 0, 0, 0]))
	await _frames(3)
	check(world._kedama.is_empty() and world.enemies_remaining == preset_opponents, "zero clears all kedama")
	world.set_kedama_counts(counts)
	await _frames(3)
	reload_current_scene()
	await scene_changed
	await _frames(3)
	check(current_scene.kedama_counts == counts and current_scene._kedama.size() == 5,
		"applied counts are kept when restarting the scene")
	current_scene.queue_free()
	await process_frame


func _check_level_debug_panel() -> void:
	for level in range(1, 4):
		CampaignSave.open_stage(self, level - 1)
		await scene_changed
		var stage: Node2D = current_scene.active_stage
		var placed: Array[Node] = []
		if level == 1:
			placed = stage.get_node(^"Enemies").get_children().filter(
				func(marker: Node) -> bool: return marker is Marker2D)
		var active := get_nodes_in_group(&"enemies").filter(stage.is_ancestor_of)
		check(active.is_empty() and (level != 1 or not placed.is_empty()),
			"level %d starts with nearby enemy placements still to be checked" % level)
		await _frames(3)
		var debug_spawns := get_nodes_in_group(&"enemies").filter(
			func(enemy: Node) -> bool: return enemy.get_parent() == stage)
		check(debug_spawns.is_empty() and stage.enemies_remaining == placed.size(),
			"level %d starts without deferred or cached debug spawns" % level)

	var world: Node2D = current_scene.active_stage
	var debug := world.get_node("KedamaDebug")
	var tabs := debug.get_node("%EnemyTabs") as TabContainer
	var field: SpinBox = debug._test_enemy_field
	_open_debug_panel()
	tabs.current_tab = tabs.get_tab_idx_from_control(debug.get_node("%TestRows"))
	check(paused and field.is_visible_in_tree() and field.value == 0,
		"F3 shows the orange test enemy count starting at zero")
	field.get_line_edit().text = "2"
	debug.get_node("%Apply").pressed.emit()
	await _frames(3)
	var spawned := get_nodes_in_group(&"enemies").filter(world.is_ancestor_of)
	check(not paused and spawned.size() == 2 and world.enemies_remaining == 2,
		"applying a count spawns two opponents and resumes combat")
	for enemy in spawned:
		check(enemy.scene_file_path == "res://enemies/enemy_melee.tscn", "F3 spawns the orange melee enemy")

	world.set_kedama_counts(PackedInt32Array([1, 0, 0, 0]))
	await _frames(3)
	_open_debug_panel()
	check(field.value == 2, "reopening the panel shows the applied count")
	field.get_line_edit().text = "0"
	debug.get_node("%Apply").pressed.emit()
	await _frames(3)
	check(world._opponents.is_empty() and world._kedama.size() == 1 and world.enemies_remaining == 1,
		"zero removes the test enemies and retains enemies from the other tabs")

	world.set_kedama_counts(PackedInt32Array([5, 5, 5, 5]))
	world.set_test_enemy_count(8)
	await _frames(2)
	check(world._kedama.size() == 20 and world._opponents.size() == 8,
		"the level has room for both spawn groups at their limits")
	var spawns_clear := true
	for enemy: EnemyBase in world._opponents:
		var body := enemy.get_node(^"CollisionShape2D") as CollisionShape2D
		for mob: Kedama in world._kedama:
			var other_body := mob.get_node(^"Body") as CollisionShape2D
			spawns_clear = spawns_clear and not body.shape.collide(body.global_transform,
				other_body.shape, other_body.global_transform)
	check(spawns_clear, "orange test enemy spawns do not overlap the kedama")
	current_scene.restart_stage()
	await scene_changed
	await _frames(3)
	world = current_scene.active_stage
	check(get_nodes_in_group(&"enemies").filter(world.is_ancestor_of).is_empty() and world.enemies_remaining == 0,
		"restarting a level clears all debug enemies")
	_open_debug_panel()
	_press_debug_key(KEY_ESCAPE)
	check(not paused and current_scene.active_stage == world, "Escape closes the debug panel before leaving the level")
	_leave_via_settings()
	await _frames(3)
	check(paused and current_scene.has_node(^"CheckpointMap/LevelSelect"),
		"The settings button opens the checkpoint map")
	await _check_level1_doors()
	for level in range(2, 4):
		CampaignSave.open_stage(self, level - 1)
		await scene_changed
		world = current_scene.active_stage
		var actor := world.get_node("Player") as CharacterBody2D
		actor.position = Vector2(0, 3090)
		await _frames(45)
		var result := world.get_node("DuelHUD/Result/Center/Card/Copy/Title") as Label
		check(paused and result.is_visible_in_tree() and result.text == "关卡完成",
			"the player reaches the bottom door and completes level %d" % level)
		_leave_via_settings()
		await _frames(3)
		check(paused and current_scene.has_node(^"CheckpointMap/LevelSelect"),
			"the completion result can open the checkpoint map from level %d" % level)
	paused = false
	current_scene.queue_free()
	await process_frame


func _check_level1_doors() -> void:
	CampaignSave.open_stage(self, 0)
	await scene_changed
	var campaign := current_scene
	var world: Node2D = campaign.active_stage
	var actor := world.get_node(^"Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.hurtbox.is_invincible = true
	var door := world.get_node(^"GuardedDoor") as Node2D
	var arrival := world.get_node(^"GuardedDoorArrival") as Marker2D
	var exit_door := world.get_node(^"ExitDoor") as Node2D
	actor.global_position = door.global_position
	await _frames(2)
	_press_debug_key(KEY_R)
	check(not paused and not door.get_node(^"Keycap").visible, "living guards block the first door")
	await _defeat_guards(world.door_guards)
	await _frames(2)
	check(door.get_node(^"Keycap").visible, "defeating the first guards reveals the R prompt")
	_press_debug_key(KEY_R)
	for _frame in range(Engine.physics_ticks_per_second * 3):
		if not paused:
			break
		await physics_frame
	check(not paused and actor.global_position.is_equal_approx(arrival.global_position),
		"pressing R after defeating the first guards moves the player to the linked room")

	actor.global_position = exit_door.global_position
	await _frames(2)
	_press_debug_key(KEY_R)
	check(not paused and campaign.active_stage == world and not exit_door.get_node(^"Keycap").visible,
		"living exit guards block the final door")
	await _defeat_guards(world.exit_door_guards)
	await _frames(2)
	check(exit_door.get_node(^"Keycap").visible, "defeating the exit guards reveals the R prompt")
	_press_debug_key(KEY_R)
	for _frame in range(Engine.physics_ticks_per_second * 3):
		if not paused and campaign.active_stage.campaign_stage == 1:
			break
		await physics_frame
	check(not paused and campaign.active_stage.campaign_stage == 1,
		"pressing R at the unlocked final door teleports directly to stage two")


func _defeat_guards(guards: Array) -> void:
	for frame in 30:
		if guards.all(func(marker): return is_instance_valid(marker.enemy)):
			for guard in guards:
				guard.enemy.die()
			return
		await process_frame
	check(false, "all nearby guards should be active within 30 frames")


func _open_debug_panel() -> void:
	_press_debug_key(KEY_F3)


func _leave_via_settings() -> void:
	var was_paused := paused
	var overlay := current_scene.active_stage.get_node("DuelHUD/PauseOverlay") as Control
	_press_debug_key(KEY_ESCAPE)
	check(paused and overlay.visible, "Escape opens settings and pauses gameplay")
	_press_debug_key(KEY_ESCAPE)
	check(paused == was_paused and not overlay.visible, "closing settings restores the previous pause state")
	_press_debug_key(KEY_ESCAPE)
	for step in range(3):
		_press_debug_key(KEY_S)
	_press_debug_key(KEY_J)


func _press_debug_key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _check_wall_contact() -> void:
	player.position = Vector2(40, 0)
	var rolling := _spawn(Kedama.Kind.ROLLING, Vector2(-140, -1))
	await _frames(4)
	check(rolling._roll_started, "roller begins pursuit before the wall obstructs it")
	var wall := _add_solid(Vector2(-82, -48), Vector2(12, 96))
	var avoided_wall := false
	for _frame in range(240):
		await physics_frame
		if rolling.position.x > wall.position.x + 20.0:
			avoided_wall = rolling.position.y < -75.0
			break
	check(avoided_wall, "roller flies over a wall added during pursuit (position %s, waypoint %d/%d)" %
		[rolling.position, rolling._air_nav._path_index, rolling._air_nav._path.size()])
	wall.queue_free()
	rolling.queue_free()
	await process_frame


func _check_platform_routes() -> void:
	player.hurtbox.is_invincible = true
	var platform := _add_solid(Vector2(-120, -80), Vector2(176, 16))
	for kind in [Kedama.Kind.RED, Kedama.Kind.ROLLING]:
		player.position = Vector2(-80, 0)
		var pursuer := _spawn(kind, Vector2(-136, -1))
		await _frames(8)
		check(pursuer._red_alerted or pursuer._roll_started, "variant %d sees the player before the platform hides them" % kind)
		player.position = Vector2(-120, -89)
		var went_around := false
		for _frame in range(420):
			await physics_frame
			went_around = went_around or (pursuer.position.y < -76.0 and absf(pursuer.position.x + 120.0) > 97.0)
			if pursuer.position.distance_to(player.position) < 24.0:
				break
		check(went_around and pursuer.position.distance_to(player.position) < 24.0,
			"variant %d follows the player around the side of an overhead platform (%s)" % [kind, pursuer.position])

		player.position = Vector2(-120, 0)
		var exited_side := false
		for _frame in range(420):
			await physics_frame
			exited_side = exited_side or (pursuer.position.y > -89.0 and absf(pursuer.position.x + 120.0) > 97.0)
			if pursuer.position.distance_to(player.position) < 24.0:
				break
		check(exited_side and pursuer.position.distance_to(player.position) < 24.0,
			"variant %d replans and reaches the player below the platform (%s)" % [kind, pursuer.position])
		pursuer.queue_free()
		await process_frame
	platform.queue_free()
	await process_frame


func _check_distant_pursuit() -> void:
	player.hurtbox.is_invincible = true
	var origin := Vector2(2200, 0)
	var floor := _add_solid(origin + Vector2(500, 16), Vector2(1800, 32))
	for kind in [Kedama.Kind.RED, Kedama.Kind.ROLLING]:
		player.position = origin + Vector2(72, 0)
		var pursuer := _spawn(kind, origin + Vector2(-80, -1))
		await _frames(8)
		player.position = origin + Vector2(1200, 0)
		for _frame in range(1150):
			await physics_frame
			if pursuer.position.distance_to(player.position) < 24.0:
				break
		check(pursuer.position.distance_to(player.position) < 24.0,
			"variant %d pursues across more than 1200 px (%s)" % [kind, pursuer.position - origin])
		player.position.y = -850.0
		for _frame in range(850):
			await physics_frame
			if pursuer.position.distance_to(player.position) < 24.0:
				break
		check(pursuer.position.distance_to(player.position) < 24.0,
			"variant %d keeps pursuing a clear target 850 px above it (%s)" % [kind, pursuer.position - origin])
		pursuer.queue_free()
		await process_frame

	var walls: Array[StaticBody2D] = [floor]
	for side in [-1, 1]:
		walls.append(_add_solid(origin + Vector2(side * 280, -680), Vector2(32, 1392)))
	var platforms := 6
	for index in range(platforms):
		var side := -1.0 if index % 2 == 0 else 1.0
		walls.append(_add_solid(origin + Vector2(side * 60.0, -200.0 * (index + 1)), Vector2(440, 24)))
	for kind in [Kedama.Kind.RED, Kedama.Kind.ROLLING]:
		player.position = origin + Vector2(72, 0)
		var pursuer := _spawn(kind, origin + Vector2(-80, -1))
		await _frames(8)
		player.position = origin + Vector2(0, -1310)
		var openings: Array[bool] = []
		openings.resize(platforms)
		openings.fill(false)
		for _frame in range(4200):
			await physics_frame
			var relative := pursuer.position - origin
			for index in range(openings.size()):
				var side := 1.0 if index % 2 == 0 else -1.0
				if absf(relative.y + 200.0 * (index + 1)) < 16.0 and relative.x * side > 160.0:
					openings[index] = true
			if pursuer.position.distance_to(player.position) < 24.0:
				break
		check(not openings.has(false) and pursuer.position.distance_to(player.position) < 24.0,
			"variant %d reaches a far player through six alternating shafts (%s, %s)" %
			[kind, pursuer.position - origin, openings])
		pursuer.queue_free()
		await process_frame
	for wall in walls:
		wall.queue_free()
	await process_frame


func _check_moving_search_target() -> void:
	var origin := Vector2(2200, 0)
	var floor := _add_solid(origin + Vector2(0, 16), Vector2(3000, 32))
	var barrier := _add_solid(origin + Vector2(0, -160), Vector2(3000, 30))
	player.position = origin
	var pursuer := _spawn(Kedama.Kind.RED, origin + Vector2(-80, -1))
	await _frames(8)

	player.position = origin + Vector2(140, -900)
	await _frames(2)
	var navigator := pursuer._air_nav
	var old_goal := navigator._goal
	check(navigator._searching, "the barrier keeps the first search active")

	player.position.x -= 8.0
	await _frames(2)
	check(navigator._goal == old_goal, "small target movements do not reset the search")

	player.position.x -= 272.0
	await _frames(2)
	check(navigator._goal == player.global_position + Vector2(0, -2.0),
		"a large target movement replaces the active search goal")

	pursuer.queue_free()
	barrier.queue_free()
	floor.queue_free()
	await process_frame


func _check_contact_next_to_wall() -> void:
	player.position = Vector2(-35, 0)
	var red := _spawn(Kedama.Kind.RED, Vector2(-140, -1))
	await _frames(8)
	var wall := _add_solid(Vector2(-100, -48), Vector2(20, 96))
	player.position = Vector2(-81.5, 0)
	var touched := false
	for _frame in range(420):
		await physics_frame
		if red.position.x > -79.0 and red._contact._combat_overlaps().has(player.hurtbox):
			touched = true
			break
	check(touched, "red can reach an exposed player standing closer to the wall than its body fits")
	wall.queue_free()
	red.queue_free()
	await process_frame


func _check_corner_attack() -> void:
	player.position = Vector2(0, -170)
	var attack := player.get_node(^"BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	var wall := _add_solid(player.position + Vector2(29, 24), Vector2(12, 100))
	var exposed := _spawn(Kedama.Kind.WHITE, player.position + Vector2(54, -10))
	exposed.set_physics_process(false)
	await _frames(2)
	attack.cancel_attack()
	attack._start_attack(1, Vector2.RIGHT)
	check(not attack.hitboxes[0].has_clear_path_to(exposed.hurtbox.global_position),
		"the wall corner blocks the view of the enemy center")
	attack.advance_combat(0.17)
	check(exposed.state == EnemyBase.State.DEAD, "normal attacks hit the exposed upper edge of a kedama")

	wall.position.y -= 80.0
	var covered := _spawn(Kedama.Kind.WHITE, player.position + Vector2(54, -10))
	covered.set_physics_process(false)
	await _frames(2)
	attack.cancel_attack()
	attack._start_attack(1, Vector2.RIGHT)
	attack.advance_combat(0.17)
	check(covered.state != EnemyBase.State.DEAD, "a fully covered kedama is safe from melee through the wall")
	attack.cancel_attack()
	wall.queue_free()
	covered.queue_free()
	await process_frame


func _spawn(kind: Kedama.Kind, point: Vector2) -> Kedama:
	var enemy := MOB.instantiate() as Kedama
	enemy.kind = kind
	enemy.position = point
	arena.add_child(enemy)
	return enemy


func _add_solid(point: Vector2, size: Vector2) -> StaticBody2D:
	var floor := StaticBody2D.new()
	floor.position = point
	var collider := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	collider.shape = rectangle
	floor.add_child(collider)
	arena.add_child(floor)
	return floor


func _frames(count: int) -> void:
	for _frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
