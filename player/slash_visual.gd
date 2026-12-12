class_name SlashVisual
extends MeshInstance2D

const SLASH_SHADER := preload("res://assets/shaders/slash.gdshader")
const SHAPE := preload("res://assets/vfx/meac/knife1.png")
const PALETTE := preload("res://assets/vfx/combat_palette.tres")
const SWEEP_PARTICLES := preload("res://common/sweep_particles.tscn")
const AttackLightHelper := preload("res://common/attack_light.gd")
const PLAYBACK_TICKS := TerraBladeSwing.TICK_COUNT - TerraBladeSwing.FIRST_ACTIVE_TICK
const DEFAULT_SLASH_SCALE := 1.2
const KNIFE_TEXTURE := preload("res://assets/vfx/aqua_knife.png")
const KNIFE_TIP_OFFSET := Vector2(22.0, 0.0)
const BASE_KNIFE_SLASH_SCALE := 0.7

@export_range(0.0, 1.0) var phase: float = 0.0:
	set(value):
		phase = value
		if is_node_ready() and not released:
			_apply_pose()

# 旧终结技为每把刀使用独立的透视投影条带。
var cross_lane: float = 0.0
var cross_center: float = 70.0
var cross_half_width: float = 42.0
var cross_half_height: float = 58.0
var distortion_strength: float = 7.0
var distortion: AttackDistortion
var _effect_time: float = 0.0
var hit_flash: float = 0.0
var swing: TerraBladeSwing
var direction: float = 1.0
var sweep_reduction: float = 0.0
var sweep_tick_limit: int = 0
var symmetric_sweep: bool = false
var slash_scale: float = DEFAULT_SLASH_SCALE
var source_tick: int = TerraBladeSwing.FIRST_ACTIVE_TICK
var main_vector := Vector2.ZERO
var center_offset := Vector2.ZERO
var follow_actor: Node2D
var follow_offset := Vector2(0.0, -28.0)
var fade_duration: float = 0.2
var sweep_particle_count: int = 112
var custom_palette: Texture2D
var show_sword_sprite: bool = true
var disable_bloom: bool = false
var released: bool = false
var trail_opacity: float = 1.0
var emitted_particle_count: int = 0
var _fade_elapsed: float = 0.0
var _blade_fade_duration: float = 0.2
var _history_elapsed: float = 0.0
var _last_emitted_tick: int = TerraBladeSwing.FIRST_ACTIVE_TICK - 1
var _tail_history := PackedVector2Array()
var _particles: GPUParticles2D
var sword_sprite: Sprite2D
var _hide_sword: bool = false
var light_color: Color = Color(0.28, 0.78, 1.0, 1.0)
var _base_light_energy: float = 0.0
var _light: PointLight2D

@onready var animation_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	add_to_group("slash_effects")
	var active_palette := custom_palette if custom_palette != null else PALETTE
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = SLASH_SHADER
	(material as ShaderMaterial).set_shader_parameter("blade_shape", SHAPE)
	(material as ShaderMaterial).set_shader_parameter("color_palette", active_palette)
	distortion = AttackDistortion.new()
	distortion.z_index = -1
	add_child(distortion)
	_particles = SWEEP_PARTICLES.instantiate() as GPUParticles2D
	_particles.amount = maxi(1, sweep_particle_count)
	# 每刀独立缩放粒子，避免修改共享材质而影响其他攻击特效。
	var size_ratio := slash_scale / DEFAULT_SLASH_SCALE
	var particle_material := _particles.process_material.duplicate() as ParticleProcessMaterial
	particle_material.scale_min *= size_ratio
	particle_material.scale_max *= size_ratio
	particle_material.gravity *= size_ratio
	particle_material.damping_min *= size_ratio
	particle_material.damping_max *= size_ratio
	_particles.process_material = particle_material
	if custom_palette != null and _particles.material is ShaderMaterial:
		var p_canvas_mat := (_particles.material as ShaderMaterial).duplicate() as ShaderMaterial
		p_canvas_mat.set_shader_parameter("color_palette", custom_palette)
		_particles.material = p_canvas_mat
	_particles.visibility_rect = Rect2(_particles.visibility_rect.position * size_ratio,
		_particles.visibility_rect.size * size_ratio)
	add_child(_particles)
	if disable_bloom:
		var bloom := BloomControl.new()
		bloom.name = "BloomControl"
		bloom.bloom_enabled = false
		add_child(bloom)
	_light = AttackLightHelper.create(self, light_color, 0.0, 1.35 * size_ratio, 34.0)
	sword_sprite = Sprite2D.new()
	sword_sprite.name = "Sword"
	sword_sprite.texture = KNIFE_TEXTURE
	sword_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sword_sprite.offset = KNIFE_TIP_OFFSET
	sword_sprite.z_index = 1
	add_child(sword_sprite)
	swing = TerraBladeSwing.new()
	if symmetric_sweep:
		# 起手位于攻击轴负侧，收刀落在镜像角度；当前轨迹总计少扫约四十二度。
		var first := TerraBladeSwing.FIRST_ACTIVE_TICK
		var last := TerraBladeSwing.LAST_ACTIVE_TICK
		var swept := 0.0
		for tick in range(first + 1, last + 1):
			swept += swing.vectors[tick - 1].angle_to(swing.vectors[tick])
		sweep_reduction = maxf(0.0, swept + 2.0 * swing.vectors[first].angle())
	_follow_owner()
	_apply_pose()


func start(duration: float, glow_energy: float) -> void:
	_hide_sword = glow_energy <= 0.0
	(material as ShaderMaterial).set_shader_parameter("energy", glow_energy)
	_base_light_energy = clampf(glow_energy / 3.2, 0.0, 2.0) * 3.4
	if _light != null:
		_light.color = light_color
		_light.energy = _base_light_energy
	_update_sword_pose()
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
		global_position = follow_actor.global_position + follow_offset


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
	_tail_history = _current_history()
	_blade_fade_duration = _compute_blade_fade_duration()
	_update_sword_pose()


func advance_tail(delta: float) -> void:
	_effect_time += delta
	_fade_elapsed += delta
	advance_feedback(delta)
	_history_elapsed += delta
	while _history_elapsed >= 1.0 / TerraBladeSwing.AI_RATE:
		_history_elapsed -= 1.0 / TerraBladeSwing.AI_RATE
		# 逐步移除最旧的运动采样，使拖尾自然缩短。
		if not _tail_history.is_empty():
			_tail_history.insert(0, raw_vector_at(source_tick))
			_tail_history.resize(_current_history().size())
	trail_opacity = pow(1.0 - clampf(_fade_elapsed / fade_duration, 0.0, 1.0), 1.6)
	(material as ShaderMaterial).set_shader_parameter("trail_opacity", trail_opacity)
	_update_light()
	_update_sword_pose()
	_build_history_mesh(_tail_history)
	# 继续保留节点，直到其世界空间的路径粒子播放完毕。
	if _fade_elapsed >= maxf(fade_duration, 0.45):
		queue_free()


func flash_hit() -> void:
	hit_flash = 1.0
	(material as ShaderMaterial).set_shader_parameter("hit_flash", hit_flash)


func advance_feedback(delta: float) -> void:
	hit_flash = maxf(0.0, hit_flash - delta / 0.085)
	(material as ShaderMaterial).set_shader_parameter("hit_flash", hit_flash)
	_update_sword_pose()


func is_active_pose() -> bool:
	return not released and source_tick <= TerraBladeSwing.LAST_ACTIVE_TICK


func _apply_pose() -> void:
	# 跳过准备动作，从原版首个有效挥砍姿态开始渲染。
	var ticks := mini(sweep_tick_limit, PLAYBACK_TICKS) if sweep_tick_limit > 0 else PLAYBACK_TICKS
	source_tick = mini(TerraBladeSwing.TICK_COUNT - 1, TerraBladeSwing.FIRST_ACTIVE_TICK
		+ floori(phase * ticks + 0.00001))
	main_vector = raw_vector_at(source_tick) * Vector2(1.0, direction)
	center_offset = _center_at(source_tick)
	_update_light()
	_update_sword_pose()
	_build_history_mesh(_current_history())
	_emit_sweep_particles()


func _update_sword_pose() -> void:
	if sword_sprite == null:
		return
	var blade_alpha := _blade_opacity()
	var show_blade := show_sword_sprite and not _hide_sword and cross_lane == 0.0 and blade_alpha > 0.001 and main_vector.length_squared() > 0.0001
	sword_sprite.visible = show_blade
	if not show_blade:
		return
	sword_sprite.position = center_offset + main_vector * slash_scale
	sword_sprite.rotation = main_vector.angle() + PI
	var uniform_scale := slash_scale / BASE_KNIFE_SLASH_SCALE
	sword_sprite.scale = Vector2(uniform_scale, uniform_scale * direction)
	var tint := Color.WHITE.lerp(Color(1.35, 1.55, 1.8, 1.0), hit_flash)
	tint.a = blade_alpha
	sword_sprite.modulate = tint


func _compute_blade_fade_duration() -> float:
	if _tail_history.is_empty():
		return 0.0
	var tip := raw_vector_at(source_tick)
	var first_distinct := -1
	for i in range(_tail_history.size()):
		if not _tail_history[i].is_equal_approx(tip):
			first_distinct = i
			break
	if first_distinct == -1:
		return 0.0
	var collapse_duration := float(_tail_history.size() - first_distinct) / TerraBladeSwing.AI_RATE
	return minf(fade_duration, collapse_duration)


func _blade_opacity() -> float:
	if not released:
		return 1.0
	if _blade_fade_duration <= 0.0001:
		return 0.0
	return pow(1.0 - clampf(_fade_elapsed / _blade_fade_duration, 0.0, 1.0), 1.6)


func _update_light() -> void:
	if _light == null:
		return
	_light.color = light_color
	_light.position = (center_offset + main_vector * 0.6) * slash_scale
	_light.energy = _base_light_energy * trail_opacity * (1.0 + hit_flash * 0.55)


func _emit_sweep_particles() -> void:
	var last_active := mini(source_tick, TerraBladeSwing.LAST_ACTIVE_TICK)
	var active_ticks := TerraBladeSwing.LAST_ACTIVE_TICK - TerraBladeSwing.FIRST_ACTIVE_TICK + 1
	for tick in range(_last_emitted_tick + 1, last_active + 1):
		var budget := roundi(float(tick - TerraBladeSwing.FIRST_ACTIVE_TICK + 1)
			/ active_ticks * sweep_particle_count)
		var current := raw_vector_at(tick) * Vector2(1.0, direction)
		var previous := raw_vector_at(tick - 1) * Vector2(1.0, direction)
		var center := _center_at(tick)
		while emitted_particle_count < budget:
			var path := previous.lerp(current, randf()) * randf_range(0.25, 0.98) * slash_scale
			var world_point := to_global(center + path)
			var tangent := global_transform.basis_xform((current - previous).normalized())
			var velocity := tangent * randf_range(20.0, 65.0) + Vector2(randf_range(-8.0, 8.0), -8.0)
			velocity *= slash_scale / DEFAULT_SLASH_SCALE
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
		if cross_lane == 0.0:
			vertices.append(center_offset + vector * 0.15 * slash_scale)
			vertices.append(center_offset + vector * slash_scale)
			warp_vertices.append(center_offset)
			warp_vertices.append(center_offset + vector * slash_scale * 1.12)
		else:
			# 使用窄刀刃条带，而非共用玩家轴心的两个放射扇面。
			var sample_tick := maxi(21, source_tick - j)
			var tangent := raw_vector_at(sample_tick + 1) - raw_vector_at(sample_tick - 1)
			var normal := tangent.normalized().orthogonal()
			var t := clampf(float(sample_tick - 21) / 13.0, 0.0, 1.0)
			var width := 6.0 + sin(PI * t) * 7.0
			vertices.append((vector - normal * width) * slash_scale)
			vertices.append((vector + normal * width) * slash_scale)
			warp_vertices.append((vector - normal * (width + 9.0)) * slash_scale)
			warp_vertices.append((vector + normal * (width + 9.0)) * slash_scale)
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



func raw_vector_at(tick: int) -> Vector2:
	if cross_lane == 0.0:
		return swing.vectors[clampi(tick, 0, 41)].rotated(_sweep_angle_offset(tick))
	var t := clampf(float(tick - 21) / 13.0, 0.0, 1.0)
	var travel := t * 2.0 - 1.0
	# 相反的深度斜率配合透视缩放，形成两条斜向下挥砍轨迹；
	# 两条轨迹均在挥砍中点经过躯干前方的交叉中心。
	var depth := cross_lane * travel * 34.0
	var point := Vector2(cross_center + cross_lane * travel * cross_half_width,
		travel * cross_half_height)
	return point * (500.0 / (500.0 - depth))


func _sweep_angle_offset(tick: int) -> float:
	# 从首个有效姿态的零修正逐步过渡到收尾修正，半径与起手角度保持原值。
	var progress := clampf(float(tick - TerraBladeSwing.FIRST_ACTIVE_TICK)
		/ (TerraBladeSwing.LAST_ACTIVE_TICK - TerraBladeSwing.FIRST_ACTIVE_TICK), 0.0, 1.0)
	return -sweep_reduction * progress


func _center_at(tick: int) -> Vector2:
	if cross_lane != 0.0:
		return Vector2.ZERO
	# 原版持握中心根据上一采样的刀向计算，与缩短后的轨迹同步修正。
	return swing.centers[tick].rotated(_sweep_angle_offset(tick - 1)) \
		* Vector2(1.0, direction) * (slash_scale / DEFAULT_SLASH_SCALE)


func _current_history() -> PackedVector2Array:
	if cross_lane == 0.0:
		var history := swing.histories[source_tick].duplicate()
		if sweep_reduction != 0.0:
			for i in range(history.size()):
				history[i] = raw_vector_at(source_tick - i)
		return history
	var result := PackedVector2Array()
	for tick in range(source_tick, 19, -1):
		result.append(raw_vector_at(tick))
	return result
