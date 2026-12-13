extends "res://ui/level_select.gd"

const NEXT_STAGE_INDEX := 1
const ARRIVAL_FADE_DURATION := 1.0

@onready var _arrival_fade: ColorRect = $ArrivalFade


func _ready() -> void:
	_selected_stage = NEXT_STAGE_INDEX
	super._ready()
	set_process_unhandled_key_input(false)

	# 选关地图的首帧保持全黑。
	await get_tree().process_frame
	var tween := create_tween().set_ignore_time_scale(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_arrival_fade, ^"color:a", 0.0, ARRIVAL_FADE_DURATION)
	await tween.finished
	_arrival_fade.hide()
	set_process_unhandled_key_input(true)


func _play_map_music(bgm: BackgroundMusic) -> void:
	bgm.play(BackgroundMusic.CLEAR, BackgroundMusic.MAP)
