extends RefCounted

const SpawnMarker := preload("enemy_spawn_marker.gd")
const CELL_SIZE := 768.0

var markers: Array[SpawnMarker] = []
var _cells: Dictionary[Vector2i, Array] = {}
var _tracked: Dictionary[SpawnMarker, bool] = {}
var _max_spawn_screens := 0.0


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
	var radius := screen * _max_spawn_screens
	var first := _cell_at(player.global_position - radius)
	var last := _cell_at(player.global_position + radius)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for marker: SpawnMarker in _cells.get(Vector2i(x, y), []):
				if not marker.defeated and not _tracked.has(marker):
					_update_marker(marker, player, screen)


func update_at_arrival(marker: SpawnMarker, player: Node2D) -> void:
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
