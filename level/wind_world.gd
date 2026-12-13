extends "res://ui/world.gd"

const SpawnMarker := preload("res://level/shared/enemy_spawn_marker.gd")
const SpawnRegion := preload("res://level/shared/enemy_spawn_region.gd")

@onready var _boss_spawn := get_node_or_null(^"Enemies/KisumeBossSpawn") as SpawnMarker

var _spawn_markers: Array[SpawnMarker] = []
var _spawn_region := SpawnRegion.new()


func _ready() -> void:
	super._ready()
	for container in [$Enemies, $Enemies2, $Enemies3]:
		_spawn_region.register(container)
	_spawn_markers = _spawn_region.markers


func _process(_delta: float) -> void:
	if not _player.is_dead:
		_spawn_region.update(_player)


func spawn_boss_near_player() -> void:
	if _boss_spawn != null:
		_spawn_region.update_at_arrival(_boss_spawn, _player)


func has_pending_enemy_near(point: Vector2, radius_squared: float) -> bool:
	for marker in _spawn_region.pending:
		if marker.enemy_scene == RUIN_HAZARD and marker.enemy_kind != Ruin.SPIDER:
			continue
		if point.distance_squared_to(marker.global_position) <= radius_squared:
			return true
	return false


func _saved_enemy_progress() -> PackedStringArray:
	var defeated := PackedStringArray()
	for marker in _spawn_markers:
		if marker.defeated:
			defeated.append(str(get_path_to(marker)))
	return defeated


func _restore_enemy_progress(defeated: PackedStringArray) -> void:
	for marker in _spawn_markers:
		marker.restore_defeated(str(get_path_to(marker)) in defeated)
