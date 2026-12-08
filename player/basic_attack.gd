class_name BasicAttack
extends Node2D

const IMPACT_SCENE := preload("res://common/attack_impact.tscn")
const SLASH_SCENE := preload("res://player/slash_effect.tscn")

signal attack_started(step: int)
signal attack_finished(step: int)

@export_group("Basic Attack")
## Five timing beats, starting at the first active source pose (no preparation).
@export_range(0.02, 0.15, 0.005) var frame_duration: float = 0.035
@export_range(0.0, 0.5, 0.005) var combo_followup_window: float = 0.1
## Delay between the attack press and the first slash actually starting. A dash
## pressed inside this window claims the strike and becomes a thrust instead, so
## a slash and a thrust can never run at the same time.
@export_range(0.0, 0.15, 0.005) var attack_buffer: float = 0.04
## How long after the attack press a dash still converts that press into a
## thrust. Measured from the press itself, so it covers the buffer plus the
## opening frames of the swing. A dash pressed later than this is swallowed
## entirely: no dash, no thrust, and the swing keeps going untouched.
@export_range(0.0, 0.2, 0.005) var attack_dash_window: float = 0.05
@export var attack_data: AttackData

@export_group("Slash")
## Master dial for how loud the slash looks. Scales glow, refraction, sweep
## particles and the impact burst together. 0 leaves the hitbox working but
## hides every visual.
@export_range(0.0, 2.0, 0.05) var effect_intensity: float = 1.0
@export_range(0.25, 3.0, 0.05) var slash_scale: float = 1.2
@export_range(1.0, 8.0, 0.1) var slash_glow_energy: float = 3.2
@export_range(0.05, 0.6, 0.01) var trail_fade_duration: float = 0.2
@export_range(0, 256, 16) var sweep_particle_count: int = 112
@export_range(0.0, 16.0, 0.5) var distortion_strength: float = 7.0
@export_group("Hit Feedback")
@export_range(32, 512, 16) var impact_particle_count: int = 192
@export_range(1.0, 10.0, 0.1) var impact_glow_energy: float = 5.0
@export_range(0.0, 0.1, 0.005) var hitstop_duration: float = 0.035
@export_range(0.0, 4.0, 0.1) var hit_shake_intensity: float = 1.2
@export_range(0.0, 0.3, 0.01) var hit_shake_duration: float = 0.1

var current_step: int = 0
var is_attacking: bool = false
var _elapsed: float = 0.0
var _followup_left: float = 0.0
var _queued: bool = false
var _chain_boundary_reached: bool = false
var _strike_cancelled: Array[bool] = [false, false]
## Counts down the pre-swing buffer. While it runs no slash exists yet, so a
## dash can still claim the press without a slash having to be torn down.
var _pending_attack: float = 0.0
## Seconds since the last accepted attack press, buffered or not. This is the
## clock the dash window is measured against, so "early in the attack" means
## early relative to the press and not to the first active frame.
var _since_press: float = -1.0

@onready var juice: Node = get_node("/root/Juice")
@onready var actor: CharacterBody2D = get_parent() as CharacterBody2D
@onready var body_sprite: Sprite2D = actor.get_node("Sprite")
@onready var slashes: Array[Node2D] = [$SlashA, $SlashB]
var visuals: Array[SlashVisual] = [null, null]
@onready var hitboxes: Array[Hitbox] = [$SlashA/Hitbox, $SlashB/Hitbox]


func _ready() -> void:
	for i in range(2):
		hitboxes[i].owner_actor = actor
		hitboxes[i].hit_confirmed.connect(_on_hit_confirmed)
		hitboxes[i].clashed.connect(func(_other: Hitbox, _pos: Vector2): _strike_cancelled[i] = true)
		hitboxes[i].attack_parried.connect(func(_other: Node2D, _pos: Vector2): _strike_cancelled[i] = true)
		hitboxes[i].set_physics_process(false)
	juice.actions_flushed.connect(_on_actions_flushed)
	if actor.has_signal("dash_started"):
		actor.dash_started.connect(_on_actor_dash_started)


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("attack"):
		request_attack()
	advance_combat(delta)


## Attacks pressed while the scene was frozen. Settled here, once, the moment the
## freeze ends - which is what keeps a dash-thrust from degrading into a plain
## dash when the press lands inside the dash's own hitstop.
func _on_actions_flushed(actions: Array) -> void:
	if actions.has(&"attack"):
		request_attack()


func request_attack() -> void:
	if actor.is_dashing:
		# Only the opening frames of a dash can turn an attack press into a
		# thrust. Later than that the dash is committed and the press is
		# swallowed, so no slash ever runs alongside a dash.
		var thrust := actor.get_node_or_null("DashThrust") as DashThrust
		if thrust != null and thrust.can_claim_dash():
			_fire_thrust()
		return
	if not is_attacking:
		_since_press = 0.0
		if _followup_left > 0.0:
			# Chaining inside the followup window is already committed input.
			_start_attack(3 - current_step)
		elif attack_buffer > 0.0:
			_pending_attack = attack_buffer
		else:
			_start_attack(1)
	elif _elapsed + 0.000001 >= frame_duration * 2.0:
		_since_press = 0.0
		if _chain_boundary_reached:
			_start_attack(3 - current_step)
		else:
			_queued = true


## Whether a dash may start right now. The dash is only allowed to interrupt the
## opening moments of an attack; past that window it is refused so a slash can
## never be cut short mid-swing.
func allows_dash() -> bool:
	if _pending_attack > 0.0 or not is_attacking:
		return true
	return _since_press >= 0.0 and _since_press <= attack_dash_window


## Whether a press is still waiting out its buffer. The dash needs this: a
## pending press is an attack the player already asked for, so a dash arriving
## inside the window should turn it into a thrust.
func has_pending_attack() -> bool:
	return _pending_attack > 0.0


func _on_actor_dash_started(_direction: Vector2) -> void:
	# Defense in depth: player.gd already refuses a dash outside the window, but
	# if one is forced through, the swing must not be torn down for it.
	if not allows_dash():
		return
	# A dash inside the window claims the strike. Stop a slash that is already
	# swinging, and consume a press that was still buffered, then hand the frame
	# to the thrust.
	var claimed := is_attacking or _pending_attack > 0.0
	_pending_attack = 0.0
	if not claimed:
		return
	if is_attacking:
		cancel_attack()
	_fire_thrust()


func _fire_thrust() -> bool:
	var thrust := actor.get_node_or_null("DashThrust") as DashThrust
	if thrust == null or not thrust.request_attack():
		return false
	cancel_attack()
	return true


func cancel_attack() -> void:
	if current_step != 0 and is_instance_valid(visuals[current_step - 1]):
		visuals[current_step - 1].release()
	for hitbox in hitboxes:
		hitbox.deactivate()
	is_attacking = false
	_queued = false
	_followup_left = 0.0
	_pending_attack = 0.0
	_since_press = -1.0
	current_step = 0


func attack_duration() -> float:
	return frame_duration * 5.0


func chain_time() -> float:
	return frame_duration * 4.0


func advance_combat(delta: float) -> void:
	if _since_press >= 0.0:
		_since_press += delta
	var remaining := delta
	while remaining > 0.000001:
		if _pending_attack > 0.0:
			# No slash exists during the buffer, so it costs nothing to sit here.
			var spent := minf(remaining, _pending_attack)
			_pending_attack -= spent
			remaining -= spent
			if _pending_attack > 0.000001:
				return
			_pending_attack = 0.0
			_start_attack(1)
		if not is_attacking:
			_followup_left = maxf(0.0, _followup_left - remaining)
			return
		var event_time := attack_duration() if _chain_boundary_reached else chain_time()
		var source_step := attack_duration() / SlashVisual.PLAYBACK_TICKS
		var next_source_tick := (floori(_elapsed / source_step + 0.00001) + 1) * source_step
		var step_delta := minf(remaining, minf(event_time, next_source_tick) - _elapsed)
		var i := current_step - 1
		visuals[i].advance_active(maxf(0.0, step_delta))
		_update_sword_hitbox(i)
		_elapsed += step_delta
		remaining -= step_delta
		if _elapsed + 0.000001 >= event_time:
			if not _chain_boundary_reached:
				_chain_boundary_reached = true
				if _queued:
					_start_attack(3 - current_step)
			else:
				is_attacking = false
				hitboxes[i].deactivate()
				visuals[i].release()
				_followup_left = combo_followup_window
				attack_finished.emit(current_step)
		# Stop at the contact pose. Do not spend the rest of this tick's delta
		# after pausing the scene, or fast substeps would run through the hitstop.
		if get_tree().paused:
			return


func _start_attack(step: int) -> void:
	if current_step != 0 and is_instance_valid(visuals[current_step - 1]):
		visuals[current_step - 1].release()
	for hitbox in hitboxes:
		hitbox.deactivate()
	current_step = step
	is_attacking = true
	_elapsed = 0.0
	_followup_left = 0.0
	_queued = false
	_chain_boundary_reached = false
	var i := step - 1
	var facing := 1.0 if body_sprite.flip_h else -1.0
	slashes[i].scale.x = facing
	var effect := SLASH_SCENE.instantiate() as SlashVisual
	effect.follow_actor = actor
	effect.direction = 1.0 if step == 1 else -1.0
	effect.slash_scale = slash_scale
	effect.fade_duration = trail_fade_duration
	effect.distortion_strength = distortion_strength * effect_intensity
	effect.sweep_particle_count = roundi(sweep_particle_count * effect_intensity)
	effect.scale = Vector2(facing, 1.0)
	get_tree().current_scene.add_child(effect)
	visuals[i] = effect
	effect.start(attack_duration(), slash_glow_energy * effect_intensity)
	_strike_cancelled[i] = false
	hitboxes[i].activate(attack_data)
	_update_sword_hitbox(i)
	attack_started.emit(step)


func _update_sword_hitbox(i: int) -> void:
	var visual := visuals[i]
	var vector := visual.main_vector * slash_scale
	hitboxes[i].position = Vector2(0.0, -28.0) + visual.center_offset + vector * 0.55
	hitboxes[i].rotation = vector.angle() - PI / 2.0
	var capsule := hitboxes[i].get_node("CollisionShape2D").shape as CapsuleShape2D
	capsule.height = maxf(22.5, vector.length() * 0.9 + 22.5)
	hitboxes[i].active = (i == current_step - 1 and is_attacking
		and visual.is_active_pose() and not _strike_cancelled[i])
	if hitboxes[i].active:
		hitboxes[i]._physics_process(0.0)


func _on_hit_confirmed(data: AttackData, target: Node2D, hit_pos: Vector2) -> void:
	visuals[current_step - 1].flash_hit()
	var forward := 1.0 if slashes[current_step - 1].scale.x > 0.0 else -1.0
	play_hit_feedback(data, target, hit_pos, Vector2(forward, -0.2).normalized())


func play_hit_feedback(data: AttackData, _target: Node2D, hit_pos: Vector2,
		direction: Vector2, stop_duration: float = -1.0, allow_bounce: bool = true) -> void:
	var impact := IMPACT_SCENE.instantiate() as AttackImpact
	impact.particle_count = maxi(1, roundi(impact_particle_count * effect_intensity))
	impact.glow_energy = impact_glow_energy * effect_intensity
	impact.direction = direction
	get_tree().current_scene.add_child(impact)
	impact.global_position = hit_pos
	if allow_bounce and data.resets_air_action and not actor.is_on_floor():
		actor.apply_bounce(Vector2(actor.velocity.x, -220.0), true)
	juice.hitstop(hitstop_duration if stop_duration < 0.0 else stop_duration)
	juice.shake(hit_shake_intensity, hit_shake_duration)
