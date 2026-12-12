class_name TimeFieldClock
extends Node2D

## 咲夜区域时停技能（Private Square）的柔边时钟领域特效。
## 结合自定义去饱和/柔边光晕着色器、径向光尘粒子、点光源与多层柔光指针绘制，
## 完整表现「前摇蓄力 -> 生成展开 -> 持续运转 -> 结束消散」的全生命周期动画。

enum Phase { WINDUP, ACTIVE, DISAPPEAR }

const CLOCK_SHADER := preload("res://assets/shaders/time_field_clock.gdshader")
const AttackLightHelper := preload("res://common/attack_light.gd")

const HOUR_START_ANGLE := -TAU / 12.0  # 11 点钟方向
const BACKDROP_MARGIN := 1.35          # 与着色器内 1.35 缓冲系数保持一致

## 时停领域基准半径（像素）。
@export_range(16.0, 640.0, 1.0, "suffix:px") var field_radius: float = 168.0
## 领域生成时的展开与冲击波动画时长（秒）。
@export_range(0.05, 1.2, 0.01, "suffix:s") var spawn_anim_duration: float = 0.26
## 领域结束时的余辉消散动画时长（秒）。
@export_range(0.05, 1.5, 0.01, "suffix:s") var fade_out_duration: float = 0.34
## 领域边缘柔化羽化宽度（相对半径的比例）。
@export_range(0.08, 0.5, 0.01) var edge_softness: float = 0.26
## 领域内背景去饱和强度。
@export_range(0.0, 1.0, 0.01) var desaturate_strength: float = 0.42

## 当前生命周期阶段。
var phase: Phase = Phase.WINDUP
## 当前阶段进度（0..1）。
var progress: float = 0.0
## 当前整体透明度（0..1）。
var alpha: float = 0.0
## 当前相对半径缩放系数。
var radius_scale: float = 0.52
## 分针角度（弧度，0 为 12 点，顺时针为正）。
var minute_angle: float = 0.0
## 时针角度（弧度，0 为 12 点，顺时针为正）。
var hour_angle: float = HOUR_START_ANGLE
## 秒针角度（弧度，0 为 12 点，顺时针为正）。
var second_angle: float = 0.0
## 生成冲击波进度（0..1）。
var spawn_progress: float = 0.0
## 消散动画进度（0..1）。
var fade_out_progress: float = 0.0

var _elapsed: float = 0.0
var _spawn_elapsed: float = 0.0
var _fade_elapsed: float = 0.0
var _disappear_start_alpha: float = 1.0
var _disappear_start_scale: float = 1.0
var _disappear_start_minute: float = 0.0
var _disappear_start_hour: float = 0.0
var _total_duration: float = 2.0
var _outer_rot: float = 0.0
var _inner_rot: float = 0.0
var _pulse: float = 0.0

var _backdrop: ColorRect
var _shader_mat: ShaderMaterial
var _ambient_motes: GPUParticles2D
var _burst_particles: GPUParticles2D
var _light: PointLight2D


func _ready() -> void:
	top_level = true
	z_as_relative = false
	z_index = -1
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded
	_ensure_nodes()
	_sync_layout()
	_sync_shader()


func _ensure_nodes() -> void:
	if _backdrop != null:
		return
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.z_index = -1
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = CLOCK_SHADER
	_backdrop.material = _shader_mat
	add_child(_backdrop)

	var soft_tex := _make_radial_dot_texture(32)

	_ambient_motes = GPUParticles2D.new()
	_ambient_motes.name = "AmbientMotes"
	_ambient_motes.z_index = 1
	_ambient_motes.emitting = false
	_ambient_motes.amount = 28
	_ambient_motes.lifetime = 1.6
	_ambient_motes.preprocess = 0.4
	_ambient_motes.local_coords = true
	_ambient_motes.texture = soft_tex
	_ambient_motes.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var ambient_mat := CanvasItemMaterial.new()
	ambient_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	ambient_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_ambient_motes.material = ambient_mat
	_ambient_motes.process_material = _make_ambient_process_material(field_radius * 0.92)
	add_child(_ambient_motes)

	_burst_particles = GPUParticles2D.new()
	_burst_particles.name = "BurstParticles"
	_burst_particles.z_index = 2
	_burst_particles.emitting = false
	_burst_particles.one_shot = true
	_burst_particles.explosiveness = 0.95
	_burst_particles.amount = 36
	_burst_particles.lifetime = 0.55
	_burst_particles.local_coords = true
	_burst_particles.texture = soft_tex
	_burst_particles.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var burst_mat := CanvasItemMaterial.new()
	burst_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	burst_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_burst_particles.material = burst_mat
	_burst_particles.process_material = _make_burst_process_material(field_radius)
	add_child(_burst_particles)

	_light = AttackLightHelper.create(self, Color(0.55, 0.88, 1.0, 1.0), 0.0, field_radius / 64.0, 24.0)


func _make_radial_dot_texture(dim: int) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.82, 0.95, 1.0, 0.65),
		Color(0.46, 0.80, 1.0, 0.16),
		Color(0.32, 0.66, 1.0, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = dim
	tex.height = dim
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex


func _make_ambient_process_material(emission_radius: float) -> ParticleProcessMaterial:
	var mat := ParticleProcessMaterial.new()
	mat.particle_flag_disable_z = true
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = maxf(emission_radius, 8.0)
	mat.direction = Vector3(0.0, -1.0, 0.0)
	mat.spread = 35.0
	mat.gravity = Vector3(0.0, -6.0, 0.0)
	mat.initial_velocity_min = 6.0
	mat.initial_velocity_max = 18.0
	mat.scale_min = 0.22
	mat.scale_max = 0.48
	var color_grad := Gradient.new()
	color_grad.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	color_grad.colors = PackedColorArray([
		Color(0.62, 0.88, 1.0, 0.0),
		Color(0.76, 0.94, 1.0, 0.62),
		Color(0.56, 0.84, 1.0, 0.42),
		Color(0.44, 0.74, 1.0, 0.0),
	])
	var color_ramp := GradientTexture1D.new()
	color_ramp.gradient = color_grad
	mat.color_ramp = color_ramp
	return mat


func _make_burst_process_material(radius: float) -> ParticleProcessMaterial:
	var mat := ParticleProcessMaterial.new()
	mat.particle_flag_disable_z = true
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	mat.emission_ring_radius = maxf(radius * 0.28, 6.0)
	mat.emission_ring_inner_radius = maxf(radius * 0.14, 2.0)
	mat.emission_ring_height = 0.0
	mat.emission_ring_axis = Vector3(0.0, 0.0, 1.0)
	mat.direction = Vector3(1.0, 0.0, 0.0)
	mat.spread = 180.0
	mat.gravity = Vector3.ZERO
	mat.initial_velocity_min = radius * 1.15
	mat.initial_velocity_max = radius * 1.95
	mat.damping_min = radius * 2.1
	mat.damping_max = radius * 2.8
	mat.scale_min = 0.28
	mat.scale_max = 0.64
	var color_grad := Gradient.new()
	color_grad.offsets = PackedFloat32Array([0.0, 0.28, 1.0])
	color_grad.colors = PackedColorArray([
		Color(0.95, 0.98, 1.0, 0.85),
		Color(0.58, 0.90, 1.0, 0.58),
		Color(0.32, 0.68, 1.0, 0.0),
	])
	var color_ramp := GradientTexture1D.new()
	color_ramp.gradient = color_grad
	mat.color_ramp = color_ramp
	return mat


func _sync_layout() -> void:
	if _backdrop != null:
		var side := field_radius * 2.0 * BACKDROP_MARGIN
		_backdrop.size = Vector2(side, side)
		_backdrop.position = -_backdrop.size * 0.5
	var rect := Rect2(-field_radius * 1.6, -field_radius * 1.6, field_radius * 3.2, field_radius * 3.2)
	if _ambient_motes != null:
		_ambient_motes.visibility_rect = rect
		var ambient_proc := _ambient_motes.process_material as ParticleProcessMaterial
		if ambient_proc != null:
			ambient_proc.emission_sphere_radius = maxf(field_radius * 0.92, 8.0)
	if _burst_particles != null:
		_burst_particles.visibility_rect = rect
		var burst_proc := _burst_particles.process_material as ParticleProcessMaterial
		if burst_proc != null:
			burst_proc.emission_ring_radius = maxf(field_radius * 0.28, 6.0)
			burst_proc.emission_ring_inner_radius = maxf(field_radius * 0.14, 2.0)
			burst_proc.initial_velocity_min = field_radius * 1.15
			burst_proc.initial_velocity_max = field_radius * 1.95
			burst_proc.damping_min = field_radius * 2.1
			burst_proc.damping_max = field_radius * 2.8
	if _light != null:
		_light.texture_scale = maxf(field_radius / 58.0, 0.5)


## 初始化为前摇蓄力阶段。
func setup_windup(radius: float, softness: float = 0.26) -> void:
	field_radius = maxf(radius, 16.0)
	edge_softness = clampf(softness, 0.08, 0.5)
	phase = Phase.WINDUP
	progress = 0.0
	alpha = 0.18
	radius_scale = 0.52
	spawn_progress = 0.0
	fade_out_progress = 0.0
	minute_angle = -TAU * 0.25
	hour_angle = HOUR_START_ANGLE - 0.35
	second_angle = -TAU * 0.5
	_elapsed = 0.0
	_spawn_elapsed = 0.0
	_fade_elapsed = 0.0
	_ensure_nodes()
	_ambient_motes.emitting = false
	_burst_particles.emitting = false
	_sync_layout()
	_sync_shader()
	queue_redraw()


## 更新前摇蓄力进度（0..1）。
func set_windup_progress(p: float) -> void:
	progress = clampf(p, 0.0, 1.0)
	if phase != Phase.WINDUP:
		return
	var eased := 1.0 - pow(1.0 - progress, 2.4)
	radius_scale = lerpf(0.52, 1.0, eased)
	alpha = lerpf(0.18, 0.78, eased)
	minute_angle = lerpf(-TAU * 0.25, 0.0, eased)
	hour_angle = lerpf(HOUR_START_ANGLE - 0.35, HOUR_START_ANGLE, eased)
	second_angle = lerpf(-TAU * 0.5, 0.0, eased)
	_sync_shader()
	queue_redraw()


## 初始化为持续生效阶段，并触发生成展开动画。
func setup_active(radius: float, duration: float, spawn_dur: float = 0.26, fade_dur: float = 0.34, softness: float = 0.26) -> void:
	field_radius = maxf(radius, 16.0)
	_total_duration = maxf(duration, 0.001)
	spawn_anim_duration = maxf(spawn_dur, 0.05)
	fade_out_duration = maxf(fade_dur, 0.05)
	edge_softness = clampf(softness, 0.08, 0.5)
	phase = Phase.ACTIVE
	progress = 0.0
	alpha = 0.35
	radius_scale = 0.72
	spawn_progress = 0.0
	fade_out_progress = 0.0
	minute_angle = 0.0
	hour_angle = HOUR_START_ANGLE
	second_angle = 0.0
	_elapsed = 0.0
	_spawn_elapsed = 0.0
	_fade_elapsed = 0.0
	_ensure_nodes()
	_sync_layout()
	_ambient_motes.emitting = true
	_burst_particles.restart()
	_sync_shader()
	queue_redraw()


## 根据领域剩余时间更新指针位置。
func set_active_time_left(time_left: float, total_duration: float) -> void:
	_total_duration = maxf(total_duration, 0.001)
	if phase != Phase.ACTIVE:
		return
	progress = clampf(1.0 - maxf(time_left, 0.0) / _total_duration, 0.0, 1.0)
	minute_angle = progress * TAU
	hour_angle = lerpf(HOUR_START_ANGLE, 0.0, progress)
	second_angle = progress * TAU * 2.0
	queue_redraw()


## 触发结束消散动画（幂等），播完后自动 queue_free()。
func begin_disappear() -> void:
	if phase == Phase.DISAPPEAR:
		return
	phase = Phase.DISAPPEAR
	_fade_elapsed = 0.0
	fade_out_progress = 0.0
	_disappear_start_alpha = maxf(alpha, 0.001)
	_disappear_start_scale = radius_scale
	_disappear_start_minute = minute_angle
	_disappear_start_hour = hour_angle
	_ensure_nodes()
	_ambient_motes.emitting = false
	_sync_shader()
	queue_redraw()


func _process(delta: float) -> void:
	step(delta)


## 推进一帧动画状态；独立抽出便于无头测试按固定步长验证。
func step(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	_elapsed += dt
	_pulse = 0.5 + 0.5 * sin(_elapsed * 3.1)

	match phase:
		Phase.WINDUP:
			_outer_rot += dt * 0.65
			_inner_rot -= dt * 0.90
			if _light != null:
				_light.energy = lerpf(0.25, 0.95, progress)
		Phase.ACTIVE:
			_spawn_elapsed += dt
			spawn_progress = clampf(_spawn_elapsed / spawn_anim_duration, 0.0, 1.0)
			radius_scale = _ease_out_back(spawn_progress, 0.72, 1.0, 1.08)
			alpha = lerpf(0.35, 1.0, 1.0 - pow(1.0 - spawn_progress, 2.2))
			_outer_rot += dt * 0.14
			_inner_rot -= dt * 0.22
			if _light != null:
				var flash := (1.0 - spawn_progress) * 1.4
				_light.energy = 0.72 + flash + _pulse * 0.10
		Phase.DISAPPEAR:
			_fade_elapsed += dt
			fade_out_progress = clampf(_fade_elapsed / fade_out_duration, 0.0, 1.0)
			var ease_out := 1.0 - pow(1.0 - fade_out_progress, 2.2)
			var fade_curve := pow(1.0 - fade_out_progress, 1.65)
			alpha = _disappear_start_alpha * fade_curve
			radius_scale = lerpf(_disappear_start_scale, 1.12, ease_out)
			# 指针柔和收敛至 12 点，形成整点余辉。
			var snap_t := clampf(fade_out_progress * 2.2, 0.0, 1.0)
			minute_angle = lerpf(_disappear_start_minute, TAU, snap_t)
			hour_angle = lerpf(_disappear_start_hour, 0.0, snap_t)
			second_angle += dt * 0.4
			_outer_rot += dt * 0.24
			_inner_rot -= dt * 0.30
			if _light != null:
				var chime := sin(fade_out_progress * PI) * 0.55
				_light.energy = (0.72 + chime) * fade_curve
			if fade_out_progress >= 1.0:
				alpha = 0.0
				_sync_shader()
				queue_free()
				return

	_sync_shader()
	queue_redraw()


func _ease_out_back(t: float, from_val: float, to_val: float, overshoot: float = 1.0) -> float:
	var c1 := 1.70158 * overshoot
	var c3 := c1 + 1.0
	var x := t - 1.0
	var eased := 1.0 + c3 * x * x * x + c1 * x * x
	return lerpf(from_val, to_val, eased)


func _sync_shader() -> void:
	if _shader_mat == null:
		return
	var rim_boost := 1.0
	if phase == Phase.WINDUP:
		rim_boost = lerpf(0.65, 1.15, progress)
	elif phase == Phase.ACTIVE:
		rim_boost = 1.0 + (1.0 - spawn_progress) * 0.95 + _pulse * 0.08
	else:
		rim_boost = 1.15 + sin(fade_out_progress * PI) * 0.65

	_shader_mat.set_shader_parameter("u_alpha", clampf(alpha, 0.0, 1.0))
	_shader_mat.set_shader_parameter("u_radius_scale", clampf(radius_scale, 0.01, 1.6))
	_shader_mat.set_shader_parameter("u_edge_softness", clampf(edge_softness, 0.08, 0.5))
	_shader_mat.set_shader_parameter("u_desaturate", desaturate_strength if phase != Phase.WINDUP else desaturate_strength * 0.45)
	_shader_mat.set_shader_parameter("u_time", _elapsed)
	_shader_mat.set_shader_parameter("u_spawn_wave", spawn_progress if phase == Phase.ACTIVE else 0.0)
	_shader_mat.set_shader_parameter("u_fade_wave", fade_out_progress if phase == Phase.DISAPPEAR else 0.0)
	_shader_mat.set_shader_parameter("u_rim_boost", clampf(rim_boost, 0.0, 2.5))


func _draw() -> void:
	if alpha <= 0.001:
		return
	var r := field_radius * radius_scale
	var ice_cyan := Color(0.56, 0.90, 1.0, alpha)
	var silver_blue := Color(0.76, 0.92, 1.0, alpha)
	var warm_gold := Color(0.98, 0.88, 0.58, alpha)
	var glow_cyan := Color(0.36, 0.78, 1.0, alpha)

	# 外装饰环（多层柔光笔触，避免硬边锐线）。
	_draw_soft_arc(r * 0.94, 0.0, TAU, 96, glow_cyan, ice_cyan, 6.5, 1.3, 0.16, 0.58)
	_draw_soft_arc(r * 0.88, 0.0, TAU, 84, glow_cyan, silver_blue, 3.8, 0.9, 0.11, 0.34)

	# 内花纹装饰环与 6 处星芒罗盘刻点（缓慢逆时针旋转）。
	_draw_soft_arc(r * 0.60, 0.0, TAU, 72, glow_cyan, silver_blue, 4.2, 0.9, 0.10, 0.28)
	for i in range(6):
		var a := _inner_rot + TAU * float(i) / 6.0
		var center := Vector2.from_angle(a) * (r * 0.60)
		_draw_diamond(center, 3.8 * radius_scale, a, Color(warm_gold.r, warm_gold.g, warm_gold.b, alpha * 0.52), Color(glow_cyan.r, glow_cyan.g, glow_cyan.b, alpha * 0.16))

	# 48 个微弱分刻度与 12 个菱形整点刻度。
	for tick in range(48):
		var a := _outer_rot + TAU * float(tick) / 48.0
		if tick % 4 == 0:
			var is_cardinal := tick % 12 == 0
			var outer_p := Vector2.from_angle(a) * (r * 0.895)
			var diamond_size := (5.8 if is_cardinal else 3.8) * maxf(radius_scale, 0.55)
			var core_c := Color(warm_gold.r, warm_gold.g, warm_gold.b, alpha * (0.85 if is_cardinal else 0.56))
			var halo_c := Color(glow_cyan.r, glow_cyan.g, glow_cyan.b, alpha * (0.24 if is_cardinal else 0.14))
			_draw_diamond(outer_p, diamond_size, a, core_c, halo_c)
		else:
			var axis := Vector2.from_angle(a)
			var p0 := axis * (r * 0.895)
			var p1 := axis * (r * 0.862)
			draw_line(p0, p1, Color(silver_blue.r, silver_blue.g, silver_blue.b, alpha * 0.26), 1.0, true)

	# 进度 / 倒计时弧线。
	if phase == Phase.WINDUP:
		var sweep := TAU * progress
		if sweep > 0.01:
			_draw_soft_arc(r * 0.96, -PI * 0.5, -PI * 0.5 + sweep, 72, glow_cyan, silver_blue, 7.5, 1.8, 0.24, 0.86)
	elif phase == Phase.ACTIVE:
		var remain := clampf(1.0 - progress, 0.0, 1.0)
		var sweep := TAU * remain
		if sweep > 0.01:
			_draw_soft_arc(r * 0.96, -PI * 0.5, -PI * 0.5 + sweep, 84, glow_cyan, ice_cyan, 8.0, 1.9, 0.24, 0.88)
	elif phase == Phase.DISAPPEAR:
		var chime_alpha := sin(fade_out_progress * PI) * 0.65
		if chime_alpha > 0.01:
			_draw_soft_arc(r * 0.96, 0.0, TAU, 84, glow_cyan, warm_gold, 9.0, 1.8, chime_alpha * 0.35, chime_alpha * 0.85)

	# 精致多边形指针（双层柔光绘制）。
	var hand_glow := Color(0.42, 0.82, 1.0, alpha * 0.24)
	var hand_core := Color(0.95, 0.98, 1.0, alpha * 0.94)
	var hour_core := Color(0.98, 0.90, 0.66, alpha * 0.92)
	_draw_spear_hand(hour_angle, r * 0.42, r * 0.075, r * 0.045, hand_glow, hour_core)
	_draw_spear_hand(minute_angle, r * 0.68, r * 0.10, r * 0.032, hand_glow, hand_core)

	# 秒针：纤细银白指针带短尾配重。
	var sec_dir := Vector2.UP.rotated(second_angle)
	var sec_tail := -sec_dir * (r * 0.14)
	var sec_tip := sec_dir * (r * 0.78)
	draw_line(sec_tail, sec_tip, Color(glow_cyan.r, glow_cyan.g, glow_cyan.b, alpha * 0.22), 3.6, true)
	draw_line(sec_tail, sec_tip, Color(silver_blue.r, silver_blue.g, silver_blue.b, alpha * 0.78), 1.1, true)

	# 中心表轴：柔和光晕 + 银金外圈 + 亮白核心。
	draw_circle(Vector2.ZERO, 9.0 * maxf(radius_scale, 0.6), Color(glow_cyan.r, glow_cyan.g, glow_cyan.b, alpha * 0.18))
	draw_circle(Vector2.ZERO, 4.4 * maxf(radius_scale, 0.6), Color(warm_gold.r, warm_gold.g, warm_gold.b, alpha * 0.78))
	draw_circle(Vector2.ZERO, 2.1 * maxf(radius_scale, 0.6), Color(1.0, 1.0, 1.0, alpha * 0.95))


func _draw_soft_arc(radius: float, start_a: float, end_a: float, segs: int,
		halo_color: Color, core_color: Color, halo_w: float, core_w: float,
		halo_a: float, core_a: float) -> void:
	draw_arc(Vector2.ZERO, radius, start_a, end_a, segs,
		Color(halo_color.r, halo_color.g, halo_color.b, halo_a * alpha), halo_w, true)
	draw_arc(Vector2.ZERO, radius, start_a, end_a, segs,
		Color(core_color.r, core_color.g, core_color.b, core_a * alpha), core_w, true)


func _draw_diamond(center: Vector2, half_len: float, angle: float, core_color: Color, halo_color: Color) -> void:
	var dir := Vector2.from_angle(angle)
	var perp := Vector2(-dir.y, dir.x)
	var half_w := half_len * 0.42
	var halo_pts := PackedVector2Array([
		center + dir * (half_len * 1.45),
		center + perp * (half_w * 1.45),
		center - dir * (half_len * 1.45),
		center - perp * (half_w * 1.45),
	])
	draw_colored_polygon(halo_pts, halo_color)
	var core_pts := PackedVector2Array([
		center + dir * half_len,
		center + perp * half_w,
		center - dir * half_len,
		center - perp * half_w,
	])
	draw_colored_polygon(core_pts, core_color)


func _draw_spear_hand(angle: float, length: float, tail: float, half_width: float,
		halo_color: Color, core_color: Color) -> void:
	var dir := Vector2.UP.rotated(angle)
	var perp := Vector2(-dir.y, dir.x)
	var mid := dir * (length * 0.28)
	var halo_pts := PackedVector2Array([
		-dir * (tail * 1.2),
		mid + perp * (half_width * 1.7),
		dir * (length * 1.04),
		mid - perp * (half_width * 1.7),
	])
	draw_colored_polygon(halo_pts, halo_color)
	var core_pts := PackedVector2Array([
		-dir * tail,
		mid + perp * half_width,
		dir * length,
		mid - perp * half_width,
	])
	draw_colored_polygon(core_pts, core_color)
