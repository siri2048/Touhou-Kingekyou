extends CharacterBody2D

## Emitted the moment a dash really fires, so attack controllers can decide
## whether the dash claims the strike as a thrust.
signal dash_started(direction: Vector2)

# =====================================================================================
#  PLATFORMER PLAYER
#
#  A full movement kit layered onto one CharacterBody2D velocity:
#
#    * RUNNING with acceleration and friction (a touch less control in the air)
#    * FORGIVENESS: coyote time and a jump buffer, so near-misses still jump
#    * JUMP FEEL: variable height, a heavier fall, and a floaty apex
#    * DOUBLE JUMP: an extra mid-air jump, refilled on the floor
#    * AIR DASH: a short fixed-speed burst in any of 8 directions, gated by a
#                cooldown and one per airtime
#    * WALL SLIDE: hug a wall in the air to slow your fall
#    * WALL JUMP: kick off the wall (up and away), briefly locking steering so the
#                 push reads as deliberate, and refreshing the dash and air jump so
#                 the moves chain into each other
#
#  Each move is a little state machine of timers and flags on the same velocity.
#  Every tuning number is exported, so you can tune it in the Inspector, even
#  while the game is running.
# =====================================================================================

# TUNING NOTE: every number below is meant to be tuned on the Player root node of
# player.tscn. Do NOT set the same properties on the Player *instance* inside
# main.tscn - a scene-instance override silently wins over both player.tscn and the
# defaults here, which makes the Inspector look like it ignores your changes.

# --- Horizontal movement ---
@export_group("Run")
@export var speed: float = 130.0
@export var acceleration: float = 1300.0
@export var friction: float = 1600.0

# --- Jumping ---
@export_group("Jump")
@export var jump_velocity: float = -300.0
@export var double_jump_velocity: float = -260.0  # the second (air) jump, a touch weaker
@export var jump_cut: float = 0.45
@export var max_air_jumps: int = 1       # extra jumps after leaving the ground

# --- Dash ---  a fixed-speed burst in any of 8 directions (hold a direction to
# aim it), with a cooldown; you get one per airtime.
@export_group("Dash")
@export var dash_speed: float = 340.0
@export var dash_duration: float = 0.14
@export var dash_cooldown: float = 0.35
## Share of the dash speed kept vertically when the dash ends. A little upward
## carry after an up-dash feels good; a down-dash keeps almost none so you do
## not slam into the floor.
@export var dash_end_speed_mult: float = 0.5
## A dash that goes straight up while you are standing on the floor is allowed;
## set this to false to make floor dashes horizontal only.
@export var allow_ground_up_dash: bool = true

# --- Wall slide & wall jump ---
@export_group("Wall")
@export var wall_slide_speed: float = 55.0    # capped fall speed while hugging a wall
@export var wall_jump_velocity: float = -300.0  # upward kick of a wall jump
@export var wall_jump_push: float = 170.0   # sideways shove away from the wall
@export var wall_jump_lock: float = 0.12    # brief input lock so the kick reads as deliberate

# --- Forgiveness windows (seconds) ---
@export_group("Forgiveness")
@export var coyote_time: float = 0.10
@export var jump_buffer: float = 0.10

# --- Gravity feel ---
var base_gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
@export_group("Gravity")
@export var rise_gravity_mult: float = 0.9
@export var fall_gravity_mult: float = 1.5
@export var max_fall_speed: float = 400.0
@export var apex_speed_threshold: float = 45.0
@export var apex_gravity_mult: float = 0.55

# --- Pixel-perfect drawing ---
@export_group("Pixel Art")
## Size of one art pixel in world units. The sprite frames are drawn 1:1 (a 12x12
## frame is 12 world units wide), so 1.0 snaps the sprite to whole art pixels.
## Set it to 2.0 if your sprite is drawn at 2x.
@export var pixel_size: float = 1.0
## Snapping only moves the *drawn* sprite: the body keeps its sub-pixel position,
## so movement and collision stay smooth. Turn this off to see the difference.
@export var snap_to_pixel_grid: bool = true

@export_group("")

# --- Runtime state ---
var coyote_timer = 0.0
var jump_buffer_timer = 0.0
var air_jumps_left = 0

# Dash + wall state
var dash_sequence: int = 0
var is_dashing = false
var dash_timer = 0.0
var dash_cooldown_timer = 0.0
var can_dash = true
var dash_dir = Vector2.RIGHT
var wall_jump_lock_timer = 0.0
var is_wall_sliding = false
var double_jump_timer = 0.0   # >0 while the double-jump flip animation should show
var can_cut_jump = false      # only a real jump can be cut short, not a dash's lift

@onready var animated_sprite = $Sprite

# The offset the scene puts the sprite at (feet on the body's origin). Cached so
# the snap never reads back its own result.
var _sprite_offset := Vector2.ZERO


func _ready():
	$Hurtbox.owner_actor = self
	_sprite_offset = animated_sprite.position


func _process(_delta):
	_snap_sprite_to_pixel_grid()


# Draw the sprite on the art-pixel grid while the body stays between pixels:
# that split is the whole trick. A body at x = 12.37 would otherwise draw its
# texels 0.37 of a tile out of step with the level, which at 720p (one art pixel
# is 4 screen pixels with the 320x180 base resolution) reads as the character's
# pixels floating between the scene's pixels.
func _snap_sprite_to_pixel_grid():
	var target := global_position + _sprite_offset
	if not snap_to_pixel_grid:
		animated_sprite.global_position = target
		return
	var grid := maxf(pixel_size, 0.001)
	animated_sprite.global_position = (target / grid).round() * grid


func _physics_process(delta):
	# Dash is an override: while it's active we ignore gravity/steering and just fly.
	_tick_dash(delta)
	if double_jump_timer > 0.0:
		double_jump_timer -= delta
	if is_dashing:
		# Keep remembering jump presses during the dash so a dash-then-jump
		# chain is not lost, and so a dash can end on the floor and jump.
		if Input.is_action_just_pressed("jump"):
			jump_buffer_timer = jump_buffer
		_update_animation()
		move_and_slide()
		return

	_apply_gravity(delta)
	_handle_wall_slide(delta)
	_handle_jump(delta)
	_handle_horizontal(delta)
	_try_start_dash()
	_update_animation()
	move_and_slide()


func _apply_gravity(delta):
	if not is_on_floor():
		var mult = rise_gravity_mult if velocity.y < 0.0 else fall_gravity_mult
		if absf(velocity.y) < apex_speed_threshold:
			mult *= apex_gravity_mult
		velocity.y += base_gravity * mult * delta
		velocity.y = min(velocity.y, max_fall_speed)


# The jump chain, in priority order: WALL jump > ground jump > air (double) jump.
func _handle_jump(delta):
	# On the floor, refill both the coyote grace and the air-jump counter.
	if is_on_floor():
		coyote_timer = coyote_time
		air_jumps_left = max_air_jumps
	else:
		coyote_timer = max(coyote_timer - delta, 0.0)

	# The jump key also aims a dash upward, so jump + dash must not also spend a
	# jump. This only applies when the dash would really fire - if it is on
	# cooldown or already used up, the press still has to jump.
	var aiming_up_dash = Input.is_action_just_pressed("dash") and _can_dash() \
		and (Input.is_action_pressed("jump") or Input.is_action_pressed("move_up"))
	if Input.is_action_just_pressed("jump") and not aiming_up_dash:
		jump_buffer_timer = jump_buffer
	else:
		jump_buffer_timer = max(jump_buffer_timer - delta, 0.0)

	# A buffered press while hugging a wall in mid-air = a wall jump (highest priority).
	if jump_buffer_timer > 0.0 and is_on_wall_only() and not is_on_floor():
		_do_wall_jump()
		jump_buffer_timer = 0.0
	# A buffered press + coyote grace = a normal ground jump.
	elif jump_buffer_timer > 0.0 and coyote_timer > 0.0:
		velocity.y = jump_velocity
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		can_cut_jump = true
	# Otherwise spend an air jump (the double jump).
	elif jump_buffer_timer > 0.0 and air_jumps_left > 0:
		velocity.y = double_jump_velocity
		air_jumps_left -= 1
		double_jump_timer = 0.45   # show the double-jump flip animation
		jump_buffer_timer = 0.0
		can_cut_jump = true

	# Variable jump height: let go early for a shorter hop. Only a jump can be
	# cut this way - letting go of the jump key after an up-dash must not kill
	# the lift the dash left behind.
	if Input.is_action_just_released("jump") and velocity.y < 0.0 and can_cut_jump:
		velocity.y *= jump_cut
		can_cut_jump = false
	if velocity.y >= 0.0:
		can_cut_jump = false


# Kick off a wall: shove away + up, refresh the air jump AND the dash so wall play
# chains, and lock steering briefly so the kick reads as committed.
func _do_wall_jump():
	var wall_normal = get_wall_normal()
	velocity.x = wall_normal.x * wall_jump_push
	velocity.y = wall_jump_velocity
	wall_jump_lock_timer = wall_jump_lock
	can_cut_jump = true
	air_jumps_left = max_air_jumps   # give the double jump back after a wall jump
	can_dash = true                  # ...and the dash, so wall play stays expressive
	animated_sprite.flip_h = wall_normal.x > 0.0


# Hug a wall in the air while pressing into it to slide down slowly instead of
# free-falling. That is the setup that makes a wall jump feel intentional.
func _handle_wall_slide(delta):
	is_wall_sliding = false
	if is_on_floor() or not is_on_wall_only() or velocity.y <= 0.0:
		return
	var direction = Input.get_axis("move_left", "move_right")
	var wall_normal = get_wall_normal()
	# Only slide if you're actively pushing TOWARD the wall.
	if direction != 0.0 and signf(direction) == -signf(wall_normal.x):
		velocity.y = minf(velocity.y, wall_slide_speed)
		is_wall_sliding = true
		animated_sprite.flip_h = wall_normal.x < 0.0


# Counts the dash + cooldown timers, drives the dash velocity while it's active,
# and refreshes the dash whenever you're on the ground (one dash per airtime).
func _tick_dash(delta):
	if dash_cooldown_timer > 0.0:
		dash_cooldown_timer -= delta
	if is_dashing:
		dash_timer -= delta
		# dash_dir is a unit vector, so a diagonal dash covers the same distance
		# as a straight one - it just splits the speed between both axes.
		velocity = dash_dir * dash_speed
		if dash_timer <= 0.0:
			is_dashing = false
			_end_dash()
	if is_on_floor():
		can_dash = true


# Ease out of the dash: the horizontal part settles into a normal run, and an
# upward dash keeps a little lift so it does not stop dead in mid-air.
func _end_dash():
	velocity.x = signf(dash_dir.x) * speed if dash_dir.x != 0.0 else 0.0
	if dash_dir.y < 0.0:
		velocity.y = dash_dir.y * dash_speed * dash_end_speed_mult
	else:
		velocity.y = 0.0


# The 8 dash directions, indexed by 45-degree sector starting from "right" and
# going clockwise on screen (+Y is down). A lookup table instead of
# Vector2.from_angle keeps the axes exactly 0 / +-1, so a straight up or down
# dash never picks up a stray sideways speed from float rounding. The diagonals
# are unit vectors (1/sqrt(2) = 0.70710678), so every dash covers the same
# distance whichever way it points.
const DASH_DIRECTIONS: Array[Vector2] = [
	Vector2(1, 0),
	Vector2(0.70710678, 0.70710678),
	Vector2(0, 1),
	Vector2(-0.70710678, 0.70710678),
	Vector2(-1, 0),
	Vector2(-0.70710678, -0.70710678),
	Vector2(0, -1),
	Vector2(0.70710678, -0.70710678),
]

# The direction a dash should go: the held direction snapped to the nearest 45
# degrees (so a stick or a slightly-off key press still gives a clean 8-way
# dash), or the way you are facing when nothing is held. The jump key counts as
# "up" here, so jump + dash aims upward just like up + dash does.
func _get_dash_direction() -> Vector2:
	var input_vector = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if Input.is_action_pressed("jump"):
		input_vector.y -= 1.0
	if input_vector.length() < 0.3:
		return Vector2(1.0 if animated_sprite.flip_h else -1.0, 0.0)
	# get_vector already applies the deadzone; rounding the angle to a 45-degree
	# sector is what turns "somewhere up-right" into exactly one of the 8.
	var sector = roundi(input_vector.angle() / (PI / 4.0))
	return DASH_DIRECTIONS[posmod(sector, 8)]


# How long the current dash has been running. INF when no dash is active, so a
# plain comparison answers "is the dash still in its opening frames?".
func dash_elapsed() -> float:
	if not is_dashing:
		return INF
	return dash_duration - dash_timer


# Whether a dash would actually fire right now. A dash may only take over the
# opening moments of an attack; once the swing is past its window the dash press
# is swallowed outright (no dash, and therefore no thrust either).
func _can_dash() -> bool:
	if is_dashing or not can_dash or dash_cooldown_timer > 0.0:
		return false
	var attack := get_node_or_null("BasicAttack") as BasicAttack
	return attack == null or attack.allows_dash()


# Fire a dash on input if one's available. Dashes in the held direction (all 8
# of them), or the way you're facing if you're not steering.
func _try_start_dash():
	if not Input.is_action_just_pressed("dash"):
		return
	if not _can_dash():
		return
	dash_dir = _get_dash_direction()
	# You cannot dash into the floor you are standing on, so drop the downward
	# part. Same for an upward floor dash when it is switched off.
	if is_on_floor():
		if dash_dir.y > 0.0 or (dash_dir.y < 0.0 and not allow_ground_up_dash):
			dash_dir.y = 0.0
		if dash_dir == Vector2.ZERO:
			dash_dir = Vector2(1.0 if animated_sprite.flip_h else -1.0, 0.0)
		dash_dir = dash_dir.normalized()
	dash_sequence += 1
	is_dashing = true
	is_wall_sliding = false
	can_cut_jump = false   # the dash owns the vertical speed from here on
	dash_timer = dash_duration
	dash_cooldown_timer = dash_cooldown
	can_dash = false
	# Only turn the sprite when the dash actually has a sideways component.
	if dash_dir.x != 0.0:
		animated_sprite.flip_h = dash_dir.x > 0.0
	dash_started.emit(dash_dir)


func _handle_horizontal(delta):
	# Just after a wall jump, ignore steering for a beat so the kick is committed.
	if wall_jump_lock_timer > 0.0:
		wall_jump_lock_timer -= delta
		animated_sprite.flip_h = velocity.x > 0.0
		return

	var direction = Input.get_axis("move_left", "move_right")
	if direction != 0.0:
		var accel = acceleration if is_on_floor() else acceleration * 0.7
		velocity.x = move_toward(velocity.x, direction * speed, accel * delta)
		animated_sprite.flip_h = direction > 0.0
	else:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)


func _update_animation():
	return
	# A dash owns the sprite if the project has a "dash" animation for it.
	if is_dashing and animated_sprite.sprite_frames.has_animation("dash"):
		animated_sprite.play("dash")
	# Clinging to a wall takes priority - show the wall-cling pose.
	elif is_wall_sliding:
		animated_sprite.play("wall_jump")
	elif not is_on_floor():
		if double_jump_timer > 0.0:
			animated_sprite.play("double_jump")
		elif velocity.y < 0.0:
			animated_sprite.play("jump")
		else:
			animated_sprite.play("fall")
	elif abs(velocity.x) > 10.0:
		animated_sprite.play("run")
	else:
		animated_sprite.play("idle")


# Shared combat/level interface: an airborne hit refreshes movement resources.
func apply_bounce(bounce_velocity: Vector2, reset_air_actions: bool = true) -> void:
	if is_dashing:
		is_dashing = false
	velocity = bounce_velocity
	can_cut_jump = false
	if reset_air_actions:
		air_jumps_left = max_air_jumps
		can_dash = true
		dash_cooldown_timer = 0.0
