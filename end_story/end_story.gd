extends "res://begin story/begin_story.gd"

const Ending := preload("res://end_story/scene_text.gd")
const PATCHOULI_ART := {
	"body": preload("res://end_story/portraits/patchouli_full.png"),
	"chin": Vector2(536, 371),
	"expressions": {
		"sleepy": [preload("res://end_story/portraits/patchouli_sleepy.png"),
			Vector4(252.0, 307.0, 0.98, 0.98)],
		"curious": [preload("res://end_story/portraits/patchouli_curious.png"),
			Vector4(243.0, 307.0, 0.99, 0.975)],
		"silent": [preload("res://end_story/portraits/patchouli_silent.png"),
			Vector4(253.0, 290.0, 0.99, 0.98)],
		"suggesting": [preload("res://end_story/portraits/patchouli_suggesting.png"),
			Vector4(254.0, 289.0, 0.99, 0.975)],
	},
}

@onready var _patchouli: TextureRect = %Patchouli
@onready var _flash: ColorRect = %StoryFlash

var _flash_tween: Tween


func _setup_dialogue() -> void:
	_beats = Ending.BEATS
	_portraits[Ending.PATCHOULI] = _patchouli
	super._setup_dialogue()


func _show_beat() -> void:
	var beat := _beats[_beat_index]
	var poses: Dictionary = beat.get("poses", {})
	if poses.has(Ending.PATCHOULI):
		PortraitArt.apply_head(_patchouli, PATCHOULI_ART, poses[Ending.PATCHOULI])

	super._show_beat()

	if beat.get("speaker") == Ending.PATCHOULI:
		_speaker_name.text = "帕秋莉"
		_name_plate.show()

	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if beat.get("ending", false) \
			else HORIZONTAL_ALIGNMENT_LEFT
	if beat.get("ending", false):
		_next.text = "返回标题"
	_show_flash(beat.get("flash", -1))


func _show_flash(effect: int) -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	_flash.hide()

	match effect:
		Ending.Flash.SUN:
			_flash.color = Color(1.0, 0.97, 0.89, 0.72)
		Ending.Flash.TIME_STOP:
			_flash.color = Color(0.45, 0.62, 0.82, 0.28)
		_:
			return

	_flash.show()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash, "color:a", 0.0, 0.65)
	_flash_tween.tween_callback(_flash.hide)
