extends Node

signal attack_pressed_during_hitstop

@export var hitstop_enabled: bool = true
@export var screen_shake_enabled: bool = true

var hitstop_remaining: float = 0.0
var shake_remaining: float = 0.0
var _owns_pause: bool = false
var _camera: Camera2D
var _camera_base_offset := Vector2.ZERO
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _shake_clock: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func hitstop(duration: float = 0.035) -> void:
	if not hitstop_enabled or duration <= 0.0:
		return
	# Do not take ownership of a pause initiated by a menu or another system.
	if get_tree().paused and not _owns_pause:
		return
	hitstop_remaining = maxf(hitstop_remaining, duration)
	_owns_pause = true
	get_tree().paused = true


func shake(intensity: float = 1.2, duration: float = 0.1) -> void:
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


func _input(event: InputEvent) -> void:
	# SceneTree pause freezes actors, animations and GPU particles, but a brief
	# hitstop must not swallow attack presses that fall inside the buffer window.
	if _owns_pause and event.is_action_pressed("attack") and not event.is_echo():
		attack_pressed_during_hitstop.emit()


func _process(delta: float) -> void:
	if _owns_pause:
		hitstop_remaining = maxf(0.0, hitstop_remaining - delta)
		if hitstop_remaining <= 0.0:
			_owns_pause = false
			get_tree().paused = false
	if shake_remaining > 0.0:
		shake_remaining = maxf(0.0, shake_remaining - delta)
		_shake_clock += delta
		if is_instance_valid(_camera):
			var envelope := pow(shake_remaining / _shake_duration, 2.0)
			_camera.offset = _camera_base_offset + Vector2(sin(_shake_clock * 140.0),
				cos(_shake_clock * 173.0)) * _shake_strength * envelope
			_camera.force_update_scroll()
		if shake_remaining <= 0.0:
			_restore_camera()


func _restore_camera() -> void:
	if is_instance_valid(_camera):
		_camera.offset = _camera_base_offset
		_camera.force_update_scroll()
	_camera = null
	_shake_strength = 0.0


func _exit_tree() -> void:
	_restore_camera()
	if _owns_pause:
		get_tree().paused = false
