class_name MuramasaFlashVfx
extends Node2D

const SOFT_TEX := preload("res://assets/vfx/meac/light_point_soft.png")

## 原地单次闪光（不跟随古剑位移），复刻 MEAC LightEff1（高光实心圆 + 横向超长圆柱）。
@export_range(0.05, 1.0, 0.01) var duration: float = 0.18
@export var flash_color: Color = Color(1.0, 0.76, 0.18, 1.0)
@export var core_color: Color = Color(2.3, 1.85, 0.65, 1.0)
@export_range(1.0, 40.0, 0.5) var peak_circle_radius: float = 8.0
@export_range(20.0, 400.0, 4.0) var peak_cylinder_length: float = 144.0
@export_range(0.5, 12.0, 0.1) var peak_cylinder_half_height: float = 1.6
@export_range(0.2, 3.0, 0.05) var bloom_scale: float = 1.0
@export_range(0.0, 1.0, 0.02) var bloom_alpha: float = 0.45
@export_range(0.05, 0.5, 0.01) var rise_ratio: float = 0.18
@export_range(0.5, 4.0, 0.1) var decay_power: float = 1.8

var circle_radius: float = 0.0
var cylinder_length: float = 0.0

var _age: float = 0.0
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

	_age = 1.0 / 60.0
	_advance_shape()


func _physics_process(delta: float) -> void:
	_age += delta
	_advance_shape()
	if _age >= duration:
		queue_free()


func _advance_shape() -> void:
	var t := clampf(_age / maxf(duration, 0.001), 0.0, 1.0)
	var rise := clampf(rise_ratio, 0.01, 0.95)
	var envelope := sin((t / rise) * PI * 0.5) if t < rise else pow(1.0 - (t - rise) / maxf(1.0 - rise, 0.001), decay_power)
	_bloom_alpha = envelope

	cylinder_length = peak_cylinder_length * envelope
	var bar_half_len := cylinder_length * 0.5
	_bar_half_h = peak_cylinder_half_height * envelope
	circle_radius = peak_circle_radius * envelope

	var soft_size := SOFT_TEX.get_size()
	var sw := maxf(soft_size.x, 1.0)
	var sh := maxf(soft_size.y, 1.0)
	_bar_bloom.scale = Vector2((bar_half_len * 2.1 * bloom_scale) / sw, (maxf(_bar_half_h, 0.6) * 2.2 * bloom_scale) / sh)
	_bar_bloom.modulate = Color(flash_color.r * 1.45, flash_color.g * 1.35, flash_color.b * 1.0, bloom_alpha * 0.85 * _bloom_alpha)
	_circle_bloom.scale = Vector2((circle_radius * 2.5 * bloom_scale) / sw, (circle_radius * 2.5 * bloom_scale) / sh)
	_circle_bloom.modulate = Color(flash_color.r * 1.55, flash_color.g * 1.42, flash_color.b * 1.05, bloom_alpha * _bloom_alpha)
	queue_redraw()


func _draw() -> void:
	if _bloom_alpha <= 0.01:
		return
	var half_len := cylinder_length * 0.5
	var glow_col := Color(flash_color.r * 1.6, flash_color.g * 1.45, flash_color.b * 1.05, 0.48 * _bloom_alpha)
	var bar_core_col := Color(core_color.r * 0.95, core_color.g * 0.95, core_color.b * 0.92, _bloom_alpha)
	var circle_halo_col := Color(flash_color.r * 1.65, flash_color.g * 1.5, flash_color.b * 1.1, 0.48 * _bloom_alpha)
	var circle_core_col := Color(core_color.r, core_color.g, core_color.b, _bloom_alpha)

	if half_len > 0.5 and _bar_half_h > 0.15:
		var glow_h := _bar_half_h * 1.35 * bloom_scale
		draw_rect(Rect2(-half_len, -glow_h, cylinder_length, glow_h * 2.0), glow_col)
		draw_circle(Vector2(-half_len, 0.0), glow_h, glow_col)
		draw_circle(Vector2(half_len, 0.0), glow_h, glow_col)

		draw_rect(Rect2(-half_len, -_bar_half_h, cylinder_length, _bar_half_h * 2.0), bar_core_col)
		draw_circle(Vector2(-half_len, 0.0), _bar_half_h, bar_core_col)
		draw_circle(Vector2(half_len, 0.0), _bar_half_h, bar_core_col)

	if circle_radius > 0.2:
		draw_circle(Vector2.ZERO, circle_radius * (1.0 + 0.25 * bloom_scale), circle_halo_col)
		draw_circle(Vector2.ZERO, circle_radius, circle_core_col)
