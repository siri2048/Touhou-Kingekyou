class_name ThrustVisual
extends MeshInstance2D

const THRUST_SHADER := preload("res://assets/shaders/thrust.gdshader")
const SHAPE := preload("res://assets/vfx/meac/thrust_shape.png")
const PALETTE := preload("res://assets/vfx/combat_palette.tres")
const PARTICLES := preload("res://common/sweep_particles.tscn")

var follow_actor: Node2D
var travel_direction := Vector2.RIGHT
var reach: float = 84.0
var width: float = 22.0
var glow_energy: float = 3.2
var distortion_strength: float = 7.0
var fade_duration: float = 0.18
var released: bool = false
var trail_opacity: float = 1.0
var _time: float = 0.0
var _fade_time: float = 0.0
var _opening: float = 0.35
var _hit_flash: float = 0.0
var _emission_budget: float = 0.0
var _previous_center := Vector2.ZERO
var _particles: GPUParticles2D
var distortion: AttackDistortion


func _ready() -> void:
	add_to_group("thrust_effects")
	z_index = 3
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = THRUST_SHADER
	(material as ShaderMaterial).set_shader_parameter("thrust_shape", SHAPE)
	(material as ShaderMaterial).set_shader_parameter("color_palette", PALETTE)
	(material as ShaderMaterial).set_shader_parameter("energy", glow_energy)
	distortion = AttackDistortion.new()
	distortion.z_index = -1
	add_child(distortion)
	_particles = PARTICLES.instantiate() as GPUParticles2D
	_particles.amount = 128
	add_child(_particles)
	_follow()
	_previous_center = global_position
	_build_mesh()


func _physics_process(delta: float) -> void:
	if not released and not is_instance_valid(follow_actor):
		release()
	if released:
		advance_fade(delta)


func advance_active(delta: float) -> void:
	if released:
		return
	_time += delta
	_opening = lerpf(_opening, 1.0, 1.0 - pow(0.5, delta * 60.0))
	_hit_flash = maxf(0.0, _hit_flash - delta / 0.085)
	_follow()
	_emission_budget += delta * 650.0
	while _emission_budget >= 1.0:
		_emission_budget -= 1.0
		var center := _previous_center.lerp(global_position, randf())
		var side := travel_direction.orthogonal()
		var point := center + travel_direction * randf_range(-24.0, reach) + side * randf_range(-width, width) * 0.4
		var velocity := -travel_direction * randf_range(25.0, 70.0) + side * randf_range(-20.0, 20.0)
		_particles.emit_particle(Transform2D(0.0, point), velocity, Color.WHITE, Color(),
			GPUParticles2D.EMIT_FLAG_POSITION | GPUParticles2D.EMIT_FLAG_VELOCITY | GPUParticles2D.EMIT_FLAG_COLOR)
	_previous_center = global_position
	_build_mesh()


func _follow() -> void:
	if is_instance_valid(follow_actor):
		global_position = follow_actor.global_position + Vector2(0, -28)
	rotation = travel_direction.angle()


func flash_hit() -> void:
	_hit_flash = 1.0
	(material as ShaderMaterial).set_shader_parameter("hit_flash", _hit_flash)


func release() -> void:
	if released:
		return
	_follow()
	follow_actor = null
	released = true


func advance_fade(delta: float) -> void:
	_time += delta
	_fade_time += delta
	trail_opacity = pow(1.0 - clampf(_fade_time / fade_duration, 0, 1), 1.6)
	_opening *= pow(0.4, delta * 60.0)
	_build_mesh()
	if _fade_time >= maxf(fade_duration, 0.45):
		queue_free()


func _build_mesh() -> void:
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	const SEGMENTS := 30
	const ROWS := 8
	for x in range(SEGMENTS + 1):
		var u := float(x) / SEGMENTS
		# Inspired by MEAC DashingLightEff's axial strip, fast width opening and
		# sharp leading point. It follows the existing dash; no movement is added.
		var half_width := width * pow(maxf(0.0, sin(PI * u)), 0.75) * (1.0 - u * 0.65) * _opening
		for y in range(ROWS + 1):
			var v := float(y) / ROWS
			vertices.append(Vector2(lerpf(-32.0, reach, u), (v * 2.0 - 1.0) * half_width))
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
	mesh = ribbon
	distortion.mesh = ribbon
	distortion.scale = Vector2(1.08, 1.8)
	distortion.configure(distortion_strength, Vector2.ZERO, trail_opacity, _time, true)
	var shader_material := material as ShaderMaterial
	shader_material.set_shader_parameter("trail_opacity", trail_opacity)
	shader_material.set_shader_parameter("effect_time", _time)
	shader_material.set_shader_parameter("hit_flash", _hit_flash)
