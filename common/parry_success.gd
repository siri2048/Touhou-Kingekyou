extends Node2D

const LIFETIME := 0.46
const AttackLightHelper := preload("res://common/attack_light.gd")
const SPARK_SHADER := preload("res://assets/shaders/impact_spark.gdshader")
var _age := 0.0
var _light: PointLight2D


func _ready() -> void:
	add_to_group(&"parry_effects")
	z_index = 12
	_light = AttackLightHelper.create(self, Color(1.0, 0.76, 0.26, 1.0), 4.2, 1.9, 36.0)
	_create_golden_particles()


func _create_golden_particles() -> void:
	var color_grad := Gradient.new()
	color_grad.offsets = PackedFloat32Array([0.0, 0.2, 0.7, 1.0])
	color_grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.82, 1.0),
		Color(1.0, 0.78, 0.22, 1.0),
		Color(0.95, 0.42, 0.04, 0.7),
		Color(0.55, 0.16, 0.02, 0.0),
	])
	var color_ramp := GradientTexture1D.new()
	color_ramp.gradient = color_grad

	var shrink_curve := Curve.new()
	shrink_curve.add_point(Vector2(0.0, 1.0))
	shrink_curve.add_point(Vector2(1.0, 0.0))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink_curve

	var streaks := _make_emitter("ParryParticles", 112, 0.40, 4, 24, 5.0)
	var streak_proc := ParticleProcessMaterial.new()
	streak_proc.particle_flag_disable_z = true
	streak_proc.particle_flag_align_y = true
	streak_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	streak_proc.emission_sphere_radius = 8.0
	streak_proc.direction = Vector3(1.0, 0.0, 0.0)
	streak_proc.spread = 180.0
	streak_proc.gravity = Vector3.ZERO
	streak_proc.initial_velocity_min = 420.0
	streak_proc.initial_velocity_max = 540.0
	streak_proc.damping_min = 820.0
	streak_proc.damping_max = 950.0
	streak_proc.lifetime_randomness = 0.15
	streak_proc.scale_min = 0.45
	streak_proc.scale_max = 1.05
	streak_proc.scale_curve = shrink_tex
	streak_proc.color_ramp = color_ramp
	streaks.process_material = streak_proc
	add_child(streaks)
	streaks.restart()

	var motes := _make_emitter("ParryMotes", 40, 0.42, 10, 10, 4.5)
	var mote_proc := ParticleProcessMaterial.new()
	mote_proc.particle_flag_disable_z = true
	mote_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mote_proc.emission_sphere_radius = 8.0
	mote_proc.direction = Vector3(1.0, 0.0, 0.0)
	mote_proc.spread = 180.0
	mote_proc.gravity = Vector3.ZERO
	mote_proc.initial_velocity_min = 320.0
	mote_proc.initial_velocity_max = 460.0
	mote_proc.damping_min = 600.0
	mote_proc.damping_max = 780.0
	mote_proc.lifetime_randomness = 0.15
	mote_proc.scale_min = 0.25
	mote_proc.scale_max = 0.75
	mote_proc.scale_curve = shrink_tex
	mote_proc.color_ramp = color_ramp
	motes.process_material = mote_proc
	add_child(motes)
	motes.restart()


func _make_emitter(node_name: String, count: int, life: float, tex_w: int, tex_h: int, energy: float) -> GPUParticles2D:
	var particles := GPUParticles2D.new()
	particles.name = node_name
	particles.z_index = 1
	particles.emitting = false
	particles.amount = count
	particles.lifetime = life
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.randomness = 0.5
	particles.local_coords = false
	particles.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	particles.visibility_rect = Rect2(-260, -260, 520, 520)

	var white_grad := Gradient.new()
	white_grad.colors = PackedColorArray([Color.WHITE, Color.WHITE])
	var tex := GradientTexture2D.new()
	tex.gradient = white_grad
	tex.width = tex_w
	tex.height = tex_h
	particles.texture = tex

	var shader_mat := ShaderMaterial.new()
	shader_mat.shader = SPARK_SHADER
	shader_mat.set_shader_parameter("energy", energy)
	particles.material = shader_mat
	return particles


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	if _light != null:
		_light.energy = 4.2 * pow(1.0 - clampf(_age / LIFETIME, 0.0, 1.0), 2.0)
	queue_redraw()


func _draw() -> void:
	var progress := clampf(_age / LIFETIME, 0.0, 1.0)
	var fade := pow(1.0 - progress, 2.0)
	var radius := lerpf(10.0, 85.0, 1.0 - pow(1.0 - progress, 3.0))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 80,
		Color(2.5, 1.65, 0.5, fade), 3.0 * (1.0 - progress) + 0.5, true)
	draw_arc(Vector2.ZERO, radius * 0.75, 0.0, TAU, 64,
		Color(1.4, 0.85, 0.25, fade * 0.6), 1.0, true)
	var hand_color := Color(2.4, 1.75, 0.65, fade)
	draw_line(Vector2.ZERO, Vector2.UP.rotated(progress * TAU) * radius * 0.65, hand_color, 2.0, true)
	draw_line(Vector2.ZERO, Vector2.UP.rotated(1.8) * radius * 0.42, hand_color, 2.0, true)
