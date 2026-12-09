class_name AfterimageTrail
extends Node2D

# 冲刺期间每隔 interval 秒生成一份当前姿态的残影，普通冲刺和冲刺攻击共用这套拖尾。
# 每份残影都是独立的 Sprite2D，直接复制生成瞬间的实际绘制位置与当前帧，
# 不使用预测或插值，避免残影偏离角色。

@export var enabled: bool = true
## 相邻残影的生成间隔，单位为秒；约 0.14 秒的冲刺采用 0.03 秒间隔时会产生约五份残影。
@export_range(0.01, 0.2, 0.005) var interval: float = 0.03
@export_range(0.05, 1.0, 0.01) var lifetime: float = 0.24
## 蔚蓝风格的冲刺拖尾蓝色，仅保留精灵的透明度遮罩。
@export var color: Color = Color(0.62, 0.83, 1.0, 1.0)
@export_range(1, 32, 1) var max_alive: int = 10
## 距离上次残影位置不足此值时跳过生成，避免角色顶墙冲刺时在原地堆叠残影。
@export_range(0.0, 40.0, 1.0) var min_travel: float = 2.0

var _clock: float = 0.0
var _was_dashing: bool = false
var _last_spawn := Vector2.INF

@onready var actor: CharacterBody2D = get_parent() as CharacterBody2D
@onready var sprite: Sprite2D = actor.get_node("Sprite") as Sprite2D


func _physics_process(delta: float) -> void:
	if not enabled or not actor.is_dashing:
		_was_dashing = false
		_clock = 0.0
		return
	if not _was_dashing:
		# 新冲刺的首帧始终生成第一份残影，即使角色尚未发生移动。
		_was_dashing = true
		_last_spawn = Vector2.INF
		_clock = 0.0
	_clock -= delta
	if _clock > 0.0:
		return
	_clock += interval
	_spawn()


## 当前仍存活的残影数量。
func alive_count() -> int:
	return get_tree().get_nodes_in_group("afterimages").size()


func _spawn() -> void:
	if alive_count() >= max_alive:
		return
	# 读取精灵的绘制位置，而非角色物理位置；精灵已对齐像素网格，残影也应落在同一位置。
	var here := sprite.global_position
	if here.distance_to(_last_spawn) < min_travel:
		return
	_last_spawn = here

	var ghost := Afterimage.new()
	# 复制当前屏幕正在显示的帧，使残影姿态与角色一致。
	ghost.texture = sprite.texture
	ghost.hframes = sprite.hframes
	ghost.vframes = sprite.vframes
	ghost.frame = sprite.frame
	ghost.region_enabled = sprite.region_enabled
	ghost.region_rect = sprite.region_rect
	ghost.flip_h = sprite.flip_h
	ghost.flip_v = sprite.flip_v
	ghost.offset = sprite.offset
	ghost.centered = sprite.centered
	ghost.tint = color
	ghost.lifetime = lifetime
	# 绘制在角色后方、关卡前方。
	ghost.z_as_relative = false
	ghost.z_index = actor.z_index - 1
	get_tree().current_scene.add_child(ghost)
	ghost.global_transform = Transform2D(sprite.global_rotation, sprite.global_scale,
		0.0, here)
