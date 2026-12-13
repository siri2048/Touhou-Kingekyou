extends Node2D

const CampaignSave := preload("res://common/campaign_save.gd")
const EXIT_MAP := preload("res://level/shared/exit_map.tscn")
const STAGE_NODES := [^"Level1", ^"Level2", ^"Level3"]

var active_stage: Node2D
var _stage_index := 0


func _enter_tree() -> void:
	_stage_index = CampaignSave.take_entry_stage()
	for index in STAGE_NODES.size():
		var stage := get_node(STAGE_NODES[index]) as Node2D
		if index == _stage_index:
			active_stage = stage
		else:
			# The layout stays visible in the editor. Only the selected world enters play.
			remove_child(stage)
			stage.queue_free()


func restart_stage() -> Error:
	return CampaignSave.open_stage(get_tree(), _stage_index)


func show_exit_map() -> void:
	_clear_stage()
	get_tree().paused = false
	var layer := CanvasLayer.new()
	layer.name = "ExitMap"
	add_child(layer)
	var map := EXIT_MAP.instantiate()
	map.open_stage = _select_from_exit_map
	layer.add_child(map)


func _select_from_exit_map(index: int) -> Error:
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
	_stage_index = index
	active_stage = stage
	add_child(active_stage)


func _clear_stage() -> void:
	# Transient combat effects can also be children of the current scene.
	for child in get_children():
		remove_child(child)
		child.queue_free()
	active_stage = null
