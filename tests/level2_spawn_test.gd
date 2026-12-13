extends SceneTree

const CampaignSave := preload("res://common/campaign_save.gd")
const SpawnMarker := preload("res://level/shared/enemy_spawn_marker.gd")
const HAZARD := preload("res://enemies/ruin_hazard.tscn")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)


func _run() -> void:
	CampaignSave.open_stage(self, 1)
	await scene_changed
	var world: Node2D = current_scene.active_stage
	world.set_process(false)
	var player: Node2D = world.get_node("Player")
	player.set_physics_process(false)
	var placements: Array[SpawnMarker] = []
	for container in [world.get_node("Enemies"), world.get_node("Enemies2"), world.get_node("Enemies3")]:
		for child in container.get_children():
			check(child is SpawnMarker, "placement is a marker, not an enemy")
			if child is SpawnMarker:
				placements.append(child)
	check(not placements.is_empty() and placements == world._spawn_markers,
		"register every placement from each container once, in scene order")
	# 在实际地图里选出最密集的出生区，摆怪数量变化不应使测试失效。
	var size: Vector2 = world._spawn_region._screen_size(player)
	var center := Vector2.ZERO
	var expected: Array[SpawnMarker] = []
	for origin in placements:
		var nearby: Array[SpawnMarker] = []
		for other in placements:
			if ((other.global_position - origin.global_position) / size).length_squared() <= other.spawn_screens ** 2:
				nearby.append(other)
		if nearby.size() > expected.size():
			center = origin.global_position
			expected = nearby
	player.global_position = center
	var spawned := 0
	var peak := 0
	var peak_usec := 0
	for frame in range(expected.size() + 1):
		var start := Time.get_ticks_usec()
		world._process(1.0 / 60.0)
		peak_usec = maxi(peak_usec, Time.get_ticks_usec() - start)
		var count := 0
		for placement in expected:
			if is_instance_valid(placement.enemy):
				count += 1
		peak = maxi(peak, count - spawned)
		if frame == 0:
			check(expected.any(func(m): return m.global_position == center and is_instance_valid(m.enemy)),
				"the nearest placement is active on the first frame")
			check(world.has_pending_enemy_near(center, size.length_squared() * 4.0),
				"queued opponents count for a nearby enemy gate")
		spawned = count
		if spawned == expected.size():
			break
	check(spawned == expected.size() and peak <= 4, "a burst is spread over frames without dropping enemies")
	check(not world.has_pending_enemy_near(center, INF), "no queued enemies remain after the batch")
	check(placements.all(func(m): return m in expected or m.enemy == null),
		"no enemy outside the configured radius was spawned")
	print("Dense region: ", spawned, " enemies, peak ", peak, " new per update, ", peak_usec, " us")
	player.global_position = Vector2(100000, 100000)
	world._process(1.0 / 60.0)
	await process_frame
	check(expected.all(func(m): return m.enemy == null or m.enemy is KisumeBoss),
		"teleporting outside the indexed region unloads its ordinary enemies")
	player.global_position = center
	world._process(1.0 / 60.0)
	player.global_position = Vector2(100000, 100000)
	world._process(1.0 / 60.0)
	await process_frame
	check(expected.all(func(m): return m.enemy == null or m.enemy is KisumeBoss),
		"abandoning a partially loaded group discards outstanding spawns")
	var marker := SpawnMarker.new()
	marker.enemy_scene = HAZARD
	marker.enemy_kind = 2
	world.add_child(marker)
	marker.global_position = Vector2(100000, 100000)
	var screen := Vector2(400, 640)
	player.global_position = marker.global_position + Vector2(801, 0)
	marker.update_spawn(player, screen)
	check(marker.enemy == null, "outside two screens does not generate")
	player.global_position = marker.global_position + Vector2(800, 0)
	marker.update_spawn(player, screen)
	var first := marker.enemy
	check(is_instance_valid(first) and first.kind == 2, "two screens generates correct variant")
	first.set_physics_process(false)
	for i in range(60):
		first._physics_process(1.0 / 60.0)
		check(is_equal_approx(first.global_position.x, marker.global_position.x)
			and absf(first.global_position.y - marker.global_position.y) <= 6.01, "hover is anchored")
	player.global_position = marker.global_position + Vector2(1100, 0)
	marker.update_spawn(player, screen)
	await process_frame
	check(not is_instance_valid(first) and not marker.defeated, "distance unload is not death")
	player.global_position = marker.global_position
	marker.update_spawn(player, screen)
	check(is_instance_valid(marker.enemy), "return spawns again")
	marker.enemy.die()
	await process_frame
	marker.update_spawn(player, screen)
	check(marker.defeated and not is_instance_valid(marker.enemy), "death prevents respawning")
	var wisp_marker := SpawnMarker.new()
	wisp_marker.enemy_scene = HAZARD
	wisp_marker.enemy_kind = 1
	world.add_child(wisp_marker)
	wisp_marker.global_position = marker.global_position
	wisp_marker.update_spawn(player, screen)
	var wisp := wisp_marker.enemy
	wisp.set_physics_process(false)
	for i in range(60):
		wisp._physics_process(1.0 / 60.0)
		check(is_equal_approx(wisp.global_position.x, wisp_marker.global_position.x)
			and absf(wisp.global_position.y - wisp_marker.global_position.y) <= 6.01, "wisp hover is anchored")
	wisp.queue_free()
	await process_frame
	wisp_marker.update_spawn(player, screen)
	check(not wisp_marker.defeated and wisp_marker.enemy == null, "expiry is not death or immediate respawn")
	player.global_position = wisp_marker.global_position + Vector2(1100, 0)
	wisp_marker.update_spawn(player, screen)
	player.global_position = wisp_marker.global_position
	wisp_marker.update_spawn(player, screen)
	check(is_instance_valid(wisp_marker.enemy), "expired wisp rearms after leaving")
	var saved_marker: SpawnMarker = world._spawn_markers[0]
	saved_marker.defeated = true
	var defeated: PackedStringArray = world._saved_enemy_progress()
	saved_marker.defeated = false
	world._restore_enemy_progress(defeated)
	check(saved_marker.defeated, "save restores defeated markers")
	print("Level 2 spawn tests: ", failures, " failures")
	quit(failures)
