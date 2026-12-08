class_name DashThrust
extends Node2D

signal thrust_started(direction: Vector2)
signal thrust_finished

@export var attack_data: AttackData
@export_group("Thrust")
## Master dial for how loud the streak looks. One number scales beam width,
## brightness, refraction, speed-line opacity and particle density together.
## 0 hides the effect entirely; the hitbox still works.
@export_range(0.0, 2.0, 0.05) var effect_intensity: float = 1.0
## Streak length as a multiple of the ground the dash actually covers. 1.0 keeps
## it exactly on the dash path (no overhang past the actor at all); higher values
## stretch both ends at once, so the point reaches past the actor and the tail
## reaches back behind the dash origin.
@export_range(1.0, 5.0, 0.05) var length_per_dash: float = 1.0
@export_range(8.0, 56.0, 1.0) var thrust_width: float = 26.0
## How early in the dash an attack press can still claim it. Pressed later, the
## attack is swallowed: the dash plays out as a plain dash with no slash.
@export_range(0.0, 0.2, 0.005) var dash_attack_window: float = 0.05
## How far ahead of the actor the hitbox reaches. MEAC keeps the dash hit range
## far shorter than the dash streak, so the beam stays flourish rather than
## quietly adding range to the attack.
@export_range(0.0, 160.0, 2.0) var hit_reach: float = 44.0
@export_range(0.0, 0.15, 0.005) var hitstop_duration: float = 0.07
@export_range(1.0, 8.0, 0.1) var glow_energy: float = 3.0
@export_range(0.0, 24.0, 0.5) var distortion_strength: float = 6.0
@export_range(0.0, 0.3, 0.005) var fade_duration: float = 0.22
@export_range(0.0, 4.0, 0.1) var start_shake_intensity: float = 1.2
@export_range(0.0, 0.3, 0.01) var start_shake_duration: float = 0.08

var active: bool = false
var last_dash_sequence: int = -1
var direction := Vector2.RIGHT
var beam_length: float = 140.0
var visual: ThrustVisual
var _previous_center := Vector2.ZERO
## Where the current dash actually started. The band has to begin there, not
## where the attack was pressed, or an attack pressed a couple of frames late
## would clip the first stretch of the path away.
var _dash_origin := Vector2.ZERO
var _dash_origin_sequence: int = -1

@onready var juice: Node = get_node("/root/Juice")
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
	if actor.has_signal("dash_started"):
		actor.dash_started.connect(_on_dash_started)


func _on_dash_started(_dash_direction: Vector2) -> void:
	# Fires before the dash's first move_and_slide(), so this is the true start.
	_dash_origin = actor.global_position
	_dash_origin_sequence = actor.dash_sequence


## Whether this dash is still young enough to accept an attack press, and has
## not already spent its thrust. This is the single gate both the attack
## controller and request_attack() go through.
func can_claim_dash() -> bool:
	if not actor.is_dashing or actor.dash_sequence == last_dash_sequence:
		return false
	return actor.dash_elapsed() <= dash_attack_window


## Fires at most once per dash, and only during the dash's opening frames.
## Returns false when the press was refused, so the caller knows it was not
## consumed and must not start a slash instead.
func request_attack() -> bool:
	if not can_claim_dash():
		return false
	last_dash_sequence = actor.dash_sequence
	direction = actor.dash_dir.normalized()
	var dash_travel: float = actor.dash_speed * actor.dash_duration
	beam_length = dash_travel * length_per_dash
	active = true
	_previous_center = actor.global_position + Vector2(0, -28)
	var band_origin := _dash_origin if _dash_origin_sequence == actor.dash_sequence \
		else actor.global_position

	visual = ThrustVisual.new()
	visual.follow_actor = actor
	visual.travel_direction = direction
	visual.origin = band_origin + Vector2(0, -28)
	visual.travel = dash_travel
	visual.stretch = length_per_dash
	visual.width = thrust_width
	visual.glow_energy = glow_energy
	visual.distortion_strength = distortion_strength
	visual.intensity = effect_intensity
	visual.fade_duration = fade_duration
	get_tree().current_scene.add_child(visual)

	hitbox.activate(attack_data)
	_sweep()
	juice.shake(start_shake_intensity, start_shake_duration)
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
	var end := center + direction * hit_reach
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
