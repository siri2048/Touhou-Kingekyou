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
	var placement_count := 0
	for container in [world.get_node("Enemies"), world.get_node("Enemies2"), world.get_node("Enemies3")]:
		for child in container.get_children():
			placement_count += 1
			check(child is SpawnMarker, "placement is a marker, not an enemy")
	check(placement_count > 0 and world._spawn_markers.size() == placement_count,
		"all authored placements are registered")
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
