extends RefCounted

const SpawnMarker := preload("enemy_spawn_marker.gd")
const CELL_SIZE := 768.0
const MAX_SPAWNS_PER_FRAME := 4
const SPAWN_BUDGET_USEC := 1500

var markers: Array[SpawnMarker] = []
var pending: Array[SpawnMarker] = []
var _cells: Dictionary[Vector2i, Array] = {}
var _tracked: Dictionary[SpawnMarker, bool] = {}
var _max_spawn_screens := 0.0
var _last_position := Vector2.INF
var _last_size := Vector2.ZERO


func register(container: Node) -> void:
	for child in container.get_children():
		var marker := child as SpawnMarker
		if marker == null:
			continue
		markers.append(marker)
		var cell := _cell_at(marker.global_position)
		if not _cells.has(cell):
			_cells[cell] = []
		_cells[cell].append(marker)
		_max_spawn_screens = maxf(_max_spawn_screens, marker.spawn_screens)


func update(player: Node2D) -> void:
	var screen := _screen_size(player)
	# Active enemies can leave their original cell while pursuing the player.
	for marker in _tracked.keys():
		_update_marker(marker, player, screen)
	if player.global_position != _last_position or screen != _last_size:
		_queue_nearby(player.global_position, screen)
	var deadline := Time.get_ticks_usec() + SPAWN_BUDGET_USEC
	for i in mini(pending.size(), MAX_SPAWNS_PER_FRAME):
		_update_marker(pending.pop_back(), player, screen)
		if Time.get_ticks_usec() >= deadline:
			break


func _queue_nearby(center: Vector2, screen: Vector2) -> void:
	_last_position = center
	_last_size = screen
	pending.clear()
	var radius := screen * _max_spawn_screens
	var first := _cell_at(center - radius)
	var last := _cell_at(center + radius)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for marker: SpawnMarker in _cells.get(Vector2i(x, y), []):
				if not _tracked.has(marker) and marker.can_spawn(center, screen):
					pending.append(marker)
	# 从队尾取最近的点，传送或缩放后直接丢弃旧队列。
	pending.sort_custom(func(a: SpawnMarker, b: SpawnMarker) -> bool:
		return center.distance_squared_to(a.global_position) > center.distance_squared_to(b.global_position))


func update_at_arrival(marker: SpawnMarker, player: Node2D) -> void:
	pending.erase(marker)
	_update_marker(marker, player, _screen_size(player))


func _update_marker(marker: SpawnMarker, player: Node2D, screen: Vector2) -> void:
	marker.update_spawn(player, screen)
	if marker.needs_tracking():
		_tracked[marker] = true
	else:
		_tracked.erase(marker)


func _cell_at(point: Vector2) -> Vector2i:
	return Vector2i((point / CELL_SIZE).floor())


func _screen_size(player: Node2D) -> Vector2:
	var viewport := player.get_viewport()
	var size := viewport.get_visible_rect().size
	var frame := player.get_tree().get_first_node_in_group(&"playfield_frame") as Control
	if frame != null and frame.size.x > 0.0:
		size.x = frame.size.x
	var camera := viewport.get_camera_2d()
	if camera != null:
		size /= camera.zoom
	return size.max(Vector2.ONE)
