extends Node2D

enum Phase { DEPLOY, PULLBACK, FLASH, THRUST }

const DEPLOY_TIME := 0.34
const PULLBACK_TIME := 0.50
const FLASH_TIME := 0.05
const PULLBACK_DISTANCE := 15.0
const THRUST_SPEED := 1180.0
const BLADE_TIP := 17.0
const BLADE_REAR := -11.0
const TRAIL_LENGTH := 94.0
const TIP_HALO := preload("res://assets/vfx/meac/light_point_soft.png")
const TIP_POINT := preload("res://assets/vfx/meac/light_point.png")
const TIP_SHADER := preload("res://assets/shaders/knife_tip_glow.gdshader")
const PALETTE := preload("res://assets/vfx/combat_palette.tres")
const AttackLightHelper := preload("res://common/attack_light.gd")

var wielder: CharacterBody2D
var hit_targets: Array[Node]
var resolve_target: Callable
var rear_offset: Vector2
var phase := Phase.DEPLOY
var target_point := Vector2.ZERO
var direction := Vector2.RIGHT
var _elapsed := 0.0
var _origin := Vector2.ZERO
var _rest_position := Vector2.ZERO
var _deploy_end_rotation := 0.0
var _initial_rotation := 0.0
var _spin_sign := 1.0
var _travelled := 0.0
var _target_distance := 0.0
var _hitbox := Hitbox.new()
var _shape := RectangleShape2D.new()
var _collider := CollisionShape2D.new()
var _tip_glow: Node2D
var _light: PointLight2D


func _ready() -> void:
	_origin = wielder.hurtbox.global_position
	global_position = _origin
	_initial_rotation = rear_offset.angle()
	_spin_sign = -1.0 if randf() < 0.5 else 1.0
	rotation = _initial_rotation
	direction = -rear_offset.normalized()
	var initial_angle := _aim_direction_from(_origin + rear_offset).angle()
	var base_end := _initial_rotation + _spin_sign * TAU * 1.75
	_deploy_end_rotation = base_end + angle_difference(base_end, initial_angle)
	_collider.shape = _shape
	_collider.name = "CollisionShape2D"
	_hitbox.collision_layer = 8
	_hitbox.collision_mask = 64
	_hitbox.monitoring = false
	_hitbox.owner_actor = wielder
	_hitbox.use_owner_origin = false
	_hitbox.blocked_by_terrain = false
	_hitbox.allows_melee_trade = false
	_hitbox.add_child(_collider)
	add_child(_hitbox)
	_hitbox.set_physics_process(false)
	_hitbox.hit_confirmed.connect(_on_hit)
	_tip_glow = _make_tip_glow()
	_light = AttackLightHelper.create(self, Color(0.32, 0.80, 1.0, 1.0), 2.2, 0.95, 28.0, Vector2(BLADE_TIP, 0.0))


func _physics_process(delta: float) -> void:
	if not is_instance_valid(wielder) or wielder.is_dead:
		queue_free()
		return
	_elapsed += delta
	match phase:
		Phase.DEPLOY:
			var progress := minf(_elapsed / DEPLOY_TIME, 1.0)
			var eased := 1.0 - pow(1.0 - progress, 3.0)
			var behind: Vector2 = wielder.hurtbox.global_position + rear_offset
			direction = _aim_direction_from(behind)
			_deploy_end_rotation += angle_difference(_deploy_end_rotation, direction.angle())
			global_position = _origin.lerp(behind, eased)
			global_rotation = lerpf(_initial_rotation, _deploy_end_rotation, eased)
			if _elapsed >= DEPLOY_TIME - 0.000001:
				_begin_pullback(behind)
		Phase.PULLBACK:
			_update_aim(_rest_position)
			var progress := clampf(_elapsed / PULLBACK_TIME, 0.0, 1.0)
			var draw_back := smoothstep(0.0, 1.0, progress)
			global_position = _rest_position - direction * PULLBACK_DISTANCE * draw_back
			if _elapsed >= PULLBACK_TIME - 0.000001:
				phase = Phase.FLASH
				_elapsed = 0.0
		Phase.FLASH:
			_update_aim(_rest_position)
			global_position = _rest_position - direction * PULLBACK_DISTANCE
			if _light != null:
				_light.energy = 3.6
			if _elapsed >= FLASH_TIME - 0.000001:
				_begin_thrust()
		Phase.THRUST:
			if _light != null:
				_light.energy = 2.8
			_advance_thrust(delta)
	queue_redraw()


func _aim_direction_from(anchor: Vector2) -> Vector2:
	target_point = resolve_target.call()
	var aimed := anchor.direction_to(target_point)
	if aimed.is_zero_approx():
		return direction if not direction.is_zero_approx() else -rear_offset.normalized()
	return aimed


func _update_aim(anchor: Vector2) -> void:
	direction = _aim_direction_from(anchor)
	global_rotation = direction.angle()


func _begin_pullback(behind: Vector2) -> void:
	global_position = behind
	_rest_position = behind
	_update_aim(_rest_position)
	phase = Phase.PULLBACK
	_elapsed = 0.0


func _begin_thrust() -> void:
	phase = Phase.THRUST
	_elapsed = 0.0
	global_rotation = direction.angle()
	_target_distance = maxf(0.0, (target_point - global_position).dot(direction))
	var data := AttackData.new()
	data.is_clashable = false
	_hitbox.activate(data)
	_hitbox.impact_direction = direction
	_hitbox._hit_targets = hit_targets
	_tip_glow.show()


func _advance_thrust(delta: float) -> void:
	var distance := THRUST_SPEED * delta
	# 扫过整段位移及刀身，避免高速掠过碰撞框。只查询受击区域。
	_shape.size = Vector2(distance + BLADE_TIP - BLADE_REAR, 7.0)
	_collider.position.x = (distance + BLADE_TIP + BLADE_REAR) * 0.5
	_hitbox._physics_process(0.0)
	global_position += direction * distance
	_travelled += distance
	_tip_glow.scale = Vector2.ONE * (1.0 + 0.07 * sin(_elapsed * 37.0))
	if _travelled >= _target_distance and not _trail_can_reach_screen():
		_hitbox.deactivate()
		queue_free()


func _trail_can_reach_screen() -> bool:
	# 在视口坐标中检查拖尾末端到飞刀未来航线。画面外起步的飞刀仍可飞入画面。
	var canvas := get_canvas_transform()
	var margin := 28.0 * maxf(canvas.x.length(), canvas.y.length())
	var view := get_viewport_rect().grow(margin)
	var tail := canvas * to_global(Vector2(BLADE_REAR - minf(_travelled, TRAIL_LENGTH), 0))
	if view.has_point(tail):
		return true
	var screen_direction := canvas.basis_xform(direction).normalized()
	var finish := tail + screen_direction * (tail.distance_to(view.get_center()) + view.size.length())
	var corners := [view.position, Vector2(view.end.x, view.position.y),
		view.end, Vector2(view.position.x, view.end.y)]
	for i in range(4):
		if Geometry2D.segment_intersects_segment(tail, finish, corners[i], corners[(i + 1) % 4]) != null:
			return true
	return false


func _make_tip_glow() -> Node2D:
	var glow := Node2D.new()
	glow.name = "TipGlow"
	glow.position.x = BLADE_TIP
	glow.z_index = 1
	var glow_material := ShaderMaterial.new()
	glow_material.shader = TIP_SHADER
	glow_material.set_shader_parameter("color_palette", PALETTE)
	glow_material.set_shader_parameter("energy", 2.5)
	for size in [Vector2(31, 31), Vector2(27, 7), Vector2(6, 20)]:
		var layer := Sprite2D.new()
		layer.texture = TIP_HALO if size.x == size.y else TIP_POINT
		layer.scale = size / layer.texture.get_size()
		layer.material = glow_material
		layer.modulate.a = 0.72
		glow.add_child(layer)
	add_child(glow)
	glow.hide()
	return glow


func _draw() -> void:
	if phase == Phase.THRUST:
		_draw_trail()
	draw_colored_polygon(PackedVector2Array([Vector2(-7, -3), Vector2(7, -3),
		Vector2(BLADE_TIP, 0), Vector2(7, 3), Vector2(-7, 3)]), Color(0.63, 0.88, 1.2))
	draw_line(Vector2(-6, 0), Vector2(BLADE_TIP - 1.0, 0), Color(0.87, 0.96, 1.4), 1.0)
	draw_line(Vector2(-7, -4), Vector2(-7, 4), Color(0.17, 0.53, 0.92), 2.0)
	draw_line(Vector2(BLADE_REAR, 0), Vector2(-7, 0), Color(0.28, 0.54, 0.79), 2.0)
	if phase == Phase.PULLBACK:
		_draw_charge_motes()
	elif phase == Phase.FLASH or (phase == Phase.THRUST and _elapsed < 0.07):
		_draw_charge_flash()


func _draw_trail() -> void:
	var length := minf(_travelled, TRAIL_LENGTH)
	for i in range(14):
		var u := float(i) / 14.0
		var start := Vector2(BLADE_REAR - length * u, 0)
		var end := Vector2(BLADE_REAR - length * (u + 1.0 / 14.0), 0)
		var strength := (1.0 - u) * (1.0 - u)
		var tint := Color.from_hsv(fposmod(0.54 + u * 0.46 - _elapsed * 0.56, 1.0),
			0.66, 1.15, strength * 0.83)
		draw_line(start, end, tint, lerpf(7.0, 1.0, u), true)
		draw_line(start, end, Color(0.57, 0.90, 1.3, strength * 0.78), lerpf(2.4, 0.6, u), true)


func _draw_charge_motes() -> void:
	var progress := clampf(_elapsed / PULLBACK_TIME, 0.0, 1.0)
	for i in range(5):
		var axis := Vector2.from_angle(float(i) * TAU / 5.0 + progress)
		var position_on_ring := axis * lerpf(19.0, 2.0, progress) + Vector2(3, 0)
		draw_circle(position_on_ring, 1.0, Color(0.47, 0.78, 1.45, 0.45 + progress * 0.45))


func _draw_charge_flash() -> void:
	var age := _elapsed if phase == Phase.FLASH else FLASH_TIME + _elapsed
	var fade := pow(maxf(0.0, 1.0 - age / 0.12), 1.4)
	var center := Vector2(3, 0)
	var tint := Color(0.47, 1.1, 2.8, fade)
	draw_arc(center, lerpf(6.0, 18.0, age / 0.12), 0.0, TAU, 32, tint, 1.2, true)
	draw_line(center - Vector2(19, 0) * fade, center + Vector2(19, 0) * fade, tint, 2.5, true)
	draw_line(center - Vector2(0, 10) * fade, center + Vector2(0, 10) * fade, tint, 1.6, true)


func _on_hit(_data: AttackData, _target: Node2D, hit_pos: Vector2) -> void:
	var combat := wielder.get_node(^"BasicAttack") as BasicAttack
	combat.play_hit_feedback(hit_pos, direction)
