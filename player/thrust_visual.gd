class_name ThrustVisual
extends Node2D

# Dash streak modelled on MEAC's DashingLightEff. The band is anchored to the
# dash path: it starts where the dash started and ends at the actor, so it covers
# exactly the ground the dash really travelled. Three layers share the band: the
# screen refraction, racing speed lines, and the beam. Both ends dissolve, so
# nothing ends on a hard cut that reads as a pasted-on white block.

const THRUST_SHADER := preload("res://assets/shaders/thrust.gdshader")
const SPEEDLINE_SHADER := preload("res://assets/shaders/thrust_speedline.gdshader")
const SHAPE := preload("res://assets/vfx/meac/thrust_shape.png")
const PALETTE := preload("res://assets/vfx/combat_palette.tres")
const PARTICLES := preload("res://common/sweep_particles.tscn")

const SEGMENTS := 32
const ROWS := 8

var follow_actor: Node2D
var travel_direction := Vector2.RIGHT
## World position where the dash started; the band's tail is pinned here.
var origin := Vector2.ZERO
## Nominal dash travel, used as the ceiling for how far the band may grow.
var travel: float = 140.0
## Multiplier applied to the ground actually covered. 1.0 keeps the band exactly
## on the dash path; above 1.0 the extra length is split evenly between the two
## ends, so the point reaches past the actor and the tail reaches back behind the
## dash origin. Because it scales with *real* travel, a dash pinned against a
## wall (zero travel) draws nothing at all, whatever this is set to.
var stretch: float = 1.0
var width: float = 30.0
var glow_energy: float = 3.0
var distortion_strength: float = 8.0
## Single master dial for how loud the streak looks. It scales beam width,
## brightness, refraction, speed-line opacity and particle density together, so
## the whole effect can be tuned with one number instead of five.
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


## Current band extent: distance behind the actor plus the reach ahead of it.
func band_span() -> float:
	return _span_back + _span_front


## How far the band reaches ahead of the actor. 0 at stretch = 1.0.
func front_reach() -> float:
	return _span_front


## How far the band reaches behind the actor, i.e. past the dash origin.
func back_reach() -> float:
	return _span_back


## Whether the streak draws anything at all. A dash pinned against geometry
## travels no ground, so the band collapses and every layer hides.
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
	# No travel means no trail: a dash pinned against a wall must stay silent.
	if _span_back <= 1.0:
		return
	# Sparse on purpose: dense emission turned the band into a cloud of dots that
	# hid the beam itself.
	_emission_budget += delta * 260.0 * intensity
	var side := travel_direction.orthogonal()
	while _emission_budget >= 1.0:
		_emission_budget -= 1.0
		var center := _previous_center.lerp(global_position, randf())
		# Keep the spray on the band: it is the trail, not a cloud around it.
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
	# The band is the ground the dash actually covered, never the ground it was
	# supposed to cover: that is what keeps a dash that is pinned against a wall
	# from drawing a streak where nothing moved.
	var travelled := clampf((global_position - origin).dot(travel_direction), 0.0, travel)
	# Stretch adds the same amount to both ends, so the total becomes
	# travelled x stretch while the point and the tail grow together.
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
	# A collapsed band has nothing to draw. Hiding the layers instead of building
	# a degenerate mesh also keeps the speed-line quad from showing up as a sliver
	# when the dash never moved.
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
	# A band only a few pixels long would otherwise read as a fat blob: thin it out
	# while it is still short, so a dash that barely moved barely shows. Anything
	# past 40 px is left exactly as tuned.
	var width_scale := clampf(band_span() / 40.0, 0.15, 1.0)
	for x in range(SEGMENTS + 1):
		var u := float(x) / SEGMENTS
		# Swells just behind the tail, holds a broad body, then narrows into the
		# leading point. The shader fades both ends, so nothing ends on a cut.
		var swell := smoothstep(0.0, 0.12, u)
		var point := 1.0 - smoothstep(0.55, 1.0, u)
		var ripple := 1.0 + sin(_time * 22.0 - u * 8.0) * 0.05
		var half_width := width * intensity * swell * point * ripple * _opening * width_scale
		var along := lerpf(-_span_back, _span_front, u)
		for y in range(ROWS + 1):
			var v := float(y) / ROWS
			var offset := (v * 2.0 - 1.0) * half_width
			vertices.append(Vector2(along, offset))
			# The refraction mask is a little taller so the warp bleeds past the
			# visible edge of the beam.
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

	# Speed lines track the same band.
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
