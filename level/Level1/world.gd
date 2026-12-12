extends "res://ui/world.gd"

const RoomCamera := preload("room_camera.gd")
const EXIT_MAP := preload("exit_map.tscn")
const KEYCAP_SCRIPT := preload("res://ui/keycap_icon.gd")
const DOOR_RANGE := Rect2(-52, -80, 104, 88)
const TRANSITION_DURATION := 1.0

@export var door_guards: Array[EnemyBase]
@export var exit_door_guards: Array[EnemyBase]

@onready var _door: Node2D = $GuardedDoor
@onready var _door_prompt: Panel = $GuardedDoor/Keycap
@onready var _door_arrival: Marker2D = $GuardedDoorArrival
@onready var _exit_door: Node2D = $ExitDoor
@onready var _exit_door_prompt: Panel = $ExitDoor/Keycap
@onready var _camera: RoomCamera = $Camera2D
@onready var _basic_attack: BasicAttack = $Player/BasicAttack
@onready var _player_body: CollisionShape2D = $Player/PhysicsBox
@onready var _door_iris: ColorRect = $DoorTransition/Iris
@onready var _door_iris_material: ShaderMaterial = _door_iris.material
@onready var _passage_fade: ColorRect = $DoorTransition/PassageFade
@onready var _upper_passage: ReferenceRect = $UpperPassageTrigger
@onready var _lower_passage: ReferenceRect = $LowerPassageTrigger
@onready var _upper_arrival: Marker2D = $UpperPassageArrival
@onready var _lower_arrival: Marker2D = $LowerPassageArrival

var _door_guards_remaining: int
var _exit_door_guards_remaining: int
var _transition_active := false
var _defeated_enemies := PackedStringArray()


func _ready() -> void:
	super._ready()
	_duel_hud.enable_level_navigation()
	var left_hud := $ScreenLayout/Columns/LeftHUD/Contents
	var return_hint := left_hud.get_node(^"Keys/LevelSelect") as Control
	return_hint.reparent(left_hud, false)
	left_hud.move_child(return_hint, 0)
	var empty_style := StyleBoxEmpty.new()
	for prompt in [_door_prompt, _exit_door_prompt]:
		prompt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		prompt.add_theme_stylebox_override(&"panel", empty_style)
		var key_label := prompt.get_node_or_null(^"Key") as Label
		if key_label != null:
			key_label.hide()
		if prompt.get_node_or_null(^"KeycapIcon") == null:
			var icon := KEYCAP_SCRIPT.make("R", 1.0, 1.6)
			icon.name = "KeycapIcon"
			icon.use_parent_material = true
			icon.position = (prompt.size - icon.custom_minimum_size) * 0.5
			prompt.add_child(icon)

	_door_guards_remaining = door_guards.size()
	for guard in door_guards:
		guard.died.connect(_on_door_guard_died, CONNECT_ONE_SHOT)
	_exit_door_guards_remaining = exit_door_guards.size()
	for guard in exit_door_guards:
		guard.died.connect(_on_exit_door_guard_died, CONNECT_ONE_SHOT)

	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		if enemy is EnemyBase and $Enemies.is_ancestor_of(enemy):
			enemies_remaining += 1
			enemy.died.connect(_on_placed_enemy_died.bind(enemy), CONNECT_ONE_SHOT)
			enemy.tree_exiting.connect(_on_placed_enemy_exiting.bind(enemy), CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	if _transition_active:
		get_tree().paused = false


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo
			and event.physical_keycode == KEY_R):
		return
	if _can_use_door():
		get_viewport().set_input_as_handled()
		_play_transition(_door_arrival, _door_iris, _set_iris_opening)
	elif _can_use_guarded_door(_exit_door, _exit_door_guards_remaining):
		get_viewport().set_input_as_handled()
		_play_exit_transition()


func _process(_delta: float) -> void:
	_door_prompt.visible = _can_use_door()
	_exit_door_prompt.visible = _can_use_guarded_door(_exit_door, _exit_door_guards_remaining)
	if _transition_active or _player.is_dead or _camera.is_free_camera:
		return

	var player_center := _player_body.global_position
	if _upper_passage.get_global_rect().has_point(player_center):
		_play_transition(_lower_arrival, _passage_fade, _set_fade_opening)
	elif _lower_passage.get_global_rect().has_point(player_center):
		_play_transition(_upper_arrival, _passage_fade, _set_fade_opening)


func _on_door_guard_died() -> void:
	_door_guards_remaining -= 1


func _on_exit_door_guard_died() -> void:
	_exit_door_guards_remaining -= 1


func _can_use_door() -> bool:
	return _can_use_guarded_door(_door, _door_guards_remaining)


func _can_use_guarded_door(door: Node2D, guards_remaining: int) -> bool:
	return not _transition_active and guards_remaining == 0 \
		and not _player.is_dead and not _camera.is_free_camera \
		and DOOR_RANGE.has_point(door.to_local(_player.global_position))


func _play_transition(arrival: Marker2D, overlay: ColorRect, set_opening: Callable) -> void:
	await _cover_screen(overlay, set_opening)
	_teleport_player(arrival.global_position)
	await _reveal_screen(overlay, set_opening)


func _play_exit_transition() -> void:
	await _cover_screen(_door_iris, _set_iris_opening)
	get_node("/root/Juice").reset_feedback()
	var result := get_tree().change_scene_to_packed(EXIT_MAP)
	if result != OK:
		push_error("Could not open the level map: %s" % error_string(result))
		await _reveal_screen(_door_iris, _set_iris_opening)


func _cover_screen(overlay: ColorRect, set_opening: Callable) -> void:
	_transition_active = true
	_door_prompt.hide()
	_exit_door_prompt.hide()
	get_tree().paused = true

	set_opening.call(1.0)
	overlay.show()
	await _tween_transition(overlay, set_opening, 1.0, 0.0).finished
	# 先绘制一帧全黑，再传送或切换场景。
	await get_tree().process_frame


func _reveal_screen(overlay: ColorRect, set_opening: Callable) -> void:
	set_opening.call(0.0)
	await _tween_transition(overlay, set_opening, 0.0, 1.0).finished

	overlay.hide()
	_transition_active = false
	get_tree().paused = false


func _tween_transition(overlay: ColorRect, set_opening: Callable, from_opening: float, to_opening: float) -> Tween:
	var tween := overlay.create_tween().set_ignore_time_scale(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(set_opening, from_opening, to_opening, TRANSITION_DURATION)
	return tween


func _set_iris_opening(opening: float) -> void:
	var viewport_rect := get_viewport_rect()
	var body_center := _player_body.get_global_transform_with_canvas().origin
	_door_iris_material.set_shader_parameter(&"center_uv", (body_center - viewport_rect.position) / viewport_rect.size)
	_door_iris_material.set_shader_parameter(&"opening", opening)


func _set_fade_opening(opening: float) -> void:
	_passage_fade.color.a = 1.0 - opening


func _teleport_player(destination: Vector2) -> void:
	get_node("/root/Juice").reset_feedback()
	_basic_attack.cancel_attack()
	_player.is_dashing = false
	_player.dash_timer = 0.0
	_player.dash_buffer_timer = 0.0
	_player.velocity = Vector2.ZERO
	_player.global_position = destination
	_player.reset_physics_interpolation()
	_camera.snap_follow_center()


func _on_placed_enemy_exiting(enemy: EnemyBase) -> void:
	# 古剑可能自行离场，这种情况只更新剩余敌人数量。
	if enemy.is_queued_for_deletion() and enemy.state != EnemyBase.State.DEAD:
		_defeated_enemies.append(String(get_path_to(enemy)))
		enemies_remaining -= 1
		_opponent_defeated = enemies_remaining == 0
		_queue_result()


func _on_placed_enemy_died(enemy: EnemyBase) -> void:
	_defeated_enemies.append(String(get_path_to(enemy)))
	_on_opponent_died()


func _saved_enemy_progress() -> PackedStringArray:
	return _defeated_enemies.duplicate()


func _restore_enemy_progress(defeated: PackedStringArray) -> void:
	_defeated_enemies = defeated.duplicate()
	for enemy in $Enemies.get_children():
		if not (enemy is EnemyBase and String(get_path_to(enemy)) in defeated):
			continue
		if enemy in door_guards:
			_door_guards_remaining -= 1
			door_guards.erase(enemy)
		if enemy in exit_door_guards:
			_exit_door_guards_remaining -= 1
			exit_door_guards.erase(enemy)
		enemies_remaining -= 1
		$Enemies.remove_child(enemy)
		enemy.queue_free()
	_opponent_defeated = enemies_remaining == 0
