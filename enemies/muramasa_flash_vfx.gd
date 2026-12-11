class_name MuramasaFlashVfx
extends Node2D

const SOFT_TEX := preload("res://assets/vfx/meac/light_point_soft.png")
const SOFT_FLASH_SHADER := preload("res://assets/shaders/swoop_flash_soft.gdshader")

## 原地单次攻击预警闪光（供古剑、琪斯美下砸/折线/螺旋/三连俯冲等共用），使用解析光学柔边着色器绘制。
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
var envelope: float = 0.0
var progress: float = 0.0

var _age: float = 0.0
var _bar_half_h: float = 0.0
var _bloom_alpha: float = 1.0

var _quad: ColorRect
var _shader_material: ShaderMaterial
var _bar_bloom: Sprite2D
var _circle_bloom: Sprite2D


func _ready() -> void:
	add_to_group(&"muramasa_flash_effects")
	z_as_relative = false
	z_index = 6

	var aura_radius := maxf(peak_circle_radius * 7.8 * bloom_scale, 12.0)
	var core_radius := maxf(peak_circle_radius * 1.8, 3.0)
	var flare_length := maxf(peak_cylinder_length * 1.625, 28.0)
	var flare_thickness := maxf(peak_cylinder_half_height * 2.75, 1.0)
	var ring_start_radius := maxf(peak_circle_radius * 1.4, 3.0)
	var ring_end_radius := maxf(peak_circle_radius * 7.6 * bloom_scale, 10.0)
	var ring_softness := maxf(peak_circle_radius * 1.2, 3.0)
	var intensity := clampf(bloom_alpha * 2.78, 0.08, 3.0)

	var quad_w := maxf(flare_length * 1.48, aura_radius * 4.4)
	var quad_h := maxf(aura_radius * 3.8, ring_end_radius * 3.6)
	var quad_size := Vector2(quad_w, quad_h)

	_shader_material = ShaderMaterial.new()
	_shader_material.shader = SOFT_FLASH_SHADER
	_shader_material.set_shader_parameter(&"quad_size", quad_size)
	_shader_material.set_shader_parameter(&"flash_color", flash_color)
	_shader_material.set_shader_parameter(&"core_color", core_color)
	_shader_material.set_shader_parameter(&"aura_radius", aura_radius)
	_shader_material.set_shader_parameter(&"core_radius", core_radius)
	_shader_material.set_shader_parameter(&"flare_length", flare_length)
	_shader_material.set_shader_parameter(&"flare_thickness", flare_thickness)
	_shader_material.set_shader_parameter(&"ring_start_radius", ring_start_radius)
	_shader_material.set_shader_parameter(&"ring_end_radius", ring_end_radius)
	_shader_material.set_shader_parameter(&"ring_softness", ring_softness)
	_shader_material.set_shader_parameter(&"intensity", intensity)

	_quad = ColorRect.new()
	_quad.name = "SoftFlashQuad"
	_quad.color = Color.WHITE
	_quad.size = quad_size
	_quad.position = -quad_size * 0.5
	_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quad.material = _shader_material
	add_child(_quad)

	# 保留兼容引用节点（不参与绘制，由 SoftFlashQuad 统一渲染无硬边光学柔光）。
	_bar_bloom = Sprite2D.new()
	_bar_bloom.texture = SOFT_TEX
	_bar_bloom.visible = false
	add_child(_bar_bloom)

	_circle_bloom = Sprite2D.new()
	_circle_bloom.texture = SOFT_TEX
	_circle_bloom.visible = false
	add_child(_circle_bloom)

	_age = 1.0 / 60.0
	_advance_shape()


func _physics_process(delta: float) -> void:
	_age += delta
	_advance_shape()
	if _age >= duration:
		queue_free()


func _advance_shape() -> void:
	progress = clampf(_age / maxf(duration, 0.001), 0.0, 1.0)
	var rise := clampf(rise_ratio, 0.01, 0.95)
	envelope = sin((progress / rise) * PI * 0.5) if progress < rise else pow(1.0 - (progress - rise) / maxf(1.0 - rise, 0.001), decay_power)
	_bloom_alpha = envelope

	cylinder_length = peak_cylinder_length * envelope
	var bar_half_len := cylinder_length * 0.5
	_bar_half_h = peak_cylinder_half_height * envelope
	circle_radius = peak_circle_radius * envelope

	if _shader_material != null:
		_shader_material.set_shader_parameter(&"envelope", envelope)
		_shader_material.set_shader_parameter(&"progress", progress)

	var soft_size := SOFT_TEX.get_size()
	var sw := maxf(soft_size.x, 1.0)
	var sh := maxf(soft_size.y, 1.0)
	_bar_bloom.scale = Vector2((bar_half_len * 2.1 * bloom_scale) / sw, (maxf(_bar_half_h, 0.6) * 2.2 * bloom_scale) / sh)
	_bar_bloom.modulate = Color(flash_color.r * 1.45, flash_color.g * 1.35, flash_color.b * 1.0, bloom_alpha * 0.85 * _bloom_alpha)
	_circle_bloom.scale = Vector2((circle_radius * 2.5 * bloom_scale) / sw, (circle_radius * 2.5 * bloom_scale) / sh)
	_circle_bloom.modulate = Color(flash_color.r * 1.55, flash_color.g * 1.42, flash_color.b * 1.05, bloom_alpha * _bloom_alpha)
