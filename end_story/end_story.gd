extends "res://begin story/begin_story.gd"

const Ending := preload("res://end_story/scene_text.gd")
const PATCHOULI_BODY := preload("res://end_story/portraits/patchouli_full.png")
const PATCHOULI_FACE_REGIONS := [
	Vector4(488, 294, 38, 32),
	Vector4(576, 286, 30, 32),
	Vector4(542, 346, 20, 13),
]
const PATCHOULI_EXPRESSION_SCALE := 0.89
const PATCHOULI_EXPRESSIONS := {
	"sleepy": [preload("res://end_story/portraits/patchouli_sleepy.png"),
		Vector2(210, 235), Vector2(290, 229), Vector2(255, 283)],
	"curious": [preload("res://end_story/portraits/patchouli_curious.png"),
		Vector2(204, 231), Vector2(278, 218), Vector2(249, 282)],
	"silent": [preload("res://end_story/portraits/patchouli_silent.png"),
		Vector2(207, 213), Vector2(285, 210), Vector2(254, 267)],
	"suggesting": [preload("res://end_story/portraits/patchouli_suggesting.png"),
		Vector2(211, 216), Vector2(291, 208), Vector2(258, 269)],
}

@onready var _patchouli: TextureRect = %Patchouli
@onready var _flash: ColorRect = %StoryFlash

var _patchouli_face: ShaderMaterial
var _flash_tween: Tween


func _setup_dialogue() -> void:
	_beats = Ending.BEATS
	_portraits[Ending.PATCHOULI] = _patchouli
	_patchouli.texture = PATCHOULI_BODY
	_patchouli_face = ShaderMaterial.new()
	_patchouli_face.shader = PortraitArt.FACE_SHADER
	_patchouli_face.set_shader_parameter("face_regions", PackedVector4Array(PATCHOULI_FACE_REGIONS))
	_patchouli_face.set_shader_parameter("expression_scale", PATCHOULI_EXPRESSION_SCALE)
	_patchouli.material = _patchouli_face
	super._setup_dialogue()


func _show_beat() -> void:
	var beat := _beats[_beat_index]
	var poses: Dictionary = beat.get("poses", {})
	if poses.has(Ending.PATCHOULI):
		var expression: Array = PATCHOULI_EXPRESSIONS[poses[Ending.PATCHOULI]]
		_patchouli_face.set_shader_parameter("expression_texture", expression[0])
		_patchouli_face.set_shader_parameter("expression_centers", PackedVector2Array(expression.slice(1)))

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
