extends "res://ui/vertical_follow_camera.gd"


func snap_follow_center() -> void:
	_snap_follow_y()
	reset_smoothing()
	reset_physics_interpolation()
	force_update_scroll()
