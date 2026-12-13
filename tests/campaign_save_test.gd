extends SceneTree

const CampaignSave := preload("res://common/campaign_save.gd")
const TITLE := "res://ui/start.tscn"

var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	CampaignSave.save_path = "user://campaign_test_%d.cfg" % OS.get_process_id()
	CampaignSave.begin_new_game()
	change_scene_to_file(TITLE)
	await scene_changed
	_press(KEY_D)
	_press(KEY_J)
	var panel := current_scene.get_node(^"SavePanel")
	check(panel.visible and panel._slot_buttons.size() == 3 and panel._load_button.disabled
		and not panel._save_button.visible, "the title displays three empty slots and disables loading")
	_press(KEY_S)
	check(panel._selected_slot == 2 and panel._slot_buttons[1].button_pressed and panel._load_button.disabled,
		"S selects the second slot without changing saved data")
	_press(KEY_ESCAPE)
	check(not panel.visible and current_scene.scene_file_path == TITLE, "Escape closes the title save menu")

	change_scene_to_file(CampaignSave.LEVELS[0])
	await scene_changed
	var world := current_scene
	_kill_player(world)
	await process_frame
	check(world.get_node(^"DuelHUD/Result/Center/Card/Copy/Restart").text == "按 R 键重新开始",
		"dying without a save shows the ordinary restart hint")
	_press(KEY_R)
	await scene_changed
	world = current_scene
	check(world.scene_file_path == CampaignSave.LEVELS[0] and not world.get_node(^"Player").is_dead,
		"the death shortcut restarts the current level when the slots are empty")
	var player := world.get_node(^"Player") as CharacterBody2D
	player.set_physics_process(false)
	var defeated_paths := PackedStringArray()
	world._duel_hud._high_score = 1000
	for guard: EnemyBase in world.door_guards:
		defeated_paths.append(String(world.get_path_to(guard)))
		guard.die()
	var destination: Vector2 = world.get_node(^"GuardedDoorArrival").global_position
	player.global_position = destination
	player.lives_left = 4
	player.time_arts.energy = 39.0
	player._set_dash_time(0.42)
	player.animated_sprite.flip_h = true
	check(world.get_node_or_null(^"SavePanel") == null
		and world.get_node_or_null(^"ScreenLayout/Columns/LeftHUD/Contents/Keys/SaveMenu") == null,
		"levels do not mount an in-level SavePanel or F5 save key hint")
	check(CampaignSave.mark_monster_seen("ruin.skeleton"), "first encounter is new before saving")
	_press(KEY_F5)
	check(not paused and world.get_node_or_null(^"SavePanel") == null,
		"pressing F5 inside a level does not pause or open a save menu")
	check(CampaignSave.save(1, world.capture_save_progress()) == OK,
		"slot 1 saves captured level progress")
	var saved := CampaignSave.read_slot(1)
	check(saved.get("position") == destination and saved.get("lives") == 4
		and saved.get("defeated") == defeated_paths and saved.get("score") == 2,
		"saving writes the position, lives, defeated guards and score")
	check(CampaignSave.mark_monster_seen("ruin.shield")
		and not CampaignSave.mark_monster_seen("ruin.shield")
		and CampaignSave.read_slot(1)["seen_monsters"].has("ruin.shield"),
		"encounters persist immediately for the active slot")
	player.lives_left = 3
	check(CampaignSave.save(1, world.capture_save_progress()) == OK
		and CampaignSave.read_slot(1).get("lives") == 3, "overwriting replaces the checkpoint on disk")

	# 去掉新版本的保存顺序，模拟此前的单槽文件。
	var legacy := ConfigFile.new()
	legacy.load(CampaignSave.save_path)
	var legacy_progress: Dictionary = legacy.get_value("save", "progress")
	legacy_progress.erase("save_order")
	legacy.set_value("save", "progress", legacy_progress)
	legacy.save(CampaignSave.save_path)
	check(CampaignSave.read_slot(1).get("lives") == 3 and CampaignSave.latest_slot() == 1,
		"slot 1 reads the existing single-slot file without migration")

	for slot in [2, 3]:
		CampaignSave.begin_new_game()
		change_scene_to_file(CampaignSave.LEVELS[slot - 1])
		await scene_changed
		current_scene.get_node(^"Player").lives_left = slot + 3
		CampaignSave.mark_monster_seen("slot_%d.monster" % slot)
		check(CampaignSave.save(slot, current_scene.capture_save_progress()) == OK,
			"slot %d saves independent campaign progress" % slot)
	check(CampaignSave.read_slot(1).get("lives") == 3 and CampaignSave.read_slot(2).get("lives") == 5
		and CampaignSave.read_slot(3).get("lives") == 6 and CampaignSave.latest_slot() == 3,
		"the three slots keep independent progress in manual save order")
	check(CampaignSave.read_slot(2)["seen_monsters"] == PackedStringArray(["slot_2.monster"])
		and CampaignSave.read_slot(3)["seen_monsters"] == PackedStringArray(["slot_3.monster"]),
		"starting separate campaigns keeps the monster encounter history independent")

	change_scene_to_file(TITLE)
	await scene_changed
	CampaignSave.begin_new_game()
	_press(KEY_D)
	_press(KEY_J)
	panel = current_scene.get_node(^"SavePanel")
	check(panel._load_button.has_focus() and not panel._load_button.disabled,
		"the title enables loading an existing checkpoint")
	_press(KEY_J)
	await scene_changed
	world = current_scene
	player = world.get_node(^"Player") as CharacterBody2D
	player.set_physics_process(false)
	await process_frame
	check(world.scene_file_path == CampaignSave.LEVELS[0] and player.global_position.is_equal_approx(destination)
		and player.lives_left == 3 and is_equal_approx(player.time_arts.energy, 39.0)
		and is_equal_approx(player.dash_time_left, 0.42) and player.animated_sprite.flip_h,
		"loading from the title restores the player state in the saved level")
	check(world._door_guards_remaining == 0 and world._exit_door_guards_remaining > 0
		and world._duel_hud.current_score() == 2 and not world.has_node(NodePath(defeated_paths[0])),
		"loading restores guard gates and score without re-awarding defeated enemies")
	check(not CampaignSave.mark_monster_seen("ruin.skeleton") and not CampaignSave.mark_monster_seen("ruin.shield"),
		"neither monster introduces itself again after reloading")
	check(CampaignSave.mark_monster_seen("ruin.wisp") and CampaignSave.latest_slot() == 3
		and not CampaignSave.read_slot(3)["seen_monsters"].has("ruin.wisp"),
		"an encounter update affects only the active slot and never changes the manual save order")

	player.is_dead = true
	paused = true
	_press(KEY_F5)
	check(world.get_node_or_null(^"SavePanel") == null,
		"pressing F5 on the death screen does not open a save menu")
	paused = false
	change_scene_to_file(TITLE)
	await scene_changed
	_press(KEY_D)
	_press(KEY_J)
	panel = current_scene.get_node(^"SavePanel")
	_press(KEY_S)
	check(panel._selected_slot == 2 and panel._load_button.has_focus(), "the title save panel can select slot 2")
	_press(KEY_J)
	await scene_changed
	check(not paused and current_scene.scene_file_path == CampaignSave.LEVELS[1] and CampaignSave.active_slot == 2,
		"loading slot 2 from the title resumes that slot")
	_kill_player(current_scene)
	await process_frame
	check(current_scene.get_node(^"DuelHUD/Result/Center/Card/Copy/Restart").text == "按 R 键读取最近存档",
		"the death screen advertises loading the latest save")
	_press(KEY_R)
	await scene_changed
	await process_frame
	check(not paused and current_scene.scene_file_path == CampaignSave.LEVELS[2]
		and current_scene.get_node(^"Player").lives_left == 6 and CampaignSave.active_slot == 3,
		"R after death loads the most recently saved checkpoint, even when another slot was active")
	var copied_progress: Dictionary = current_scene.capture_save_progress()
	check(CampaignSave.save(2, copied_progress) == OK and CampaignSave.latest_slot() == 2,
		"overwriting a lower slot makes it the newest save")
	check(CampaignSave.read_slot(2)["seen_monsters"] == CampaignSave.read_slot(3)["seen_monsters"]
		and CampaignSave.mark_monster_seen("slot_2.copy")
		and not CampaignSave.read_slot(3)["seen_monsters"].has("slot_2.copy"),
		"two slots can save the same run and then track future encounters separately")
	CampaignSave.begin_new_game()
	check(CampaignSave.mark_monster_seen("ruin.skeleton"), "a new run starts with its own encounter history")
	for slot in range(1, CampaignSave.SLOT_COUNT + 1):
		DirAccess.remove_absolute(CampaignSave.slot_path(slot))
	print("CAMPAIGN SAVE: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _kill_player(world: Node) -> void:
	var player := world.get_node(^"Player") as CharacterBody2D
	player.lives_left = 1
	player._on_damaged(AttackData.new(), null, player.global_position)


func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
