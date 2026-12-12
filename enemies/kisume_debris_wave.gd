class_name KisumeDebrisWave
extends Node2D

## 沿地面单向依次蹦出碎石的波浪控制器，直到抵达场景左右边界或撞墙为止。

signal rock_spawned(rock: Node2D)

const ROCK_SCRIPT := preload("res://enemies/kisume_debris.gd")
const TERRAIN_MASK := 1

var direction: float = 1.0
var source_boss: Node2D
var arena_rect: Rect2 = Rect2(-260.0, -300.0, 520.0, 300.0)
var origin_x: float = NAN
var max_travel_distance: float = 224.0
var step_distance: float = 32.0
var step_interval: float = 0.14
var base_hop_speed: float = 360.0
var reflected_damage: int = 5
var parry_debris_immunity_duration: float = 0.50

var _step_index: int = 0
var _timer: float = 0.0
var _current_x: float = 0.0
var _last_floor_y: float = 0.0
var _target_player: Node2D
var _finished: bool = false


func _ready() -> void:
	add_to_group(&"kisume_debris_waves")
	_target_player = get_tree().get_first_node_in_group(&"player") as Node2D
	_last_floor_y = global_position.y
	_current_x = global_position.x
	if is_nan(origin_x):
		origin_x = _current_x - signf(direction) * step_distance
	_spawn_next_rock()


func _physics_process(delta: float) -> void:
	if _finished:
		return
	var elapsed := delta * _time_rate()
	if elapsed <= 0.000001:
		return
	_timer += elapsed
	while _timer >= step_interval and not _finished:
		_timer -= step_interval
		_current_x += signf(direction) * step_distance
		_spawn_next_rock()


func _spawn_next_rock() -> void:
	if absf(_current_x - origin_x) > max_travel_distance + 0.01:
		_finish()
		return
	var min_x := arena_rect.position.x + 14.0
	var max_x := arena_rect.end.x - 14.0
	if _current_x < min_x or _current_x > max_x:
		_finish()
		return

	var space := get_world_2d().direct_space_state if is_inside_tree() else null
	if space != null:
		if _step_index > 0:
			var prev_x := _current_x - signf(direction) * step_distance
			var wall_ray := PhysicsRayQueryParameters2D.create(
				Vector2(prev_x, _last_floor_y - 12.0),
				Vector2(_current_x, _last_floor_y - 12.0),
				TERRAIN_MASK
			)
			if not space.intersect_ray(wall_ray).is_empty():
				_finish()
				return
		var floor_ray := PhysicsRayQueryParameters2D.create(
			Vector2(_current_x, _last_floor_y - 48.0),
			Vector2(_current_x, _last_floor_y + 72.0),
			TERRAIN_MASK
		)
		var hit := space.intersect_ray(floor_ray)
		if hit.is_empty():
			_finish()
			return
		_last_floor_y = hit.position.y

	var parent_node := get_parent()
	if parent_node == null:
		_finish()
		return

	var rock := Node2D.new()
	rock.set_script(ROCK_SCRIPT)
	rock.direction = signf(direction)
	if is_instance_valid(source_boss):
		rock.source_boss = source_boss
	else:
		source_boss = null
		rock.source_boss = null
	rock.reflected_damage = reflected_damage
	rock.parry_debris_immunity_duration = parry_debris_immunity_duration
	rock.hop_speed = base_hop_speed + sin(float(_step_index) * 0.85) * 28.0
	var world_pos := Vector2(_current_x, _last_floor_y)
	rock.position = parent_node.to_local(world_pos) if parent_node is Node2D else world_pos
	parent_node.add_child(rock)
	rock_spawned.emit(rock)
	_step_index += 1


func _finish() -> void:
	if _finished:
		return
	_finished = true
	queue_free()


func _time_rate() -> float:
	if is_instance_valid(_target_player):
		var arts := _target_player.get_node_or_null(^"TimeArts")
		if arts != null:
			return arts.rate_at(Vector2(_current_x, _last_floor_y))
	return 1.0
