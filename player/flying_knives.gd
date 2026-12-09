class_name FlyingKnives
extends CharacterBody2D

signal returned

enum State { OUTBOUND, HOLD, RETURN, CAUGHT }
const RATE := 120.0
const SPIN_STEP := 0.41
const TRAIL_LENGTH := 20
const PALETTE := preload("res://assets/vfx/combat_palette.tres")
const SHAPE := preload("res://assets/vfx/meac/knife1.png")
const TRAIL_SHADER := preload("res://assets/shaders/slash.gdshader")

var actor: CharacterBody2D
var combat: Node
var travel_direction := Vector2.RIGHT
var travel_distance: float = 320.0
var outbound_duration: float = 0.32
var hold_duration: float = 0.1
var return_speed: float = 1600.0
var knife_scale: float = 0.35
var attack_data: AttackData
var state: State = State.OUTBOUND
var state_time: float = 0.0
var spin_angle: float = 0.0
var _origin := Vector2.ZERO
var _target := Vector2.ZERO
var _history: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var _trails: Array[MeshInstance2D] = []
var _distortions: Array[AttackDistortion] = []
var _blades: Array[Polygon2D] = []
var _ticks: int = 0
var _spin_remainder: float = 0.0
var _caught_time: float = 0.0
var hitbox: Hitbox
var hitboxes: Array[Hitbox] = []
var _shared_hit_targets: Array[Node] = []


func terrain_radius() -> float:
	return 6.0 * knife_scale / 0.35


func spawn_forward_offset() -> float:
	# 即使调大飞刀尺寸，也确保生成位置避开角色身后的墙。
	return maxf(12.0, terrain_radius() + 2.0)


func _ready() -> void:
	add_to_group("flying_knife_attacks")
	collision_layer = 0
	collision_mask = 1
	z_index = 3
	var body_shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = terrain_radius()
	body_shape.shape = circle
	add_child(body_shape)
	for i in range(2):
		var blade_hitbox := Hitbox.new()
		blade_hitbox.name = "Hitbox" if i == 0 else "SecondHitbox"
		blade_hitbox.owner_actor = actor
		blade_hitbox.collision_layer = 8
		blade_hitbox.collision_mask = 80
		var shape_node := CollisionShape2D.new()
		shape_node.name = "CollisionShape2D"
		var capsule := CapsuleShape2D.new()
		capsule.radius = 22.5 * knife_scale
		capsule.height = 130.0 * knife_scale
		shape_node.shape = capsule
		blade_hitbox.add_child(shape_node)
		add_child(blade_hitbox)
		blade_hitbox.set_physics_process(false)
		blade_hitbox.hit_confirmed.connect(_on_hit)
		blade_hitbox.activate(attack_data)
		blade_hitbox._hit_targets = _shared_hit_targets
		hitboxes.append(blade_hitbox)
	hitbox = hitboxes[0]
	for i in range(2):
		var trail := MeshInstance2D.new()
		var shader_material := ShaderMaterial.new()
		shader_material.shader = TRAIL_SHADER
		shader_material.set_shader_parameter("blade_shape", SHAPE)
		shader_material.set_shader_parameter("color_palette", PALETTE)
		shader_material.set_shader_parameter("trail_weight_scale", 1.1)
		shader_material.set_shader_parameter("energy", combat.slash_glow_energy * combat.effect_intensity)
		trail.material = shader_material
		add_child(trail)
		_trails.append(trail)
		var warp := AttackDistortion.new()
		warp.z_index = -1
		add_child(warp)
		_distortions.append(warp)
		var blade := Polygon2D.new()
		blade.polygon = PackedVector2Array([Vector2(9,-3),Vector2(33,-3),Vector2(49,0),Vector2(33,3),Vector2(9,3),Vector2(5,0)])
		blade.color = Color(0.65, 0.9, 1.0)
		add_child(blade)
		_blades.append(blade)
	_origin = global_position
	_target = _origin + travel_direction * travel_distance
	# 复现原版 attackType=100 准备阶段最终得到的旋转角度，但不额外添加投掷前摇。
	var facing := 1.0 if travel_direction.x >= 0.0 else -1.0
	var target_vector := project_vector(-PI / 2.0 - facing * 0.8, 120.0)
	var prepared := Vector2.ZERO
	for i in range(80):
		var outward := Vector2(0,1) if prepared == Vector2.ZERO else prepared.normalized()
		prepared = prepared.lerp(target_vector, 0.08) + outward * 5.0
	spin_angle = prepared.angle()
	_record_spin()
	_update_hitbox(false)


static func project_vector(angle: float, radius: float = 140.0) -> Vector2:
	# 参考叶绿镗的旋转攻击：attackType=100，投影参数为 Vector2Elipse2(140, rotation, -1.2, 0, 1000)。
	var y := radius * sin(angle)
	var z := -y * sin(-1.2)
	return Vector2(radius * cos(angle), y * cos(-1.2)) * (1000.0 / (1000.0 - z))


func _physics_process(delta: float) -> void:
	advance_attack(delta)


func advance_attack(delta: float) -> void:
	if not is_instance_valid(actor):
		queue_free()
		return
	var remaining := delta
	while remaining > 0.000001:
		var step := minf(remaining, 1.0 / RATE)
		remaining -= step
		if state == State.CAUGHT:
			_caught_time += step + remaining
			for trail in _trails:
				(trail.material as ShaderMaterial).set_shader_parameter("trail_opacity", maxf(0.0, 1.0 - _caught_time / 0.12))
			for warp in _distortions:
				_update_distortion(warp, maxf(0.0, 1.0 - _caught_time / 0.12))
			if _caught_time >= 0.12:
				queue_free()
			return
		_move(step)
		if state == State.CAUGHT:
			return
		_spin_remainder += step
		while _spin_remainder + 0.000001 >= 1.0 / RATE:
			_spin_remainder -= 1.0 / RATE
			spin_angle += SPIN_STEP * (1.0 if travel_direction.x >= 0.0 else -1.0)
			_ticks += 1
			_record_spin()
			# 参考 MeleeProj：同一目标的命中间隔为 15 次人工智能更新，两把刀共用此间隔。
			if _ticks % 15 == 0:
				_shared_hit_targets.clear()
			_update_hitbox()
			if get_tree().paused:
				return


func _move(delta: float) -> void:
	state_time += delta
	if state == State.OUTBOUND:
		var t := clampf(state_time / outbound_duration, 0.0, 1.0)
		var destination := _origin.lerp(_target, 1.0 - pow(1.0 - t, 3.0))
		var collision := move_and_collide(destination - global_position)
		if collision != null:
			begin_return()
		elif t >= 1.0 - 0.000001:
			global_position = _target
			state = State.HOLD
			state_time = 0.0
	elif state == State.HOLD:
		if state_time + 0.000001 >= hold_duration:
			begin_return()
	elif state == State.RETURN:
		var destination := actor.global_position + Vector2(0, -28)
		var offset := destination - global_position
		if offset.length() <= maxf(12.0, return_speed * delta):
			global_position = destination
			state = State.CAUGHT
			for blade_hitbox in hitboxes:
				blade_hitbox.deactivate()
			for blade in _blades:
				blade.hide()
			returned.emit()
		else:
			global_position += offset.normalized() * return_speed * delta


func begin_return() -> void:
	state = State.RETURN
	state_time = 0.0
	# 回程自动追踪角色并穿过地形，避免武器被墙卡住而永久锁攻；出程仍进行物理扫掠碰撞检测。
	collision_mask = 0


func _record_spin() -> void:
	for i in range(2):
		var vector := project_vector(spin_angle + i * PI)
		_history[i].insert(0, vector)
		if _history[i].size() > TRAIL_LENGTH:
			_history[i].resize(TRAIL_LENGTH)
		_blades[i].rotation = vector.angle()
		_blades[i].scale = Vector2(vector.length() * knife_scale / 49.0, knife_scale * 1.8)
		var vertices := PackedVector2Array()
		var warp_vertices := PackedVector2Array()
		var uvs := PackedVector2Array()
		var indices := PackedInt32Array()
		for j in range(_history[i].size()):
			var point := _history[i][j] * knife_scale
			var factor := 1.0 - float(j) / _history[i].size()
			vertices.append(point * 0.3) # 长柄模式对应 longHandle=true，沿用 MeleeProj.DrawTrail 的内沿比例。
			vertices.append(point)
			# 折射网格覆盖旋转刀刃扫过的扇面，并略微越过亮拖尾边缘，让背景扰动保持可见。
			warp_vertices.append(Vector2.ZERO)
			warp_vertices.append(point * 1.15)
			uvs.append(Vector2(factor,1))
			uvs.append(Vector2(factor,0))
			if j > 0:
				var a := (j - 1) * 2
				indices.append_array(PackedInt32Array([a,a+1,a+2,a+1,a+3,a+2]))
		if indices.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var ribbon := ArrayMesh.new()
		ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		_trails[i].mesh = ribbon
		arrays[Mesh.ARRAY_VERTEX] = warp_vertices
		var warp_ribbon := ArrayMesh.new()
		warp_ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_distortions[i].mesh = warp_ribbon
		_update_distortion(_distortions[i], 1.0)


func _update_distortion(warp: AttackDistortion, opacity: float) -> void:
	var strength: float = combat.distortion_strength * combat.effect_intensity if is_instance_valid(combat) else 0.0
	warp.configure(strength, Vector2.ZERO, opacity, float(_ticks) / RATE)


func _update_hitbox(query_damage: bool = true) -> void:
	# 先增加半周相位，再进行透视投影，与第二把可见刀刃的计算一致。
	for i in range(hitboxes.size()):
		var blade_hitbox := hitboxes[i]
		var vector := project_vector(spin_angle + i * PI) * knife_scale
		blade_hitbox.position = vector * 0.6
		blade_hitbox.rotation = vector.angle() - PI / 2.0
		var capsule := blade_hitbox.get_node("CollisionShape2D").shape as CapsuleShape2D
		capsule.height = maxf(capsule.radius * 2.0, vector.length() * 0.8 + capsule.radius * 2.0)
	if query_damage:
		for blade_hitbox in hitboxes:
			blade_hitbox._physics_process(0.0)
			if get_tree().paused:
				break


func _on_hit(data: AttackData, target: Node2D, hit_pos: Vector2) -> void:
	# 沿用原版旋转接触攻击；命中敌人不改变飞行状态。
	if is_instance_valid(combat):
		combat.play_hit_feedback(data, target, hit_pos, travel_direction, -1.0, false)
