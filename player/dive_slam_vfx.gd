class_name DiveSlamVfx
extends Node2D

const SWEEP_PARTICLES := preload("res://common/sweep_particles.tscn")
const PARTICLE_PROCESS_SHADER := preload("res://assets/shaders/dive_slam_particle_process.gdshader")
const AttackLightHelper := preload("res://common/attack_light.gd")

const LIGHT_DURATION := 0.22
const PARTICLE_LIFETIME := 0.48
const BLUE_COUNT := 24
const STONE_COUNT := 20

var effect_intensity: float = 1.0

var _light: PointLight2D
var _age: float = 0.0


func _ready() -> void:
	add_to_group(&"dive_slam_effects")
	z_index = 4
	if effect_intensity > 0.0:
		_emit_blue_particles()
		_emit_stone_particles()
		_light = AttackLightHelper.create(
			self,
			Color(0.62, 0.85, 1.0, 1.0),
			2.2 * clampf(effect_intensity, 0.0, 2.0),
			1.4,
			34.0
		)


func _emit_blue_particles() -> void:
	var count := maxi(1, roundi(BLUE_COUNT * 0.5 * effect_intensity))
	_spawn_blue_emitter("BlueSlamParticles", -1.0, count)
	_spawn_blue_emitter("BlueSlamParticlesRight", 1.0, count)


func _spawn_blue_emitter(node_name: String, side: float, count: int) -> GPUParticles2D:
	var emitter := SWEEP_PARTICLES.instantiate() as GPUParticles2D
	emitter.name = node_name
	emitter.lifetime = PARTICLE_LIFETIME
	emitter.amount = count
	emitter.one_shot = true
	emitter.explosiveness = 1.0
	emitter.randomness = 0.45
	emitter.local_coords = false
	emitter.position = Vector2(side * 6.0, 2.0)

	var texture := emitter.texture.duplicate() as GradientTexture2D
	texture.width = 4
	texture.height = 18
	emitter.texture = texture

	var process_material := ShaderMaterial.new()
	process_material.shader = PARTICLE_PROCESS_SHADER
	process_material.set_shader_parameter("direction", Vector3(side * 0.55, -1.0, 0.0))
	process_material.set_shader_parameter("spread_deg", 28.0)
	process_material.set_shader_parameter("box_extents", Vector2(8.0, 1.0))
	process_material.set_shader_parameter("velocity_min", 180.0)
	process_material.set_shader_parameter("velocity_max", 360.0)
	process_material.set_shader_parameter("gravity_y", 480.0)
	process_material.set_shader_parameter("damping_min", 25.0)
	process_material.set_shader_parameter("damping_max", 60.0)
	process_material.set_shader_parameter("scale_min", 0.45)
	process_material.set_shader_parameter("scale_max", 1.0)
	process_material.set_shader_parameter("align_y", true)
	process_material.set_shader_parameter("use_stone_ramp", false)
	emitter.process_material = process_material
	emitter.material = emitter.material.duplicate()
	(emitter.material as ShaderMaterial).set_shader_parameter("energy", 3.5 * effect_intensity)
	add_child(emitter)
	emitter.restart()
	return emitter


func _emit_stone_particles() -> void:
	var count := maxi(1, roundi(STONE_COUNT * 0.5 * effect_intensity))
	_spawn_stone_emitter("StoneSlamParticles", -1.0, count)
	_spawn_stone_emitter("StoneSlamParticlesRight", 1.0, count)


func _spawn_stone_emitter(node_name: String, side: float, count: int) -> GPUParticles2D:
	var emitter := GPUParticles2D.new()
	emitter.name = node_name
	emitter.local_coords = false
	emitter.lifetime = PARTICLE_LIFETIME
	emitter.amount = count
	emitter.one_shot = true
	emitter.explosiveness = 1.0
	emitter.randomness = 0.5
	emitter.position = Vector2(side * 6.0, 2.0)
	emitter.visibility_rect = Rect2(-240.0, -240.0, 480.0, 480.0)

	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	emitter.material = mat

	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 6
	texture.height = 6
	emitter.texture = texture

	var process_material := ShaderMaterial.new()
	process_material.shader = PARTICLE_PROCESS_SHADER
	process_material.set_shader_parameter("direction", Vector3(side * 0.65, -1.0, 0.0))
	process_material.set_shader_parameter("spread_deg", 30.0)
	process_material.set_shader_parameter("box_extents", Vector2(8.0, 1.0))
	process_material.set_shader_parameter("velocity_min", 150.0)
	process_material.set_shader_parameter("velocity_max", 320.0)
	process_material.set_shader_parameter("gravity_y", 620.0)
	process_material.set_shader_parameter("damping_min", 15.0)
	process_material.set_shader_parameter("damping_max", 40.0)
	process_material.set_shader_parameter("scale_min", 0.325)
	process_material.set_shader_parameter("scale_max", 0.675)
	process_material.set_shader_parameter("angular_velocity_min", -320.0)
	process_material.set_shader_parameter("angular_velocity_max", 320.0)
	process_material.set_shader_parameter("align_y", false)
	process_material.set_shader_parameter("use_stone_ramp", true)
	emitter.process_material = process_material
	add_child(emitter)
	emitter.restart()
	return emitter


func _process(delta: float) -> void:
	_age += delta
	if _light != null:
		var t := clampf(_age / LIGHT_DURATION, 0.0, 1.0)
		_light.energy = 2.2 * clampf(effect_intensity, 0.0, 2.0) * (1.0 - t) * (1.0 - t)
	if _age >= PARTICLE_LIFETIME + 0.15:
		queue_free()
