extends "res://ui/level_select.gd"

@onready var _arrival_fade: ColorRect = $ArrivalFade


func _ready() -> void:
	super._ready()
	move_child(_arrival_fade, -1)
	set_process_unhandled_key_input(false)

	# 选关地图的首帧保持全黑。
	await get_tree().process_frame
	await SceneTransition.fade(_arrival_fade, 0.0, SceneTransition.HALF_DURATION).finished
	_arrival_fade.hide()
	set_process_unhandled_key_input(true)


func _play_map_music(bgm: BackgroundMusic) -> void:
	bgm.play(BackgroundMusic.CLEAR, BackgroundMusic.MAP)
