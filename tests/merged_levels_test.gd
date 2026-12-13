extends SceneTree

const CampaignSave := preload("res://common/campaign_save.gd")
const MAIN := preload("res://level/main.tscn")
const STORY_TEXT := preload("res://begin story/scene_text.gd")

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	var layout := MAIN.instantiate()
	var shaft_bounds := _tile_bounds(layout.get_node(^"Level1/BackgroundWall"))
	var wind_bounds := _tile_bounds(layout.get_node(^"Level2/BackgroundWall"))
	var hell_bounds := _tile_bounds(layout.get_node(^"Level3/BackgroundWall"))
	_check(not shaft_bounds.intersects(wind_bounds) and not shaft_bounds.intersects(hell_bounds)
		and not wind_bounds.intersects(hell_bounds), "the three authored tile maps do not overlap")
	layout.free()

	change_scene_to_file("res://begin story/begin_story_game.tscn")
	await scene_changed
	while current_scene._transitioning:
		await process_frame
	current_scene._beat_index = STORY_TEXT.BEATS.size() - 1
	current_scene._advance_beat()
	await scene_changed
	var campaign := current_scene
	_check(campaign.scene_file_path == CampaignSave.MAIN_SCENE,
		"finishing the last story beat enters the merged scene directly")
	var shaft: Node2D = campaign.active_stage
	var player := shaft.get_node(^"Player") as CharacterBody2D
	player.set_physics_process(false)
	player.hurtbox.is_invincible = true
	_check(campaign.get_child_count() == 1 and shaft.name == &"Level1"
		and get_nodes_in_group(&"player") == [player], "only the first stage enters the gameplay tree")
	_check(get_nodes_in_group(&"enemies").is_empty(), "the distant shaft enemies are not instantiated at entry")
	var portal := shaft.get_node(^"ExitDoor") as Node2D
	player.global_position = portal.global_position
	await process_frame
	await process_frame
	_press(KEY_R)
	_check(not paused and not portal.get_node(^"Keycap").visible, "living exit guards keep the door locked")
	# 六个出口守卫至少需要两次更新。先确认门仍锁定，再等待本批守卫就绪。
	await _until(func() -> bool:
		return shaft.exit_door_guards.all(func(m): return is_instance_valid(m.enemy)))
	for marker: Marker2D in shaft.exit_door_guards:
		_check(is_instance_valid(marker.enemy), "the nearby guard is streamed in")
		if not is_instance_valid(marker.enemy):
			quit(1)
			return
		marker.enemy.die()
	await process_frame
	await process_frame
	_press(KEY_R)
	var iris := shaft.get_node(^"DoorTransition/Iris") as ColorRect
	_check(paused and iris.visible, "the first exit still begins with the iris")
	await _until(func() -> bool: return campaign.active_stage == null)
	var map := campaign.get_node_or_null(^"ExitMap/LevelSelect") as Control
	_check(map != null and not paused and get_nodes_in_group(&"player").is_empty(),
		"the same main scene hosts the exit map with the old stage cleaned up")
	if map == null:
		quit(1)
		return
	var arrival_fade := map.get_node(^"ArrivalFade") as ColorRect
	_check(arrival_fade.visible and map._selected_stage == map.CONTINUE_TARGET
		and map._targets.size() == 1,
		"the map fades in with Continue selected and unvisited checkpoints locked")
	await _until(func() -> bool: return not arrival_fade.visible)
	_press(KEY_J)
	await _until(func() -> bool: return campaign.active_stage != null)
	var wind: Node2D = campaign.active_stage
	_check(current_scene == campaign and wind != null and wind.name == &"Level2",
		"confirming the map enters stage two inside the same main scene")
	if wind == null:
		quit(1)
		return
	player = wind.get_node(^"Player")
	player.set_physics_process(false)
	player.hurtbox.is_invincible = true
	var boss_marker: Marker2D = wind.get_node(^"Enemies/KisumeBossSpawn")
	_check(get_nodes_in_group(&"player") == [player] and boss_marker.enemy == null,
		"only the active player exists and the distant Boss stays unloaded")

	var passage := wind.get_node(^"PassageTeleport")
	var body := player.get_node(^"PhysicsBox") as CollisionShape2D
	var offset := body.global_position - player.global_position
	var entrance: Rect2 = passage.get_node(^"UpperTrigger").get_global_rect()
	var arrival: Rect2 = passage.get_node(^"LowerTrigger").get_global_rect()
	player.global_position = entrance.get_center() - offset
	await _until(func() -> bool: return paused)
	_check(passage.get_node(^"Transition/Fade").visible, "the shifted passage triggers its original fade")
	await _until(func() -> bool: return not paused)
	_check(player.global_position.is_equal_approx(arrival.get_center() + Vector2(0, 32) - offset),
		"the passage arrives at the translated lower trigger")

	var boss_door := wind.get_node(^"TeleportDoor4")
	wind.set_process(false)
	player.global_position = boss_door.global_position
	_press(KEY_R)
	_check(paused and boss_door.get_node(^"DoorTransition/Iris").visible,
		"the second stage's guarded portal keeps the iris transition")
	await _until(func() -> bool: return is_instance_valid(boss_marker.enemy))
	var boss := boss_marker.enemy as KisumeBoss
	_check(paused and boss != null and player.global_position.is_equal_approx(boss_door.arrival.global_position),
		"the Boss is instantiated at the destination before the iris opens")
	await _until(func() -> bool: return not paused)
	if boss != null:
		boss.set_physics_process(false)
		boss.current_hp -= 1
		var hp := boss.current_hp
		wind.set_process(true)
		player.global_position = wind.to_global(Vector2(5922, -66))
		await process_frame
		await process_frame
		_check(boss_marker.enemy == boss and boss.current_hp == hp, "distance unloading preserves the active Boss fight")

	var exit := wind.get_node(^"Props/WoodenDoorBottom/LevelExit") as Area2D
	player.global_position = exit.global_position - offset
	await _until(func() -> bool: return paused)
	var result := wind.get_node(^"DuelHUD/Result/Center/Card/Copy/Title") as Label
	_check(paused and result.is_visible_in_tree() and result.text == "关卡完成",
		"stage two still completes at its translated exit")
	var campaign_id := campaign.get_instance_id()
	_press(KEY_R)
	await _until(func() -> bool: return current_scene != null and current_scene.get_instance_id() != campaign_id)
	_check(not paused and current_scene != null and current_scene.get_instance_id() != campaign_id
		and current_scene.scene_file_path == CampaignSave.MAIN_SCENE
		and current_scene.active_stage.name == &"Level2", "restarting from the result returns to stage two")

	campaign = current_scene
	wind = campaign.active_stage
	player = wind.get_node(^"Player")
	player.set_physics_process(false)
	player.global_position = wind.level_exit.global_position - offset
	await _until(func() -> bool: return paused)
	_press(KEY_J)
	await _until(func() -> bool: return campaign.has_node(^"CheckpointMap/LevelSelect"))
	var third_map := campaign.get_node_or_null(^"CheckpointMap/LevelSelect") as Control
	_check(third_map != null and third_map._selected_stage == third_map.CONTINUE_TARGET,
		"the second exit offers Continue on the checkpoint map")
	_press(KEY_J)
	await _until(func() -> bool: return campaign.active_stage.campaign_stage == 2)
	var hell: Node2D = campaign.active_stage
	_check(current_scene == campaign and hell != null and hell.campaign_stage == 2,
		"selecting the third stage stays inside the merged scene")
	if hell != null:
		player = hell.get_node(^"Player")
		player.set_physics_process(false)
		body = player.get_node(^"PhysicsBox")
		exit = hell.level_exit
		player.global_position = exit.global_position - (body.global_position - player.global_position)
		await _until(func() -> bool: return paused)
		result = hell.get_node(^"DuelHUD/Result/Center/Card/Copy/Title")
		_check(paused and result.is_visible_in_tree() and result.text == "关卡完成",
			"the third stage still completes at its translated exit")
	print("MERGED LEVELS: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _tile_bounds(layer: TileMapLayer) -> Rect2:
	var cells := layer.get_used_rect()
	var tile := Vector2(layer.tile_set.tile_size)
	var stage := layer.get_parent() as Node2D
	return stage.transform * layer.transform * Rect2(Vector2(cells.position) * tile, Vector2(cells.size) * tile)


func _until(condition: Callable) -> void:
	for frame in range(210):
		if condition.call():
			return
		await physics_frame


func _press(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
