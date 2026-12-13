extends Node2D

const CampaignSave := preload("res://common/campaign_save.gd")
const CHECKPOINT_MAP := preload("res://ui/level_select.tscn")
const TeleportTransition := preload("res://level/shared/teleport_transition.gd")
const STAGE_NODES := [^"Level1", ^"Level2", ^"Level3"]
const WIND_STAGE := 1

var active_stage: Node2D
var _stage_index := 0
var _starting_skills := 0


func _enter_tree() -> void:
	_stage_index = CampaignSave.take_entry_stage()
	_starting_skills = CampaignSave.take_entry_skills()
	for index in STAGE_NODES.size():
		var stage := get_node(STAGE_NODES[index]) as Node2D
		if index == _stage_index:
			active_stage = stage
			stage.starting_skills = _starting_skills
		else:
			# The layout stays visible in the editor. Only the selected world enters play.
			remove_child(stage)
			stage.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode in [KEY_6, KEY_KP_6] or event.physical_keycode in [KEY_6, KEY_KP_6]:
		get_viewport().set_input_as_handled()
		_debug_jump_to_boss.call_deferred()


func _debug_jump_to_boss() -> void:
	if get_tree().paused or active_stage.get_node(^"Player").is_dead:
		return
	if _stage_index != WIND_STAGE:
		var wind := _instantiate_stage(WIND_STAGE)
		if wind == null:
			return
		get_node("/root/Juice").reset_feedback()
		_mount_stage(WIND_STAGE, wind)
	var arrival := active_stage.get_node(^"TeleportDoor4Arrival") as Marker2D
	TeleportTransition.move_player(active_stage.get_node(^"Player"),
			active_stage.get_node(^"Camera2D"), arrival.global_position)


func restart_stage() -> Error:
	return CampaignSave.open_stage(get_tree(), _stage_index, _starting_skills)


func enter_wind_through_door(iris: ColorRect) -> Error:
	var wind := _instantiate_stage(WIND_STAGE)
	if wind == null:
		return ERR_CANT_OPEN
	get_node("/root/Juice").reset_feedback()
	# Carry the closed iris across the stage swap so neither scene can flash through.
	var layer := iris.get_parent() as CanvasLayer
	layer.get_parent().remove_child(layer)
	_mount_stage(WIND_STAGE, wind, true)
	add_child(layer)
	_reveal_wind_entry(layer, iris)
	return OK


func _reveal_wind_entry(layer: CanvasLayer, iris: ColorRect) -> void:
	var hud := active_stage.get_node(^"DuelHUD")
	hud.set_process_unhandled_input(false)
	active_stage.get_node(^"Camera2D").snap_follow_center()
	var opening := TeleportTransition.set_iris_opening.bind(iris, active_stage.get_node(^"Player/PhysicsBox"))
	opening.call(0.0)
	await get_tree().process_frame
	await TeleportTransition.tween_opening(iris, opening, 0.0, 1.0).finished
	layer.queue_free()
	hud.set_process_unhandled_input(true)
	get_tree().paused = false


func show_checkpoint_map(on_closed: Callable) -> void:
	var was_paused := get_tree().paused
	var next_stage: int = active_stage.next_stage_after_exit()
	var map := CHECKPOINT_MAP.instantiate()
	if next_stage != -1:
		map.continue_route = _advance_from_map.bind(next_stage)
	map.go_back = _close_checkpoint_map.bind(was_paused, on_closed)
	get_tree().paused = true
	_mount_map(map, &"CheckpointMap")


func _mount_map(map: Control, layer_name: StringName) -> void:
	var layer := CanvasLayer.new()
	layer.name = layer_name
	layer.layer = 101
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	layer.add_child(map)


func _close_checkpoint_map(was_paused: bool, on_closed: Callable) -> void:
	var layer := $CheckpointMap
	remove_child(layer)
	layer.queue_free()
	get_tree().paused = was_paused
	active_stage.resume_music()
	on_closed.call()


func _advance_from_map(index: int) -> Error:
	if index < 0 or index >= STAGE_NODES.size():
		return ERR_INVALID_PARAMETER
	var stage := _instantiate_stage(index)
	if stage == null:
		return ERR_CANT_OPEN
	_mount_stage.call_deferred(index, stage)
	return OK


func _instantiate_stage(index: int) -> Node2D:
	var packed := load(CampaignSave.MAIN_SCENE) as PackedScene
	if packed == null:
		return null
	# Extract a fresh stage from the authored scene before any of its siblings enter play.
	var layout := packed.instantiate()
	var stage := layout.get_node(STAGE_NODES[index]) as Node2D
	layout.remove_child(stage)
	layout.free()
	return stage


func _mount_stage(index: int, stage: Node2D, start_paused := false) -> void:
	_clear_stage()
	get_tree().paused = start_paused
	_stage_index = index
	active_stage = stage
	active_stage.starting_skills = _starting_skills
	add_child(active_stage)


func _clear_stage() -> void:
	if active_stage != null:
		_starting_skills = active_stage.get_node(^"Player").time_arts.unlocked_skills
	# Transient combat effects can also be children of the current scene.
	for child in get_children():
		remove_child(child)
		child.queue_free()
	active_stage = null
