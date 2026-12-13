extends Node2D

const CampaignSave := preload("res://common/campaign_save.gd")
const EXIT_MAP := preload("res://level/shared/exit_map.tscn")
const CHECKPOINT_MAP := preload("res://ui/level_select.tscn")
const STAGE_NODES := [^"Level1", ^"Level2", ^"Level3"]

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


func restart_stage() -> Error:
	return CampaignSave.open_stage(get_tree(), _stage_index, _starting_skills)


func show_exit_map() -> void:
	_clear_stage()
	get_tree().paused = false
	var map := EXIT_MAP.instantiate()
	map.continue_route = _advance_from_map.bind(1)
	_mount_map(map, &"ExitMap")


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
	var packed := load(CampaignSave.MAIN_SCENE) as PackedScene
	if packed == null:
		return ERR_CANT_OPEN
	# Extract a fresh stage from the authored scene before any of its siblings enter play.
	var layout := packed.instantiate()
	var stage := layout.get_node(STAGE_NODES[index]) as Node2D
	layout.remove_child(stage)
	layout.free()
	_mount_stage.call_deferred(index, stage)
	return OK


func _mount_stage(index: int, stage: Node2D) -> void:
	_clear_stage()
	get_tree().paused = false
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
