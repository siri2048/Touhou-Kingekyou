class_name ThrustVisual
extends Node2D

# 参考 MEAC 的 DashingLightEff 绘制突刺拖尾。
# 条带尾端固定在冲刺起点，前端跟随角色，覆盖实际经过的地面。
# 折射、速度线和光束共用同一条带，两端均逐渐消散，避免像贴图白块般硬切。

const THRUST_SHADER := preload("res://assets/shaders/thrust.gdshader")
const SPEEDLINE_SHADER := preload("res://assets/shaders/thrust_speedline.gdshader")
const SHAPE := preload("res://assets/vfx/meac/thrust_shape.png")
const PALETTE := preload("res://assets/vfx/combat_palette.tres")
const PARTICLES := preload("res://common/sweep_particles.tscn")
const AttackLightHelper := preload("res://common/attack_light.gd")

const SEGMENTS := 32
const ROWS := 8

var follow_actor: Node2D
var travel_direction := Vector2.RIGHT
## 冲刺开始时的世界位置，条带尾端固定于此。
var origin := Vector2.ZERO
## 理论冲刺距离，用作条带增长的上限。
## 相对实际位移的长度倍率。1.0 时完全贴合冲刺路径；
## 大于 1.0 时，多出的长度均分给前后两端，分别越过角色与冲刺起点。
## 倍率基于实际位移，所以顶墙零位移时，无论倍率多高都不会绘制条带。
var stretch: float = 1.0
var width: float = 30.0
var glow_energy: float = 3.0
var distortion_strength: float = 8.0
## 突刺特效总强度，同时调整光束宽度、亮度、折射、速度线透明度及粒子密度，便于统一调参。
var intensity: float = 1.0
var fade_duration: float = 0.22
var released: bool = false
var trail_opacity: float = 1.0

var _time: float = 0.0
var _fade_time: float = 0.0
var _opening: float = 0.2
var _hit_flash: float = 0.0
var _emission_budget: float = 0.0
var _span_back: float = 0.0
var _span_front: float = 0.0
var _previous_center := Vector2.ZERO

var _beam: MeshInstance2D
var _speedlines: MeshInstance2D
var _particles: GPUParticles2D
var _light: PointLight2D
var distortion: AttackDistortion


func _ready() -> void:
	add_to_group("thrust_effects")

	distortion = AttackDistortion.new()
	distortion.z_as_relative = false
	distortion.z_index = 2
	add_child(distortion)

	_speedlines = _make_quad(SPEEDLINE_SHADER, 2)
	add_child(_speedlines)

	_beam = MeshInstance2D.new()
	_beam.z_as_relative = false
	_beam.z_index = 3
	_beam.material = ShaderMaterial.new()
	(_beam.material as ShaderMaterial).shader = THRUST_SHADER
	(_beam.material as ShaderMaterial).set_shader_parameter("thrust_shape", SHAPE)
	(_beam.material as ShaderMaterial).set_shader_parameter("color_palette", PALETTE)
	add_child(_beam)

	_particles = PARTICLES.instantiate() as GPUParticles2D
	_particles.amount = maxi(1, roundi(96.0 * intensity))
	_particles.z_as_relative = false
	_particles.z_index = 3
	add_child(_particles)
	_light = AttackLightHelper.create(self, Color(0.28, 0.78, 1.0, 1.0), 0.0, 1.55 * maxf(0.4, intensity), 34.0)

	_follow()
	_previous_center = global_position
	_build_mesh()
	_apply_uniforms()


func _make_quad(shader: Shader, layer: int) -> MeshInstance2D:
	var node := MeshInstance2D.new()
	node.mesh = QuadMesh.new()
	node.z_as_relative = false
	node.z_index = layer
	node.material = ShaderMaterial.new()
	(node.material as ShaderMaterial).shader = shader
	return node


## 当前条带总长度，等于角色后方长度与前方延伸长度之和。
func band_span() -> float:
	return _span_back + _span_front


## 条带超出角色前方的长度；倍率为 1.0 时为零。
func front_reach() -> float:
	return _span_front


## 条带越过冲刺起点、向角色后方延伸的长度。
func back_reach() -> float:
	return _span_back


## 判断拖尾是否实际可见。顶墙冲刺没有位移时，条带收缩至零，所有图层均隐藏。
func is_band_visible() -> bool:
	return _beam.visible


func _physics_process(delta: float) -> void:
	if not released and not is_instance_valid(follow_actor):
		release()
	if released:
		advance_fade(delta)


func advance_active(delta: float) -> void:
	if released:
		return
	_time += delta
	_opening = lerpf(_opening, 1.0, 1.0 - pow(0.3, delta * 60.0))
	_hit_flash = maxf(0.0, _hit_flash - delta / 0.09)
	_follow()
	_emit_trail(delta)
	_previous_center = global_position
	_build_mesh()
	_apply_uniforms()


func _emit_trail(delta: float) -> void:
	# 没有位移就没有拖尾；顶墙冲刺不应产生额外视觉效果。
	if _span_back <= 1.0:
		return
	# 有意降低粒子密度，避免密集光点遮盖光束主体。
	_emission_budget += delta * 260.0 * intensity
	var side := travel_direction.orthogonal()
	while _emission_budget >= 1.0:
		_emission_budget -= 1.0
		var center := _previous_center.lerp(global_position, randf())
		# 粒子喷射位置限制在条带内，避免形成包围光束的散点云。
		var point := center - travel_direction * randf_range(0.0, _span_back) \
			+ side * randf_range(-width, width) * 0.35
		var velocity := -travel_direction * randf_range(30.0, 90.0) \
			+ side * randf_range(-18.0, 18.0)
		_particles.emit_particle(Transform2D(0.0, point), velocity, Color.WHITE, Color(),
			GPUParticles2D.EMIT_FLAG_POSITION | GPUParticles2D.EMIT_FLAG_VELOCITY
			| GPUParticles2D.EMIT_FLAG_COLOR)


func _follow() -> void:
	if is_instance_valid(follow_actor):
		global_position = follow_actor.global_position + Vector2(0, -28)
	rotation = travel_direction.angle()
	# 条带依据实际经过的路径构造，而非理论冲刺距离，避免顶墙时在未经过的位置画出拖尾。
	var travelled := maxf(0.0, (global_position - origin).dot(travel_direction))
	# 延长倍率为两端增加相同长度，总长等于实际位移乘以倍率，尖端与尾端同步伸展。
	var extra := maxf(0.0, stretch - 1.0) * travelled * 0.5
	_span_back = travelled + extra
	_span_front = extra


func flash_hit() -> void:
	_hit_flash = 1.0


func release() -> void:
	if released:
		return
	_follow()
	follow_actor = null
	released = true


func advance_fade(delta: float) -> void:
	_time += delta
	_fade_time += delta
	trail_opacity = pow(1.0 - clampf(_fade_time / fade_duration, 0.0, 1.0), 1.6)
	_opening *= pow(0.35, delta * 60.0)
	_build_mesh()
	_apply_uniforms()
	if _fade_time >= maxf(fade_duration, 0.5):
		queue_free()


func _build_mesh() -> void:
	# 零长度条带不需要绘制；直接隐藏图层，避免退化网格或速度线四边形露出细缝。
	var visible_band := band_span() > 1.0
	_beam.visible = visible_band
	_speedlines.visible = visible_band
	distortion.visible = visible_band
	if not visible_band:
		return
	var vertices := PackedVector2Array()
	var warp_vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	# 条带仅有几像素长时同步减小宽度，避免变成粗光团；
	# 超过 40 像素后保持原定宽度，短距离移动只产生轻微效果。
	var width_scale := clampf(band_span() / 40.0, 0.15, 1.0)
	for x in range(SEGMENTS + 1):
		var u := float(x) / SEGMENTS
		# 尾端后方略微膨胀，主体保持宽阔，前端逐渐收尖；着色器再淡出两端，避免硬切。
		var swell := smoothstep(0.0, 0.12, u)
		var point := 1.0 - smoothstep(0.55, 1.0, u)
		var ripple := 1.0 + sin(_time * 22.0 - u * 8.0) * 0.05
		var half_width := width * intensity * swell * point * ripple * _opening * width_scale
		var along := lerpf(-_span_back, _span_front, u)
		for y in range(ROWS + 1):
			var v := float(y) / ROWS
			var offset := (v * 2.0 - 1.0) * half_width
			vertices.append(Vector2(along, offset))
			# 折射遮罩稍高于光束，让扰动越过可见边缘。
			warp_vertices.append(Vector2(along, offset * 1.3))
			uvs.append(Vector2(u, v))
	for x in range(SEGMENTS):
		for y in range(ROWS):
			var a := x * (ROWS + 1) + y
			var b := a + ROWS + 1
			indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var ribbon := ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_beam.mesh = ribbon

	arrays[Mesh.ARRAY_VERTEX] = warp_vertices
	var warp_ribbon := ArrayMesh.new()
	warp_ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	distortion.mesh = warp_ribbon

	# 速度线沿同一条带运动。
	var span := band_span()
	(_speedlines.mesh as QuadMesh).size = Vector2(span, width * intensity * 2.2 * width_scale)
	_speedlines.position = Vector2((_span_front - _span_back) * 0.5, 0.0)


func _apply_uniforms() -> void:
	var beam_material := _beam.material as ShaderMaterial
	beam_material.set_shader_parameter("trail_opacity", trail_opacity)
	beam_material.set_shader_parameter("effect_time", _time)
	beam_material.set_shader_parameter("hit_flash", _hit_flash)
	beam_material.set_shader_parameter("energy", glow_energy * intensity)

	var line_material := _speedlines.material as ShaderMaterial
	line_material.set_shader_parameter("effect_time", _time)
	line_material.set_shader_parameter("opacity", trail_opacity * _opening * intensity)

	distortion.configure(distortion_strength * intensity, Vector2.ZERO, trail_opacity, _time, true)
	if _light != null:
		var visible_band := band_span() > 1.0
		_light.position = Vector2((_span_front - _span_back) * 0.35, 0.0)
		var base_e := clampf(glow_energy / 3.0, 0.0, 2.0) * 3.4 * intensity
		_light.energy = base_e * trail_opacity * clampf(_opening / 0.2, 0.0, 1.0) * (1.0 + _hit_flash * 0.5) if visible_band else 0.0
