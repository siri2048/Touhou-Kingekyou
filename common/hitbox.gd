class_name Hitbox
extends Area2D

signal hit_confirmed(attack_data: AttackData, target: Node2D, hit_pos: Vector2)
signal clashed(other: Hitbox, hit_pos: Vector2)
signal attack_blocked(defender: Hurtbox, hit_pos: Vector2)
signal attack_parried(parrier: Node2D, hit_pos: Vector2)

const MELEE_BODY_GROUP := &"melee_body_hitboxes"

@export var attack_data: AttackData
var owner_actor: Node2D
var active: bool = false
## 世界坐标中的本次出招方向。零向量用于没有单向限制的判定。
var attack_direction := Vector2.ZERO
## 与攻击范围过滤独立，用于反冲等效果的实际来向。
var impact_direction := Vector2.ZERO
## 飞行道具可以从自己的位置判定前方和视线。
var use_owner_origin := true
## 部分法术可穿过地形，且不参与近战互杀仲裁。
var blocked_by_terrain := true
var allows_melee_trade := true
## 仅两段普攻与上下劈为 true，用于触发鬼火泡反冲等近战挥砍派生。
var is_basic_slash := false
## Optional per-attack target eligibility check, independent of hit cooldown.
var target_filter: Callable
var _hit_targets: Array[Node] = []
var _melee_body: CollisionShape2D


func _ready() -> void:
	# 在移动与攻击输入处理后结算伤害。通过逻辑开关控制伤害，避免在物理查询期间修改碰撞形状。
	process_physics_priority = 10


func activate(new_data: AttackData = null) -> void:
	if new_data != null:
		attack_data = new_data
	_hit_targets.clear()
	active = true


func deactivate() -> void:
	active = false


func set_melee_body(collider: CollisionShape2D) -> void:
	_melee_body = collider
	if collider != null:
		add_to_group(MELEE_BODY_GROUP)
	elif is_in_group(MELEE_BODY_GROUP):
		remove_from_group(MELEE_BODY_GROUP)


func _physics_process(_delta: float) -> void:
	if not active or attack_data == null:
		return
	var areas := _combat_overlaps()
	# 同时发生弹反与拼刀时，优先处理弹反。
	if _try_parry(areas):
		return
	for area in areas:
		if area is Hitbox and area.active and area.owner_actor != owner_actor:
			if area._try_parry(area._combat_overlaps()):
				continue
			if (attack_data.is_clashable and area.attack_data != null
					and area.attack_data.is_clashable):
				var hit_pos := (global_position + area.global_position) * 0.5
				if _try_lethal_trade(area, hit_pos):
					return
				deactivate()
				area.deactivate()
				clashed.emit(area, hit_pos)
				area.clashed.emit(self, hit_pos)
				var events := get_node_or_null("/root/Events")
				if events != null and events.has_signal("blade_clashed"):
					events.emit_signal("blade_clashed", hit_pos)
				return
	for area in areas:
		if not active:
			break
		if area is Hurtbox and area.owner_actor != owner_actor:
			var target: Node2D = area.owner_actor if area.owner_actor != null else area
			if target in _hit_targets or area.is_invincible_to(attack_data) or not _allows_target(target):
				continue
			var counter := area.trade_weapon as Hitbox
			if counter != null and counter.active:
				var counter_areas: Array[Area2D] = counter._combat_overlaps()
				if counter._try_parry(counter_areas):
					continue
				if counter_areas.has(_owner_hurtbox()) and _try_lethal_trade(counter, area.global_position):
					return
			_hit_targets.append(target)
			var hit_pos: Vector2 = area.global_position
			if area.receive_hit(attack_data, owner_actor, hit_pos, _incoming_direction(area), self):
				hit_confirmed.emit(attack_data, target, hit_pos)


func _allows_target(target: Node2D) -> bool:
	return not target_filter.is_valid() or target_filter.call(target)


func _owner_hurtbox() -> Hurtbox:
	return owner_actor.get_node_or_null(^"Hurtbox") as Hurtbox if is_instance_valid(owner_actor) else null


func _try_lethal_trade(other: Hitbox, hit_pos: Vector2) -> bool:
	if not allows_melee_trade or not other.allows_melee_trade:
		return false
	var own := _owner_hurtbox()
	var theirs := other._owner_hurtbox()
	if own == null or theirs == null or own.is_invincible_to(other.attack_data) or theirs.is_invincible_to(attack_data):
		return false
	if not _allows_target(other.owner_actor) or not other._allows_target(owner_actor):
		return false
	if not (_target_in_front(theirs) or body_hits(theirs)) \
			or not (other._target_in_front(own) or other.body_hits(own)):
		return false
	if not has_clear_path_to(theirs.global_position) or not other.has_clear_path_to(own.global_position):
		return false
	if own.trade_weapon != self and theirs.trade_weapon != other:
		return false
	# 同一对判定内先结算两边的伤害，再触发会暂停场景的命中反馈。
	deactivate()
	other.deactivate()
	var landed := theirs.receive_hit(attack_data, owner_actor, hit_pos, _incoming_direction(theirs), self)
	var counter_landed := own.receive_hit(other.attack_data, other.owner_actor, hit_pos,
		other._incoming_direction(own), other)
	if landed:
		hit_confirmed.emit(attack_data, other.owner_actor, hit_pos)
	if counter_landed:
		other.hit_confirmed.emit(other.attack_data, owner_actor, hit_pos)
	return true


func _try_parry(areas: Array[Area2D]) -> bool:
	if not active or attack_data == null or not attack_data.is_parryable:
		return false
	for area in areas:
		if (area is Hurtbox and area.owner_actor != owner_actor
				and area.is_parrying and not area.is_invincible_to(attack_data)):
			parry_by(area)
			# 首次成功可能暂停场景，同帧其余攻击要在暂停前一并结算。
			area.parry_overlapping_attacks()
			return true
	return false


func parry_by(parrier: Hurtbox) -> void:
	if not active or attack_data == null or not attack_data.is_parryable:
		return
	if not parrier.is_parrying or parrier.is_invincible_to(attack_data) or parrier.owner_actor == owner_actor:
		return
	deactivate()
	parrier.receive_hit(attack_data, owner_actor, parrier.global_position)
	attack_parried.emit(parrier.owner_actor, parrier.global_position)
	if is_instance_valid(owner_actor) and owner_actor.has_method("on_parried"):
		owner_actor.call("on_parried", parrier.owner_actor)
	var events := get_node_or_null("/root/Events")
	if events != null and events.has_signal("parry_succeeded"):
		events.emit_signal("parry_succeeded", owner_actor, parrier.global_position)


func _target_in_front(area: Area2D) -> bool:
	if attack_direction == Vector2.ZERO or not is_instance_valid(owner_actor):
		return true
	var origin := _attack_origin()
	if use_owner_origin and _owner_hurtbox() == null:
		origin = owner_actor.global_position
	var target := area.global_position
	if area is Hitbox:
		var target_hurtbox: Hurtbox = area._owner_hurtbox()
		if target_hurtbox != null:
			target = target_hurtbox.global_position
	return (target - origin).dot(attack_direction) >= 0.0


func _incoming_direction(target: Hurtbox) -> Vector2:
	if not _target_in_front(target):
		return _attack_origin().direction_to(target.global_position)
	return attack_direction if impact_direction.is_zero_approx() else impact_direction


func has_clear_path_to(target: Vector2) -> bool:
	if not blocked_by_terrain:
		return true
	var query := PhysicsRayQueryParameters2D.create(_attack_origin(), target, 1)
	query.hit_from_inside = true
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _attack_origin() -> Vector2:
	if use_owner_origin:
		var own := _owner_hurtbox()
		if own != null:
			return own.global_position
	return global_position


func _combat_overlaps() -> Array[Area2D]:
	var areas: Array[Area2D] = []
	_collect_overlaps($CollisionShape2D, areas, false)
	if is_instance_valid(_melee_body) and not _melee_body.disabled:
		_collect_overlaps(_melee_body, areas, true)
	return areas


func body_hits(target: Hurtbox) -> bool:
	if not is_instance_valid(_melee_body) or _melee_body.disabled \
			or (collision_mask & target.collision_layer) == 0:
		return false
	var target_shape := target.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if target_shape == null or target_shape.disabled or not target.monitorable:
		return false
	return _melee_body.shape.collide(_melee_body.global_transform, target_shape.shape, target_shape.global_transform) \
		and _can_reach(target, _melee_body, true)


func _collect_overlaps(shape_node: CollisionShape2D, areas: Array[Area2D], body: bool) -> void:
	# 使用当前变换查询，避免转身时沿用上一帧的重叠缓存。
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape_node.shape
	query.transform = shape_node.global_transform
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.exclude = [get_rid()]
	for result in get_world_2d().direct_space_state.intersect_shape(query, 64):
		var area := result.collider as Area2D
		if area == null or area in areas:
			continue
		# 身体补充受击判定，刀刃负责拼刀判定。
		if (body and not area is Hurtbox) or (not body and not _target_in_front(area)):
			continue
		if _can_reach(area, shape_node, body):
			areas.append(area)


func _can_reach(area: Area2D, shape_node: CollisionShape2D, body: bool) -> bool:
	var target := area.global_position
	if area is Hitbox:
		var target_hurtbox: Hurtbox = area._owner_hurtbox()
		if target_hurtbox != null:
			target = target_hurtbox.global_position
	return has_clear_path_to(target) or (area is Hurtbox and area.check_exposed_edges
		and _can_hit_exposed_edge(area, shape_node, body))


func _can_hit_exposed_edge(target: Hurtbox, weapon: CollisionShape2D, body: bool) -> bool:
	var collider := target.get_node(^"CollisionShape2D") as CollisionShape2D
	var rectangle := collider.shape as RectangleShape2D
	if rectangle == null:
		return false
	var extent := rectangle.size * 0.5 - Vector2.ONE
	var probe := CircleShape2D.new()
	probe.radius = 0.5
	var origin := _attack_origin()
	# 用受击区的边角和边中心。探测点必须在刀的实际判定内，且与出刀位置之间没有墙。
	for y in [-1.0, 0.0, 1.0]:
		for x in [-1.0, 0.0, 1.0]:
			if x == 0.0 and y == 0.0:
				continue
			var point := collider.global_transform * (extent * Vector2(x, y))
			if not body and (point - origin).dot(attack_direction) < 0.0:
				continue
			if weapon.shape.collide(weapon.global_transform, probe, Transform2D(0, point)) \
					and has_clear_path_to(point):
				return true
	return false
