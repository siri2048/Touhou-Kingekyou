extends "res://begin story/begin_story.gd"

signal finished

var _was_paused := false


func _ready() -> void:
	_was_paused = get_tree().paused
	get_tree().paused = true
	_beats = Story.KISUME_DEFEAT
	_portraits[Story.Actor.KISUME] = $Kisume
	_setup_dialogue()
	_transitioning = false


func _finish_story() -> void:
	if _transitioning:
		return
	_transitioning = true
	_menu.get_popup().hide()
	finished.emit()


func _exit_tree() -> void:
	get_tree().paused = _was_paused
