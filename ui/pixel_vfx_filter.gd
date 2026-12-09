class_name PixelVfxFilter
extends Node2D

## 将世界空间中高于普通场景亮度的高动态范围（HDR）特效像素风格化，并锁定到场景世界像素网格，
## 同时保持背景瓦片、角色精灵、屏幕畸变与高画布层 UI 清晰不受影响。

const FILTER_SHADER := preload("res://assets/shaders/pixel_vfx_filter.gdshader")
const BOUNDS_MARGIN := 64.0

## 总开关；关闭时自动停用 BackBufferCopy 并隐藏滤镜覆盖面。
@export var enabled: bool = true:
	set(value):
		enabled = value
		_apply_settings()

## 过滤模式：仅处理特效（基于 HDR 阈值识别）或对整个游戏视口进行像素化。
@export_enum("VFX Only (HDR)", "Whole Playfield") var target_mode: int = 0:
	set(value):
		target_mode = value
		_apply_settings()

## 场景基础像素尺寸（世界像素），应与角色/瓦片美术像素网格保持一致。
@export_range(1.0, 8.0, 1.0) var scene_pixel_size: float = 1.0:
	set(value):
		scene_pixel_size = value
		_apply_settings()

## 特效像素块尺寸（世界像素）；着色器会自动对齐到 scene_pixel_size 的整数倍。
@export_range(1.0, 8.0, 1.0) var vfx_pixel_size: float = 2.0:
	set(value):
		vfx_pixel_size = value
		_apply_settings()

## 世界像素网格起点偏移，用于微调采样网格与场景贴图对齐。
@export var grid_offset := Vector2.ZERO:
	set(value):
		grid_offset = value
		_apply_settings()

## 每通道感知色阶数；设为 0 可关闭色彩量化与抖动，仅做像素采样对齐。
@export_range(0, 16, 1) var color_levels: int = 6:
	set(value):
		color_levels = value
		_apply_settings()

## 4x4 有序 Bayer 抖动强度，使梯度色阶呈像素风格过渡。
@export_range(0.0, 1.0, 0.05) var dither_strength: float = 0.35:
	set(value):
		dither_strength = value
		_apply_settings()

## 判定某像素属于特效的线性 HDR 亮度阈值（普通贴图 ≤ 1.0，发光特效 > 1.0）。
@export_range(0.5, 2.0, 0.02) var vfx_hdr_threshold: float = 1.02:
	set(value):
		vfx_hdr_threshold = value
		_apply_settings()

## 色阶量化上限；超出部分按高光余量保留，避免破坏 WorldEnvironment 泛光。
@export_range(1.5, 8.0, 0.1) var hdr_quantize_ceiling: float = 3.5:
	set(value):
		hdr_quantize_ceiling = value
		_apply_settings()

## 特效块边缘的 3x3 子采样覆盖阈值，用于锯齿硬边与有序抖动裁剪。
@export_range(0.0, 0.9, 0.05) var edge_coverage_cutoff: float = 0.25:
	set(value):
		edge_coverage_cutoff = value
		_apply_settings()

@export_group("Anti-Aliasing")
## 抗锯齿总开关；开启时同时启用像素轮廓超采样与像素边缘锐利双线性过渡。
@export var anti_aliasing: bool = true:
	set(value):
		anti_aliasing = value
		_apply_settings()

## 像素轮廓与 3x3 超采样抗锯齿强度；柔化斜线/弧形特效边缘的锯齿阶梯。
@export_range(0.0, 1.0, 0.05) var aa_strength: float = 0.6:
	set(value):
		aa_strength = value
		_apply_settings()

## 像素块接缝处的锐利双线性抗锯齿强度；仅在非整数缩放或震屏时平滑 1 物理像素边界，块内部保持锐利。
@export_range(0.0, 1.0, 0.05) var pixel_edge_aa: float = 0.5:
	set(value):
		pixel_edge_aa = value
		_apply_settings()

var _back_buffer: BackBufferCopy
var _surface: Polygon2D
var _material: ShaderMaterial
var _last_bounds := Rect2()


func _ready() -> void:
	# 顿帧暂停期间仍保持与震屏、相机位置同步。
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_as_relative = false
	z_index = 99

	_back_buffer = BackBufferCopy.new()
	_back_buffer.name = "BackBufferCopy"
	_back_buffer.z_as_relative = false
	_back_buffer.z_index = 99
	_back_buffer.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(_back_buffer)

	_material = ShaderMaterial.new()
	_material.shader = FILTER_SHADER

	_surface = Polygon2D.new()
	_surface.name = "FilterSurface"
	_surface.z_as_relative = false
	_surface.z_index = 100
	_surface.color = Color.WHITE
	_surface.material = _material
	add_child(_surface)

	_apply_settings()
	_update_bounds()


func _process(_delta: float) -> void:
	if enabled:
		_update_bounds()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_pixel_filter") and not event.is_echo():
		enabled = not enabled
		get_viewport().set_input_as_handled()


func _update_bounds() -> void:
	if _surface == null or get_viewport() == null:
		return
	var rect := get_viewport_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var inv := get_viewport().get_canvas_transform().affine_inverse()
	var corners := [
		inv * rect.position,
		inv * Vector2(rect.end.x, rect.position.y),
		inv * rect.end,
		inv * Vector2(rect.position.x, rect.end.y),
	]
	var min_pt: Vector2 = corners[0]
	var max_pt: Vector2 = corners[0]
	for corner in corners:
		min_pt = min_pt.min(corner)
		max_pt = max_pt.max(corner)
	var expanded := Rect2(
		min_pt - Vector2(BOUNDS_MARGIN, BOUNDS_MARGIN),
		(max_pt - min_pt) + Vector2(BOUNDS_MARGIN * 2.0, BOUNDS_MARGIN * 2.0)
	)
	if expanded.is_equal_approx(_last_bounds):
		return
	_last_bounds = expanded
	_surface.polygon = PackedVector2Array([
		expanded.position,
		Vector2(expanded.end.x, expanded.position.y),
		expanded.end,
		Vector2(expanded.position.x, expanded.end.y),
	])


func _apply_settings() -> void:
	if _back_buffer != null:
		_back_buffer.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if enabled else BackBufferCopy.COPY_MODE_DISABLED
		_back_buffer.visible = enabled
	if _surface != null:
		_surface.visible = enabled
	if _material == null:
		return
	_material.set_shader_parameter("target_mode", target_mode)
	_material.set_shader_parameter("scene_pixel_size", scene_pixel_size)
	_material.set_shader_parameter("vfx_pixel_size", vfx_pixel_size)
	_material.set_shader_parameter("grid_offset", grid_offset)
	_material.set_shader_parameter("color_levels", color_levels)
	_material.set_shader_parameter("dither_strength", dither_strength)
	_material.set_shader_parameter("vfx_hdr_threshold", vfx_hdr_threshold)
	_material.set_shader_parameter("hdr_quantize_ceiling", hdr_quantize_ceiling)
	_material.set_shader_parameter("edge_coverage_cutoff", edge_coverage_cutoff)
	_material.set_shader_parameter("aa_strength", aa_strength if anti_aliasing else 0.0)
	_material.set_shader_parameter("pixel_edge_aa", pixel_edge_aa if anti_aliasing else 0.0)
