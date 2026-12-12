class_name MuramasaDashTrail
extends MeshInstance2D

const TRAIL_SHADER := preload("res://assets/shaders/muramasa_trail.gdshader")
const TRAIL_SHAPE := preload("res://assets/vfx/meac/thrust_shape.png")
const PALETTE := preload("res://assets/vfx/combat_palette.tres")

## 复刻 MEAC DashingLightEff1 的长拖尾与尖端几何，前沿对齐到古剑剑尖。
var follow_node: Node2D
var follow_offset := Vector2.ZERO
var initial_direction := Vector2.RIGHT
var half_width: float = 20.0
var fade_duration: float = 0.22
var max_points: int = 36
var released: bool = false
var trail_opacity: float = 1.0
var color_palette: Texture2D
var energy: float = 2.8
var start_collapsed: bool = false

var _points := PackedVector2Array()
var _prev_head := Vector2.ZERO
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
	mat.set_shader_parameter(&"color_palette", color_palette if color_palette != null else PALETTE)
	mat.set_shader_parameter(&"trail_opacity", 1.0)
	mat.set_shader_parameter(&"energy", energy)
	material = mat
	if is_instance_valid(follow_node):
		var head := _target_point()
		if start_collapsed:
			_points.append(head)
			_points.append(head)
		else:
			var back_dir := initial_direction.normalized() if initial_direction.length_squared() > 0.001 else Vector2.RIGHT
			_points.append(head)
			_points.append(head - back_dir * 12.0)
			_points.append(head - back_dir * 28.0)
		_prev_head = head
		_rebuild_mesh()


func _target_point() -> Vector2:
	if not is_instance_valid(follow_node):
		return global_position
	if follow_node.has_method(&"_blade_tip_position"):
		return follow_node.call(&"_blade_tip_position")
	return follow_node.global_position + follow_offset


func _physics_process(delta: float) -> void:
	_effect_time += delta
	var mat := material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter(&"effect_time", _effect_time)
	if not released:
		if not is_instance_valid(follow_node):
			release()
		else:
			var curr_head := _target_point()
			_sample_accum += delta
			var step := 1.0 / 120.0
			var substeps := floori(_sample_accum / step)
			if substeps > 0:
				for s in range(1, substeps + 1):
					var weight := float(s) / float(substeps)
					_push_point(_prev_head.lerp(curr_head, weight))
				_sample_accum -= float(substeps) * step
			elif _points.is_empty():
				_push_point(curr_head)
			_points[0] = curr_head
			_prev_head = curr_head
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
		_push_point(_target_point())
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
		var factor := float(i) / denom
		var u := 1.0 - factor
		var tangent := Vector2.ZERO
		if i == 0:
			tangent = _points[0] - _points[1]
		elif i == count - 1:
			tangent = _points[count - 2] - _points[count - 1]
		else:
			tangent = _points[i - 1] - _points[i + 1]
		var normal := tangent.normalized().orthogonal() if tangent.length_squared() > 0.0001 else Vector2.UP
		# 前沿在剑尖收成锐利尖端，随后迅速展开再向尾部渐细。
		var front_point := smoothstep(0.0, 1.0, minf(1.0, factor * 5.0))
		var tail_taper := pow(1.0 - factor, 1.1)
		var width := half_width * front_point * tail_taper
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
