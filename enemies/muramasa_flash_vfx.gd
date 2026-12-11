class_name MuramasaFlashVfx
extends Node2D

const SOFT_TEX := preload("res://assets/vfx/meac/light_point_soft.png")

## 原地闪光（不跟随古剑位移），复刻 MEAC LightEff1（高光实心圆 + 横向超长圆柱）。
var duration: float = 0.36
var circle_radius: float = 0.0
var cylinder_length: float = 0.0

var _age: float = 0.0
var _t_left: float = 30.0
var _effect_scale: float = 0.6
var _ai0: float = 0.0
var _bar_half_h: float = 0.0
var _bloom_alpha: float = 1.0

var _bar_bloom: Sprite2D
var _circle_bloom: Sprite2D


func _ready() -> void:
	add_to_group(&"muramasa_flash_effects")
	z_as_relative = false
	z_index = 6

	var add_mat := CanvasItemMaterial.new()
	add_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add_mat

	_bar_bloom = Sprite2D.new()
	_bar_bloom.texture = SOFT_TEX
	_bar_bloom.use_parent_material = true
	add_child(_bar_bloom)

	_circle_bloom = Sprite2D.new()
	_circle_bloom.texture = SOFT_TEX
	_circle_bloom.use_parent_material = true
	add_child(_circle_bloom)

	_advance_shape(1.0 / 60.0)


func _process(delta: float) -> void:
	_age += delta
	_advance_shape(delta)
	if _age >= duration or _t_left <= 0.0:
		queue_free()


func _advance_shape(delta: float) -> void:
	var rate := 30.0 / maxf(duration, 0.001)
	var step_ticks := delta * rate
	_t_left = maxf(0.0, _t_left - step_ticks)
	if _t_left > 25.0:
		_ai0 = lerpf(_ai0, 2.0, 1.0 - pow(0.5, step_ticks))
	elif _t_left > 20.0:
		_effect_scale = lerpf(_effect_scale, 0.3, 1.0 - pow(0.5, step_ticks))
		_ai0 = lerpf(_ai0, 1.0, 1.0 - pow(0.5, step_ticks))
	elif _t_left < 5.0:
		_effect_scale = lerpf(_effect_scale, 0.0, 1.0 - pow(0.8, step_ticks))
	else:
		_ai0 += sin(_t_left * 0.5) * 0.1 * step_ticks

	_bloom_alpha = clampf(_t_left / 5.0, 0.0, 1.0) if _t_left < 5.0 else 1.0
	var bar_half_len := maxf(0.0, 135.0 * _ai0)
	cylinder_length = bar_half_len * 2.0
	var scale_ratio := _effect_scale / 0.6
	_bar_half_h = maxf(0.0, 2.4 * scale_ratio * _ai0)
	circle_radius = maxf(0.0, 15.0 * scale_ratio * clampf(_ai0, 0.0, 1.35))

	var soft_size := SOFT_TEX.get_size()
	var sw := maxf(soft_size.x, 1.0)
	var sh := maxf(soft_size.y, 1.0)
	_bar_bloom.scale = Vector2((bar_half_len * 2.2) / sw, (maxf(_bar_half_h, 0.8) * 2.4) / sh)
	_bar_bloom.modulate = Color(0.42, 1.45, 1.8, 0.42 * _bloom_alpha)
	_circle_bloom.scale = Vector2((circle_radius * 2.8) / sw, (circle_radius * 2.8) / sh)
	_circle_bloom.modulate = Color(0.45, 1.55, 1.9, 0.55 * _bloom_alpha)
	queue_redraw()


func _draw() -> void:
	if _bloom_alpha <= 0.01:
		return
	var half_len := cylinder_length * 0.5
	var glow_col := Color(0.45, 1.55, 1.95, 0.48 * _bloom_alpha)
	var core_col := Color(2.15, 2.25, 2.35, _bloom_alpha)

	if half_len > 0.5 and _bar_half_h > 0.2:
		var glow_h := _bar_half_h * 1.35
		draw_rect(Rect2(-half_len, -glow_h, cylinder_length, glow_h * 2.0), glow_col)
		draw_circle(Vector2(-half_len, 0.0), glow_h, glow_col)
		draw_circle(Vector2(half_len, 0.0), glow_h, glow_col)

		draw_rect(Rect2(-half_len, -_bar_half_h, cylinder_length, _bar_half_h * 2.0), core_col)
		draw_circle(Vector2(-half_len, 0.0), _bar_half_h, core_col)
		draw_circle(Vector2(half_len, 0.0), _bar_half_h, core_col)

	if circle_radius > 0.3:
		draw_circle(Vector2.ZERO, circle_radius * 1.25, Color(0.5, 1.65, 2.05, 0.5 * _bloom_alpha))
		draw_circle(Vector2.ZERO, circle_radius, Color(2.35, 2.4, 2.45, _bloom_alpha))
