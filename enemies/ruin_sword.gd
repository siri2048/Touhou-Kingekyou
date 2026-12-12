extends EnemyBase

enum Phase { IDLE, ALIGN, CHARGE, FLASH, DASH, PARRY_RECOIL, REFLECTED, EMBEDDED }

const ART := preload("res://assets/characters/muramasa.png")
const AFTERIMAGE := preload("res://common/afterimage.gd")
const FLASH_VFX := preload("res://enemies/muramasa_flash_vfx.gd")
const DASH_TRAIL := preload("res://enemies/muramasa_dash_trail.gd")
const PIXEL_DEATH_VFX := preload("res://enemies/sprite_pixel_death_vfx.gd")
const OUTLINE_SHADER := preload("res://assets/shaders/cyan_outline_unshaded.gdshader")
const TIP_GLOW_SHADER := preload("res://assets/shaders/knife_tip_glow.gdshader")
const TIP_POINT_TEX := preload("res://assets/vfx/meac/light_point.png")
const TIP_HALO_TEX := preload("res://assets/vfx/meac/light_point_soft.png")
const TIP_PALETTE := preload("res://assets/vfx/combat_palette.tres")
# muramasa.png (50x64) 剑柄在左下、剑尖在右上。
const SPRITE_TIP_ANGLE := atan2(-64.0, 50.0)
const FLIPPED_SPRITE_TIP_ANGLE := atan2(-64.0, -50.0)
const BLADE_TIP_DISTANCE := 40.0
const BLADE_HALF_WIDTH := 8.0

@export_group("Muramasa AI")
@export var preferred_attack_distance: float = 250.0
@export var cornered_horizontal_threshold: float = 140.0
@export var cornered_above_offset: float = 155.0
@export var align_speed: float = 680.0
@export var align_hold_duration: float = 0.28
@export var charge_duration: float = 0.42
@export var charge_back_distance: float = 36.0
@export var dash_speed: float = 1680.0
@export var parry_reaction_target: float = 0.34
@export var flash_delay_min: float = 0.12
@export var flash_delay_max: float = 0.24
@export var recoil_duration: float = 0.48
@export var recoil_distance: float = 175.0
@export var reflected_speed: float = 1200.0
@export var embed_pause_duration: float = 0.85

@export_group("Muramasa Flash")
@export_range(0.05, 1.0, 0.01) var flash_duration: float = 0.18
@export var flash_color: Color = Color(1.0, 0.76, 0.18, 1.0)
@export var flash_core_color: Color = Color(2.3, 1.85, 0.65, 1.0)
@export_range(1.0, 40.0, 0.5) var flash_circle_radius: float = 8.0
@export_range(20.0, 400.0, 4.0) var flash_cylinder_length: float = 144.0
@export_range(0.5, 12.0, 0.1) var flash_cylinder_half_height: float = 1.6
@export_range(0.2, 3.0, 0.05) var flash_bloom_scale: float = 1.0
@export_range(0.0, 1.0, 0.02) var flash_bloom_alpha: float = 0.45
@export_range(0.05, 0.5, 0.01) var flash_rise_ratio: float = 0.18
@export_range(0.5, 4.0, 0.1) var flash_decay_power: float = 1.8

@export_group("Muramasa VFX")
@export var afterimage_interval: float = 0.012
@export var afterimage_lifetime: float = 0.11
@export_range(0.0, 1.0, 0.05) var afterimage_opacity: float = 0.8
@export var afterimage_color: Color = Color(0.22, 0.92, 1.0, 1.0)
@export var outline_color: Color = Color(0.18, 0.96, 1.0, 1.0)
## 前刺时剑尖的青色高光亮度（MEAC LightStar + BloomLight），中等强度即可。
@export_range(0.0, 4.0, 0.05) var tip_glow_energy: float = 1.35
@export_range(0.3, 2.5, 0.05) var tip_glow_scale: float = 1.0

@onready var _sprite: Sprite2D = $Sprite
@onready var _strike: Hitbox = $Contact
@onready var _strike_shape := $Contact/CollisionShape2D.shape as RectangleShape2D

var phase := Phase.IDLE
var parries := 0
var attack_index := 0

var _left := 0.0
var _age := 0.0
var _anchor := Vector2.ZERO
var _side := -1.0
var _horizontal_attack := true
var _facing_angle := 0.0
var _dash_dir := Vector2.RIGHT
var _align_hold := 0.0
var _charge_origin := Vector2.ZERO
var _charge_elapsed := 0.0
var _recoil_start := Vector2.ZERO
var _recoil_angle := 0.0
var _recoil_elapsed := 0.0
var _wobble_sign := 1.0
var _afterimage_clock := 0.0
var _normal_z_index := 2
var _active_trail: MeshInstance2D
var _outline: Sprite2D
var _tip_glow: Node2D
var _tip_glow_material: ShaderMaterial


func _ready() -> void:
	super._ready()
	process_physics_priority = -1
	z_as_relative = false
	_normal_z_index = z_index if z_index > -80 else 2
	z_index = _normal_z_index
	hurtbox.is_invincible = true
	_anchor = global_position
	_facing_angle = randf_range(0.0, TAU)
	_sprite.texture = ART
	_setup_outline()
	_setup_tip_glow()
	_strike.owner_actor = self
	_strike.use_owner_origin = false
	_strike.allows_melee_trade = false
	_strike.blocked_by_terrain = false
	_strike.set_physics_process(false)
	_update_art()


func _exit_tree() -> void:
	_release_trail()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	var elapsed := delta * _time_rate()
	_age += elapsed
	_left -= elapsed
	match phase:
		Phase.IDLE:
			_tick_idle(elapsed)
		Phase.ALIGN:
			_tick_align(elapsed)
		Phase.CHARGE:
			_tick_charge(elapsed)
		Phase.FLASH:
			if _left <= 0.0:
				_begin_dash()
		Phase.DASH:
			_tick_dash(elapsed)
		Phase.PARRY_RECOIL:
			_tick_parry_recoil(elapsed)
		Phase.REFLECTED:
			_tick_reflected(elapsed)
		Phase.EMBEDDED:
			_tick_embedded()
	_update_art()
	_step_afterimages(elapsed)


func _setup_outline() -> void:
	var outline := Sprite2D.new()
	outline.name = "Outline"
	outline.texture = ART
	outline.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	outline.show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	mat.set_shader_parameter(&"outline_color", outline_color)
	mat.set_shader_parameter(&"outline_width", 1.0)
	mat.set_shader_parameter(&"use_8_way", true)
	outline.material = mat
	_outline = outline
	_sprite.add_child(outline)


func _setup_tip_glow() -> void:
	# 复刻 MEAC LightStar 双交叉光条与 BloomLight 柔光。
	_tip_glow = Node2D.new()
	_tip_glow.name = "TipGlow"
	_tip_glow.z_index = 3
	_tip_glow.visible = false
	add_child(_tip_glow)
	_tip_glow_material = ShaderMaterial.new()
	_tip_glow_material.shader = TIP_GLOW_SHADER
	_tip_glow_material.set_shader_parameter(&"color_palette", TIP_PALETTE)
	_tip_glow_material.set_shader_parameter(&"energy", tip_glow_energy)
	var specs := [
		[TIP_HALO_TEX, Vector2(36.0, 36.0), 0.42],
		[TIP_POINT_TEX, Vector2(34.0, 6.0), 0.68],
		[TIP_POINT_TEX, Vector2(6.0, 22.0), 0.48],
	]
	for spec in specs:
		var tex: Texture2D = spec[0]
		var dims: Vector2 = spec[1]
		var alpha: float = spec[2]
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sp.material = _tip_glow_material
		sp.scale = dims / tex.get_size()
		sp.modulate.a = alpha
		_tip_glow.add_child(sp)


func _tick_idle(_delta: float) -> void:
	global_position.x = _anchor.x
	global_position.y = _anchor.y + sin(_age * 2.2) * 10.0
	if not _player_is_alive():
		return
	var rect := _screen_rect()
	var center := global_position + hurtbox.position
	if rect.has_point(center):
		_side = -1.0 if absf(center.x - rect.position.x) <= absf(rect.end.x - center.x) else 1.0
		attack_index = 0
		_horizontal_attack = true
		_align_hold = 0.0
		phase = Phase.ALIGN


func _tick_align(delta: float) -> void:
	if not _player_is_alive():
		return
	var rect := _screen_rect()
	var aim := _player_aim_pos()
	var margins := _screen_keep_margins(0.0)
	var available_space := (aim.x - (rect.position.x + margins.x)) if _side < 0.0 else ((rect.end.x - margins.x) - aim.x)
	var cornered := available_space < cornered_horizontal_threshold
	var target_center: Vector2
	if cornered:
		_horizontal_attack = false
		target_center = _clamp_center_in_screen(Vector2(aim.x, aim.y - cornered_above_offset), _facing_angle)
		var aim_vec := aim - (global_position + hurtbox.position)
		_dash_dir = aim_vec.normalized() if aim_vec.length_squared() > 1.0 else Vector2.DOWN
	else:
		_horizontal_attack = true
		var desired_x := aim.x + _side * preferred_attack_distance
		target_center = _clamp_center_in_screen(Vector2(desired_x, aim.y), 0.0)
		_dash_dir = Vector2(-_side, 0.0)
	var target_pos := target_center - hurtbox.position
	global_position = global_position.move_toward(target_pos, align_speed * delta)
	global_position = _clamp_center_in_screen(global_position + hurtbox.position, _facing_angle) - hurtbox.position
	_facing_angle = rotate_toward(_facing_angle, _dash_dir.angle(), 14.0 * delta)
	var offset := target_pos - global_position
	if absf(offset.x) <= 10.0 and absf(offset.y) <= 12.0:
		_align_hold += delta
		if _align_hold >= align_hold_duration:
			_enter_charge()
	else:
		_align_hold = maxf(0.0, _align_hold - delta * 0.5)


func _enter_charge() -> void:
	phase = Phase.CHARGE
	_charge_origin = _clamp_center_in_screen(global_position + hurtbox.position, _facing_angle) - hurtbox.position
	global_position = _charge_origin
	_charge_elapsed = 0.0
	if _horizontal_attack:
		_dash_dir = Vector2(-_side, 0.0)
	elif _player_is_alive():
		var aim_vec := _player_aim_pos() - (_charge_origin + hurtbox.position)
		if aim_vec.length_squared() > 1.0:
			_dash_dir = aim_vec.normalized()
	_facing_angle = _dash_dir.angle()


func _tick_charge(delta: float) -> void:
	_charge_elapsed += delta
	var t := clampf(_charge_elapsed / maxf(charge_duration, 0.001), 0.0, 1.0)
	var pull := charge_back_distance * (1.0 - pow(1.0 - t, 3.0))
	var next_center: Vector2
	if _horizontal_attack:
		if _player_is_alive():
			var desired_y := _player_aim_pos().y - hurtbox.position.y
			_charge_origin.y = move_toward(_charge_origin.y, desired_y, align_speed * 1.4 * delta)
		_dash_dir = Vector2(-_side, 0.0)
		next_center = Vector2(_charge_origin.x - _dash_dir.x * pull, _charge_origin.y) + hurtbox.position
	else:
		if _player_is_alive():
			var aim_vec := _player_aim_pos() - (_charge_origin + hurtbox.position)
			if aim_vec.length_squared() > 1.0:
				_dash_dir = aim_vec.normalized()
		next_center = _charge_origin + hurtbox.position - _dash_dir * pull
	_facing_angle = _dash_dir.angle()
	global_position = _clamp_center_in_screen(next_center, _facing_angle) - hurtbox.position
	if t >= 1.0:
		_enter_flash()


func _enter_flash() -> void:
	phase = Phase.FLASH
	_facing_angle = _dash_dir.angle()
	var dist := 240.0
	if _player_is_alive():
		dist = maxf(0.0, _blade_tip_position().distance_to(_player_aim_pos()))
	_left = clampf(parry_reaction_target - dist / maxf(dash_speed, 1.0), flash_delay_min, flash_delay_max)
	var parent := get_tree().current_scene
	if parent != null:
		var flash := FLASH_VFX.new()
		flash.duration = flash_duration
		flash.flash_color = flash_color
		flash.core_color = flash_core_color
		flash.peak_circle_radius = flash_circle_radius
		flash.peak_cylinder_length = flash_cylinder_length
		flash.peak_cylinder_half_height = flash_cylinder_half_height
		flash.bloom_scale = flash_bloom_scale
		flash.bloom_alpha = flash_bloom_alpha
		flash.rise_ratio = flash_rise_ratio
		flash.decay_power = flash_decay_power
		flash.global_position = _blade_tip_position()
		parent.add_child(flash)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(&"combat_warning")


func _begin_dash() -> void:
	phase = Phase.DASH
	_left = 1.6
	_facing_angle = _dash_dir.angle()
	_afterimage_clock = 0.0
	hurtbox.is_invincible = false
	_strike.owner_actor = self
	_strike.set_melee_body($Body)
	_strike.collision_mask = 32
	_strike.blocked_by_terrain = false
	_strike.attack_direction = Vector2.ZERO
	_strike.impact_direction = _dash_dir
	_strike.rotation = _dash_dir.angle()
	_strike.position = hurtbox.position
	_strike_shape.size = Vector2(54.0, 18.0)
	var data := AttackData.new()
	data.is_clashable = false
	data.is_parryable = true
	data.ignores_dodge_invincibility = true
	_strike.activate(data)
	_update_art()
	_spawn_trail()
	_spawn_afterimage()
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(&"ancient_sword_thrust")


func _tick_dash(delta: float) -> void:
	var before := global_position
	global_position += _dash_dir * dash_speed * delta
	var travelled := global_position.distance_to(before)
	_strike.rotation = _dash_dir.angle()
	_strike.position = hurtbox.position - _dash_dir * travelled * 0.5
	_strike_shape.size = Vector2(54.0 + travelled, 18.0)
	_strike._physics_process(0.0)
	if phase != Phase.DASH:
		return
	_update_art()
	var rect := _screen_rect()
	var center := global_position + hurtbox.position
	var margins := _screen_keep_margins(_facing_angle)
	var reached_left := _dash_dir.x < 0.0 and center.x <= rect.position.x + margins.x
	var reached_right := _dash_dir.x > 0.0 and center.x >= rect.end.x - margins.x
	var reached_top := _dash_dir.y < 0.0 and center.y <= rect.position.y + margins.y
	var reached_bottom := _dash_dir.y > 0.0 and center.y >= rect.end.y - margins.y
	if reached_left or reached_right or reached_top or reached_bottom or _left <= 0.0:
		global_position = _clamp_center_in_screen(center, _facing_angle) - hurtbox.position
		_update_art()
		hurtbox.is_invincible = true
		_strike.deactivate()
		_release_trail()
		attack_index += 1
		if reached_right:
			_side = 1.0
		elif reached_left:
			_side = -1.0
		else:
			var aim := _player_aim_pos()
			_side = 1.0 if (rect.end.x - aim.x) >= (aim.x - rect.position.x) else -1.0
		_horizontal_attack = true
		_align_hold = 0.0
		phase = Phase.ALIGN


func take_damage(_attack_data: AttackData, attacker: Node2D) -> void:
	if state == State.DEAD or phase != Phase.DASH:
		return
	if attacker == null or (attacker != target_player and not attacker.is_in_group(&"player")):
		return
	on_parried(attacker)


func on_parried(parrier: Node2D) -> void:
	if phase != Phase.DASH:
		return
	hurtbox.is_invincible = true
	_strike.deactivate()
	_release_trail()
	parries += 1
	if parries == 1:
		attack_index += 1
		_horizontal_attack = false
		_recoil_start = global_position
		_recoil_elapsed = 0.0
		_afterimage_clock = 0.0
		_recoil_angle = randf_range(deg_to_rad(-30.0), deg_to_rad(30.0))
		_wobble_sign = 1.0 if randf() < 0.5 else -1.0
		phase = Phase.PARRY_RECOIL
		return
	phase = Phase.REFLECTED
	_left = 2.0
	_dash_dir = -_dash_dir.normalized()
	_facing_angle = _dash_dir.angle()
	_afterimage_clock = 0.0
	_strike.owner_actor = parrier
	_strike.set_melee_body(null)
	_strike.collision_mask = 64
	_strike.blocked_by_terrain = true
	_strike.attack_direction = Vector2.ZERO
	_strike.impact_direction = _dash_dir
	var data := AttackData.new()
	data.is_clashable = false
	data.is_parryable = false
	_strike.activate(data)
	_spawn_trail()


func _tick_parry_recoil(delta: float) -> void:
	_recoil_elapsed += delta
	var t := clampf(_recoil_elapsed / maxf(recoil_duration, 0.001), 0.0, 1.0)
	var ease_pos := 1.0 - pow(1.0 - t, 3.0)
	var target_pos := _recoil_target_position()
	global_position = _recoil_start.lerp(target_pos, ease_pos)

	var aim_pos := _player_aim_pos() if _player_is_alive() else (_recoil_start + Vector2(-_side, 0.0) * 120.0)
	var base_angle := (aim_pos - (global_position + hurtbox.position)).angle()
	var max_wobble := deg_to_rad(20.0) * _wobble_sign
	var wobble := 0.0
	if t < 0.38:
		var u := t / 0.38
		wobble = max_wobble * sin(u * PI * 0.5)
	elif t < 0.72:
		var u := (t - 0.38) / 0.34
		var s := u * u * (3.0 - 2.0 * u)
		wobble = lerpf(max_wobble, -max_wobble * 0.5, s)
	else:
		var u := (t - 0.72) / 0.28
		var s := 1.0 - pow(1.0 - u, 2.5)
		wobble = lerpf(-max_wobble * 0.5, 0.0, s)
	_facing_angle = base_angle + wobble
	global_position = _clamp_center_in_screen(global_position + hurtbox.position, _facing_angle) - hurtbox.position
	_update_art()

	if t >= 1.0:
		_enter_charge()


func _recoil_target_position() -> Vector2:
	var aim := _player_aim_pos() if _player_is_alive() else (_recoil_start + Vector2(-_side, 0.0) * 120.0)
	var offset := Vector2(_side, 0.0).rotated(_recoil_angle) * recoil_distance
	var center := aim + offset
	var space := get_world_2d().direct_space_state
	if space != null:
		var q1 := PhysicsRayQueryParameters2D.create(aim, center, 1)
		if not space.intersect_ray(q1).is_empty():
			var alt_offset := Vector2(_side, 0.0).rotated(-_recoil_angle) * recoil_distance
			var alt_center := aim + alt_offset
			var q2 := PhysicsRayQueryParameters2D.create(aim, alt_center, 1)
			if space.intersect_ray(q2).is_empty():
				_recoil_angle = -_recoil_angle
				center = alt_center
	center = _clamp_center_in_screen(center, _facing_angle)
	return center - hurtbox.position


func _tick_reflected(delta: float) -> void:
	var before := global_position
	var start_center := global_position + hurtbox.position
	var step_dist := reflected_speed * delta
	var query := PhysicsRayQueryParameters2D.create(
		start_center,
		start_center + _dash_dir * (step_dist + 18.0),
		1
	)
	query.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	var hit_wall := not hit.is_empty()
	if hit_wall:
		var hit_pos: Vector2 = hit.position
		global_position = hit_pos - hurtbox.position
	else:
		global_position += _dash_dir * step_dist
	var travelled := global_position.distance_to(before)
	_strike.rotation = _dash_dir.angle()
	_strike.position = hurtbox.position - _dash_dir * travelled * 0.5
	_strike_shape.size = Vector2(54.0 + travelled, 18.0)
	_strike._physics_process(0.0)
	_update_art()
	if hit_wall or _left <= 0.0:
		_strike.deactivate()
		_release_trail()
		z_index = _embedded_z_index()
		phase = Phase.EMBEDDED
		_left = embed_pause_duration


func _tick_embedded() -> void:
	if _left <= 0.0:
		_update_art()
		var parent := get_tree().current_scene
		if parent != null:
			PIXEL_DEATH_VFX.spawn_from_sprite(_sprite, parent)
		die()


func _embedded_z_index() -> int:
	var scene := get_tree().current_scene
	if scene != null:
		var solid := scene.get_node_or_null(^"SolidBlocks") as CanvasItem
		if solid != null:
			return solid.z_index - 1
	return -85


func _screen_rect() -> Rect2:
	var viewport := get_viewport()
	var view_size := viewport.get_visible_rect().size if viewport != null else Vector2(640.0, 640.0)
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		view_size = Vector2(640.0, 640.0)
	var playfield := get_tree().get_first_node_in_group(&"playfield_frame") as Control
	var frame_width := playfield.size.x if playfield != null and playfield.size.x > 0.0 else view_size.x
	var cam := viewport.get_camera_2d() if viewport != null else null
	if cam != null:
		var zoom_x := maxf(cam.zoom.x, 0.01)
		var zoom_y := maxf(cam.zoom.y, 0.01)
		var size := Vector2(frame_width / zoom_x, view_size.y / zoom_y)
		return Rect2(cam.get_screen_center_position() - size * 0.5, size)
	var fallback_center := target_player.global_position + Vector2(0.0, -28.0) if is_instance_valid(target_player) else Vector2.ZERO
	var fallback_size := Vector2(640.0, 640.0)
	return Rect2(fallback_center - fallback_size * 0.5, fallback_size)


func _blade_tip_position() -> Vector2:
	var scale_factor := maxf(absf(_sprite.scale.x), absf(_sprite.scale.y)) if _sprite != null else 1.0
	return global_position + hurtbox.position + Vector2.from_angle(_facing_angle) * (BLADE_TIP_DISTANCE * scale_factor)


func _screen_keep_margins(angle: float) -> Vector2:
	var dir := Vector2.from_angle(angle)
	var half_x := absf(dir.x) * BLADE_TIP_DISTANCE + absf(dir.y) * BLADE_HALF_WIDTH
	var half_y := absf(dir.y) * BLADE_TIP_DISTANCE + absf(dir.x) * BLADE_HALF_WIDTH
	return Vector2(maxf(20.0, half_x * 0.52), maxf(20.0, half_y * 0.52))


func _clamp_center_in_screen(center: Vector2, angle: float) -> Vector2:
	var rect := _screen_rect()
	var margins := _screen_keep_margins(angle)
	if rect.size.x > margins.x * 2.0:
		center.x = clampf(center.x, rect.position.x + margins.x, rect.end.x - margins.x)
	if rect.size.y > margins.y * 2.0:
		center.y = clampf(center.y, rect.position.y + margins.y, rect.end.y - margins.y)
	return center


func in_screen_fraction() -> float:
	var rect := _screen_rect()
	var center := global_position + hurtbox.position
	var axis := Vector2.from_angle(_facing_angle)
	var inside := 0
	const SAMPLES := 21
	for i in range(SAMPLES):
		var u := lerpf(-BLADE_TIP_DISTANCE, BLADE_TIP_DISTANCE, float(i) / float(SAMPLES - 1))
		if rect.has_point(center + axis * u):
			inside += 1
	return float(inside) / float(SAMPLES)


func _player_aim_pos() -> Vector2:
	if is_instance_valid(target_player):
		var target_hurt := target_player.get_node_or_null(^"Hurtbox") as Node2D
		if target_hurt != null:
			return target_hurt.global_position
		return target_player.global_position + Vector2(0.0, -28.0)
	return global_position + hurtbox.position


func _player_is_alive() -> bool:
	return is_instance_valid(target_player) and not target_player.is_dead


func _spawn_trail() -> void:
	_release_trail()
	var parent := get_tree().current_scene
	if parent == null:
		return
	var trail := DASH_TRAIL.new()
	trail.follow_node = self
	trail.follow_offset = hurtbox.position
	trail.initial_direction = _dash_dir
	trail.global_position = _blade_tip_position()
	parent.add_child(trail)
	_active_trail = trail


func _release_trail() -> void:
	if is_instance_valid(_active_trail):
		_active_trail.release()
	_active_trail = null


func _step_afterimages(delta: float) -> void:
	_afterimage_clock -= delta
	while _afterimage_clock <= 0.0:
		_afterimage_clock += maxf(afterimage_interval, 0.004)
		_spawn_afterimage()


func _spawn_afterimage() -> void:
	var parent := get_tree().current_scene
	if parent == null or _sprite.texture == null:
		return
	var ghost := AFTERIMAGE.new()
	ghost.texture = _sprite.texture
	ghost.offset = _sprite.offset
	ghost.centered = _sprite.centered
	ghost.flip_h = _sprite.flip_h
	ghost.flip_v = _sprite.flip_v
	ghost.tint = afterimage_color
	ghost.lifetime = afterimage_lifetime
	ghost.initial_opacity = afterimage_opacity
	ghost.z_as_relative = false
	ghost.z_index = z_index - 1
	parent.add_child(ghost)
	ghost.global_transform = Transform2D(_sprite.global_rotation, _sprite.global_scale, 0.0, _sprite.global_position)


func _update_art() -> void:
	if _sprite == null:
		return
	_sprite.position = hurtbox.position
	if phase == Phase.EMBEDDED:
		var remain_shake := maxf(0.0, _left - (embed_pause_duration - 0.12))
		if remain_shake > 0.0:
			var amp := (remain_shake / 0.12) * 2.5
			_sprite.position += _dash_dir.orthogonal() * sin(_age * 95.0) * amp
	var flipped := cos(_facing_angle) < -0.001
	_sprite.flip_h = flipped
	if _outline != null:
		_outline.flip_h = flipped
	_sprite.rotation = _facing_angle - (FLIPPED_SPRITE_TIP_ANGLE if flipped else SPRITE_TIP_ANGLE)
	if _tip_glow != null:
		var thrusting := (phase == Phase.DASH or phase == Phase.REFLECTED) and tip_glow_energy > 0.0
		_tip_glow.visible = thrusting
		if thrusting:
			_tip_glow.position = _blade_tip_position() - global_position
			_tip_glow.rotation = _facing_angle
			var pulse := 1.0 + sin(_age * 36.0) * 0.05
			_tip_glow.scale = Vector2.ONE * tip_glow_scale * pulse
			if _tip_glow_material != null:
				_tip_glow_material.set_shader_parameter(&"energy", tip_glow_energy)
	queue_redraw()


func _draw() -> void:
	var center := hurtbox.position
	var alpha := 0.55 if phase != Phase.EMBEDDED else clampf(_left / maxf(embed_pause_duration, 0.01) * 0.55, 0.0, 0.55)
	var aura := Color(0.15, 1.15, 1.1, alpha)
	for i in range(6):
		var angle := _age * -8.0 + float(i) * TAU / 6.0
		var drift := Vector2.from_angle(angle) * (18.0 + 4.0 * sin(angle * 2.0))
		draw_circle(center + drift, 1.4 + float(i % 3) * 0.6, aura)
