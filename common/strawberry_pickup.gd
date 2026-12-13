extends "res://common/floating_pickup.gd"


func _ready() -> void:
	add_to_group(&"strawberry_pickups")
	_setup_pickup(preload("res://assets/strawberry.png"), 7)


func _grant_reward(attacker: Node2D) -> bool:
	return attacker.has_method(&"collect_strawberry") and attacker.collect_strawberry(self)
