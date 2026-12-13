extends RefCounted

const Story := preload("res://begin story/scene_text.gd")
const FACE_SHADER := preload("res://begin story/portraits/face_expression.gdshader")
const KISUME_SHADER := preload("res://begin story/portraits/kisume_expression.gdshader")

# Regions are the center and radii of the two eye areas and the mouth, in full-body pixels.
# Each expression registers the same features in its reference image.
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
		"regions": [Vector4(274, 133, 25, 19), Vector4(328, 129, 21, 20), Vector4(306, 163, 17, 11)],
		"scale": 1.53,
		"expressions": {
			"courteous": [preload("res://begin story/portraits/sakuya_courteous.png"),
				Vector2(197, 211), Vector2(284, 204), Vector2(247, 254)],
			"deadpan": [preload("res://begin story/portraits/sakuya_deadpan.png"),
				Vector2(200, 215), Vector2(284, 208), Vector2(246, 260)],
			"surprised": [preload("res://begin story/portraits/sakuya_surprised.png"),
				Vector2(197, 210), Vector2(282, 201), Vector2(247, 257)],
			"smirk": [preload("res://begin story/portraits/sakuya_smirk.png"),
				Vector2(199, 217), Vector2(286, 206), Vector2(251, 258)],
		},
	},
	Story.Actor.REMILIA: {
		"body": preload("res://begin story/portraits/full_body/remilia.png"),
		"regions": [Vector4(312, 166, 27, 23), Vector4(373, 177, 22, 22), Vector4(345, 205, 23, 17)],
		"scale": 1.34,
		"expressions": {
			"protest": [preload("res://begin story/portraits/remilia_protest.png"),
				Vector2(206, 231), Vector2(280, 241), Vector2(248, 277)],
			"excited": [preload("res://begin story/portraits/remilia_excited.png"),
				Vector2(193, 222), Vector2(268, 237), Vector2(230, 275)],
			"drowsy": [preload("res://begin story/portraits/remilia_drowsy.png"),
				Vector2(205, 225), Vector2(280, 246), Vector2(243, 275)],
			"strawberries": [preload("res://begin story/portraits/remilia_strawberries.png"),
				Vector2(189, 224), Vector2(267, 238), Vector2(231, 276)],
		},
	},
	Story.Actor.MEILING: {
		"body": preload("res://begin story/portraits/full_body/meiling.png"),
		"regions": [Vector4(275, 159, 26, 21), Vector4(334, 171, 22, 21), Vector4(303, 197, 18, 12)],
		"scale": 1.42,
		"expressions": {
			"sleepy": [preload("res://begin story/portraits/meiling_sleepy.png"),
				Vector2(240, 236), Vector2(321, 253), Vector2(272, 286)],
			"startled": [preload("res://begin story/portraits/meiling_startled.png"),
				Vector2(233, 215), Vector2(311, 239), Vector2(264, 283)],
			"puzzled": [preload("res://begin story/portraits/meiling_puzzled.png"),
				Vector2(229, 210), Vector2(317, 232), Vector2(274, 272)],
		},
	},
}


static func apply_expression(portrait: TextureRect, actor: int, expression: String, use_bust: bool) -> void:
	var art: Dictionary = ART[actor]
	if use_bust and actor != Story.Actor.KISUME:
		portrait.texture = art["expressions"][expression][0]
		return

	var material := portrait.material as ShaderMaterial
	if material == null:
		portrait.texture = art["body"]
		material = ShaderMaterial.new()
		portrait.material = material
		if actor == Story.Actor.KISUME:
			material.shader = KISUME_SHADER
		else:
			material.shader = FACE_SHADER
			material.set_shader_parameter("face_regions", PackedVector4Array(art["regions"]))
			material.set_shader_parameter("expression_scale", art["scale"])

	if actor == Story.Actor.KISUME:
		material.set_shader_parameter("head_top", art["expressions"][expression])
		return

	var reference: Array = art["expressions"][expression]
	material.set_shader_parameter("expression_texture", reference[0])
	material.set_shader_parameter("expression_centers", PackedVector2Array(reference.slice(1)))
