extends Camera2D

const DEAD_ZONE_HEIGHT_RATIO := 0.2

@export var follow_target: Node2D
@export_range(0.1, 30.0, 0.1) var follow_speed := 10.0

var _subpixel_y := 0.0


func _ready() -> void:
	global_position.y = roundf(global_position.y)


func _process(delta: float) -> void:
	if not is_instance_valid(follow_target):
		return
	var camera_y := global_position.y
	var half_zone := maxf(0.5, get_viewport_rect().size.y * DEAD_ZONE_HEIGHT_RATIO * 0.5 / zoom.y)
	var player_y := follow_target.global_position.y
	# 把目标对齐到死区内最近的整像素，确保小幅越界也能回到边缘。
	var target_y := clampf(camera_y, ceilf(player_y - half_zone), floorf(player_y + half_zone))
	if target_y == camera_y:
		_subpixel_y = 0.0
		return

	# 累积不足一像素的缓动位移，避免镜头在接近目标时提前停住。
	var smoothed_y := lerpf(camera_y + _subpixel_y, target_y, 1.0 - exp(-follow_speed * delta))
	var snapped_y := roundf(smoothed_y)
	_subpixel_y = smoothed_y - snapped_y
	if snapped_y != camera_y:
		global_position.y = snapped_y
		force_update_scroll()
