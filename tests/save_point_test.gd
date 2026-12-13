extends SceneTree

const Save := preload("res://common/campaign_save.gd")
const LEVEL := preload("res://level/main.tscn")
const POINTS := [
	{"Point1": Vector2(128, 2858)},
	{"Point1": Vector2(5488, -64), "Point7": Vector2(2560, 13920)},
	{},
]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Save.save_path = "res://.godot/flag_test_%d.cfg" % OS.get_process_id()
	Save.begin_new_game()
	root.get_node(^"Juice").hitstop_enabled = false
	_check_authored_layout()
	Save.open_stage(self, 0)
	await scene_changed
	var initial_world: Node2D = current_scene.active_stage
	var locked_map := await _open_from_settings()
	_check(locked_map._targets.is_empty(), "A new game starts with every map node locked")
	_click_node(locked_map, 0)
	_press(KEY_J)
	await process_frame
	_check(is_instance_valid(locked_map) and current_scene.active_stage == initial_world,
		"Clicking a locked node or pressing J must not respawn")
	_press(KEY_ESCAPE)
	await scene_changed
	_check(not paused and current_scene.scene_file_path == "res://ui/start.tscn",
		"Escape from the settings map returns to the title")
	var order := 0
	for stage in Save.LEVEL_NAMES.size():
		Save.open_stage(self, stage)
		await scene_changed
		var world: Node2D = current_scene.active_stage
		var player := world.get_node(^"Player") as CharacterBody2D
		player.set_physics_process(false)
		world.set_invincible_mode(true)
		await _settle()
		var group := world.get_node_or_null(^"SavePoints")
		var points: Array = group.get_children() if group != null else []
		_check(points.size() == POINTS[stage].size(), "Unexpected save point count in stage %d" % stage)
		if points.is_empty():
			continue
		player.time_arts.unlocked_skills = 7
		var previous: Area2D
		for point: Area2D in points:
			var pos := point.global_position
			_check(point.position == POINTS[stage].get(String(point.name)), "Unexpected flag location")
			var ray := PhysicsRayQueryParameters2D.create(pos - Vector2(0, 72), pos + Vector2(0, 32), 1)
			var hit := world.get_world_2d().direct_space_state.intersect_ray(ray)
			var feet: Vector2 = hit.get("position", pos)
			var body := player.get_node(^"PhysicsBox") as CollisionShape2D
			var trigger := point.get_node(^"CollisionShape2D") as CollisionShape2D
			var standing_box := Transform2D(0.0, feet) * body.transform * body.shape.get_rect()
			_check(not hit.is_empty() and standing_box.intersects(trigger.global_transform * trigger.shape.get_rect()),
				"A player standing on the floor reaches %s" % point.get_path())
			_check(point.get_node(^"Pole").visible and not point.get_node(^"Flag").visible,
				"Unused pole must be empty")
			_check(not Save.has_checkpoint(order), "Checkpoint remains locked before contact")
			var dash := (order + 1) / 8.0
			player._set_dash_time(dash)
			player.lives_left = 1
			player.time_arts.energy = 32.0 + order
			player.global_position = feet + Vector2(12, 0)
			await _settle()
			_check(player.lives_left == player.life_count and player.time_arts.energy == player.time_arts.CAPACITY,
				"Touching the flag refills health and time energy")
			_check(Save.has_checkpoint(order), "Touching the flag unlocks its map node")
			order += 1
			var data := Save.read_slot(1)
			_check(data.get("stage") == stage and data.get("checkpoint") == String(point.name)
				and data.get("position") == world.to_local(pos) and data.get("velocity") == Vector2.ZERO
				and data.get("save_order") == order, "Failed autosave at %s" % point.get_path())
			_check(data.get("lives") == player.life_count and data.get("energy") == player.time_arts.CAPACITY
				and is_equal_approx(data.get("dash", 0.0), dash), "The flag saves full health and energy with the existing dash meter")
			_check(point.get_node(^"Flag").visible and not point.get_node(^"Pole").visible, "Flag did not rise")
			if previous != null:
				_check(not previous.get_node(^"Flag").visible and previous.get_node(^"Pole").visible,
					"Previous flag still active")
			previous = point
		var last := previous.name
		Save.load_into(self, 1)
		await scene_changed
		world = current_scene.active_stage
		await _settle()
		_check(world.get_node(^"Player").time_arts.unlocked_skills == 7, "Lost unlocked skills")
		var flag := world.get_node("SavePoints/%s/Flag" % last) as Sprite2D
		var frames := {}
		for tick in 70:
			frames[flag.frame] = true
			await process_frame
		_check(flag.visible and frames.size() == 8, "Expected eight waving flag frames")
		_check(Save.read_slot(1).get("save_order") == order, "Loading must not trigger a write")

	# Simulate launching a fresh process and loading the campaign slot.
	Save.begin_new_game()
	Save.load_into(self, 1)
	await scene_changed
	var map := await _open_from_settings()
	_check(map._targets == [0, 1, 2], "All three checkpoint unlocks persist in the slot")
	for index in [1, 2, 0]:
		var campaign_id := current_scene.get_instance_id()
		scene_changed.connect(func() -> void:
			current_scene.active_stage.get_node(^"Player").set_physics_process(false), CONNECT_ONE_SHOT)
		if index == 0:
			_press(KEY_J)
		else:
			_click_node(map, index)
		for tick in 8:
			await process_frame
			if current_scene != null and current_scene.get_instance_id() != campaign_id:
				break
		var changed := current_scene != null and current_scene.get_instance_id() != campaign_id
		_check(changed, "Selecting an unlocked node enters its stage")
		if not changed:
			quit(1)
			return
		var world: Node2D = current_scene.active_stage
		var player := world.get_node(^"Player") as CharacterBody2D
		player.set_physics_process(false)
		var fade := world.get_node_or_null(^"CheckpointFade") as CanvasLayer
		_check(paused and fade != null and fade.get_child(0).color == Color.BLACK,
			"Map travel starts fully black")
		var saw_partial_fade := false
		for tick in 120:
			if not paused or not is_instance_valid(fade):
				break
			var opacity: float = fade.get_child(0).color.a
			if opacity > 0.0 and opacity < 1.0:
				saw_partial_fade = true
			await process_frame
		_check(saw_partial_fade and not paused and not world.has_node(^"CheckpointFade"),
			"Map travel fades in and returns control")
		await _settle()
		var checkpoint: Array = Save.MAP_CHECKPOINTS[index]
		_check(world.campaign_stage == checkpoint[0] and player.position.is_equal_approx(POINTS[checkpoint[0]][checkpoint[1]])
			and is_equal_approx(player.dash_time_left, (index + 1) / 8.0) and player.velocity.is_zero_approx()
			and not player.is_dead, "Map node %d revives with its own position and progress" % index)
		_check(player.lives_left == player.life_count and player.time_arts.energy == player.time_arts.CAPACITY,
			"Map node %d revives with full health and time energy" % index)
		player.lives_left = 1
		player._on_damaged(AttackData.new(), null, player.global_position)
		await process_frame
		var death_button := world.get_node(^"DuelHUD/Result/Center/Card/Copy/MapButton") as Button
		_check(death_button.is_visible_in_tree() and death_button.text == "回到地图", "Death offers Return to Map")
		_press(KEY_J)
		await process_frame
		map = current_scene.get_node_or_null(^"CheckpointMap/LevelSelect")
		_check(map != null, "The death button opens the checkpoint map")
		if map == null:
			quit(1)
			return
	_press(KEY_ESCAPE)
	await scene_changed
	_check(not paused and current_scene.scene_file_path == "res://ui/start.tscn",
		"Escape from the death map returns to the title")
	_check(Save.read_slot(1).get("save_order") == order, "Map travel must not trigger a write")
	var legacy := ConfigFile.new()
	legacy.load(Save.slot_path(1))
	var legacy_progress: Dictionary = legacy.get_value("save", "progress")
	legacy_progress.erase("checkpoints")
	legacy_progress["lives"] = 1
	legacy_progress["energy"] = 12.0
	legacy.set_value("save", "progress", legacy_progress)
	legacy.save(Save.slot_path(1))
	Save.load_into(self, 1)
	await scene_changed
	_check(not Save.has_checkpoint(0) and not Save.has_checkpoint(1) and Save.has_checkpoint(2),
		"Older files restore the matching checkpoint")
	await _settle()
	var legacy_player := current_scene.active_stage.get_node(^"Player") as CharacterBody2D
	_check(legacy_player.lives_left == legacy_player.life_count
		and legacy_player.time_arts.energy == legacy_player.time_arts.CAPACITY,
		"An older save at a valid flag refills health and energy without overwriting the slot")
	_check(Save.read_slot(1).get("energy") == 12.0 and Save.read_slot(1).get("save_order") == order,
		"Loading an older flag does not write a new autosave")
	legacy_progress["checkpoint"] = "Point6"
	legacy.set_value("save", "progress", legacy_progress)
	legacy.save(Save.slot_path(1))
	Save.load_into(self, 1)
	await scene_changed
	legacy_player = current_scene.active_stage.get_node(^"Player")
	legacy_player.set_physics_process(false)
	await process_frame
	_check(not Save.has_checkpoint(2) and legacy_player.position.is_equal_approx(Vector2(5922, -66)),
		"An old save from a removed flag loads at the stage entrance")
	_check(legacy_player.lives_left == 1 and legacy_player.time_arts.energy == 12.0,
		"Loading at the stage entrance restores the saved meters")

	Save.begin_new_game()
	_check(Save.autosave_slot() == 2, "New runs should use a free slot")
	var progress := Save.read_slot(1)
	for slot in [2, 3, 1]:
		_check(Save.save(slot, progress) == OK and Save.autosave_slot() == slot, "Keep active slot")
	Save.begin_new_game()
	_check(Save.autosave_slot() == 2, "Use oldest save when all slots are full")
	for slot in range(1, Save.SLOT_COUNT + 1):
		DirAccess.remove_absolute(Save.slot_path(slot))
	print("SAVE POINTS: %d points, %d failures" % [order, failures])
	quit(1 if failures else 0)


func _check_authored_layout() -> void:
	var layout := LEVEL.instantiate()
	for stage in POINTS.size():
		var group := layout.get_node_or_null("Level%d/SavePoints" % (stage + 1))
		var names: Array[String] = []
		if group != null:
			for point in group.get_children():
				names.append(String(point.name))
		var expected: Dictionary = POINTS[stage]
		_check(names.size() == expected.size() and names.all(func(point_name: String) -> bool:
			return expected.has(point_name)),
			"The authored scene contains exactly the expected points for stage %d" % stage)

	var shaft_points := layout.get_node(^"Level1/SavePoints")
	var stale_point := shaft_points.get_node(^"Point1").duplicate()
	stale_point.name = &"RetiredPoint"
	shaft_points.add_child(stale_point)
	root.add_child(layout)
	_check(not shaft_points.has_node(^"RetiredPoint"),
		"A restored copy of a retired flag is removed when the stage starts")
	layout.free()


func _open_from_settings() -> Control:
	_press(KEY_ESCAPE)
	var settings: Control = current_scene.active_stage.get_node(^"DuelHUD/PauseOverlay/Center/SettingsPage")
	var button := settings.get_node(^"%LevelSelectButton") as Button
	_check(button.is_visible_in_tree() and button.text == "回到地图", "Escape settings offers Return to Map")
	button.pressed.emit()
	await process_frame
	return current_scene.get_node(^"CheckpointMap/LevelSelect")


func _press(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	root.push_input(key, true)


func _click_node(map: Control, index: int) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = map._art_offset(map._art_scale()) + map.STAGE_POSITIONS[index] * map._art_scale()
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)


func _settle() -> void:
	for tick in 4:
		await physics_frame


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
