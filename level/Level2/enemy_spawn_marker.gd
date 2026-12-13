extends Marker2D
## Lightweight placement marker; only nearby enemies are instantiated.

@export var enemy_scene: PackedScene
@export var enemy_kind := 0
@export_range(0.5, 5.0, 0.25) var spawn_screens := 2.0
@export_range(0.5, 6.0, 0.25) var despawn_screens := 2.5

var defeated := false
var enemy: EnemyBase
var _expired := false


func update_spawn(player: Node2D, screen_size: Vector2) -> void:
	if defeated or enemy_scene == null:
		return
	var spawn_distance := ((global_position - player.global_position) / screen_size).length_squared()
	var spawn_limit := spawn_screens * spawn_screens
	var unload_limit := maxf(spawn_screens, despawn_screens) ** 2
	if is_instance_valid(enemy):
		if enemy.state == EnemyBase.State.DEAD or enemy.is_queued_for_deletion():
			return
		var distance := ((enemy.global_position - player.global_position) / screen_size).length_squared()
		if distance >= unload_limit and spawn_distance >= unload_limit:
			var old := enemy
			enemy = null
			old.queue_free()
		return
	if _expired:
		# A timed-out wisp rearms only after the player leaves its region.
		if spawn_distance >= unload_limit:
			_expired = false
		return
	if spawn_distance <= spawn_limit:
		enemy = enemy_scene.instantiate() as EnemyBase
		if "kind" in enemy:
			enemy.kind = enemy_kind
		enemy.died.connect(_mark_defeated)
		enemy.tree_exiting.connect(_on_enemy_exiting.bind(enemy))
		add_child(enemy)


func _mark_defeated() -> void:
	defeated = true


func _on_enemy_exiting(instance: EnemyBase) -> void:
	if enemy == instance:
		_expired = not defeated
		enemy = null
