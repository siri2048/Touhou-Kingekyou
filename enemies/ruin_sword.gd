extends EnemyBase

enum Phase { IDLE, ALIGN, CHARGE, FLASH, DASH, PARRY_RECOIL, REFLECTED, EMBEDDED }

const ART := preload("res://assets/characters/muramasa.png")
const AirNavigator := preload("res://enemies/air_navigator.gd")
const DETECTION_RANGE := 340.0
const PURSUIT_RANGE := 720.0
const APPROACH_SPEED := 165.0
const AFTERIMAGE := preload("res://common/afterimage.gd")
const FLASH_VFX := preload("res://enemies/muramasa_flash_vfx.gd")
const DASH_TRAIL := preload("res://enemies/muramasa_dash_trail.gd")
const PIXEL_DEATH_VFX := preload("res://enemies/sprite_pixel_death_vfx.gd")
const OUTLINE_SHADER := preload("res://assets/shaders/cyan_outline_unshaded.gdshader")
# muramasa.png (50x64) 剑柄在左下、剑尖在右上。
const SPRITE_TIP_ANGLE := atan2(-64.0, 50.0)

@export_group("Muramasa AI")
@export var screen_edge_margin: float = 42.0
@export var align_speed: float = 340.0
@export var align_hold_duration: float = 0.35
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

@export_group("Muramasa VFX")
@export var afterimage_interval: float = 0.012
@export var afterimage_lifetime: float = 0.11
@export_range(0.0, 1.0, 0.05) var afterimage_opacity: float = 0.8
@export var afterimage_color: Color = Color(0.22, 0.92, 1.0, 1.0)
@export var outline_color: Color = Color(0.18, 0.96, 1.0, 1.0)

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
var _attack_dir := Vector2.RIGHT
var _engaged := false
var _navigator := AirNavigator.new()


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
	_strike.owner_actor = self
	_strike.use_owner_origin = false
	_strike.allows_melee_trade = false
	_strike.blocked_by_terrain = false
	_strike.set_physics_process(false)
	_update_art()


func _exit_tree() -> void:
	_release_trail()
	_navigator.configure(self, $Body)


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
	_sprite.add_child(outline)
func _watch(delta: float) -> void:
	if _left <= 0.0 and _player_is_alive():
		var target: Vector2 = target_player.hurtbox.global_position
		var offset := target - hurtbox.global_position
		var dist_sq := offset.length_squared()
		if not _engaged and dist_sq <= DETECTION_RANGE * DETECTION_RANGE:
			_engaged = true
		elif _engaged and dist_sq > PURSUIT_RANGE * PURSUIT_RANGE:
			_engaged = false
		if _engaged:
			if absf(offset.y) <= 23.0 and _strike.has_clear_path_to(target):
				_navigator.clear()
				_attack_dir = Vector2.LEFT if offset.x < 0.0 else Vector2.RIGHT
				phase = Phase.CHARGE
				_left = 0.56
				return
			var goal := global_position + offset
			var waypoint: Variant = _navigator.detour_to(goal, target, delta)
			var destination: Vector2 = goal if waypoint == null else waypoint
			var motion := (destination - global_position).limit_length(APPROACH_SPEED * delta)
			if not motion.is_zero_approx():
				_attack_dir = motion.normalized()
				move_and_collide(motion)
			return
	else:
		_engaged = false
	_navigator.clear()
	move_and_collide(((_anchor + Vector2(0, -17.0 + sin(_age * 5.0) * 5.0)) - global_position)
		.limit_length(70.0) * delta)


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
	var target_x := rect.position.x + screen_edge_margin if _side < 0.0 else rect.end.x - screen_edge_margin
	var target_y := _player_aim_pos().y - hurtbox.position.y
	var target_pos := Vector2(target_x, target_y)
	global_position = global_position.move_toward(target_pos, align_speed * delta)
	_dash_dir = Vector2(-_side, 0.0)
	_facing_angle = rotate_toward(_facing_angle, _dash_dir.angle(), 14.0 * delta)
	var offset := target_pos - global_position
	if absf(offset.x) <= 8.0 and absf(offset.y) <= 12.0:
		_align_hold += delta
		if _align_hold >= align_hold_duration:
			_enter_charge()
	else:
		_align_hold = maxf(0.0, _align_hold - delta * 0.5)


func _enter_charge() -> void:
	phase = Phase.CHARGE
	_charge_origin = global_position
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
	if _horizontal_attack:
		if _player_is_alive():
			var desired_y := _player_aim_pos().y - hurtbox.position.y
			_charge_origin.y = move_toward(_charge_origin.y, desired_y, align_speed * 1.4 * delta)
		_dash_dir = Vector2(-_side, 0.0)
		global_position = Vector2(_charge_origin.x - _dash_dir.x * pull, _charge_origin.y)
	else:
		if _player_is_alive():
			var aim_vec := _player_aim_pos() - (_charge_origin + hurtbox.position)
			if aim_vec.length_squared() > 1.0:
				_dash_dir = aim_vec.normalized()
		global_position = _charge_origin - _dash_dir * pull
	_facing_angle = _dash_dir.angle()
	if t >= 1.0:
		_enter_flash()


func _enter_flash() -> void:
	phase = Phase.FLASH
	_facing_angle = _dash_dir.angle()
	var dist := 280.0
	if _player_is_alive():
		dist = maxf(0.0, (global_position + hurtbox.position).distance_to(_player_aim_pos()) - 22.0)
	_left = clampf(parry_reaction_target - dist / maxf(dash_speed, 1.0), flash_delay_min, flash_delay_max)
	var parent := get_tree().current_scene
	if parent != null:
		var flash := FLASH_VFX.new()
		flash.global_position = global_position + hurtbox.position
		parent.add_child(flash)


func _begin_dash() -> void:
	phase = Phase.DASH
	_left = 1.6
	_facing_angle = _dash_dir.angle()
	_afterimage_clock = 0.0
	_strike.owner_actor = self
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
	_strike.activate(data)
	_update_art()
	_spawn_trail()
	_spawn_afterimage()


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
	if attack_index == 0:
		var crossed_left := _side > 0.0 and center.x <= rect.position.x + screen_edge_margin
		var crossed_right := _side < 0.0 and center.x >= rect.end.x - screen_edge_margin
		if crossed_left or crossed_right or _left <= 0.0:
			_strike.deactivate()
			_release_trail()
			attack_index = 1
			_side = -_side
			_horizontal_attack = true
			_align_hold = 0.0
			phase = Phase.ALIGN
	else:
		if not rect.grow(96.0).has_point(center) or _left <= 0.0:
			_strike.deactivate()
			_release_trail()
			queue_free()


func on_parried(parrier: Node2D) -> void:
	if phase != Phase.DASH:
		return
	_strike.deactivate()
	_release_trail()
	parries += 1
	if attack_index == 0:
		attack_index = 1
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
	var rect := _screen_rect()
	if rect.size.x > 64.0 and rect.size.y > 64.0:
		center.x = clampf(center.x, rect.position.x + 28.0, rect.end.x - 28.0)
		center.y = clampf(center.y, rect.position.y + 28.0, rect.end.y - 28.0)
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
	trail.global_position = global_position + hurtbox.position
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
	_sprite.rotation = _facing_angle - SPRITE_TIP_ANGLE
	queue_redraw()


func _draw() -> void:
	var center := hurtbox.position
	var alpha := 0.55 if phase != Phase.EMBEDDED else clampf(_left / maxf(embed_pause_duration, 0.01) * 0.55, 0.0, 0.55)
	var aura := Color(0.15, 1.15, 1.1, alpha)
	for i in range(6):
		var angle := _age * -8.0 + float(i) * TAU / 6.0
		var drift := Vector2.from_angle(angle) * (18.0 + 4.0 * sin(angle * 2.0))
		draw_circle(center + drift, 1.4 + float(i % 3) * 0.6, aura)
