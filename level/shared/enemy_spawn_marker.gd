extends Marker2D
## Lightweight placement marker; only nearby enemies are instantiated.

signal enemy_defeated

@export var enemy_scene: PackedScene
@export var enemy_kind := 0
@export_range(0.5, 5.0, 0.25) var spawn_screens := 2.0
@export_range(0.5, 6.0, 0.25) var despawn_screens := 2.5

var defeated := false
var enemy: EnemyBase
var spawn_as_sibling := false
var _expired := false


func needs_tracking() -> bool:
	return not defeated and (is_instance_valid(enemy) or _expired)


func can_spawn(center: Vector2, screen: Vector2) -> bool:
	return not defeated and enemy_scene != null and not needs_tracking() \
		and ((global_position - center) / screen).length_squared() <= spawn_screens * spawn_screens


func restore_defeated(value: bool) -> void:
	defeated = value
	if defeated and is_instance_valid(enemy):
		var old := enemy
		enemy = null
		old.queue_free()


func update_spawn(player: Node2D, screen_size: Vector2) -> void:
	if defeated or enemy_scene == null:
		return
	if needs_tracking():
		var unload_limit := maxf(spawn_screens, despawn_screens) ** 2
		if ((global_position - player.global_position) / screen_size).length_squared() < unload_limit:
			return
		if _expired:
			# 离开原区域后，超时消失的鬼火才允许重生。
			_expired = false
			return
		# Boss 登场后保留这一场战斗的血量和阶段。
		if enemy is KisumeBoss or enemy.state == EnemyBase.State.DEAD or enemy.is_queued_for_deletion():
			return
		var distance := ((enemy.global_position - player.global_position) / screen_size).length_squared()
		if distance >= unload_limit:
			var old := enemy
			enemy = null
			old.queue_free()
		return
	if can_spawn(player.global_position, screen_size):
		enemy = enemy_scene.instantiate() as EnemyBase
		if "kind" in enemy:
			enemy.kind = enemy_kind
		enemy.died.connect(_mark_defeated)
		enemy.tree_exiting.connect(_on_enemy_exiting.bind(enemy))
		if enemy is KisumeBoss or spawn_as_sibling:
			# Boss 特效使用敌人容器的坐标，保持与预摆时相同的父节点。
			enemy.transform = transform
			enemy.z_index += z_index
			get_parent().add_child(enemy)
		else:
			add_child(enemy)


func _mark_defeated() -> void:
	defeated = true
	enemy_defeated.emit()


func _on_enemy_exiting(instance: EnemyBase) -> void:
	if enemy == instance:
		_expired = not defeated
		enemy = null
