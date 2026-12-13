extends RefCounted

const Story := preload("res://begin story/scene_text.gd")
const FACE_SHADER := preload("res://begin story/portraits/face_expression.gdshader")
const KISUME_SHADER := preload("res://begin story/portraits/kisume_expression.gdshader")

const ART := {
	Story.Actor.KISUME: {
		"body": preload("res://begin story/portraits/full_body/kisume.tres"),
		# 图集里各表情的头顶中心，头和双手共用同一组坐标。
		"expressions": {
			"sulky": Vector2(1640, 92),
			"tearful": Vector2(1160, 92),
			"complaining": Vector2(1160, 536),
		},
	},
	Story.Actor.SAKUYA: {
		"body": preload("res://begin story/portraits/full_body/sakuya.png"),
		"chin": Vector2(306, 184),
		"expressions": {
			"courteous": [preload("res://begin story/portraits/sakuya_courteous.png"),
				Vector4(253.0, 286.0, 1.58, 1.565)],
			"deadpan": [preload("res://begin story/portraits/sakuya_deadpan.png"),
				Vector4(252.0, 286.0, 1.58, 1.57)],
			"surprised": [preload("res://begin story/portraits/sakuya_surprised.png"),
				Vector4(254.0, 285.0, 1.555, 1.555)],
			"smirk": [preload("res://begin story/portraits/sakuya_smirk.png"),
				Vector4(256.0, 287.0, 1.585, 1.57)],
		},
	},
	Story.Actor.REMILIA: {
		"body": preload("res://begin story/portraits/full_body/remilia.png"),
		"chin": Vector2(341, 230),
		"expressions": {
			"protest": [preload("res://begin story/portraits/remilia_protest.png"),
				Vector4(240.0, 307.0, 1.2, 1.265)],
			"excited": [preload("res://begin story/portraits/remilia_excited.png"),
				Vector4(228.0, 307.0, 1.2, 1.26)],
			"drowsy": [preload("res://begin story/portraits/remilia_drowsy.png"),
				Vector4(241.0, 304.0, 1.2, 1.275)],
			"strawberries": [preload("res://begin story/portraits/remilia_strawberries.png"),
				Vector4(228.0, 304.0, 1.195, 1.275)],
		},
	},
	Story.Actor.MEILING: {
		"body": preload("res://begin story/portraits/full_body/meiling.png"),
		"chin": Vector2(300, 220),
		"expressions": {
			"sleepy": [preload("res://begin story/portraits/meiling_sleepy.png"),
				Vector4(267.0, 314.0, 1.41, 1.39)],
			"startled": [preload("res://begin story/portraits/meiling_startled.png"),
				Vector4(260.0, 315.0, 1.42, 1.395)],
			"puzzled": [preload("res://begin story/portraits/meiling_puzzled.png"),
				Vector4(268.0, 305.0, 1.43, 1.395)],
		},
	},
}


static func apply_expression(portrait: TextureRect, actor: int, expression: String) -> void:
	var art: Dictionary = ART[actor]
	if actor != Story.Actor.KISUME:
		apply_head(portrait, art, expression)
		return

	if portrait.material == null:
		portrait.texture = art["body"]
		var material := ShaderMaterial.new()
		material.shader = KISUME_SHADER
		portrait.material = material
	portrait.material.set_shader_parameter("head_top", art["expressions"][expression])


static func apply_head(portrait: TextureRect, art: Dictionary, expression: String) -> void:
	var material := portrait.material as ShaderMaterial
	if material == null:
		portrait.texture = art["body"]
		material = ShaderMaterial.new()
		material.shader = FACE_SHADER
		material.set_shader_parameter("body_chin", art["chin"])
		portrait.material = material

	var reference: Array = art["expressions"][expression]
	material.set_shader_parameter("expression_texture", reference[0])
	material.set_shader_parameter("head_transform", reference[1])
