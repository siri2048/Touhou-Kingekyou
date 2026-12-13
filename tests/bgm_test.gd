extends SceneTree

const CampaignSave := preload("res://common/campaign_save.gd")

var music: BackgroundMusic
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	music = root.get_node("Bgm")
	root.get_node("Juice").hitstop_enabled = false
	CampaignSave.save_path = "user://bgm_test_%d.cfg" % OS.get_process_id()
	var volume := music.volume_percent
	music.set_volume_percent(0)
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"BGM")), "music can be muted")
	music.set_volume_percent(volume)

	change_scene_to_file("res://ui/start.tscn")
	await scene_changed
	_expect("title")
	_press(KEY_J)
	await scene_changed
	_expect("story")
	while current_scene._transitioning:
		await process_frame
	current_scene._finish_story()
	await scene_changed
	_check(current_scene.scene_file_path == CampaignSave.MAIN_SCENE
		and current_scene.active_stage.campaign_stage == 0, "the opening story leads directly to stage one")

	for index in range(3):
		if index > 0:
			CampaignSave.open_stage(self, index)
			await scene_changed
		var world: Node = current_scene.active_stage
		_check(current_scene.scene_file_path == CampaignSave.MAIN_SCENE
			and world.campaign_stage == index, "stage %d uses the merged scene" % (index + 1))
		_expect(["shaft", "wind", "hell"][index])
		var player := music._current
		_press(KEY_ESCAPE)
		await create_timer(0.4).timeout
		_check(paused and player == music._current and player.playing and not player.stream_paused
			and not music._previous.playing, "pause settings menu keeps one song playing")
		_press(KEY_ESCAPE)
		if index == 0:
			var actor := world.get_node("Player")
			actor.lives_left = 1
			actor._on_damaged(AttackData.new(), null, actor.global_position)
			await process_frame
			_expect("fall", false)
			_press(KEY_R)
			await scene_changed
			_expect("shaft")
		elif index == 1:
			world.set_kisume_count(1)
			await physics_frame
			await process_frame
			_expect("kisume")
			world.set_kisume_count(0)
			await physics_frame
			await process_frame
			_expect("wind")
		else:
			world._on_level_exit_entered(world.get_node("Player"))
			_expect("clear", false)
			await create_timer(0.4).timeout
			_check(paused and not music._current.stream_paused and not music._previous.playing,
				"clear fanfare fades in while gameplay is paused")
		_press(KEY_ESCAPE)
		_check(paused and not music._current.stream_paused, "settings keep music playing")
		for step in range(3):
			_press(KEY_S)
		_press(KEY_J)
		await process_frame
		_check(current_scene.has_node(^"CheckpointMap/LevelSelect"), "settings open the checkpoint map")
		_expect("map")
		_press(KEY_ESCAPE)
		await scene_changed
		_check(not paused and current_scene.scene_file_path == "res://ui/start.tscn",
			"Escape on the map returns to the active title screen")
		_expect("title")

	paused = false
	change_scene_to_file("res://level/shared/exit_map.tscn")
	await scene_changed
	_expect("clear", false)
	music._current.finished.emit()
	_expect("map")
	change_scene_to_file("res://level/shared/exit_map.tscn")
	await scene_changed
	var fanfare := music._current
	change_scene_to_file("res://tests/boss_test.tscn")
	await scene_changed
	fanfare.finished.emit()
	_expect("kisume")
	current_scene._opponents[0].die()
	await process_frame
	_expect("kisume")
	var result := current_scene.get_node(^"DuelHUD/Result") as Control
	for frame in range(6 * Engine.physics_ticks_per_second):
		if current_scene.has_node(^"BossDialogue"):
			break
		await physics_frame
	var dialogue := current_scene.get_node_or_null(^"BossDialogue/KisumeDialogue")
	_check(paused and dialogue != null and not result.visible, "dialogue precedes victory")
	if dialogue != null:
		dialogue._on_menu_item(dialogue.MenuItem.SKIP)
		await process_frame
		await process_frame
	_check(not paused and result.visible, "skipping dialogue resumes victory")
	_expect("clear", false)
	DirAccess.remove_absolute(CampaignSave.slot_path(1))
	print("BGM: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _expect(track: String, loop := true) -> void:
	var stream := music._current.stream as AudioStreamOggVorbis
	_check(stream != null and stream.resource_path == "res://assets/bgm/%s.ogg" % track
		and stream.loop == loop and music._current.playing, "expected %s in %s" % [
			track, current_scene.scene_file_path])


func _press(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
