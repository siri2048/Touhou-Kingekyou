class_name DummyEnemy
extends EnemyBase

const BLOOD_SCENE := preload("res://common/blood_splatter.tscn")

## The front of this stationary dummy faces right unless flipped here.
@export var facing_right: bool = true
@export_range(1.0, 40.0, 0.5) var hit_animation_fps: float = 18.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var animation_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	super._ready()
	knockback_resistance = 0.0
	sprite.flip_h = facing_right
	sprite.frame = 0
	animation_player.animation_finished.connect(_on_animation_finished)


func _physics_process(_delta: float) -> void:
	# A training target is anchored: no gravity, sliding, impulses or knockback.
	velocity = Vector2.ZERO


func take_damage(attack_data: AttackData, attacker: Node2D) -> void:
	velocity = Vector2.ZERO
	current_hp = max_hp
	var side := 1.0 if facing_right else -1.0
	if attacker != null:
		side = signf(attacker.global_position.x - global_position.x)
	var from_front := side == 0.0 or (side > 0.0) == facing_right
	animation_player.stop()
	animation_player.speed_scale = hit_animation_fps / 18.0
	animation_player.play("hit_front" if from_front else "hit_back")
	animation_player.advance(0.0)
	flash_hit()
	_spawn_blood(side)
	hit_received.emit(attack_data, attacker)


func on_parried(_parrier: Node2D) -> void:
	velocity = Vector2.ZERO


func die() -> void:
	current_hp = max_hp
	velocity = Vector2.ZERO


func _on_animation_finished(_animation: StringName) -> void:
	sprite.frame = 0


func _spawn_blood(attacker_side: float) -> void:
	var blood := BLOOD_SCENE.instantiate() as GPUParticles2D
	get_tree().current_scene.add_child(blood)
	blood.global_position = global_position + Vector2(attacker_side * 7.0, -35.0)
	var material := blood.process_material.duplicate() as ParticleProcessMaterial
	material.direction = Vector3(-attacker_side, -0.45, 0.0)
	blood.process_material = material
	blood.restart()
