class_name Hurtbox
extends Area2D

signal damaged(attack_data: AttackData, attacker: Node2D, hit_pos: Vector2)
signal parried(attack_data: AttackData, attacker: Node2D, hit_pos: Vector2)
signal invincibility_changed(active: bool, sources: Array[StringName])
signal invincibility_source_added(source: StringName, duration: float)
signal invincibility_source_removed(source: StringName)

## 贴着地形的小型矩形受击区可以用露出的边缘判定命中。
@export var check_exposed_edges := false

var owner_actor: Node2D
var is_parrying: bool = false
## 多来源无敌帧注册表；支持多种来源的无敌同时生效且互不覆盖。
var invincibility := Invincibility.new()
## 汇总只读状态与兼容写入入口：写入 true 授予 manual 持久来源，写入 false 清空全部来源。
## 新代码请使用 grant_invincibility / revoke_invincibility 管理带来源标识的无敌帧。
var is_invincible: bool:
	get:
		return invincibility.is_active()
	set(value):
		if value:
			grant_invincibility(Invincibility.SOURCE_MANUAL, INF)
		else:
			clear_invincibility()
## 可互杀的近战角色可登记当前武器，用于检测两边同时命中但武器没有相撞的情况。
var trade_weapon: Area2D
var accepts_hit: Callable
var ignores_hit: Callable
var impact_direction := Vector2.ZERO
var last_hit_source: Hitbox


func grant_invincibility(source: StringName, duration: float = INF,
		refresh_mode: int = Invincibility.RefreshMode.EXTEND) -> void:
	var result := invincibility.grant(source, duration, refresh_mode)
	if result.added:
		invincibility_source_added.emit(source, invincibility.get_remaining(source))
		invincibility_changed.emit(invincibility.is_active(), invincibility.get_active_sources())
	elif result.removed:
		invincibility_source_removed.emit(source)
		invincibility_changed.emit(invincibility.is_active(), invincibility.get_active_sources())


func revoke_invincibility(source: StringName) -> bool:
	if not invincibility.revoke(source):
		return false
	invincibility_source_removed.emit(source)
	invincibility_changed.emit(invincibility.is_active(), invincibility.get_active_sources())
	return true


func clear_invincibility() -> void:
	var removed := invincibility.clear()
	if removed.is_empty():
		return
	for source in removed:
		invincibility_source_removed.emit(source)
	invincibility_changed.emit(false, [])


func tick_invincibility(delta: float) -> void:
	var expired := invincibility.tick(delta)
	if expired.is_empty():
		return
	for source in expired:
		invincibility_source_removed.emit(source)
	invincibility_changed.emit(invincibility.is_active(), invincibility.get_active_sources())


func has_invincibility(source: StringName) -> bool:
	return invincibility.has_source(source)


func get_invincibility_remaining(source: StringName) -> float:
	return invincibility.get_remaining(source)


func get_active_invincibility_sources() -> Array[StringName]:
	return invincibility.get_active_sources()


## 判断当前受击区对指定攻击数据是否处于无敌状态。
## 若攻击标记了 `ignores_dodge_invincibility`，则仅忽略 `dash_dodge` 闪避无敌帧。
func is_invincible_to(data: AttackData) -> bool:
	if data != null and data.ignores_dodge_invincibility:
		return invincibility.is_active_excluding([Invincibility.SOURCE_DASH_DODGE])
	return is_invincible


func receive_hit(data: AttackData, attacker: Node2D, hit_pos: Vector2, direction := Vector2.ZERO,
		source: Hitbox = null) -> bool:
	if is_invincible_to(data) or data == null or attacker == owner_actor:
		return false
	if ignores_hit.is_valid() and ignores_hit.call(data, attacker, source):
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
	if not is_parrying or invincibility.is_active_excluding([Invincibility.SOURCE_DASH_DODGE]):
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
