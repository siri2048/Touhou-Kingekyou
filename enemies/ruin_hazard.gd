extends EnemyBase

enum Kind { SPIDER, WISP, BUBBLE }

const SILK := preload("res://enemies/spider_silk.gd")
const SPIDER_SHEET := preload("res://assets/characters/ruins/spider.png")
const WISP_TEXTURE := preload("res://assets/characters/ruins/wisp.png")
const SPIRIT_COLOR := preload("res://assets/shaders/ruin_wisp.gdshader")

@export var kind: Kind = Kind.SPIDER
@export_range(0.5, 60.0, 0.5) var wisp_lifetime := 8.0
@export_range(0.5, 10.0, 0.1) var silk_interval := 3.0

@onready var _sprite: Sprite2D = $Sprite
@onready var _contact: Hitbox = $Contact

var _origin := Vector2.ZERO
var _age := 0.0
var _silk_left := 0.8
var _drift_phase := 0.0
var _walk_direction := 1.0


func prepare_variant() -> void:
	var size := Vector2(28, 20)
	if kind == Kind.BUBBLE:
		size = Vector2(42, 42)
	elif kind == Kind.WISP:
		size = Vector2(20, 25)
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	for area: CollisionShape2D in [$Body, $Hurtbox/CollisionShape2D, $Contact/CollisionShape2D]:
		area.shape = rectangle
	$Body.position.y = -size.y * 0.5
	$Hurtbox.position.y = $Body.position.y
	$Contact.position.y = $Body.position.y


func _ready() -> void:
	prepare_variant()
	super._ready()
	process_physics_priority = -1
	_origin = global_position
	_drift_phase = randf() * TAU
	_sprite.position = $Body.position
	_sprite.texture = SPIDER_SHEET if kind == Kind.SPIDER else WISP_TEXTURE
	_sprite.scale = Vector2.ONE * (2.0 if kind == Kind.WISP else 2.5)
	var material := ShaderMaterial.new()
	material.shader = SPIRIT_COLOR
	material.set_shader_parameter("tint_as_flame", kind != Kind.SPIDER)
	_sprite.material = material
	if kind == Kind.SPIDER:
		_sprite.region_enabled = true
		_sprite.region_rect = Rect2(0, 12, 12, 8)
	if kind == Kind.WISP:
		remove_from_group(&"enemies")
		hurtbox.is_invincible = true
	else:
		enable_stomp($Body)
	if kind != Kind.BUBBLE:
		var data := AttackData.new()
		data.is_parryable = false
		data.is_clashable = false
		_contact.owner_actor = self
		_contact.allows_melee_trade = false
		_contact.hit_confirmed.connect(_on_contact_hit)
		_contact.activate(data)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	var rate := _time_rate()
	var elapsed := delta * rate
	_age += elapsed
	if kind == Kind.WISP and _age >= wisp_lifetime:
		queue_free()
		return
	if kind == Kind.SPIDER:
		_update_spider(elapsed)
	else:
		_update_drift()
	_move_at_time_rate(rate)
	record_stomp_motion()
	queue_redraw()


func _update_spider(delta: float) -> void:
	if not is_on_floor():
		velocity.y += get_gravity().y * delta
	if is_on_wall():
		_walk_direction = signf(get_wall_normal().x)
	elif _should_turn_at_edge():
		_walk_direction *= -1.0
	velocity.x = _walk_direction * 38.0 if is_on_floor() else 0.0
	_sprite.flip_h = _walk_direction < 0.0
	_sprite.region_rect.position.x = (int(_age * 9.0) % 3) * 13
	_silk_left -= delta
	if _silk_left <= 0.0:
		_silk_left = silk_interval
		_cast_silk()


func _should_turn_at_edge() -> bool:
	if (global_position.x - _origin.x) * _walk_direction > 62.0:
		return true
	var foot := global_position + Vector2(_walk_direction * 18.0, 0)
	var ray := PhysicsRayQueryParameters2D.create(foot - Vector2(0, 3), foot + Vector2(0, 12), 1)
	return is_on_floor() and get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func _cast_silk() -> void:
	if not is_instance_valid(target_player) or target_player.is_dead:
		return
	var mouth := global_position + Vector2(0, -11)
	var space := get_world_2d().direct_space_state
	var left := space.intersect_ray(PhysicsRayQueryParameters2D.create(mouth, mouth + Vector2(-640, 0), 1))
	var right := space.intersect_ray(PhysicsRayQueryParameters2D.create(mouth, mouth + Vector2(640, 0), 1))
	if left.is_empty() or right.is_empty():
		return
	var silk := SILK.new()
	silk.top_level = true
	silk.position = mouth
	silk.span = Vector2(left.position.x, right.position.x) - Vector2.ONE * mouth.x
	silk.player = target_player
	add_child(silk)


func _update_drift() -> void:
	var is_bubble := kind == Kind.BUBBLE
	var pace := 0.5 if is_bubble else 1.55
	var phase_angle := _age * pace + _drift_phase
	var shift := Vector2(sin(phase_angle), sin(phase_angle * 1.37 + 1.4))
	var goal := _origin + Vector2(0, -42 if is_bubble else -76) + shift * (22.0 if is_bubble else 62.0)
	velocity = (goal - global_position).limit_length(24.0 if is_bubble else 86.0)
	_sprite.position.y = $Body.position.y + sin(_age * 8.0) * 1.5
	if not is_bubble:
		_sprite.modulate.a = minf(1.0, (wisp_lifetime - _age) / 0.4)


func take_damage(data: AttackData, attacker: Node2D) -> void:
	if state == State.DEAD or kind == Kind.WISP or data.damage <= 0:
		return
	if kind == Kind.BUBBLE and is_instance_valid(attacker) and attacker.has_method(&"apply_enemy_impulse"):
		var direction := hurtbox.impact_direction
		if direction.is_zero_approx():
			direction = attacker.global_position.direction_to(global_position)
		attacker.apply_enemy_impulse(-direction.normalized() * 465.0)
	show_hit_reaction(attacker, true)
	hit_received.emit(data, attacker)
	die()


func on_stomped() -> float:
	super.on_stomped()
	return 2.0 if kind == Kind.BUBBLE else 1.0


func die() -> void:
	_contact.deactivate()
	super.die()


func _on_contact_hit(_data: AttackData, _victim: Node2D, _point: Vector2) -> void:
	_contact._hit_targets.clear()


func _draw() -> void:
	if kind == Kind.SPIDER:
		return
	var center: Vector2 = $Body.position
	var color := Color(0.13, 1.15, 1.35, 0.3)
	if kind == Kind.WISP:
		color.a *= _sprite.modulate.a
		draw_circle(center, 15.0 + sin(_age * 9.0) * 2.0, color)
	else:
		draw_circle(center, 23.0, Color(0.1, 0.52, 0.75, 0.21))
		draw_arc(center, 22.0, 0, TAU, 36, Color(0.46, 1.1, 1.42, 0.85), 1.6, true)
		draw_arc(center, 18.0, PI * 1.06, PI * 1.66, 12, Color(0.84, 1.2, 1.45), 2.0, true)
