extends Node

# =====================================================================================
#  GAME FEEL: HITSTOP + SCREEN SHAKE + HITSTOP INPUT BUFFER
#
#  One global place that owns every freeze and every camera shove, so no caller has
#  to know how pausing works. Call these two methods and forget about it:
#
#    Juice.hitstop(0.035)                            # freeze everything for 35 ms
#    Juice.shake(2.0, 0.12, Vector2.RIGHT)           # shove the camera along an axis
#    Juice.shake(1.2, 0.1)                           # no axis: two-axis jitter
#
#  Requests stack the safe way: asking for a freeze while one is already running
#  extends it to the longer of the two instead of restarting or cutting it short,
#  so a dash tick can never shorten a heavy hit's freeze.
#
#  PAUSING EATS INPUT. A node's _physics_process does not run while the tree is
#  paused, so an attack pressed during a freeze would be lost - which is exactly
#  what used to turn intended dash-thrusts into plain dashes. So every tracked
#  action pressed while frozen is recorded here and delivered once, in order, on
#  `actions_flushed` the moment the freeze ends. Consumers listen to that signal
#  instead of polling Input during a freeze.
# =====================================================================================

## Emitted once when a freeze ends, with every action pressed during it (each
## action at most once). Consumers should turn these into their own buffered
## requests, not into "the key is still held".
signal actions_flushed(actions: Array)

## Actions buffered across a freeze. Anything the player can ask for while frozen.
const TRACKED_ACTIONS: Array[StringName] = [&"attack", &"dash", &"jump"]

@export var hitstop_enabled: bool = true
@export var screen_shake_enabled: bool = true

var hitstop_remaining: float = 0.0
var shake_remaining: float = 0.0

var _owns_pause: bool = false
var _buffered: Array[StringName] = []
## Last seen physical state of each tracked action. Edge detection instead of
## just_pressed because this runs in _process, while the press may have been
## registered during the physics step of the same frame.
var _held: Dictionary = {}

var _camera: Camera2D
var _camera_base_offset := Vector2.ZERO
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _shake_clock: float = 0.0
## Unit axis the camera is shoved along. ZERO means the old two-axis jitter.
var _shake_axis := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Poll input after every gameplay node has run this physics step. A dash
	# freezes the tree inside the player's own _physics_process, which means the
	# attack controller later in the tree never gets to read the key - so the
	# poll has to happen after that, or the press that started the freeze is lost.
	process_physics_priority = 100


# --- Hitstop -------------------------------------------------------------------

## Freezes the whole tree for `duration` seconds, holding any input pressed during
## the freeze until it ends. Returns false when the request was declined (disabled,
## no duration, or another system owns the pause).
func hitstop(duration: float = 0.035) -> bool:
	if not hitstop_enabled or duration <= 0.0:
		return false
	# Do not take ownership of a pause initiated by a menu or another system.
	if get_tree().paused and not _owns_pause:
		return false
	hitstop_remaining = maxf(hitstop_remaining, duration)
	_owns_pause = true
	get_tree().paused = true
	return true


func is_hitstopping() -> bool:
	return _owns_pause and hitstop_remaining > 0.0


# --- Screen shake --------------------------------------------------------------

## Shakes the camera. Pass a direction to shove it along that axis only, which
## is what a dash wants: the jolt reads as "you went that way". Without one the
## two-axis jitter is used, which suits a hit that has no direction.
func shake(intensity: float = 1.2, duration: float = 0.1,
		direction: Vector2 = Vector2.ZERO) -> void:
	if not screen_shake_enabled or intensity <= 0.0 or duration <= 0.0:
		return
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	if camera != _camera or shake_remaining <= 0.0:
		_restore_camera()
		_camera = camera
		_camera_base_offset = camera.offset
		_shake_clock = 0.0
	_shake_strength = maxf(_shake_strength, intensity)
	_shake_duration = maxf(shake_remaining, duration)
	shake_remaining = _shake_duration
	_shake_axis = direction.normalized() if direction != Vector2.ZERO else Vector2.ZERO


## Which axis the camera is currently being shoved along. ZERO = two-axis jitter.
func shake_axis() -> Vector2:
	return _shake_axis


# --- Frame loop ----------------------------------------------------------------

func _process(delta: float) -> void:
	_tick_hitstop(delta)
	_tick_shake(delta)


func _physics_process(_delta: float) -> void:
	_poll_actions()


func _tick_hitstop(delta: float) -> void:
	if not _owns_pause:
		return
	hitstop_remaining = maxf(0.0, hitstop_remaining - delta)
	if hitstop_remaining > 0.0:
		return
	_owns_pause = false
	get_tree().paused = false
	# The scene is live again, so hand back everything asked for while it was not.
	_flush_actions()


## Records presses that a freeze would otherwise swallow. Presses outside a freeze
## are left alone: those nodes are running and read Input themselves.
##
## This runs at the very end of the physics step, after the node that may have
## frozen the tree, so a press that arrived in this same step is still counted.
func _poll_actions() -> void:
	for action in TRACKED_ACTIONS:
		var held := Input.is_action_pressed(action)
		var was_held: bool = _held.get(action, false)
		var pressed_now := held and not was_held
		_held[action] = held
		if not _owns_pause:
			continue
		if not pressed_now and not Input.is_action_just_pressed(action):
			continue
		if not _buffered.has(action):
			_buffered.append(action)


func _flush_actions() -> void:
	if _buffered.is_empty():
		return
	var actions := _buffered.duplicate()
	_buffered.clear()
	actions_flushed.emit(actions)


func _tick_shake(delta: float) -> void:
	if shake_remaining <= 0.0:
		return
	shake_remaining = maxf(0.0, shake_remaining - delta)
	_shake_clock += delta
	if is_instance_valid(_camera):
		var envelope := pow(shake_remaining / _shake_duration, 2.0)
		var wave: Vector2
		if _shake_axis == Vector2.ZERO:
			wave = Vector2(sin(_shake_clock * 140.0), cos(_shake_clock * 173.0))
		else:
			# A single axis, so the shove follows the dash exactly.
			wave = _shake_axis * sin(_shake_clock * 130.0)
		_camera.offset = _camera_base_offset + wave * _shake_strength * envelope
		_camera.force_update_scroll()
	if shake_remaining <= 0.0:
		_restore_camera()


func _restore_camera() -> void:
	if is_instance_valid(_camera):
		_camera.offset = _camera_base_offset
		_camera.force_update_scroll()
	_camera = null
	_shake_strength = 0.0
	_shake_axis = Vector2.ZERO


func _exit_tree() -> void:
	_restore_camera()
	if _owns_pause:
		get_tree().paused = false
