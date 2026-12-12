class_name StaggerClock
extends Node2D

## 怪物被弹反进入失衡状态时的时钟特效。
## 采用 UNSHADED 材质并将所有颜色通道限制在 1.0 以内，确保不触发场景 Bloom。
## 失衡开始时快速淡入（分针指 12 点、时针指 11 点），随失衡进度同步转动，
## 失衡恢复瞬间双针恰好重合于 12 点，随后快速淡出隐藏。

## 时钟外环半径（像素）。
@export_range(6.0, 32.0, 0.5, "suffix:px") var clock_radius: float = 12.0
## 失衡开始时的快速淡入时长（秒）。
@export_range(0.01, 0.5, 0.01, "suffix:s") var fade_in_duration: float = 0.10
## 失衡恢复时的快速淡出时长（秒）。
@export_range(0.01, 0.5, 0.01, "suffix:s") var fade_out_duration: float = 0.14

## 无 Bloom 暖金配色：所有 RGB 通道均 <= 1.0（严格低于场景 glow_hdr_threshold = 1.2）。
const OUTER_RING_COLOR := Color(0.96, 0.78, 0.26, 1.0)
const INNER_RING_COLOR := Color(0.86, 0.65, 0.20, 0.62)
const HAND_COLOR := Color(1.0, 0.88, 0.40, 1.0)
const HOUR_START_ANGLE := -TAU / 12.0  # 11 点钟方向（相对 12 点逆时针 30°）。

var owner_enemy: EnemyBase
var progress: float = 0.0
var minute_angle: float = 0.0
var hour_angle: float = HOUR_START_ANGLE
var alpha: float = 0.0
var is_fading_out: bool = false

var _active: bool = false
var _was_staggered: bool = false
var _stagger_total_duration: float = 1.0
var _last_stagger_left: float = 0.0
var _fade_in_elapsed: float = 0.0
var _fade_out_elapsed: float = 0.0
var _fade_out_start_alpha: float = 1.0


func _ready() -> void:
	z_index = 10
	visible = false
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded
	if owner_enemy == null and get_parent() is EnemyBase:
		owner_enemy = get_parent() as EnemyBase


func _process(delta: float) -> void:
	step(delta)


## 推进一帧时钟状态；独立抽出便于无头测试按固定步长精确验证。
func step(delta: float) -> void:
	if not is_instance_valid(owner_enemy):
		visible = false
		return
	position = owner_enemy._stagger_clock_offset()
	clock_radius = owner_enemy._stagger_clock_radius()
	if owner_enemy.state == EnemyBase.State.DEAD:
		_reset_hidden()
		return
	var staggered := owner_enemy.state == EnemyBase.State.STAGGERED and owner_enemy.stagger_time_left > 0.0
	if staggered:
		var restarted := (not _was_staggered) or (owner_enemy.stagger_time_left > _last_stagger_left + 0.01)
		if restarted:
			_begin_stagger(owner_enemy.stagger_time_left)
		_last_stagger_left = owner_enemy.stagger_time_left
		progress = clampf(1.0 - owner_enemy.stagger_time_left / _stagger_total_duration, 0.0, 1.0)
		_update_hand_angles(progress)
		_fade_in_elapsed += maxf(delta, 0.0)
		alpha = 1.0 if fade_in_duration <= 0.0 else clampf(_fade_in_elapsed / fade_in_duration, 0.0, 1.0)
		visible = true
		queue_redraw()
	elif _active:
		if not is_fading_out:
			is_fading_out = true
			_fade_out_elapsed = 0.0
			_fade_out_start_alpha = maxf(alpha, 0.001)
			progress = 1.0
			_update_hand_angles(1.0)
		_fade_out_elapsed += maxf(delta, 0.0)
		var out_ratio := 1.0 if fade_out_duration <= 0.0 else clampf(_fade_out_elapsed / fade_out_duration, 0.0, 1.0)
		alpha = lerpf(_fade_out_start_alpha, 0.0, out_ratio)
		if out_ratio >= 1.0 or alpha <= 0.001:
			_reset_hidden()
		else:
			visible = true
			queue_redraw()
	_was_staggered = staggered


func _begin_stagger(duration: float) -> void:
	_active = true
	is_fading_out = false
	_stagger_total_duration = maxf(duration, 0.001)
	_last_stagger_left = duration
	_fade_in_elapsed = 0.0
	_fade_out_elapsed = 0.0
	progress = 0.0
	_update_hand_angles(0.0)
	alpha = 0.0
	visible = true


func _update_hand_angles(t: float) -> void:
	# 分针从 12 点 (0) 顺时针转一整圈回到 12 点 (TAU)；时针从 11 点 (-TAU/12) 顺时针转到 12 点 (0)。
	minute_angle = t * TAU
	hour_angle = lerpf(HOUR_START_ANGLE, 0.0, t)


func _reset_hidden() -> void:
	_active = false
	_was_staggered = false
	is_fading_out = false
	alpha = 0.0
	visible = false


func _draw() -> void:
	if not visible or alpha <= 0.001:
		return
	var scale_factor := 1.0
	if not is_fading_out and fade_in_duration > 0.0:
		var in_t := clampf(_fade_in_elapsed / fade_in_duration, 0.0, 1.0)
		scale_factor = lerpf(0.84, 1.0, 1.0 - pow(1.0 - in_t, 2.0))
	var radius := clock_radius * scale_factor
	var outer := Color(OUTER_RING_COLOR.r, OUTER_RING_COLOR.g, OUTER_RING_COLOR.b, OUTER_RING_COLOR.a * alpha)
	var inner := Color(INNER_RING_COLOR.r, INNER_RING_COLOR.g, INNER_RING_COLOR.b, INNER_RING_COLOR.a * alpha)
	var hand := Color(HAND_COLOR.r, HAND_COLOR.g, HAND_COLOR.b, HAND_COLOR.a * alpha)

	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, outer, 1.8, true)
	draw_arc(Vector2.ZERO, radius * 0.74, 0.0, TAU, 40, inner, 1.0, true)
	# 时针（较短、略粗）与分针（较长、较细）。
	draw_line(Vector2.ZERO, Vector2.UP.rotated(hour_angle) * (radius * 0.44), hand, 2.2, true)
	draw_line(Vector2.ZERO, Vector2.UP.rotated(minute_angle) * (radius * 0.68), hand, 1.5, true)
	draw_circle(Vector2.ZERO, 1.3, hand)
