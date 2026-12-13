extends RefCounted

const FollowCamera := preload("res://ui/vertical_follow_camera.gd")
const DURATION := 1.0


static func tween_opening(overlay: ColorRect, set_opening: Callable,
		from_opening: float, to_opening: float) -> Tween:
	var tween := overlay.create_tween().set_ignore_time_scale(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(set_opening, from_opening, to_opening, DURATION)
	return tween


static func set_iris_opening(opening: float, iris: ColorRect, anchor: Node2D) -> void:
	var viewport := iris.get_viewport_rect()
	var center := anchor.get_global_transform_with_canvas().origin
	var material := iris.material as ShaderMaterial
	material.set_shader_parameter(&"center_uv", (center - viewport.position) / viewport.size)
	material.set_shader_parameter(&"opening", opening)


static func move_player(player: CharacterBody2D, camera: FollowCamera, position: Vector2) -> void:
	player.teleport_to(position)
	camera.snap_follow_center()
	# 亮屏前关卡仍暂停，主动检查传送落点附近的 Boss。
	player.get_parent().spawn_boss_near_player()
