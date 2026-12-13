extends "res://ui/world.gd"

const SpawnMarker := preload("res://level/shared/enemy_spawn_marker.gd")
const SpawnRegion := preload("res://level/shared/enemy_spawn_region.gd")
const ENDING_SCENE := "res://end_story/end_story.tscn"

@onready var _boss_spawn := get_node_or_null(^"Enemies/KisumeBossSpawn") as SpawnMarker

var _spawn_markers: Array[SpawnMarker] = []
var _spawn_region := SpawnRegion.new()
var _campaign_boss_defeated := false


func _ready() -> void:
	super._ready()
	if _boss_spawn != null:
		_boss_spawn.enemy_defeated.connect(_on_campaign_boss_defeated)
	for container in [$Enemies, $Enemies2, $Enemies3]:
		_spawn_region.register(container)
	_spawn_markers = _spawn_region.markers


func _process(_delta: float) -> void:
	if not _player.is_dead:
		_spawn_region.update(_player)


func spawn_boss_near_player() -> void:
	if _boss_spawn != null:
		_spawn_region.update_at_arrival(_boss_spawn, _player)


<<<<<<< HEAD
func _on_campaign_boss_defeated() -> void:
	_campaign_boss_defeated = true
	_on_kisume_defeated()


func _on_kisume_dialogue_finished() -> void:
	if not _campaign_boss_defeated:
		super._on_kisume_dialogue_finished()
		return

	var tree := get_tree()
	_level_completed = true
	get_node("/root/Juice").reset_feedback()
	var result := tree.change_scene_to_file(ENDING_SCENE)
	if result == OK:
		tree.paused = false
	else:
		_level_completed = false
		push_error("Could not open the ending story: %s" % error_string(result))
		super._on_kisume_dialogue_finished()
=======
func has_pending_enemy_near(point: Vector2, radius_squared: float) -> bool:
	for marker in _spawn_region.pending:
		if marker.enemy_scene == RUIN_HAZARD and marker.enemy_kind != Ruin.SPIDER:
			continue
		if point.distance_squared_to(marker.global_position) <= radius_squared:
			return true
	return false
>>>>>>> 97186e9fddfd5b927fc0be84ef7f5b1c85ac09a4


func _saved_enemy_progress() -> PackedStringArray:
	var defeated := PackedStringArray()
	for marker in _spawn_markers:
		if marker.defeated:
			defeated.append(str(get_path_to(marker)))
	return defeated


func _restore_enemy_progress(defeated: PackedStringArray) -> void:
	for marker in _spawn_markers:
		marker.restore_defeated(str(get_path_to(marker)) in defeated)
