extends "res://ui/world.gd"

const SpawnMarker := preload("enemy_spawn_marker.gd")

@onready var _boss_spawn := get_node_or_null(^"Enemies/KisumeBossSpawn") as SpawnMarker

var _spawn_markers: Array[SpawnMarker] = []


func _ready() -> void:
	super._ready()
	if _boss_spawn != null:
		_boss_spawn.enemy_defeated.connect(_on_kisume_defeated)
	for container in [$Enemies, $Enemies2, $Enemies3]:
		for child in container.get_children():
			if child is SpawnMarker:
				_spawn_markers.append(child)


func _process(_delta: float) -> void:
	if _player.is_dead:
		return
	var size := _spawn_screen_size()
	for marker in _spawn_markers:
		marker.update_spawn(_player, size)


func spawn_boss_near_player() -> void:
	if _boss_spawn != null:
		_boss_spawn.update_spawn(_player, _spawn_screen_size())


func _spawn_screen_size() -> Vector2:
	var size := get_viewport().get_visible_rect().size
	var frame := get_tree().get_first_node_in_group(&"playfield_frame") as Control
	if frame != null and frame.size.x > 0.0:
		size.x = frame.size.x
	var camera := get_viewport().get_camera_2d()
	if camera != null:
		size /= camera.zoom
	return size.max(Vector2.ONE)


func _saved_enemy_progress() -> PackedStringArray:
	var defeated := PackedStringArray()
	for marker in _spawn_markers:
		if marker.defeated:
			defeated.append(str(get_path_to(marker)))
	return defeated


func _restore_enemy_progress(defeated: PackedStringArray) -> void:
	for marker in _spawn_markers:
		marker.defeated = str(get_path_to(marker)) in defeated
		if marker.defeated and is_instance_valid(marker.enemy):
			var old := marker.enemy
			marker.enemy = null
			old.queue_free()
