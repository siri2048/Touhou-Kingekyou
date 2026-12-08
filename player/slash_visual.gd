class_name SlashVisual
extends MeshInstance2D

const SLASH_SHADER := preload("res://assets/shaders/slash.gdshader")
const SHAPE := preload("res://assets/vfx/meac/knife1.png")
const PALETTE := preload("res://assets/vfx/combat_palette.tres")
const SWEEP_PARTICLES := preload("res://common/sweep_particles.tscn")
const PLAYBACK_TICKS := TerraBladeSwing.TICK_COUNT - TerraBladeSwing.FIRST_ACTIVE_TICK

@export_range(0.0, 1.0) var phase: float = 0.0:
	set(value):
		phase = value
		if is_node_ready() and not released:
			_apply_pose()

var distortion_strength: float = 7.0
var distortion: AttackDistortion
var _effect_time: float = 0.0
var hit_flash: float = 0.0
var swing: TerraBladeSwing
var direction: float = 1.0
var slash_scale: float = 1.2
var source_tick: int = TerraBladeSwing.FIRST_ACTIVE_TICK
var main_vector := Vector2.ZERO
var center_offset := Vector2.ZERO
var follow_actor: Node2D
var fade_duration: float = 0.2
var sweep_particle_count: int = 112
var released: bool = false
var trail_opacity: float = 1.0
var emitted_particle_count: int = 0
var _fade_elapsed: float = 0.0
var _history_elapsed: float = 0.0
var _last_emitted_tick: int = TerraBladeSwing.FIRST_ACTIVE_TICK - 1
var _tail_history := PackedVector2Array()
var _particles: GPUParticles2D

@onready var animation_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	add_to_group("slash_effects")
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = SLASH_SHADER
	(material as ShaderMaterial).set_shader_parameter("blade_shape", SHAPE)
	(material as ShaderMaterial).set_shader_parameter("color_palette", PALETTE)
	distortion = AttackDistortion.new()
	distortion.z_index = -1
	add_child(distortion)
	_particles = SWEEP_PARTICLES.instantiate() as GPUParticles2D
	_particles.amount = maxi(1, sweep_particle_count)
	add_child(_particles)
	swing = TerraBladeSwing.new()
	_follow_owner()
	_apply_pose()


func start(duration: float, glow_energy: float) -> void:
	(material as ShaderMaterial).set_shader_parameter("energy", glow_energy)
	animation_player.speed_scale = 0.25 / duration
	animation_player.play("slash")
	animation_player.advance(0.0)


func _physics_process(delta: float) -> void:
	if not released:
		if not is_instance_valid(follow_actor):
			release()
		else:
			_follow_owner()
	if released:
		advance_tail(delta)


func _follow_owner() -> void:
	if is_instance_valid(follow_actor):
		global_position = follow_actor.global_position + Vector2(0.0, -28.0)


func advance_active(delta: float) -> void:
	if released:
		return
	_follow_owner()
	_effect_time += delta
	advance_feedback(delta)
	animation_player.advance(delta)


func release() -> void:
	if released:
		return
	_follow_owner()
	released = true
	follow_actor = null
	animation_player.pause()
	_tail_history = swing.histories[source_tick].duplicate()


func advance_tail(delta: float) -> void:
	_effect_time += delta
	_fade_elapsed += delta
	advance_feedback(delta)
	_history_elapsed += delta
	while _history_elapsed >= 1.0 / TerraBladeSwing.AI_RATE:
		_history_elapsed -= 1.0 / TerraBladeSwing.AI_RATE
		# Retire the oldest moving samples; this also shortens the tail naturally.
		if not _tail_history.is_empty():
			_tail_history.insert(0, swing.vectors[source_tick])
			_tail_history.resize(swing.histories[source_tick].size())
	trail_opacity = pow(1.0 - clampf(_fade_elapsed / fade_duration, 0.0, 1.0), 1.6)
	(material as ShaderMaterial).set_shader_parameter("trail_opacity", trail_opacity)
	_build_history_mesh(_tail_history)
	# Leave the node alive long enough for its world-space sweep particles.
	if _fade_elapsed >= maxf(fade_duration, 0.45):
		queue_free()


func flash_hit() -> void:
	hit_flash = 1.0
	(material as ShaderMaterial).set_shader_parameter("hit_flash", hit_flash)


func advance_feedback(delta: float) -> void:
	hit_flash = maxf(0.0, hit_flash - delta / 0.085)
	(material as ShaderMaterial).set_shader_parameter("hit_flash", hit_flash)


func is_active_pose() -> bool:
	return not released and source_tick <= TerraBladeSwing.LAST_ACTIVE_TICK


func _apply_pose() -> void:
	# Skip preparation: the first rendered pose is the first active source cut.
	source_tick = mini(TerraBladeSwing.TICK_COUNT - 1, TerraBladeSwing.FIRST_ACTIVE_TICK
		+ floori(phase * PLAYBACK_TICKS + 0.00001))
	main_vector = swing.vectors[source_tick] * Vector2(1.0, direction)
	center_offset = swing.centers[source_tick] * Vector2(1.0, direction)
	_build_history_mesh(swing.histories[source_tick])
	_emit_sweep_particles()


func _emit_sweep_particles() -> void:
	var last_active := mini(source_tick, TerraBladeSwing.LAST_ACTIVE_TICK)
	var active_ticks := TerraBladeSwing.LAST_ACTIVE_TICK - TerraBladeSwing.FIRST_ACTIVE_TICK + 1
	for tick in range(_last_emitted_tick + 1, last_active + 1):
		var budget := roundi(float(tick - TerraBladeSwing.FIRST_ACTIVE_TICK + 1)
			/ active_ticks * sweep_particle_count)
		var current := swing.vectors[tick] * Vector2(1.0, direction)
		var previous := swing.vectors[tick - 1] * Vector2(1.0, direction)
		var center := swing.centers[tick] * Vector2(1.0, direction)
		while emitted_particle_count < budget:
			var path := previous.lerp(current, randf()) * randf_range(0.25, 0.98) * slash_scale
			var world_point := to_global(center + path)
			var tangent := global_transform.basis_xform((current - previous).normalized())
			var velocity := tangent * randf_range(20.0, 65.0) + Vector2(randf_range(-8.0, 8.0), -8.0)
			var color := Color.WHITE
			_particles.emit_particle(Transform2D(0.0, world_point), velocity, color, Color(),
				GPUParticles2D.EMIT_FLAG_POSITION | GPUParticles2D.EMIT_FLAG_VELOCITY | GPUParticles2D.EMIT_FLAG_COLOR)
			emitted_particle_count += 1
	_last_emitted_tick = last_active


func _build_history_mesh(history: PackedVector2Array) -> void:
	if history.size() < 2:
		mesh = null
		distortion.mesh = null
		return
	var vertices := PackedVector2Array()
	var warp_vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in range(history.size()):
		var vector := history[j] * Vector2(1.0, direction)
		var factor := 1.0 - float(j) / history.size()
		vertices.append(center_offset + vector * 0.15 * slash_scale)
		vertices.append(center_offset + vector * slash_scale)
		warp_vertices.append(center_offset)
		warp_vertices.append(center_offset + vector * slash_scale * 1.12)
		uvs.append(Vector2(factor, 1.0))
		uvs.append(Vector2(factor, 0.0))
		if j > 0:
			var a := (j - 1) * 2
			indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var ribbon := ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = ribbon
	arrays[Mesh.ARRAY_VERTEX] = warp_vertices
	var warp_ribbon := ArrayMesh.new()
	warp_ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	distortion.mesh = warp_ribbon
	distortion.configure(distortion_strength, center_offset, trail_opacity, _effect_time)

