class_name DashThrust
extends Node2D

signal thrust_started(direction: Vector2)
signal thrust_finished

@export var attack_data: AttackData
@export_group("Thrust")
## 突刺视觉总强度，同时缩放光束宽度、亮度、折射、速度线透明度和粒子密度。
## 设为 0 时隐藏特效，但保留伤害判定。
@export_range(0.0, 2.0, 0.05) var effect_intensity: float = 1.0
## 光束长度相对实际冲刺距离的倍率。设为 1.0 时完全贴合冲刺路径；
## 提高倍率后，两端等量延伸，尖端越过角色，尾端越过冲刺起点。
@export_range(1.0, 5.0, 0.05) var length_per_dash: float = 1.0
@export_range(8.0, 56.0, 1.0) var thrust_width: float = 26.0
## 冲刺起步后允许攻击领取突刺的时间；之后只能在统一末尾窗口缓存后续普攻。
@export_range(0.0, 0.2, 0.005) var dash_attack_window: float = 0.05
## 伤害判定向角色前方延伸的距离。
## 参考 MEAC，让判定距离明显短于视觉拖尾，避免光束特效意外增加攻击范围。
@export_range(0.0, 160.0, 2.0) var hit_reach: float = 44.0
@export_range(0.0, 0.15, 0.005) var hitstop_duration: float = 0.07
@export_range(1.0, 8.0, 0.1) var glow_energy: float = 3.0
@export_range(0.0, 24.0, 0.5) var distortion_strength: float = 6.0
@export_range(0.0, 0.3, 0.005) var fade_duration: float = 0.22
@export_range(0.0, 4.0, 0.1) var start_shake_intensity: float = 1.2
@export_range(0.0, 0.3, 0.01) var start_shake_duration: float = 0.08

var active: bool = false
var last_dash_sequence: int = -1
var direction := Vector2.RIGHT
var beam_length: float = 140.0
var visual: ThrustVisual
var _previous_center := Vector2.ZERO
## 记录当前冲刺真正的起点。光束应从此处开始，而非从攻击按键的位置开始，避免较晚输入裁掉前段路径。
var _dash_origin := Vector2.ZERO
var _dash_origin_sequence: int = -1

@onready var juice: Node = get_node("/root/Juice")
@onready var actor: CharacterBody2D = get_parent() as CharacterBody2D
@onready var basic: BasicAttack = actor.get_node("BasicAttack") as BasicAttack
@onready var hitbox: Hitbox = $Hitbox


func _ready() -> void:
	process_physics_priority = 1
	hitbox.owner_actor = actor
	hitbox.set_physics_process(false)
	hitbox.hit_confirmed.connect(_on_hit_confirmed)
	hitbox.clashed.connect(func(_other: Hitbox, _pos: Vector2): finish())
	hitbox.attack_parried.connect(func(_other: Node2D, _pos: Vector2): finish())
	if actor.has_signal("dash_started"):
		actor.dash_started.connect(_on_dash_started)


func _on_dash_started(_dash_direction: Vector2) -> void:
	# 此信号早于冲刺的第一次 move_and_slide()，因此记录的是真正起点。
	_dash_origin = actor.global_position
	_dash_origin_sequence = actor.dash_sequence


## 检查本次冲刺是否仍处于接受攻击的起步阶段，且尚未使用突刺。
## 攻击控制器与 request_attack() 共用此判定入口。
func can_claim_dash() -> bool:
	if not actor.is_dashing or actor.dash_sequence == last_dash_sequence:
		return false
	return actor.dash_elapsed() <= dash_attack_window


## 每次冲刺最多触发一次突刺，且仅允许起步阶段触发。
## 拒绝时返回 false，调用方不得把这次输入改为并行挥砍。
func request_attack() -> bool:
	if not can_claim_dash():
		return false
	last_dash_sequence = actor.dash_sequence
	direction = actor.dash_dir.normalized()
	var dash_travel: float = actor.dash_speed * actor.dash_duration
	beam_length = dash_travel * length_per_dash
	active = true
	_previous_center = actor.global_position + Vector2(0, -28)
	var band_origin := _dash_origin if _dash_origin_sequence == actor.dash_sequence \
		else actor.global_position

	visual = ThrustVisual.new()
	visual.follow_actor = actor
	visual.travel_direction = direction
	visual.origin = band_origin + Vector2(0, -28)
	visual.travel = dash_travel
	visual.stretch = length_per_dash
	visual.width = thrust_width
	visual.glow_energy = glow_energy
	visual.distortion_strength = distortion_strength
	visual.intensity = effect_intensity
	visual.fade_duration = fade_duration
	get_tree().current_scene.add_child(visual)

	hitbox.activate(attack_data)
	_sweep()
	juice.shake(start_shake_intensity, start_shake_duration)
	thrust_started.emit(direction)
	return true


func _physics_process(delta: float) -> void:
	if not active:
		return
	# 父节点刚结束冲刺时，仍需结算最后一段移动路径。
	_sweep()
	if not active:
		return
	visual.advance_active(delta)
	if not actor.is_dashing or actor.dash_sequence != last_dash_sequence:
		finish()


func _sweep() -> void:
	var center := actor.global_position + Vector2(0, -28)
	var start := _previous_center + direction * 8.0
	var end := center + direction * hit_reach
	hitbox.global_position = (start + end) * 0.5
	hitbox.global_rotation = (end - start).angle() - PI / 2.0
	var capsule := hitbox.get_node("CollisionShape2D").shape as CapsuleShape2D
	capsule.radius = thrust_width * 0.5
	capsule.height = maxf(thrust_width, start.distance_to(end) + thrust_width)
	hitbox.active = active
	hitbox._physics_process(0.0)
	_previous_center = center


func finish() -> void:
	if not active:
		return
	active = false
	hitbox.deactivate()
	if is_instance_valid(visual):
		visual.release()
	thrust_finished.emit()


func _on_hit_confirmed(data: AttackData, target: Node2D, hit_pos: Vector2) -> void:
	if is_instance_valid(visual):
		visual.flash_hit()
	# 突刺不触发弹跳或修改空中动作资源，也不能结束、重启或延长冲刺；原有剩余计时与速度保持不变。
	basic.play_hit_feedback(data, target, hit_pos, direction, hitstop_duration, false)
