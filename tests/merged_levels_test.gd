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
	var wind_entry: Vector2 = layout.get_node(^"Level2/Player").position
	_check(not shaft_bounds.intersects(wind_bounds) and not shaft_bounds.intersects(hell_bounds)
		and not wind_bounds.intersects(hell_bounds), "the three authored tile maps do not overlap")
	layout.free()

	change_scene_to_file("res://ui/start.tscn")
	await scene_changed
	_press(KEY_J)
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
	_check(shaft.name == &"Level1" and not campaign.has_node(^"Level2") and not campaign.has_node(^"Level3")
		and get_nodes_in_group(&"player") == [player], "only the first stage enters the gameplay tree")
	_check(shaft.exit_door_guards.all(func(marker): return not is_instance_valid(marker.enemy)),
		"the distant exit guards are not instantiated at entry")
	for key in [KEY_E, KEY_Q, KEY_F]:
		await _tap_skill_key(key)
	var arts: Node = player.time_arts
	_check(arts.unlocked_skills == 0 and arts.knife_cast_left == 0.0 and arts.step_cast_left == 0.0
		and arts.field_cast_left == 0.0 and arts.energy == arts.starting_energy,
		"all three skill inputs are blocked in a new campaign")
	await _collect_skill(player, ^"KnifePickup")
	_check(arts.unlocked_skills == 0b001, "the first pickup unlocks only Suspended Knives")
	var portal := shaft.get_node(^"ExitDoor") as Node2D
	await _stand_at_door(player, portal)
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
	player.life_count = 7
	player.lives_left = 2
	_press(KEY_R)
	var iris := shaft.get_node(^"DoorTransition/Iris") as ColorRect
	_check(paused and iris.visible, "the first exit still begins with the iris")
	_press(KEY_ESCAPE)
	_check(not shaft.get_node(^"DuelHUD/PauseOverlay").visible, "settings stay closed during departure")
	await _until(func() -> bool: return campaign.active_stage != null and campaign.active_stage.campaign_stage == 1)
	var wind: Node2D = campaign.active_stage
	_check(current_scene == campaign and wind != null and wind.name == &"Level2"
		and not campaign.has_node(^"ExitMap") and not campaign.has_node(^"CheckpointMap")
		and not campaign.has_node(^"Level1"),
		"the exit enters stage two directly inside the same main scene")
	if wind == null or wind.name != &"Level2":
		quit(1)
		return
	player = wind.get_node(^"Player")
	player.set_physics_process(false)
	player.hurtbox.is_invincible = true
	var arrival_iris := campaign.get_node_or_null(^"DoorTransition/Iris") as ColorRect
	_check(paused and arrival_iris == iris and arrival_iris.visible
		and is_zero_approx(arrival_iris.material.get_shader_parameter(&"opening"))
		and player.position.is_equal_approx(wind_entry),
		"the closed iris covers the swap to the black entrance door")
	_check(player.life_count == 7 and player.lives_left == 2,
		"the door transfer carries remaining and maximum lives into stage two")
	_press(KEY_ESCAPE)
	_check(not wind.get_node(^"DuelHUD/PauseOverlay").visible, "settings stay closed during arrival")
	await _until(func() -> bool: return not paused)
	_check(not paused and not campaign.has_node(^"DoorTransition"),
		"the iris opens at the entrance and returns control to the player")
	_check(player.time_arts.unlocked_skills == 0b001, "stage two carries only the skill already collected")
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

	wind.set_process(false)
	for path in [^"TeleportDoor", ^"TeleportDoor2", ^"TeleportDoor3", ^"TeleportDoor4"]:
		var door := wind.get_node(path) as Node2D
		await _stand_at_door(player, door)
		_check(player.is_on_floor() and door._can_use(), "%s is usable while standing on its floor" % path)
	var boss_door := wind.get_node(^"TeleportDoor4")
	_press(KEY_R, 0)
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
	arts = player.time_arts
	_check(arts.unlocked_skills == 0b001, "restarting stage two restores its entry skills")
	await _collect_skill(player, ^"FixedTorches/WallTorch33/StepPickup")
	await _tap_skill_key(KEY_Q)
	_check(arts.unlocked_skills == 0b011 and arts.step_cast_left > 0.0,
		"collecting Time Step enables Q and leaves Private Square locked")
	arts._clear()
	await _collect_skill(player, ^"FixedTorches3/NormalMapTorch16/FieldPickup")
	await _tap_skill_key(KEY_F)
	_check(arts.unlocked_skills == 0b111 and arts.field_cast_left > 0.0,
		"collecting Private Square enables F")
	arts._clear()
	player.life_count = 8
	player.lives_left = 3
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
		_check(player.time_arts.unlocked_skills == 0b111, "stage three carries all collected skills")
		_check(player.life_count == 8 and player.lives_left == 3,
			"continuing from the map carries remaining and maximum lives into stage three")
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


func _stand_at_door(player: CharacterBody2D, door: Node2D) -> void:
	player.teleport_to(door.global_position + Vector2(0, -24))
	player.set_physics_process(true)
	await physics_frame
	await physics_frame
	await _until(func() -> bool: return player.is_on_floor())
	player.set_physics_process(false)


func _collect_skill(player: CharacterBody2D, path: NodePath) -> void:
	var pickup := player.get_parent().get_node(path) as Node2D
	var skill: int = pickup.skill
	var slash := Hitbox.new()
	slash.owner_actor = player
	slash.is_basic_slash = true
	player.add_child(slash)
	_check(pickup.hurtbox.receive_hit(AttackData.new(), player, pickup.global_position, Vector2.RIGHT, slash),
		"a basic slash collects %s" % pickup.name)
	slash.queue_free()
	await _until(func() -> bool: return player.time_arts.has_skill(skill))
	_press(KEY_J)
	await _until(func() -> bool: return not paused)


func _tap_skill_key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await physics_frame


func _press(code: Key, device := -1) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		if device >= 0:
			event.device = device
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
