class_name Hurtbox
extends Area2D

signal damaged(attack_data: AttackData, attacker: Node2D, hit_pos: Vector2)
signal parried(attack_data: AttackData, attacker: Node2D, hit_pos: Vector2)

var owner_actor: Node2D
var is_parrying: bool = false
var is_invincible: bool = false


func receive_hit(data: AttackData, attacker: Node2D, hit_pos: Vector2) -> bool:
	if is_invincible or data == null or attacker == owner_actor:
		return false
	if is_parrying and data.is_parryable:
		parried.emit(data, attacker, hit_pos)
		return false
	damaged.emit(data, attacker, hit_pos)
	return true
