class_name DashThrust
extends Node2D

signal thrust_started(direction: Vector2)
signal thrust_finished

@export var attack_data: AttackData
@export_range(24.0, 140.0, 1.0) var thrust_reach: float = 84.0
@export_range(8.0, 40.0, 1.0) var thrust_width: float = 22.0
@export_range(0.0, 0.15, 0.005) var hitstop_duration: float = 0.065
@export_range(1.0, 8.0, 0.1) var glow_energy: float = 3.2
@export_range(0.0, 16.0, 0.5) var distortion_strength: float = 7.0

var active: bool = false
var last_dash_sequence: int = -1
var direction := Vector2.RIGHT
var visual: ThrustVisual
var _previous_center := Vector2.ZERO

@onready var actor: CharacterBody2D = get_parent() as CharacterBody2D
@onready var basic: BasicAttack = actor.get_node("BasicAttack") as BasicAttack
@onready var hitbox: Hitbox = $Hitbox


func _ready() -> void:
	process_physics_priority = 1
	hitbox.owner_actor = actor
	hitbox.set_physics_process(false)
	hitbox.hit_confirmed.connect(_on_hit_confirmed)
	hitbox.clashed.connect(func(_other: Hitbox, _pos: Vector2): finish())
	hitbox.attack_parried.connect(func(_other: Node2D, _pos: Vector2): finish())


func request_attack() -> bool:
	if not actor.is_dashing or actor.dash_sequence == last_dash_sequence:
		return false
	last_dash_sequence = actor.dash_sequence
	direction = actor.dash_dir.normalized()
	active = true
	_previous_center = actor.global_position + Vector2(0, -28)
	visual = ThrustVisual.new()
	visual.follow_actor = actor
	visual.travel_direction = direction
	visual.reach = thrust_reach
	visual.width = thrust_width
	visual.glow_energy = glow_energy
	visual.distortion_strength = distortion_strength
	get_tree().current_scene.add_child(visual)
	hitbox.activate(attack_data)
	_sweep()
	thrust_started.emit(direction)
	return true


func _physics_process(delta: float) -> void:
	if not active:
		return
	# If the parent just ended its dash, include its final movement segment.
	_sweep()
	if not active:
		return
	visual.advance_active(delta)
	if not actor.is_dashing or actor.dash_sequence != last_dash_sequence:
		finish()


func _sweep() -> void:
	var center := actor.global_position + Vector2(0, -28)
	var start := _previous_center + direction * 8.0
	var end := center + direction * thrust_reach
	hitbox.global_position = (start + end) * 0.5
	hitbox.global_rotation = (end - start).angle() - PI / 2.0
	var capsule := hitbox.get_node("CollisionShape2D").shape as CapsuleShape2D
	capsule.radius = thrust_width * 0.5
	capsule.height = maxf(thrust_width, start.distance_to(end) + thrust_width)
	hitbox.active = active
	hitbox._physics_process(0.0)
	_previous_center = center


func finish() -> void:
	if not active:
		return
	active = false
	hitbox.deactivate()
	if is_instance_valid(visual):
		visual.release()
	thrust_finished.emit()


func _on_hit_confirmed(data: AttackData, target: Node2D, hit_pos: Vector2) -> void:
	if is_instance_valid(visual):
		visual.flash_hit()
	# No bounce/air-action mutation here: a thrust must not end, restart or
	# prolong the movement dash. Its remaining timer and velocity stay intact.
	basic.play_hit_feedback(data, target, hit_pos, direction, hitstop_duration, false)
