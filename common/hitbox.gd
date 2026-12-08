class_name Hitbox
extends Area2D

signal hit_confirmed(attack_data: AttackData, target: Node2D, hit_pos: Vector2)
signal clashed(other: Hitbox, hit_pos: Vector2)
signal attack_parried(parrier: Node2D, hit_pos: Vector2)

@export var attack_data: AttackData
var owner_actor: Node2D
var active: bool = false
var _hit_targets: Array[Node] = []


func _ready() -> void:
	# Resolve after movement and attack input. The logical flag gates damage
	# without mutating collision shapes during physics queries.
	process_physics_priority = 10


func activate(new_data: AttackData = null) -> void:
	if new_data != null:
		attack_data = new_data
	_hit_targets.clear()
	active = true


func deactivate() -> void:
	active = false


func _physics_process(_delta: float) -> void:
	if not active or attack_data == null:
		return
	var areas := _combat_overlaps()
	# Parry wins over a simultaneous weapon clash.
	if _try_parry(areas):
		return
	for area in areas:
		if area is Hitbox and area.active and area.owner_actor != owner_actor:
			if area._try_parry(area._combat_overlaps()):
				continue
			if (attack_data.is_clashable and area.attack_data != null
					and area.attack_data.is_clashable):
				var hit_pos := (global_position + area.global_position) * 0.5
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
			if target in _hit_targets or area.is_invincible:
				continue
			_hit_targets.append(target)
			var hit_pos: Vector2 = area.global_position
			if area.receive_hit(attack_data, owner_actor, hit_pos):
				hit_confirmed.emit(attack_data, target, hit_pos)


func _try_parry(areas: Array[Area2D]) -> bool:
	if not active or attack_data == null or not attack_data.is_parryable:
		return false
	for area in areas:
		if (area is Hurtbox and area.owner_actor != owner_actor
				and area.is_parrying and not area.is_invincible):
			deactivate()
			area.receive_hit(attack_data, owner_actor, area.global_position)
			attack_parried.emit(area.owner_actor, area.global_position)
			if owner_actor != null and owner_actor.has_method("on_parried"):
				owner_actor.call("on_parried", area.owner_actor)
			var events := get_node_or_null("/root/Events")
			if events != null and events.has_signal("parry_succeeded"):
				events.emit_signal("parry_succeeded", owner_actor, area.global_position)
			return true
	return false


func _combat_overlaps() -> Array[Area2D]:
	# Query the current transform: Area2D's cached overlaps can still describe
	# the previous facing on the tick a fast combo turns around.
	var shape_node := get_node("CollisionShape2D") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape_node.shape
	query.transform = shape_node.global_transform
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.exclude = [get_rid()]
	var areas: Array[Area2D] = []
	for result in get_world_2d().direct_space_state.intersect_shape(query, 64):
		if result.collider is Area2D:
			areas.append(result.collider as Area2D)
	return areas
