class_name MuramasaDashTrail
extends MeshInstance2D

const TRAIL_SHADER := preload("res://assets/shaders/muramasa_trail.gdshader")
const TRAIL_SHAPE := preload("res://assets/vfx/meac/thrust_shape.png")
const PALETTE := preload("res://assets/vfx/combat_palette.tres")

var follow_node: Node2D
var follow_offset := Vector2.ZERO
var half_width: float = 16.0
var fade_duration: float = 0.16
var max_points: int = 16
var released: bool = false
var trail_opacity: float = 1.0

var _points := PackedVector2Array()
var _sample_accum: float = 0.0
var _effect_time: float = 0.0
var _fade_elapsed: float = 0.0


func _ready() -> void:
	add_to_group(&"muramasa_dash_trails")
	z_as_relative = false
	z_index = 1
	var mat := ShaderMaterial.new()
	mat.shader = TRAIL_SHADER
	mat.set_shader_parameter(&"trail_shape", TRAIL_SHAPE)
	mat.set_shader_parameter(&"color_palette", PALETTE)
	mat.set_shader_parameter(&"trail_opacity", 1.0)
	mat.set_shader_parameter(&"energy", 2.8)
	material = mat
	if is_instance_valid(follow_node):
		var start_pos := follow_node.global_position + follow_offset
		_points.append(start_pos)
		_points.append(start_pos)


func _physics_process(delta: float) -> void:
	_effect_time += delta
	var mat := material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter(&"effect_time", _effect_time)
	if not released:
		if not is_instance_valid(follow_node):
			release()
		else:
			_sample_accum += delta
			var step := 1.0 / 120.0
			while _sample_accum >= step:
				_sample_accum -= step
				_push_point(follow_node.global_position + follow_offset)
			if _points.is_empty():
				_push_point(follow_node.global_position + follow_offset)
			else:
				_points[0] = follow_node.global_position + follow_offset
			_rebuild_mesh()
			return
	_fade_elapsed += delta
	trail_opacity = pow(1.0 - clampf(_fade_elapsed / maxf(fade_duration, 0.001), 0.0, 1.0), 1.6)
	if mat != null:
		mat.set_shader_parameter(&"trail_opacity", trail_opacity)
	_rebuild_mesh()
	if _fade_elapsed >= fade_duration:
		queue_free()


func release() -> void:
	if released:
		return
	if is_instance_valid(follow_node):
		_push_point(follow_node.global_position + follow_offset)
	follow_node = null
	released = true


func _push_point(pos: Vector2) -> void:
	_points.insert(0, pos)
	if _points.size() > max_points:
		_points.resize(max_points)


func _rebuild_mesh() -> void:
	var count := _points.size()
	if count < 2:
		mesh = null
		return
	var total_len := 0.0
	for i in range(count - 1):
		total_len += _points[i].distance_to(_points[i + 1])
	if total_len <= 0.5:
		mesh = null
		return

	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var denom := float(count - 1)
	for i in range(count):
		var u := 1.0 - float(i) / denom
		var tangent := Vector2.ZERO
		if i == 0:
			tangent = _points[0] - _points[1]
		elif i == count - 1:
			tangent = _points[count - 2] - _points[count - 1]
		else:
			tangent = _points[i - 1] - _points[i + 1]
		var normal := tangent.normalized().orthogonal() if tangent.length_squared() > 0.0001 else Vector2.UP
		var taper := u
		var width := half_width * taper
		var p := _points[i] - global_position
		vertices.append(p - normal * width)
		vertices.append(p + normal * width)
		uvs.append(Vector2(u, 0.0))
		uvs.append(Vector2(u, 1.0))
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
