extends "res://ui/world.gd"


func _ready() -> void:
	super._ready()

	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		if enemy is EnemyBase and $Enemies.is_ancestor_of(enemy):
			enemies_remaining += 1
			enemy.died.connect(_on_opponent_died, CONNECT_ONE_SHOT)
			enemy.tree_exiting.connect(_on_placed_enemy_exiting.bind(enemy), CONNECT_ONE_SHOT)


func _on_placed_enemy_exiting(enemy: EnemyBase) -> void:
	# 古剑可能自行离场，这种情况只更新剩余敌人数量。
	if enemy.is_queued_for_deletion() and enemy.state != EnemyBase.State.DEAD:
		enemies_remaining -= 1
		_opponent_defeated = enemies_remaining == 0
		_queue_result()
