class_name Hurtbox
extends Area2D

signal damaged(attack_data: AttackData, attacker: Node2D, hit_pos: Vector2)
signal parried(attack_data: AttackData, attacker: Node2D, hit_pos: Vector2)

## 贴着地形的小型矩形受击区可以用露出的边缘判定命中。
@export var check_exposed_edges := false

var owner_actor: Node2D
var is_parrying: bool = false
var is_invincible: bool = false
## 可互杀的近战角色可登记当前武器，用于检测两边同时命中但武器没有相撞的情况。
var trade_weapon: Area2D
var accepts_hit: Callable
var impact_direction := Vector2.ZERO
var last_hit_source: Hitbox


func receive_hit(data: AttackData, attacker: Node2D, hit_pos: Vector2, direction := Vector2.ZERO,
		source: Hitbox = null) -> bool:
	if is_invincible or data == null or attacker == owner_actor:
		return false
	if accepts_hit.is_valid() and not accepts_hit.call(data, attacker, direction):
		if source != null:
			source.attack_blocked.emit(self, hit_pos)
		return false
	impact_direction = direction
	last_hit_source = source
	if is_parrying and data.is_parryable:
		# 成功不消耗弹反窗口，余下有效时间内仍可接住其他攻击。
		parried.emit(data, attacker, hit_pos)
		return false
	damaged.emit(data, attacker, hit_pos)
	return true


func parry_overlapping_attacks() -> void:
	if not is_parrying or is_invincible:
		return
	var shape_node := get_node("CollisionShape2D") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape_node.shape
	query.transform = shape_node.global_transform
	query.collision_mask = 0xFFFFFFFF
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.exclude = [get_rid()]
	for result in get_world_2d().direct_space_state.intersect_shape(query, 128):
		var attack := result.collider as Hitbox
		if attack != null and attack.active and attack.owner_actor != owner_actor:
			# 反向核对武器实际判定，保留方向与地形阻挡规则。
			if attack._combat_overlaps().has(self):
				attack.parry_by(self)
	# 刀刃可能在身外，并未出现在上面的区域查询里。
	for attack: Hitbox in get_tree().get_nodes_in_group(Hitbox.MELEE_BODY_GROUP):
		if attack.active and attack.owner_actor != owner_actor and attack.body_hits(self):
			attack.parry_by(self)
