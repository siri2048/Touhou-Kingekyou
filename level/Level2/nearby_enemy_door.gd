extends Node2D

const FollowCamera := preload("res://ui/vertical_follow_camera.gd")
const DOOR_RANGE := Rect2(-52, -80, 104, 88)
const TRANSITION_DURATION := 1.0

@export var arrival: Marker2D
@export_range(32.0, 2048.0, 16.0, "suffix:px") var enemy_clear_radius := 480.0

@onready var _player: CharacterBody2D = $"../Player"
@onready var _player_body: CollisionShape2D = $"../Player/PhysicsBox"
@onready var _basic_attack: BasicAttack = $"../Player/BasicAttack"
@onready var _camera: FollowCamera = $"../Camera2D"
@onready var _keycap: Panel = $Keycap
@onready var _iris: ColorRect = $DoorTransition/Iris

var _transition_active := false


func _exit_tree() -> void:
	if _transition_active:
		get_tree().paused = false


func _process(_delta: float) -> void:
	_keycap.visible = _can_use()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"restart") and _can_use():
		get_viewport().set_input_as_handled()
		_play_transition()


func _can_use() -> bool:
	return not _transition_active and is_instance_valid(arrival) \
		and not _player.is_dead and not _camera.is_free_camera \
		and DOOR_RANGE.has_point(to_local(_player.global_position)) \
		and not _has_living_enemy_nearby()


func _has_living_enemy_nearby() -> bool:
	var radius_squared := enemy_clear_radius * enemy_clear_radius
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		if enemy is EnemyBase and not enemy is DummyEnemy \
				and enemy.state != EnemyBase.State.DEAD and not enemy.is_queued_for_deletion() \
				and global_position.distance_squared_to(enemy.global_position) <= radius_squared:
			return true
	return false


func _play_transition() -> void:
	_transition_active = true
	_keycap.hide()
	get_tree().paused = true
	_set_iris_opening(1.0)
	_iris.show()
	await _tween_opening(1.0, 0.0).finished
	# 先绘制一帧全黑，再传送。
	await get_tree().process_frame
	_teleport_player()
	await _tween_opening(0.0, 1.0).finished
	_iris.hide()
	_transition_active = false
	get_tree().paused = false


func _teleport_player() -> void:
	get_node("/root/Juice").reset_feedback()
	_basic_attack.cancel_attack()
	_player.is_dashing = false
	_player.dash_timer = 0.0
	_player.dash_buffer_timer = 0.0
	_player.velocity = Vector2.ZERO
	_player.global_position = arrival.global_position
	_player.reset_physics_interpolation()
	_camera._snap_follow_y()
	_camera.reset_smoothing()
	_camera.reset_physics_interpolation()
	_camera.force_update_scroll()


func _tween_opening(from_opening: float, to_opening: float) -> Tween:
	var tween := _iris.create_tween().set_ignore_time_scale(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_set_iris_opening, from_opening, to_opening, TRANSITION_DURATION)
	return tween


func _set_iris_opening(opening: float) -> void:
	var viewport_rect := get_viewport_rect()
	var body_center := _player_body.get_global_transform_with_canvas().origin
	var material := _iris.material as ShaderMaterial
	material.set_shader_parameter(&"center_uv", (body_center - viewport_rect.position) / viewport_rect.size)
	material.set_shader_parameter(&"opening", opening)
