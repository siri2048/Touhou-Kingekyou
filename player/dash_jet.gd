class_name DashJet
extends Node2D

# The exhaust a dash leaves behind.
#
#   * three thin air-wave rings, fired for every dash - including a dash attack -
#     expanding from small to large and drifting BACKWARDS along the dash axis.
#     Each ring is born at the character's CURRENT position when its own delay
#     comes up (not at the dash origin), so a moving dash leaves a layered stack
#     of waves behind it. They travel on an ease-out curve (fast, then slow) so
#     they read as puffs of air being shoved out rather than sliding along evenly.
#   * a continuous jet of blue particles and short perpendicular streaks, for the
#     plain dash only. A dash attack already fills that space with its beam, so
#     the extras are skipped there and only the rings are kept.
#
# Everything is spawned into the world (not under the player) so the exhaust stays
# where it was made while the character shoots away.

const RING_SHADER := preload("res://assets/shaders/dash_ring.gdshader")
const BAR_SHADER := preload("res://assets/shaders/dash_bar.gdshader")
const PARTICLES := preload("res://common/sweep_particles.tscn")

const RING_COUNT := 3
## Local Y offset from the body origin to roughly the middle of the sprite.
const CENTER_OFFSET := Vector2(0, -28)

@export var enabled: bool = true

@export_group("Air Wave")
@export var ring_color: Color = Color(0.62, 0.85, 1.0, 1.0)
@export_range(0.05, 0.8, 0.01) var ring_duration: float = 0.3
@export_range(4.0, 60.0, 1.0) var ring_start_radius: float = 7.0
@export_range(10.0, 120.0, 1.0) var ring_end_radius: float = 30.0
## How far each ring drifts backwards over its life.
@export_range(0.0, 120.0, 1.0) var ring_drift: float = 24.0
## Stagger between the three rings, so they do not pulse as one.
@export_range(0.0, 0.12, 0.005) var ring_delay: float = 0.045
## How much faster each following ring drifts backwards. Ring i moves
## `ring_drift * (1 + i * ring_speed_spread)` in the same time, so 0 makes all
## three travel at the same speed and 0.7 spreads them into a clear fan.
@export_range(0.0, 1.5, 0.05) var ring_speed_spread: float = 0.35

@export_group("Dash Jet")
@export var bar_color: Color = Color(0.55, 0.8, 1.0, 1.0)
@export_range(0.01, 0.2, 0.005) var bar_interval: float = 0.022
@export_range(0.05, 0.6, 0.01) var bar_lifetime: float = 0.2
@export_range(4.0, 80.0, 1.0) var bar_length: float = 36.0
@export_range(0.0, 120.0, 1.0) var bar_drift: float = 30.0
@export_range(0.0, 800.0, 10.0) var particle_rate: float = 240.0

var _actor: CharacterBody2D
var _root: Node2D
var _rings: Array[MeshInstance2D] = []
var _ring_anchors: Array[Vector2] = []
var _ring_born: Array[bool] = []
var _bars: MeshInstance2D
var _particles: GPUParticles2D

var _direction := Vector2.RIGHT
var _time: float = 0.0
var _life: float = 0.0
var _active: bool = false
var _with_extras: bool = true
var _bar_timer: float = 0.0
var _bar_rows: Array = []
var _emission: float = 0.0


func _ready() -> void:
	set_process(false)


## Called the frame a dash starts. `with_extras` is false for a dash attack, where
## the beam already covers the space the jet would fill.
func fire(direction: Vector2, with_extras: bool = true) -> void:
	if not enabled:
		return
	_cleanup()
	_actor = get_parent() as CharacterBody2D
	if _actor == null:
		return
	_direction = direction.normalized()
	_with_extras = with_extras
	_time = 0.0
	_bar_timer = 0.0
	_bar_rows.clear()
	_emission = 0.0

	_root = Node2D.new()
	_root.z_as_relative = false
	_root.z_index = _actor.z_index - 1
	get_tree().current_scene.add_child(_root)
	_root.global_position = _actor.global_position + CENTER_OFFSET
	_root.rotation = _direction.angle()

	_build_rings()
	if _with_extras:
		_build_bars()
		_build_particles()

	_life = maxf(ring_duration + ring_delay * (RING_COUNT - 1), bar_lifetime) + 0.2
	_active = true
	set_process(true)


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	_animate_rings()
	if _with_extras:
		_emit_jet(delta)
		_age_bars(delta)
		_build_bars_mesh()
	if _time >= _life:
		_finish()


func _finish() -> void:
	_active = false
	set_process(false)
	_cleanup()


func _cleanup() -> void:
	if is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_rings.clear()
	_bars = null
	_particles = null


func _exit_tree() -> void:
	_cleanup()


# --- Air waves -----------------------------------------------------------------

func _build_rings() -> void:
	_ring_anchors.clear()
	_ring_born.clear()
	for i in range(RING_COUNT):
		var ring := MeshInstance2D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		ring.mesh = quad
		var material := ShaderMaterial.new()
		material.shader = RING_SHADER
		material.set_shader_parameter("tint", ring_color)
		ring.material = material
		ring.z_index = 0
		_root.add_child(ring)
		ring.position = Vector2.ZERO
		ring.scale = Vector2.ONE * ring_start_radius
		_rings.append(ring)
		_ring_anchors.append(Vector2.ZERO)
		_ring_born.append(false)


func _animate_rings() -> void:
	for i in range(_rings.size()):
		var ring := _rings[i]
		var start := i * ring_delay
		var t := clampf((_time - start) / ring_duration, 0.0, 1.0)
		if t <= 0.0:
			ring.visible = false
			continue
		# Each ring is born wherever the character is at that moment, so a moving
		# dash leaves a layered stack of waves instead of all three stacked on the
		# starting spot.
		if not _ring_born[i]:
			_ring_born[i] = true
			if is_instance_valid(_actor):
				_ring_anchors[i] = _root.to_local(_actor.global_position + CENTER_OFFSET)
		ring.visible = true
		# Ease-out: most of the travel happens immediately, then it coasts.
		var eased := 1.0 - pow(1.0 - t, 2.6)
		var radius := lerpf(ring_start_radius, ring_end_radius, eased) * (1.0 + i * 0.12)
		ring.scale = Vector2(radius, radius)
		# Backwards along the dash axis. The spread is what separates the three
		# rings into a fan instead of a stack: each one covers more ground in the
		# same time, so the later rings pull away.
		var drift := Vector2(-ring_drift * eased * (1.0 + i * ring_speed_spread), 0.0)
		ring.position = _ring_anchors[i] + drift
		var fade := (1.0 - t) * (1.0 - t)
		# Fade in almost instantly, then die away.
		fade *= clampf(t / 0.12, 0.0, 1.0)
		(ring.material as ShaderMaterial).set_shader_parameter("opacity", fade)


# --- Jet: particles + perpendicular streaks ------------------------------------

func _build_particles() -> void:
	_particles = PARTICLES.instantiate() as GPUParticles2D
	_particles.amount = 160
	_particles.z_index = 1
	_particles.z_as_relative = false
	_root.add_child(_particles)


func _emit_jet(delta: float) -> void:
	if is_instance_valid(_actor) and _actor.is_dashing:
		if _particles != null:
			_emission += delta * particle_rate
			var side := _direction.orthogonal()
			while _emission >= 1.0:
				_emission -= 1.0
				var origin := _actor.global_position + CENTER_OFFSET \
					+ side * randf_range(-7.0, 7.0) - _direction * randf_range(0.0, 6.0)
				var velocity := -_direction * randf_range(150.0, 320.0) \
					+ side * randf_range(-45.0, 45.0)
				_particles.emit_particle(Transform2D(0.0, origin), velocity, Color.WHITE,
					Color(), GPUParticles2D.EMIT_FLAG_POSITION
					| GPUParticles2D.EMIT_FLAG_VELOCITY | GPUParticles2D.EMIT_FLAG_COLOR)
		_bar_timer -= delta
		if _bar_timer <= 0.0:
			_bar_timer += bar_interval
			_bar_rows.append({
				"age": 0.0,
				"side": randf_range(-0.6, 0.6),
				"length": randf_range(0.6, 1.25),
			})
	# The bars belong to the character's frame, so they follow it and trail behind.
	if _bars != null and is_instance_valid(_actor):
		_bars.global_position = _actor.global_position + CENTER_OFFSET
		_bars.global_rotation = _direction.angle()


func _build_bars() -> void:
	_bars = MeshInstance2D.new()
	var material := ShaderMaterial.new()
	material.shader = BAR_SHADER
	material.set_shader_parameter("tint", bar_color)
	_bars.material = material
	_bars.z_index = 1
	_bars.z_as_relative = true
	_root.add_child(_bars)


func _age_bars(delta: float) -> void:
	var kept: Array = []
	for row in _bar_rows:
		row["age"] += delta
		if row["age"] < bar_lifetime:
			kept.append(row)
	_bar_rows = kept


func _build_bars_mesh() -> void:
	if _bars == null:
		return
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var thickness := 3.0
	for row in _bar_rows:
		var t := clampf(row["age"] / bar_lifetime, 0.0, 1.0)
		# Fast at first, then coasting: the same ease-out as the rings.
		var eased := 1.0 - pow(1.0 - t, 2.2)
		var x := -bar_drift * eased
		var length_scale: float = row["length"]
		var side: float = row["side"]
		var half := bar_length * length_scale * 0.5 * (1.0 - t * 0.5)
		var y := side * bar_length
		var alpha := (1.0 - t)
		var base := vertices.size()
		vertices.append(Vector2(x, y - half))
		vertices.append(Vector2(x, y + half))
		vertices.append(Vector2(x + thickness, y + half))
		vertices.append(Vector2(x + thickness, y - half))
		uvs.append(Vector2(0.0, 0.0))
		uvs.append(Vector2(0.0, 1.0))
		uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(1.0, 0.0))
		for i in range(4):
			colors.append(Color(1.0, 1.0, 1.0, alpha))
		indices.append_array(PackedInt32Array([
			base, base + 1, base + 2, base, base + 2, base + 3]))
	if vertices.is_empty():
		_bars.visible = false
		return
	_bars.visible = true
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_bars.mesh = mesh
