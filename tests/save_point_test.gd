extends SceneTree

const Save := preload("res://common/campaign_save.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Save.save_path = "res://.godot/flag_test_%d.cfg" % OS.get_process_id()
	Save.begin_new_game()
	var order := 0
	for stage in Save.LEVEL_NAMES.size():
		Save.open_stage(self, stage)
		await scene_changed
		var world: Node2D = current_scene.active_stage
		var player := world.get_node(^"Player") as CharacterBody2D
		player.set_physics_process(false)
		world.set_invincible_mode(true)
		await _settle()
		var points := world.get_node(^"SavePoints").get_children()
		_check(points.size() >= 2, "Missing save points")
		player.time_arts.unlocked_skills = 7
		var previous: Area2D
		for point: Area2D in points:
			var pos := point.global_position
			var ray := PhysicsRayQueryParameters2D.create(pos - Vector2(0, 72), pos + Vector2(0, 2), 1)
			var hit := world.get_world_2d().direct_space_state.intersect_ray(ray)
			_check(not hit.is_empty() and pos.distance_to(hit.position) < 1.0,
				"Check floor at %s" % point.get_path())
			_check(point.get_node(^"Pole").visible and not point.get_node(^"Flag").visible,
				"Unused pole must be empty")
			player.global_position = pos + Vector2(12, -8)
			await _settle()
			order += 1
			var data := Save.read_slot(1)
			_check(data.get("stage") == stage and data.get("checkpoint") == String(point.name)
				and data.get("position") == world.to_local(pos) and data.get("velocity") == Vector2.ZERO
				and data.get("save_order") == order, "Failed autosave at %s" % point.get_path())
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


func _settle() -> void:
	for tick in 4:
		await physics_frame


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
