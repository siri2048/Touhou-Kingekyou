extends RefCounted

const FollowCamera := preload("res://ui/vertical_follow_camera.gd")
const LevelWorld := preload("world.gd")
const DURATION := 1.0


static func tween_opening(overlay: ColorRect, set_opening: Callable,
		from_opening: float, to_opening: float) -> Tween:
	var tween := overlay.create_tween().set_ignore_time_scale(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(set_opening, from_opening, to_opening, DURATION)
	return tween


static func move_player(player: CharacterBody2D, camera: FollowCamera, position: Vector2) -> void:
	player.get_node("/root/Juice").reset_feedback()
	(player.get_node(^"BasicAttack") as BasicAttack).cancel_attack()
	player.is_dashing = false
	player.dash_timer = 0.0
	player.dash_buffer_timer = 0.0
	player.velocity = Vector2.ZERO
	player.global_position = position
	player.reset_physics_interpolation()
	camera._snap_follow_y()
	camera.reset_smoothing()
	camera.reset_physics_interpolation()
	camera.force_update_scroll()
	# 亮屏前关卡仍暂停，主动检查传送落点附近的 Boss。
	var world: LevelWorld = player.get_parent()
	world.spawn_boss_near_player()
