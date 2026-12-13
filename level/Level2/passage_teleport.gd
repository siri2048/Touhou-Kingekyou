extends Node2D

const FollowCamera := preload("res://ui/vertical_follow_camera.gd")
const TeleportTransition := preload("teleport_transition.gd")
const TILE_SIZE := 32.0

@onready var _player: CharacterBody2D = $"../Player"
@onready var _player_body: CollisionShape2D = $"../Player/PhysicsBox"
@onready var _camera: FollowCamera = $"../Camera2D"
@onready var _upper_trigger: ReferenceRect = $UpperTrigger
@onready var _lower_trigger: ReferenceRect = $LowerTrigger
@onready var _fade: ColorRect = $Transition/Fade

var _transition_active := false
var _arrival_trigger: ReferenceRect


func _exit_tree() -> void:
	if _transition_active:
		get_tree().paused = false


func _physics_process(_delta: float) -> void:
	if _transition_active or _player.is_dead or _camera.is_free_camera:
		return
	var body_bounds: Rect2 = _player_body.global_transform * _player_body.shape.get_rect()
	if _arrival_trigger != null:
		# 落点相隔一格。主角碰撞体仍可能擦到触发区，完全离开后才允许折返。
		if _arrival_trigger.get_global_rect().intersects(body_bounds, true):
			return
		_arrival_trigger = null
	if _upper_trigger.get_global_rect().intersects(body_bounds, true):
		_play_transition(_lower_trigger, TILE_SIZE)
	elif _lower_trigger.get_global_rect().intersects(body_bounds, true):
		_play_transition(_upper_trigger, -TILE_SIZE)


func _play_transition(destination: ReferenceRect, vertical_offset: float) -> void:
	_transition_active = true
	_arrival_trigger = destination
	get_tree().paused = true
	_set_opening(1.0)
	_fade.show()
	await TeleportTransition.tween_opening(_fade, _set_opening, 1.0, 0.0).finished
	await get_tree().process_frame
	var arrival := destination.get_global_rect().get_center() + Vector2(0.0, vertical_offset)
	var body_offset := _player_body.global_position - _player.global_position
	TeleportTransition.move_player(_player, _camera, arrival - body_offset)
	await TeleportTransition.tween_opening(_fade, _set_opening, 0.0, 1.0).finished
	_fade.hide()
	_transition_active = false
	get_tree().paused = false


func _set_opening(opening: float) -> void:
	_fade.color.a = 1.0 - opening
