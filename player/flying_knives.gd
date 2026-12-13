class_name FlyingKnives
extends CharacterBody2D

signal returned

enum State { OUTBOUND, HOLD, RETURN, CAUGHT }
const RATE := 120.0
const MAX_HITS_PER_TARGET := 3
const SPIN_STEP := 0.41
const TRAIL_LENGTH := 20
const PALETTE := preload("res://assets/vfx/riposte_palette.tres")
const SHAPE := preload("res://assets/vfx/meac/knife1.png")
const TRAIL_SHADER := preload("res://assets/shaders/slash.gdshader")
const SWEEP_PARTICLES := preload("res://common/sweep_particles.tscn")
const TIP_SHADER := preload("res://assets/shaders/knife_tip_glow.gdshader")
const TIP_POINT := preload("res://assets/vfx/meac/light_point.png")
const TIP_HALO := preload("res://assets/vfx/meac/light_point_soft.png")
const KNIFE_TEXTURE := preload("res://assets/vfx/aqua_knife.png")
const KNIFE_TIP_OFFSET := Vector2(22.0, 0.0)
const AttackLightHelper := preload("res://common/attack_light.gd")

var actor: CharacterBody2D
var combat: Node
var travel_direction := Vector2.RIGHT
var travel_distance: float = 320.0
var outbound_duration: float = 0.32
var hold_duration: float = 0.1
var return_speed: float = 1600.0
var knife_scale: float = 0.35
var sweep_particle_rate: float = 480.0
var tip_glow_energy: float = 2.2
var attack_data: AttackData
var state: State = State.OUTBOUND
var state_time: float = 0.0
var spin_angle: float = 0.0
var _origin := Vector2.ZERO
var _target := Vector2.ZERO
var _history: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var _trails: Array[MeshInstance2D] = []
var _distortions: Array[AttackDistortion] = []
var _blades: Array[Sprite2D] = []
var _tip_glows: Array[Node2D] = []
var _blade_lights: Array[PointLight2D] = []
var _particles: GPUParticles2D
var _particle_budget: float = 0.0
var _previous_particle_origin := Vector2.ZERO
var emitted_particle_count: int = 0
var _ticks: int = 0
var _spin_remainder: float = 0.0
var _caught_time: float = 0.0
var hitbox: Hitbox
var hitboxes: Array[Hitbox] = []
var _shared_hit_targets: Array[Node] = []
# Lifetime successful hit counts shared by both blades, never cleared by cooldown.
var _target_hit_counts: Dictionary = {}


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
		blade_hitbox.attack_direction = travel_direction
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
		blade_hitbox.attack_blocked.connect(_on_blade_blocked)
		blade_hitbox.activate(attack_data)
		blade_hitbox._hit_targets = _shared_hit_targets
		blade_hitbox.target_filter = _can_hit_target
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
		var blade := Sprite2D.new()
		blade.name = "Sword%d" % i
		blade.texture = KNIFE_TEXTURE
		blade.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		blade.offset = KNIFE_TIP_OFFSET
		blade.z_index = 1
		add_child(blade)
		_blades.append(blade)
		_tip_glows.append(_create_tip_glow())
		var light_energy: float = 2.8 * (float(combat.effect_intensity) if is_instance_valid(combat) else 1.0)
		_blade_lights.append(AttackLightHelper.create(
			self, Color(1.0, 0.78, 0.28, 1.0), light_energy, 0.95 * (knife_scale / 0.35), 32.0
		))
	_create_sweep_particles()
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
	if not is_instance_valid(actor) or actor.is_dead:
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
			_emit_sweep_particles()
			# 参考 MeleeProj：同一目标的命中间隔为 15 次人工智能更新，两把刀共用此间隔。
			if _ticks % 15 == 0:
				_shared_hit_targets.clear()
			_update_hitbox()
			if is_queued_for_deletion() or get_tree().paused:
				return


func _on_blade_blocked(_defender: Hurtbox, _hit_pos: Vector2) -> void:
	abort_attack()


func abort_attack() -> void:
	for blade_hitbox in hitboxes:
		blade_hitbox.deactivate()
	_release_particles()
	hide()
	queue_free()


func _move(delta: float) -> void:
	state_time += delta
	if state == State.OUTBOUND:
		var t := clampf(state_time / outbound_duration, 0.0, 1.0)
		var destination := _origin.lerp(_target, 1.0 - pow(1.0 - t, 3.0))
		var collision := move_and_collide(destination - global_position)
		if collision != null:
			# 撞墙后在实际碰撞位置停留旋转，使用与到达目标点相同的停留时长。
			state = State.HOLD
			state_time = 0.0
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
			for glow in _tip_glows:
				glow.hide()
			_release_particles()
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
		_blades[i].position = vector * knife_scale
		_blades[i].rotation = vector.angle() + PI
		_blades[i].scale = Vector2(vector.length() * knife_scale / 44.0, knife_scale / 0.35)
		var glow := _tip_glows[i]
		glow.position = vector * knife_scale
		glow.rotation = vector.angle() + 0.35
		# 参考 MEAC BloomLight 的轻微脉动；随采样推进，顿帧时保持静止。
		var pulse := 1.0 + sin(float(_ticks) * 0.11 + i * PI) * 0.05
		glow.scale = Vector2.ONE * (knife_scale / 0.35) * pulse
		if i < _blade_lights.size() and is_instance_valid(_blade_lights[i]):
			_blade_lights[i].position = glow.position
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


func _create_tip_glow() -> Node2D:
	var glow := Node2D.new()
	glow.z_index = 2
	glow.name = "TipGlow%d" % _tip_glows.size()
	add_child(glow)
	var shader_material := ShaderMaterial.new()
	shader_material.shader = TIP_SHADER
	shader_material.set_shader_parameter("color_palette", PALETTE)
	shader_material.set_shader_parameter("energy", tip_glow_energy * combat.effect_intensity)
	# 参考 MEAC LightStar 的两束交叉亮条，并叠加 BloomLight 使用的柔光。
	for i in range(3):
		var sprite := Sprite2D.new()
		sprite.texture = TIP_HALO if i == 0 else TIP_POINT
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sprite.material = shader_material
		var dimensions := Vector2(64, 64) if i == 0 else (Vector2(40, 10) if i == 1 else Vector2(9, 30))
		sprite.scale = dimensions / sprite.texture.get_size()
		sprite.modulate.a = 0.5 if i == 0 else (0.8 if i == 1 else 0.55)
		glow.add_child(sprite)
	return glow


func _create_sweep_particles() -> void:
	_particles = SWEEP_PARTICLES.instantiate() as GPUParticles2D
	_particles.name = "FlyingKnifeSweepParticles"
	_particles.lifetime = 0.36
	_particles.amount = maxi(1, ceili(sweep_particle_rate * combat.effect_intensity * _particles.lifetime * 1.5))
	var size_ratio := knife_scale / 0.35
	var process_material := _particles.process_material.duplicate() as ParticleProcessMaterial
	process_material.scale_min *= size_ratio
	process_material.scale_max *= size_ratio
	process_material.gravity *= size_ratio
	_particles.process_material = process_material
	_particles.material = _particles.material.duplicate()
	(_particles.material as ShaderMaterial).set_shader_parameter("energy", 2.6 * combat.effect_intensity)
	(_particles.material as ShaderMaterial).set_shader_parameter("color_palette", PALETTE)
	(_particles.material as ShaderMaterial).set_shader_parameter("width_scale", 0.55)
	# 粒子独立存在于世界空间，回收飞刀不截断已发出的粒子。
	actor.add_player_effect(_particles)
	_particles.global_position = global_position
	_particles.z_index = z_index + 1
	var extent := travel_distance + 140.0 * knife_scale + 220.0 * size_ratio
	_particles.visibility_rect = Rect2(Vector2.ONE * -extent, Vector2.ONE * extent * 2.0)
	_previous_particle_origin = global_position


func _emit_sweep_particles() -> void:
	if not is_instance_valid(_particles):
		return
	_particle_budget += sweep_particle_rate * combat.effect_intensity / RATE
	var count := floori(_particle_budget + 0.000001)
	_particle_budget -= count
	for j in range(count):
		var i := emitted_particle_count % 2
		var current := _history[i][0] * knife_scale
		var previous := _history[i][mini(1, _history[i].size() - 1)] * knife_scale
		var t := randf()
		var radial := previous.lerp(current, t)
		var position_on_path := _previous_particle_origin.lerp(global_position, t) + radial * randf_range(0.45, 1.02)
		var velocity_on_path := (current - previous).normalized() * randf_range(30.0, 85.0)
		velocity_on_path += radial.normalized() * randf_range(5.0, 24.0)
		velocity_on_path *= 1.8 * knife_scale / 0.35
		_particles.emit_particle(Transform2D(velocity_on_path.angle(), position_on_path), velocity_on_path,
			Color.WHITE, Color(0, 0, 0, 1), GPUParticles2D.EMIT_FLAG_POSITION | GPUParticles2D.EMIT_FLAG_ROTATION_SCALE
			| GPUParticles2D.EMIT_FLAG_VELOCITY | GPUParticles2D.EMIT_FLAG_COLOR | GPUParticles2D.EMIT_FLAG_CUSTOM)
		emitted_particle_count += 1
	_previous_particle_origin = global_position


func _release_particles() -> void:
	if not is_instance_valid(_particles):
		return
	# 使用游戏时间清理，暂停期间不提前截断仍处于冻结状态的粒子。
	get_tree().create_timer(_particles.lifetime + 0.05, false).timeout.connect(_particles.queue_free)
	_particles = null


func _exit_tree() -> void:
	_release_particles()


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


func _can_hit_target(target: Node2D) -> bool:
	return _target_hit_counts.get(target.get_instance_id(), 0) < MAX_HITS_PER_TARGET


func _on_hit(_data: AttackData, target: Node2D, hit_pos: Vector2) -> void:
	if is_instance_valid(target):
		var id := target.get_instance_id()
		_target_hit_counts[id] = _target_hit_counts.get(id, 0) + 1
	# 沿用原版旋转接触攻击；命中敌人不改变飞行状态。
	if is_instance_valid(combat):
		combat.play_hit_feedback(hit_pos, travel_direction)
