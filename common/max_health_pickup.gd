class_name MaxHealthPickup
extends "res://common/floating_pickup.gd"

@export_range(1, 5, 1) var max_life_bonus: int = 1
@export var also_heal: bool = true


func _ready() -> void:
	add_to_group(&"max_health_pickups")
	_setup_pickup(preload("res://assets/max_health_object.png"), 6)


func _grant_reward(attacker: Node2D) -> bool:
	return attacker.has_method(&"increase_max_life") and attacker.call(
		&"increase_max_life", max_life_bonus, also_heal, global_position)
