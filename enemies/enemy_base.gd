class_name EnemyBase
extends CharacterBody2D

const HIT_FLASH_SHADER := preload("res://assets/shaders/hit_flash.gdshader")
const DamageReaction := preload("res://common/damage_reaction.gd")
const HIT_FLASH_COLOR := Color(1.9, 1.8, 1.65)

signal hit_received(attack_data: AttackData, attacker: Node2D)
signal died

enum State { IDLE, STAGGERED, DEAD }

@export var max_hp: int = 30
@export var rage_reward: float = 15.0
@export_range(0.0, 1.0) var knockback_resistance: float = 1.0
@export var hurtbox: Hurtbox

@export_group("Damage Feedback")
@export var hit_flash_sprite: Sprite2D
@export_range(0.0, 0.5, 0.01, "suffix:s") var hit_flash_duration: float = 0.14
@export_range(0.0, 12.0, 0.5, "suffix:px") var hit_visual_recoil: float = 4.0

var _damage_reaction := DamageReaction.new()

var current_hp: int
var target_player: Node2D
var state: State = State.IDLE
var stagger_time_left: float = 0.0
var stagger_clock: StaggerClock
var stomp_collider: CollisionShape2D
var _stomp_movement_frame := -1


func _ready() -> void:
	add_to_group("enemies")
	if hit_flash_sprite != null:
		var flash_material := ShaderMaterial.new()
		flash_material.shader = HIT_FLASH_SHADER
		hit_flash_sprite.material = flash_material
	current_hp = max_hp
	target_player = get_tree().get_first_node_in_group("player") as Node2D
	if hurtbox != null:
		hurtbox.owner_actor = self
		hurtbox.damaged.connect(_on_hurtbox_damaged)
	_mount_stagger_clock()


func _mount_stagger_clock() -> void:
	stagger_clock = get_node_or_null(^"StaggerClock") as StaggerClock
	if stagger_clock == null:
		stagger_clock = StaggerClock.new()
		stagger_clock.name = "StaggerClock"
		stagger_clock.owner_enemy = self
		add_child(stagger_clock)
	else:
		stagger_clock.owner_enemy = self


func _stagger_clock_offset() -> Vector2:
	if hurtbox != null:
		return hurtbox.position + Vector2(0.0, -34.0)
	return Vector2(0.0, -48.0)


func _stagger_clock_radius() -> float:
	return 11.0


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	var time_rate := _time_rate()
	delta *= time_rate
	stagger_time_left = maxf(0.0, stagger_time_left - delta)
	if state == State.STAGGERED and stagger_time_left <= 0.0:
		state = State.IDLE
	if not is_on_floor():
		velocity += get_gravity() * delta
	velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
	_move_at_time_rate(time_rate)


func _time_rate() -> float:
	if is_instance_valid(target_player):
		var arts := target_player.get_node_or_null(^"TimeArts")
		if arts != null:
			return arts.rate_at(global_position)
	return 1.0


func _move_at_time_rate(rate: float) -> void:
	# A zero-rate tick must not erase momentum or divide velocity by zero.
	if rate <= 0.0:
		return
	# CharacterBody2D 使用当前物理帧的全局步长。缩放实际位移，保留相对速度。
	velocity *= rate
	move_and_slide()
	velocity /= rate


func take_damage(attack_data: AttackData, attacker: Node2D) -> void:
	if state == State.DEAD:
		return
	var damage := attack_data.damage
	if state == State.STAGGERED:
		damage = roundi(damage * 1.5)
	current_hp = maxi(0, current_hp - damage)
	if knockback_resistance > 0.0:
		var direction := 1.0
		if attacker != null and attacker.global_position.x > global_position.x:
			direction = -1.0
		velocity = Vector2(absf(attack_data.knockback.x) * direction,
			attack_data.knockback.y) * knockback_resistance
	show_hit_reaction(attacker, current_hp <= 0)
	hit_received.emit(attack_data, attacker)
	if current_hp <= 0:
		die()


func on_parried(_parrier: Node2D) -> void:
	if state != State.DEAD:
		state = State.STAGGERED
		stagger_time_left = 1.2


func die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	if hurtbox != null:
		hurtbox.is_invincible = true
	var events := get_node_or_null("/root/Events")
	if events != null and events.has_signal("enemy_killed"):
		events.emit_signal("enemy_killed", self, rage_reward)
	died.emit()
	queue_free()


func _on_hurtbox_damaged(data: AttackData, attacker: Node2D, _hit_pos: Vector2) -> void:
	take_damage(data, attacker)


func show_hit_reaction(attacker: Node2D, lethal: bool = false, incoming: Vector2 = Vector2.ZERO) -> void:
	if incoming.is_zero_approx() and hurtbox != null:
		incoming = hurtbox.impact_direction
	var direction := DamageReaction.hit_direction(self, attacker, incoming)
	if lethal:
		DamageReaction.defeat_pose(hit_flash_sprite, direction, HIT_FLASH_COLOR, hit_flash_duration)
	else:
		_damage_reaction.play(hit_flash_sprite, direction, HIT_FLASH_COLOR, hit_flash_duration, hit_visual_recoil)


func enable_stomp(collider: CollisionShape2D) -> void:
	stomp_collider = collider
	add_to_group(&"stompable")


func record_stomp_motion() -> void:
	_stomp_movement_frame = Engine.get_physics_frames()


func stomp_motion() -> Vector2:
	return get_position_delta() if _stomp_movement_frame == Engine.get_physics_frames() else Vector2.ZERO


func on_stomped() -> float:
	show_hit_reaction(null, true, Vector2.DOWN)
	die()
	return 1.0


## Enemies without an aggro gate (including training dummies) are always active.
func is_ai_engaged() -> bool:
	return true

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


func _three_screens_away() -> bool:
	var offset := (global_position - target_player.global_position) / _screen_rect().size
	return offset.length_squared() >= 9.0
