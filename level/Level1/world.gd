extends "res://ui/world.gd"

const RoomCamera := preload("room_camera.gd")
const DOOR_RANGE := Rect2(-52, -80, 104, 88)
const DOOR_IRIS_DURATION := 1.0

@export var door_guards: Array[EnemyBase]

@onready var _door: Node2D = $GuardedDoor
@onready var _door_prompt: Panel = $GuardedDoor/Keycap
@onready var _door_arrival: Marker2D = $GuardedDoorArrival
@onready var _camera: RoomCamera = $Camera2D
@onready var _basic_attack: BasicAttack = $Player/BasicAttack
@onready var _player_body: CollisionShape2D = $Player/PhysicsBox
@onready var _door_iris: ColorRect = $DoorTransition/Iris
@onready var _door_iris_material: ShaderMaterial = _door_iris.material

var _door_guards_remaining: int
var _door_transition_active := false


func _ready() -> void:
	super._ready()

	_door_guards_remaining = door_guards.size()
	for guard in door_guards:
		guard.died.connect(_on_door_guard_died, CONNECT_ONE_SHOT)

	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		if enemy is EnemyBase and $Enemies.is_ancestor_of(enemy):
			enemies_remaining += 1
			enemy.died.connect(_on_opponent_died, CONNECT_ONE_SHOT)
			enemy.tree_exiting.connect(_on_placed_enemy_exiting.bind(enemy), CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	if _door_transition_active:
		get_tree().paused = false


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_R and _can_use_door():
		get_viewport().set_input_as_handled()
		_play_door_transition()


func _process(_delta: float) -> void:
	_door_prompt.visible = _can_use_door()


func _on_door_guard_died() -> void:
	_door_guards_remaining -= 1


func _can_use_door() -> bool:
	return not _door_transition_active and _door_guards_remaining == 0 \
		and not _player.is_dead and not _camera.is_free_camera \
		and DOOR_RANGE.has_point(_door.to_local(_player.global_position))


func _play_door_transition() -> void:
	_door_transition_active = true
	_door_prompt.hide()
	get_tree().paused = true

	_set_iris_opening(1.0)
	_door_iris.show()
	await _tween_door_iris(1.0, 0.0).finished
	# 先绘制全黑的一帧，再把玩家和相机移到目标房间。
	await get_tree().process_frame
	_teleport_through_door()
	_set_iris_opening(0.0)
	await _tween_door_iris(0.0, 1.0).finished

	_door_iris.hide()
	_door_transition_active = false
	get_tree().paused = false


func _tween_door_iris(from_opening: float, to_opening: float) -> Tween:
	var tween := _door_iris.create_tween().set_ignore_time_scale(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_set_iris_opening, from_opening, to_opening, DOOR_IRIS_DURATION)
	return tween


func _set_iris_opening(opening: float) -> void:
	var viewport_rect := get_viewport_rect()
	var body_center := _player_body.get_global_transform_with_canvas().origin
	_door_iris_material.set_shader_parameter(&"center_uv", (body_center - viewport_rect.position) / viewport_rect.size)
	_door_iris_material.set_shader_parameter(&"opening", opening)


func _teleport_through_door() -> void:
	get_node("/root/Juice").reset_feedback()
	_basic_attack.cancel_attack()
	_player.is_dashing = false
	_player.dash_timer = 0.0
	_player.dash_buffer_timer = 0.0
	_player.velocity = Vector2.ZERO
	_player.global_position = _door_arrival.global_position
	_player.reset_physics_interpolation()
	_camera.snap_follow_center()


func _on_placed_enemy_exiting(enemy: EnemyBase) -> void:
	# 古剑可能自行离场，这种情况只更新剩余敌人数量。
	if enemy.is_queued_for_deletion() and enemy.state != EnemyBase.State.DEAD:
		enemies_remaining -= 1
		_opponent_defeated = enemies_remaining == 0
		_queue_result()
