extends "res://ui/vertical_follow_camera.gd"

enum View { PASSAGE, SHAFT, EXIT }

const TILE_SIZE := 32.0

## 竖井通往东侧走廊的右墙。
@export var shaft_exit_wall: CollisionShape2D

var _view := View.PASSAGE
var _landing_x := 0.0


func snap_follow_center() -> void:
	_view = View.PASSAGE
	super.snap_follow_center()


func _find_horizontal_limits(target: Vector2, collision_mask: int) -> Vector2:
	var limits := super._find_horizontal_limits(target, collision_mask)
	var player := follow_target as CharacterBody2D
	if player == null or not is_instance_valid(shaft_exit_wall) or not limits.is_finite() \
			or not shaft_exit_wall.shape is RectangleShape2D or not _is_blocking_wall(shaft_exit_wall, collision_mask):
		_view = View.PASSAGE
		return limits

	var wall: Rect2 = shaft_exit_wall.global_transform * shaft_exit_wall.shape.get_rect()
	var shaft_right := wall.position.x
	if is_equal_approx(limits.y, shaft_right):
		_view = View.SHAFT
		return limits

	var shaft_width := shaft_right - limits.x
	var depth := target.y - wall.end.y
	var widening := limits.y - shaft_right
	if depth < 0.0 or depth >= shaft_width or widening <= 0.0:
		_view = View.PASSAGE
		return limits

	if _view == View.SHAFT:
		# 下落时保持竖井取景。若空中冲出井口，提前一格开始跟随，避免飞出画面。
		var edge := shaft_right - TILE_SIZE
		if not player.is_on_floor() and target.x <= edge:
			limits.y = shaft_right
			return limits
		_landing_x = minf(target.x, edge)
		_view = View.EXIT

	# 反向跳回竖井时，让右界随高度逐渐收回。
	var opening := smoothstep(0.0, widening, depth)
	if _view == View.EXIT:
		# 从落点到东墙限位按横坐标映射。停步不动，折返时沿原路退回。
		var end_x := limits.y - shaft_width * 0.5
		if end_x > _landing_x:
			opening = minf(opening, inverse_lerp(_landing_x, end_x, target.x))
	limits.y = lerpf(shaft_right, limits.y, maxf(0.0, opening))
	return limits
