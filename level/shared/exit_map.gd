extends "res://ui/level_select.gd"

const NEXT_STAGE_INDEX := 1

@onready var _arrival_fade: ColorRect = $ArrivalFade


func _ready() -> void:
	_selected_stage = NEXT_STAGE_INDEX
	super._ready()
	set_process_unhandled_key_input(false)

	# 选关地图的首帧保持全黑。
	await get_tree().process_frame
	await SceneTransition.fade(_arrival_fade, 0.0, SceneTransition.HALF_DURATION).finished
	_arrival_fade.hide()
	set_process_unhandled_key_input(true)


func _play_map_music(bgm: BackgroundMusic) -> void:
	bgm.play(BackgroundMusic.CLEAR, BackgroundMusic.MAP)
