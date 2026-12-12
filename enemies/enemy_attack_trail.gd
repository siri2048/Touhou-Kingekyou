extends MeshInstance2D

const SHADER := preload("res://assets/shaders/slash.gdshader")
const SHAPE := preload("res://assets/vfx/meac/knife1.png")
const PARTICLES := preload("res://common/sweep_particles.tscn")
var wielder: Node2D
var attack_direction := Vector2.RIGHT
var reach := 88.0
var half_width := 22.0
var duration := 0.16
var tint := Color(1, 0.4, 0.13)
var disable_bloom := false
var _elapsed := 0.0
var _sample_time := 0.0
var _history := PackedVector2Array()
var _particles: GPUParticles2D
var _previous_tip := Vector2.ZERO

static func palette(color: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0, 0.3, 0.7, 1])
	var base := Color(color.r, color.g, color.b).clamp()
	gradient.colors = PackedColorArray([Color(base * 0.08, 0), Color(base * 0.55, 0.35),
		Color(base, 0.85), Color(base.lerp(Color.WHITE, 0.8), 1)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 3
	return texture

func _ready() -> void:
	add_to_group("enemy_attack_trails")
	z_index = 4
	# 水平朝向使用镜像，避免左侧挥砍变成反向上挑；上挑则旋转整套轨迹。
	rotation = attack_direction.angle() if attack_direction.y != 0 else 0.0
	scale.x = attack_direction.x if attack_direction.y == 0 else 1.0
	var ramp := palette(tint)
	var shader_material := ShaderMaterial.new()
	shader_material.shader = SHADER
	shader_material.set_shader_parameter("blade_shape", SHAPE)
	shader_material.set_shader_parameter("color_palette", ramp)
	shader_material.set_shader_parameter("energy", 3.4)
	material = shader_material
	_particles = PARTICLES.instantiate() as GPUParticles2D
	_particles.amount = 96
	_particles.material = _particles.material.duplicate()
	_particles.material.set_shader_parameter("color_palette", ramp)
	_particles.material.set_shader_parameter("width_scale", 0.5)
	_particles.material.set_shader_parameter("energy", 3.0)
	_particles.visibility_rect = Rect2(-200, -200, 400, 400)
	add_child(_particles)
	if disable_bloom:
		var bloom := BloomControl.new()
		bloom.name = "BloomControl"
		bloom.bloom_enabled = false
		add_child(bloom)
	_sample(0)

func _process(delta: float) -> void:
	var rate: float = wielder._time_rate() if is_instance_valid(wielder) else 1.0
	advance(delta * rate)

func advance(delta: float) -> void:
	_elapsed += delta
	if _elapsed <= duration and is_instance_valid(wielder):
		global_position = wielder.hurtbox.global_position
		if not wielder.weapon.active:
			_sample_time = duration
			_elapsed = duration
	while _sample_time < minf(_elapsed, duration):
		_sample_time = minf(_sample_time + 1.0 / 120.0, duration)
		_sample(_sample_time / duration)
	var fade := pow(1.0 - clampf((_elapsed - duration) / 0.18, 0, 1), 1.6)
	(material as ShaderMaterial).set_shader_parameter("trail_opacity", fade)
	if _elapsed > duration + 0.4:
		queue_free()

func _sample(progress: float) -> void:
	# 与实际矩形攻击范围同宽高的前向椭圆弧，先快后慢；不扩大伤害判定。
	var angle := lerpf(-1.1, 1.1, 1.0 - pow(1.0 - progress, 2.4))
	var tip := Vector2(cos(angle) * reach, sin(angle) * half_width / sin(1.1))
	_history.insert(0, tip)
	if _history.size() > 20:
		_history.resize(20)
	if progress > 0 and progress < 1:
		for i in range(2):
			var point := to_global(_previous_tip.lerp(tip, randf()) * randf_range(0.65, 1.0))
			var velocity := global_transform.basis_xform((tip - _previous_tip).normalized()) * randf_range(45, 115)
			_particles.emit_particle(Transform2D(velocity.angle(), point), velocity, Color.WHITE, Color(0, 0, 0, 1),
				GPUParticles2D.EMIT_FLAG_POSITION | GPUParticles2D.EMIT_FLAG_ROTATION_SCALE
				| GPUParticles2D.EMIT_FLAG_VELOCITY | GPUParticles2D.EMIT_FLAG_COLOR | GPUParticles2D.EMIT_FLAG_CUSTOM)
	_previous_tip = tip
	if _history.size() < 2:
		return
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(_history.size()):
		vertices.append(_history[i] * 0.38)
		vertices.append(_history[i])
		var age := 1.0 - float(i) / _history.size()
		uvs.append(Vector2(age, 1))
		uvs.append(Vector2(age, 0))
		if i > 0:
			var a := (i - 1) * 2
			indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var ribbon := ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = ribbon
