extends Marker2D
## 第二关的轻量敌人放置点。实例只在玩家附近存在。

@export var enemy_scene: PackedScene
@export var enemy_kind := 0

var defeated := false
var enemy: EnemyBase


func update_spawn(player: Node2D, screen_size: Vector2) -> void:
	if defeated or enemy_scene == null:
		return
	var spawn_distance := ((global_position - player.global_position) / screen_size).length_squared()
	if is_instance_valid(enemy):
		if enemy.state == EnemyBase.State.DEAD or enemy.is_queued_for_deletion():
			return
		var distance := ((enemy.global_position - player.global_position) / screen_size).length_squared()
		if distance >= 9.0 and spawn_distance >= 4.0:
			var old := enemy
			enemy = null
			old.queue_free()
	elif spawn_distance <= 4.0:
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
		# Natural expiry (e.g. cyan wisp) is also permanent for this run.
		defeated = true
		enemy = null
