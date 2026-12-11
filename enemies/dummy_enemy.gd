class_name DummyEnemy
extends EnemyBase

const BLOOD_SCENE := preload("res://common/blood_splatter.tscn")
const IDLE_TEXTURE: Texture2D = preload("res://assets/characters/dummy-enemy/idle.png")
const HIT_TEXTURE: Texture2D = preload("res://assets/characters/dummy-enemy/hit.png")
const BASE_CENTER_OFFSET_X := 1.0

## 假人默认面向右侧；可通过此参数翻转朝向。
@export var facing_right: bool = true
@export_range(1.0, 40.0, 0.5) var hit_animation_fps: float = 18.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var animation_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	super._ready()
	knockback_resistance = 0.0
	_show_idle()
	animation_player.animation_finished.connect(_on_animation_finished)


func _physics_process(_delta: float) -> void:
	# 训练假人固定在原地，不受重力、滑动、冲量或击退影响。
	velocity = Vector2.ZERO


func take_damage(attack_data: AttackData, attacker: Node2D) -> void:
	velocity = Vector2.ZERO
	current_hp = max_hp
	var side := 1.0 if facing_right else -1.0
	if attacker != null:
		side = signf(attacker.global_position.x - global_position.x)
	animation_player.stop()
	animation_player.speed_scale = hit_animation_fps / 18.0
	animation_player.play("hit")
	animation_player.advance(0.0)
	show_hit_reaction(attacker)
	_spawn_blood(side)
	hit_received.emit(attack_data, attacker)


func on_parried(_parrier: Node2D) -> void:
	velocity = Vector2.ZERO


func die() -> void:
	current_hp = max_hp
	velocity = Vector2.ZERO


func _on_animation_finished(animation_name: StringName) -> void:
	if animation_name == &"hit":
		_show_idle()


func _apply_facing(face_right: bool) -> void:
	# 新贴图未翻转时朝右，偏移补偿使翻转前后底座保持水平居中。
	sprite.flip_h = not face_right
	sprite.offset.x = BASE_CENTER_OFFSET_X if face_right else -BASE_CENTER_OFFSET_X


func _show_idle() -> void:
	_apply_facing(facing_right)
	sprite.frame = 0
	sprite.hframes = 1
	sprite.texture = IDLE_TEXTURE


func _spawn_blood(attacker_side: float) -> void:
	var blood := BLOOD_SCENE.instantiate() as GPUParticles2D
	get_tree().current_scene.add_child(blood)
	blood.global_position = global_position + Vector2(attacker_side * 7.0, -35.0)
	var material := blood.process_material.duplicate() as ParticleProcessMaterial
	material.direction = Vector3(-attacker_side, -0.45, 0.0)
	blood.process_material = material
	blood.restart()
