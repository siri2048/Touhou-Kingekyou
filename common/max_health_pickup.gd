class_name MaxHealthPickup
extends Node2D

## 可被玩家普攻触发的最大生命值上限道具（max_health_object.png，横向 6 帧）。
## 不受重力影响，在初始高度上下缓慢漂浮；玩家使用普攻命中后增加最大生命值、
## 播放与小红心相同的拾取音效与竖向细长亮红光粒子，并由 DuelHUD 弹出 UI 红心槽飞入血条。

const MAX_HEALTH_TEXTURE := preload("res://assets/max_health_object.png")
const HEART_PICKUP_SCRIPT := preload("res://common/heart_pickup.gd")
const HURTBOX_SCRIPT := preload("res://common/hurtbox.gd")
const FRAME_COUNT := 6
const ENEMY_HURTBOX_LAYER := 64
const PLAYER_ATTACK_MASK := 8

@export_range(1, 5, 1) var max_life_bonus: int = 1
@export var also_heal: bool = true
@export_range(1.0, 24.0, 1.0) var anim_fps: float = 8.0
@export_range(0.0, 24.0, 0.5, "suffix:px") var float_amplitude: float = 5.0
@export_range(0.2, 8.0, 0.1) var float_speed: float = 2.4

var _age: float = 0.0
var _base_y: float = 0.0
var _collected: bool = false
var _sprite: Sprite2D
var _hurtbox: Hurtbox


func _ready() -> void:
	add_to_group(&"max_health_pickups")
	z_index = 4
	_base_y = position.y

	_sprite = get_node_or_null(^"Sprite") as Sprite2D
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "Sprite"
		_sprite.texture = MAX_HEALTH_TEXTURE
		_sprite.hframes = FRAME_COUNT
		_sprite.vframes = 1
		_sprite.frame = 0
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite.scale = Vector2(2.0, 2.0)
		add_child(_sprite)
	else:
		_sprite.texture = MAX_HEALTH_TEXTURE
		_sprite.hframes = FRAME_COUNT
		_sprite.vframes = 1

	_hurtbox = get_node_or_null(^"Hurtbox") as Hurtbox
	if _hurtbox == null:
		_hurtbox = HURTBOX_SCRIPT.new() as Hurtbox
		_hurtbox.name = "Hurtbox"
		_hurtbox.collision_layer = ENEMY_HURTBOX_LAYER
		_hurtbox.collision_mask = PLAYER_ATTACK_MASK
		_hurtbox.monitoring = false
		_hurtbox.monitorable = true
		_hurtbox.check_exposed_edges = true
		var col := CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var rect := RectangleShape2D.new()
		rect.size = Vector2(28.0, 26.0)
		col.shape = rect
		_hurtbox.add_child(col)
		add_child(_hurtbox)
	else:
		_hurtbox.collision_layer = ENEMY_HURTBOX_LAYER
		_hurtbox.collision_mask = PLAYER_ATTACK_MASK
		_hurtbox.monitoring = false
		_hurtbox.monitorable = true
		_hurtbox.check_exposed_edges = true

	_hurtbox.owner_actor = self
	_hurtbox.ignores_hit = _should_ignore_hit
	if not _hurtbox.damaged.is_connected(_on_hurtbox_damaged):
		_hurtbox.damaged.connect(_on_hurtbox_damaged)

	if get_node_or_null(^"AttackLight") == null:
		AttackLight.create(self, Color(1.0, 0.30, 0.34, 1.0), 1.0, 0.85, 24.0, Vector2.ZERO)


func _physics_process(delta: float) -> void:
	if _collected:
		return
	_age += delta
	position.y = _base_y + sin(_age * float_speed) * float_amplitude
	if _sprite != null:
		_sprite.frame = int(floor(_age * anim_fps)) % FRAME_COUNT


func _should_ignore_hit(_data: AttackData, attacker: Node2D, source: Hitbox) -> bool:
	return not _is_player_basic_attack(attacker, source)


func _is_player_basic_attack(attacker: Node2D, source: Hitbox) -> bool:
	if not is_instance_valid(attacker) or not attacker.is_in_group(&"player") or source == null:
		return false
	if source.is_basic_slash:
		return true
	var ancestor: Node = source.get_parent()
	for _depth in range(3):
		if ancestor == null:
			break
		if ancestor is BasicAttack:
			return true
		ancestor = ancestor.get_parent()
	return false


func _on_hurtbox_damaged(_data: AttackData, attacker: Node2D, _hit_pos: Vector2) -> void:
	if _collected:
		return
	if not is_instance_valid(attacker) or not attacker.has_method(&"increase_max_life"):
		return
	if not attacker.call(&"increase_max_life", max_life_bonus, also_heal, global_position):
		return
	_collected = true
	if _hurtbox != null:
		_hurtbox.is_invincible = true
		_hurtbox.monitorable = false
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(&"max_health_pickup")
	HEART_PICKUP_SCRIPT.spawn_heal_particles(attacker)
	queue_free()
