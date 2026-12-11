class_name BasicAttack
extends Node2D

const IMPACT_SCENE := preload("res://common/attack_impact.tscn")
const SLASH_SCENE := preload("res://player/slash_effect.tscn")
const DIVE_SLAM_VFX := preload("res://player/dive_slam_vfx.gd")
const RIPOSTE_PALETTE := preload("res://assets/vfx/riposte_palette.tres")

signal attack_started(step: int)
signal attack_finished(step: int)
signal attack_windup_started(step: int)
signal attack_interrupted
signal dive_slam_triggered(impact_position: Vector2)

@export_group("Basic Attack")
## 普攻范围总倍率，同时缩放挥砍判定、刀光和第三段飞刀的尺寸与投掷距离。
## 在调试检查器修改后，从下一次出刀开始生效；1.0 使用场景基础值。
@export_range(0.25, 2.0, 0.05) var attack_range_scale: float = 1.0
## 刀光和判定出现前的准备时间，单位为秒。
@export_range(0.0, 1.0, 0.01, "suffix:s") var attack_windup: float = 0.0
## 判定结束后可再次行动前的收招时间，单位为秒。
@export_range(0.0, 1.0, 0.01, "suffix:s") var attack_recovery: float = 0.0
## 从原版第一个有效攻击姿态开始播放五拍，跳过准备动作。
@export_range(0.02, 0.15, 0.005) var frame_duration: float = 0.035
@export_range(0.0, 0.5, 0.005) var combo_followup_window: float = 0.3
## 按下攻击到实际出刀之间的缓冲时长。
## 此期间输入冲刺会将该次攻击转为突刺，避免挥砍与突刺同时出现。
@export_range(0.0, 0.15, 0.005) var attack_buffer: float = 0.04
## 从按下攻击开始计算，缓冲期内允许冲刺将该次攻击转为突刺的时间。
@export_range(0.0, 0.2, 0.005) var attack_dash_window: float = 0.05
## 普通冲刺或冲刺攻击结束前，接受下一次普攻输入的时间窗口。
var dash_end_attack_buffer_window: float:
	get: return float(get_node("/root/InputBuffer").preinput_window)
	set(value): get_node("/root/InputBuffer").preinput_window = value
@export var attack_data: AttackData
@export_group("Parry Riposte")
@export_range(1.0, 2.5, 0.1) var riposte_scale_multiplier: float = 1.6

@export_group("Slash")
## 刀光视觉总强度，同时缩放泛光、折射、路径粒子和命中爆发。
## 设为 0 时保留伤害判定，但隐藏视觉效果。
@export_range(0.0, 2.0, 0.05) var effect_intensity: float = 1.0
## 水平前两段与空中上、下普攻共用的尺寸，同时缩放刀光、扰动、路径粒子与伤害碰撞箱。
## 默认 1.2；设为 2.4 时整体尺寸为当前默认的两倍，不影响第三段飞刀或冲刺攻击。
@export_range(0.25, 3.0, 0.05) var slash_scale: float = 1.2
@export_range(1.0, 8.0, 0.1) var slash_glow_energy: float = 3.2
@export_range(0.05, 0.6, 0.01) var trail_fade_duration: float = 0.2
@export_range(0, 256, 16) var sweep_particle_count: int = 112
@export_range(0.0, 16.0, 0.5) var distortion_strength: float = 7.0
@export_group("Vertical Attack")
## 上下普攻结束到下一次竖向出刀之间的间隔；可以预输入，但不会提前释放。
@export_range(0.0, 0.5, 0.005) var vertical_attack_interval: float = 0.1
@export_group("Dive Slam")
## 空中向正下方冲刺时，落地前按下攻击键可触发下砸落地特效与伤害的时间窗口（秒）。
@export_range(0.0, 1.0, 0.01, "suffix:s") var slam_preland_window: float = 0.25
## 砸地冲击波的攻击参数；留空时复用普攻 AttackData。
@export var slam_attack_data: AttackData
@export_group("Flying Knife Finisher")
## 飞刀出程占地图可见半宽的比例，与刀身和判定尺寸分开调整。
@export_range(0.1, 1.0, 0.05) var knife_distance_scale: float = 1.0
@export_range(0.0, 1.0, 0.01) var knife_hold_duration: float = 0.1
@export_range(0.1, 1.0, 0.01) var knife_outbound_duration: float = 0.32
@export_range(400.0, 3000.0, 50.0) var knife_return_speed: float = 1600.0
## 旋转双刀的统一尺寸：同步缩放刀身、旋转拖尾、攻击判定与撞墙碰撞体。
## 默认 0.35；设为 0.7 时为默认大小的两倍，不改变投掷距离和飞行速度。
@export_range(0.05, 2.0, 0.01) var knife_scale: float = 0.35
## 双飞刀合计每秒生成的路径粒子数；随特效总强度调整，设为零关闭。
@export_range(0.0, 1600.0, 40.0) var knife_sweep_particle_rate: float = 480.0
## 刀尖持续星芒与柔光的亮度，使用共用蓝白调色盘。
@export_range(0.0, 5.0, 0.1) var knife_tip_glow_energy: float = 2.2
# 为旧交叉斩视觉辅助方法保留的兼容参数，当前不再用于实际绘制。
var cross_forward: float = 70.0
var cross_half_width: float = 42.0
var cross_half_height: float = 58.0
@export_group("Hit Feedback")
@export_range(32, 512, 16) var impact_particle_count: int = 192
@export_range(1.0, 10.0, 0.1) var impact_glow_energy: float = 5.0
@export_range(0.0, 0.1, 0.005) var hitstop_duration: float = 0.035
@export_range(0.0, 4.0, 0.1) var hit_shake_intensity: float = 1.2
@export_range(0.0, 0.3, 0.01) var hit_shake_duration: float = 0.1

var knives_in_flight: bool = false
var flying_knives: FlyingKnives

var current_step: int = 0
var is_attacking: bool = false
var _elapsed: float = 0.0
var _followup_left: float = 0.0
var _queued: bool = false
var attack_direction := Vector2.RIGHT
var _pending_direction := Vector2.RIGHT
var _queued_direction := Vector2.RIGHT
var _windup_left := 0.0
var _windup_step := 0
var _windup_direction := Vector2.RIGHT
var _recovery_left := 0.0
var _vertical_recovery_left: float = 0.0
var _vertical_pending: bool = false
var _vertical_pending_direction := Vector2.UP
var _slam_window_left: float = 0.0
var _slam_hitbox_left: float = 0.0
var _slam_hitbox: Hitbox
var _strike_cancelled: Array[bool] = [false, false, false]
## 出刀前的缓冲倒计时。此时尚未生成刀光，冲刺可以直接领取攻击输入，无需销毁挥砍特效。
var _pending_attack: float = 0.0
## 判断是否缓存了一次冲刺结束后的攻击，不会因此缓存另一次冲刺。
var _dash_end_attack_queued: bool:
	get: return inputs.has_action(actor, &"attack")
var _dash_combo_offset: int = 0

@onready var juice: Node = get_node("/root/Juice")
@onready var inputs: Node = get_node("/root/InputBuffer")
@onready var actor: CharacterBody2D = get_parent() as CharacterBody2D
@onready var body_sprite: Sprite2D = actor.get_node("Sprite")
@onready var slashes: Array[Node2D] = [$SlashA, $SlashB, $SlashC]
var visuals: Array[SlashVisual] = [null, null, null]
@onready var hitboxes: Array[Hitbox] = [$SlashA/Hitbox, $SlashB/Hitbox, $SlashC/Hitbox]


var cross_visual: SlashVisual
var _cross_hits: Array[Node] = []
@onready var cross_hitbox: Hitbox = $SlashC/SecondHitbox


func _ready() -> void:
	cross_hitbox.owner_actor = actor
	cross_hitbox.attack_blocked.connect(_on_attack_blocked)
	cross_hitbox.hit_confirmed.connect(_on_hit_confirmed)
	cross_hitbox.clashed.connect(func(_other: Hitbox, _pos: Vector2): _strike_cancelled[2] = true)
	cross_hitbox.attack_parried.connect(func(_other: Node2D, _pos: Vector2): _strike_cancelled[2] = true)
	cross_hitbox.set_physics_process(false)
	_setup_slam_hitbox()
	for i in range(3):
		hitboxes[i].owner_actor = actor
		hitboxes[i].attack_blocked.connect(_on_attack_blocked)
		hitboxes[i].hit_confirmed.connect(_on_hit_confirmed)
		hitboxes[i].clashed.connect(func(_other: Hitbox, _pos: Vector2): _strike_cancelled[i] = true)
		hitboxes[i].attack_parried.connect(func(_other: Node2D, _pos: Vector2): _strike_cancelled[i] = true)
		hitboxes[i].set_physics_process(false)
	if actor.has_signal("dash_started"):
		actor.dash_started.connect(_on_actor_dash_started)


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("attack"):
		request_attack()
	advance_combat(delta)


## 处理冻结期间的攻击输入，在冻结结束后结算一次。
## 这样在冲刺起手顿帧中按下攻击，也不会丢失本应触发的突刺。
func _on_actions_flushed(actions: Array) -> void:
	if actions.has(&"attack"):
		request_attack()


## 横向键优先；普通竖向普攻仅允许在空中触发。无输入时采用指定后备方向。
func input_attack_direction(fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if Input.is_action_pressed("move_right") or Input.is_action_pressed("move_left"):
		return Vector2.RIGHT if Input.is_action_pressed("move_right") else Vector2.LEFT
	if not actor.is_on_floor():
		if Input.is_action_pressed("move_up"):
			return Vector2.UP
		if Input.is_action_pressed("move_down"):
			return Vector2.DOWN
	if fallback != Vector2.ZERO:
		return fallback
	return Vector2.RIGHT if body_sprite.flip_h else Vector2.LEFT


func combo_offset() -> int:
	return current_step if attack_direction.y == 0.0 else 0


func capture_attack_direction() -> Vector2:
	var fallback := Vector2.ZERO
	if actor.is_dashing:
		fallback = actor.dash_dir
	elif inputs.has_action(actor, &"dash"):
		fallback = inputs.peek(actor).payload.direction
	return input_attack_direction(fallback)


func _next_step(direction: Vector2, offset: int) -> int:
	# 竖向普攻始终重复单段；切回水平时从第一段开始。
	return 1 if direction.y != 0.0 or attack_direction.y != 0.0 else offset % 2 + 1


func request_attack(direction: Vector2 = Vector2.ZERO) -> void:
	if actor.is_dead or knives_in_flight:
		return
	if actor.riposte_ready and not is_attacking and not is_winding_up() and not is_recovering():
		if direction == Vector2.ZERO:
			direction = capture_attack_direction()
		cancel_attack()
		actor.riposte_ready = false
		if actor.is_dashing:
			actor.is_dashing = false
			actor._end_dash()
			actor.get_node("DashThrust").finish()
		_vertical_recovery_left = 0.0
		_start_attack(1, direction, true)
		return
	if _dash_end_attack_queued:
		return
	if direction == Vector2.ZERO:
		direction = capture_attack_direction()
	if inputs.has_action(actor, &"dash"):
		# 此输入排在已缓存的冲刺之后，不属于当前挥砍的连段输入。
		inputs.enqueue(actor, &"attack", maxf(0.0, attack_duration() - _elapsed) + attack_recovery
			+ actor.dash_duration + inputs.preinput_window,
			{"combo_offset": combo_offset(), "direction": direction})
		return
	# 已接受的按键独占缓冲，连续按键不能无限推迟出刀；后续判断仍优先处理冲刺转换。
	if _pending_attack > 0.0 and not actor.is_dashing:
		return
	if actor.is_dashing:
		var arm_slam: bool = not actor.is_on_floor() and actor.dash_dir.y > 0.99 and slam_preland_window > 0.0
		# 起步阶段的输入仍优先转为突刺；之后仅在末尾窗口缓存冲刺结束后的普攻。
		var thrust := actor.get_node_or_null("DashThrust") as DashThrust
		var time_until_end: float = actor.dash_time_until_end()
		if thrust != null and thrust.can_claim_dash():
			_fire_thrust()
		elif dash_end_attack_buffer_window > 0.0 \
				and time_until_end <= dash_end_attack_buffer_window + 0.000001:
			inputs.enqueue(actor, &"attack", time_until_end + inputs.preinput_window,
				{"combo_offset": _dash_combo_offset, "direction": direction})
		if arm_slam:
			_slam_window_left = slam_preland_window
		return
	if is_winding_up():
		return
	if is_recovering():
		if not _queued:
			_queued = true
			_queued_direction = direction
		return
	if direction.y == 0.0:
		_vertical_pending = false
	if direction.y != 0.0 and not is_attacking and _vertical_recovery_left > 0.000001:
		if not _vertical_pending:
			_vertical_pending = true
			_vertical_pending_direction = direction
		return
	if not is_attacking:
		if _followup_left > 0.0:
			# 在连段保持窗口内输入攻击，视为立即确认下一段。
			_begin_windup(_next_step(direction, current_step), direction)
		elif attack_buffer > 0.0:
			_pending_attack = attack_buffer
			_pending_direction = direction
		else:
			_begin_windup(1, direction)
	elif _elapsed + 0.000001 >= frame_duration * 2.0:
		_queued = true
		_queued_direction = direction


## 前摇可取消；挥砍和后摇期间只能缓存冲刺。
func allows_dash() -> bool:
	return not is_attacking and not is_recovering()


## 检查攻击输入是否仍在等待缓冲结束。
## 缓冲中的按键已是明确攻击请求，因此窗口内到来的冲刺应将其转为突刺。
func has_pending_attack() -> bool:
	return _pending_attack > 0.0 or is_winding_up()


func is_winding_up() -> bool:
	return _windup_left > 0.0


func is_recovering() -> bool:
	return _recovery_left > 0.0


func locks_movement() -> bool:
	return is_attacking or has_pending_attack() or is_recovering()


## 空中前摇与挥舞期间阻止下落；后摇及未攻击时恢复正常下落。
func suspends_fall() -> bool:
	return (is_attacking and not knives_in_flight) or has_pending_attack()


func interrupt_windup() -> void:
	if has_pending_attack():
		cancel_attack()


func _on_actor_dash_started(_direction: Vector2) -> void:
	_vertical_pending = false
	if is_winding_up():
		cancel_attack()
		return
	_dash_combo_offset = actor.dash_combo_offset if actor.buffered_dash_start else (
		combo_offset() if _followup_left > 0.0 else 0)
	if _pending_attack > 0.0:
		var converts_to_thrust := attack_buffer - _pending_attack <= attack_dash_window
		_pending_attack = 0.0
		if converts_to_thrust:
			_fire_thrust()


func _fire_thrust() -> bool:
	if knives_in_flight:
		return false
	var thrust := actor.get_node_or_null("DashThrust") as DashThrust
	if thrust == null or not thrust.request_attack():
		return false
	var offset := _dash_combo_offset
	cancel_attack()
	_dash_combo_offset = offset
	if offset > 0:
		current_step = offset
		_followup_left = combo_followup_window
	return true


func cancel_attack() -> void:
	if knives_in_flight:
		return
	var was_in_action := locks_movement()
	_release_current_visuals()
	cross_hitbox.deactivate()
	for hitbox in hitboxes:
		hitbox.deactivate()
	is_attacking = false
	_queued = false
	_vertical_pending = false
	_followup_left = 0.0
	_pending_attack = 0.0
	_windup_left = 0.0
	_recovery_left = 0.0
	_slam_window_left = 0.0
	_slam_hitbox_left = 0.0
	if is_instance_valid(_slam_hitbox):
		_slam_hitbox.deactivate()
	inputs.clear(actor)
	_dash_combo_offset = 0
	current_step = 0
	if was_in_action:
		attack_interrupted.emit()


func _on_attack_blocked(_defender: Hurtbox, _hit_pos: Vector2) -> void:
	if knives_in_flight:
		knives_in_flight = false
		if is_instance_valid(flying_knives):
			flying_knives.abort_attack()
		flying_knives = null
	cancel_attack()
	_recovery_left = attack_recovery


func attack_duration() -> float:
	return frame_duration * 5.0


func chain_time() -> float:
	return frame_duration * 4.0


func _finish_swing() -> void:
	if attack_direction.y != 0.0:
		_vertical_recovery_left = vertical_attack_interval
	is_attacking = false
	_queued = false
	for hitbox in hitboxes:
		hitbox.deactivate()
	_release_current_visuals()
	cross_hitbox.deactivate()
	_followup_left = combo_followup_window
	_recovery_left = attack_recovery
	attack_finished.emit(current_step)


func _setup_slam_hitbox() -> void:
	var shape_node := CollisionShape2D.new()
	shape_node.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(108.0, 36.0)
	shape_node.shape = rect
	_slam_hitbox = Hitbox.new()
	_slam_hitbox.name = "DiveSlamHitbox"
	_slam_hitbox.position = Vector2(0.0, -18.0)
	_slam_hitbox.collision_layer = 8
	_slam_hitbox.collision_mask = 64
	_slam_hitbox.monitoring = false
	_slam_hitbox.owner_actor = actor
	_slam_hitbox.use_owner_origin = false
	_slam_hitbox.allows_melee_trade = false
	_slam_hitbox.attack_direction = Vector2.ZERO
	_slam_hitbox.add_child(shape_node)
	add_child(_slam_hitbox)
	_slam_hitbox.set_physics_process(false)
	_slam_hitbox.hit_confirmed.connect(_on_slam_hit_confirmed)


func _on_slam_hit_confirmed(_data: AttackData, _target: Node2D, hit_pos: Vector2) -> void:
	play_hit_feedback(hit_pos, Vector2.UP)


func notify_landed() -> void:
	if _slam_window_left <= 0.0 or actor.is_dead:
		_slam_window_left = 0.0
		return
	_slam_window_left = 0.0
	var impact_pos := actor.global_position
	var vfx := DIVE_SLAM_VFX.new()
	vfx.effect_intensity = effect_intensity
	vfx.global_position = impact_pos
	get_tree().current_scene.add_child(vfx)
	var data: AttackData = slam_attack_data if slam_attack_data != null else attack_data
	if data != null and is_instance_valid(_slam_hitbox):
		_slam_hitbox.activate(data)
		_slam_hitbox_left = 0.08
		_slam_hitbox._physics_process(0.0)
	juice.shake(2.2, 0.12, Vector2.DOWN)
	dive_slam_triggered.emit(impact_pos)


func advance_combat(delta: float) -> void:
	_slam_window_left = maxf(0.0, _slam_window_left - delta)
	if _slam_hitbox_left > 0.0 and is_instance_valid(_slam_hitbox):
		_slam_hitbox._physics_process(0.0)
		_slam_hitbox_left = maxf(0.0, _slam_hitbox_left - delta)
		if _slam_hitbox_left <= 0.0:
			_slam_hitbox.deactivate()
	if knives_in_flight:
		_vertical_recovery_left = maxf(0.0, _vertical_recovery_left - delta)
		return
	var buffered: Dictionary = inputs.peek(actor)
	if not buffered.is_empty() and buffered.action == &"attack":
		if actor.is_dashing:
			_vertical_recovery_left = maxf(0.0, _vertical_recovery_left - delta)
			return
		# BasicAttack 先于 DashThrust 执行；开始挥砍前先结算突刺最后一段扫掠，避免两者伤害窗口重叠。
		var thrust := actor.get_node_or_null("DashThrust") as DashThrust
		if thrust != null and thrust.active:
			thrust._physics_process(0.0)
		if get_tree().paused:
			return
		inputs.consume(actor)
		var offset: int = int(buffered.payload.get("combo_offset", 0))
		var direction: Vector2 = buffered.payload.get("direction", actor.dash_dir)
		var next_offset := offset if offset > 0 else (current_step if _followup_left > 0.0 else 0)
		_begin_windup(_next_step(direction, next_offset), direction)
	if actor.is_dashing:
		# 冲刺全程保留连段位置，包括末尾预输入窗口。
		_vertical_recovery_left = maxf(0.0, _vertical_recovery_left - delta)
		return
	var remaining := delta
	while remaining > 0.000001:
		if is_recovering():
			var wait := minf(remaining, _recovery_left)
			_recovery_left = maxf(0.0, _recovery_left - wait)
			_vertical_recovery_left = maxf(0.0, _vertical_recovery_left - wait)
			remaining -= wait
			if _recovery_left > 0.000001:
				return
			_recovery_left = 0.0
			if _queued:
				_queued = false
				if not inputs.has_action(actor, &"dash"):
					_begin_windup(_next_step(_queued_direction, current_step), _queued_direction)
		if is_winding_up():
			var wait := minf(remaining, _windup_left)
			_windup_left = maxf(0.0, _windup_left - wait)
			_vertical_recovery_left = maxf(0.0, _vertical_recovery_left - wait)
			remaining -= wait
			if _windup_left > 0.000001:
				return
			_windup_left = 0.0
			_start_attack(_windup_step, _windup_direction)
			continue
		if _vertical_pending and not is_attacking:
			var wait := minf(remaining, _vertical_recovery_left)
			_vertical_recovery_left = maxf(0.0, _vertical_recovery_left - wait)
			remaining -= wait
			if _vertical_recovery_left > 0.000001:
				return
			var direction := _vertical_pending_direction
			_vertical_pending = false
			_begin_windup(1, direction)
			continue
		if _pending_attack > 0.0:
			# 缓冲期间尚未生成刀光，只需等待倒计时结束。
			var spent := minf(remaining, _pending_attack)
			_pending_attack -= spent
			_vertical_recovery_left = maxf(0.0, _vertical_recovery_left - spent)
			remaining -= spent
			if _pending_attack > 0.000001:
				return
			_pending_attack = 0.0
			_begin_windup(1, _pending_direction)
			continue
		if not is_attacking:
			_vertical_recovery_left = maxf(0.0, _vertical_recovery_left - remaining)
			_followup_left = maxf(0.0, _followup_left - remaining)
			return
		var event_time := attack_duration()
		var source_step := attack_duration() / SlashVisual.PLAYBACK_TICKS
		var next_source_tick := (floori(_elapsed / source_step + 0.00001) + 1) * source_step
		var step_delta := minf(remaining, minf(event_time, next_source_tick) - _elapsed)
		var i := current_step - 1
		visuals[i].advance_active(maxf(0.0, step_delta))
		if i == 2 and is_instance_valid(cross_visual):
			cross_visual.advance_active(maxf(0.0, step_delta))
		_update_sword_hitbox(i)
		if not is_attacking:
			return
		_elapsed += step_delta
		_vertical_recovery_left = maxf(0.0, _vertical_recovery_left - step_delta)
		remaining -= step_delta
		if _elapsed + 0.000001 >= event_time:
			var repeat := _queued
			var direction := _queued_direction
			_finish_swing()
			if repeat and not inputs.has_action(actor, &"dash"):
				if is_recovering():
					_queued = true
				else:
					_begin_windup(_next_step(direction, current_step), direction)
		# 在命中姿态处停止推进；场景暂停后不再消耗本步剩余时间，避免快速子步越过顿帧。
		if get_tree().paused:
			return


func _begin_windup(step: int, direction: Vector2) -> void:
	if direction.y != 0.0 and _vertical_recovery_left > 0.000001:
		_vertical_pending = true
		_vertical_pending_direction = direction
		return
	if attack_windup <= 0.0:
		_start_attack(step, direction)
		return
	if direction.x != 0.0:
		body_sprite.flip_h = direction.x > 0.0
	_windup_step = step
	_windup_direction = direction
	_windup_left = attack_windup
	attack_windup_started.emit(step)


func _start_attack(step: int, direction: Vector2 = Vector2.ZERO, riposte: bool = false) -> void:
	if knives_in_flight:
		return
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT if body_sprite.flip_h else Vector2.LEFT
	if direction.y != 0.0 and _vertical_recovery_left > 0.000001:
		if not _vertical_pending:
			_vertical_pending = true
			_vertical_pending_direction = direction
		return
	_vertical_pending = false
	_windup_left = 0.0
	_recovery_left = 0.0
	if direction.y != 0.0:
		step = 1
	else:
		body_sprite.flip_h = direction.x > 0.0
	attack_direction = direction
	if step == 3:
		_launch_knives()
		return
	_release_current_visuals()
	cross_hitbox.deactivate()
	for hitbox in hitboxes:
		hitbox.deactivate()
	current_step = step
	is_attacking = true
	_elapsed = 0.0
	_followup_left = 0.0
	_queued = false
	var i := step - 1
	var facing := 1.0 if body_sprite.flip_h else -1.0
	# 围绕同一个躯干原点旋转整套效果与判定，四向不引入额外尺寸倍率。
	slashes[i].position = Vector2(0, -28)
	slashes[i].rotation = direction.angle() if direction.y != 0.0 else 0.0
	slashes[i].scale = Vector2.ONE if direction.y != 0.0 else Vector2(facing, 1.0)
	var effect := SLASH_SCENE.instantiate() as SlashVisual
	effect.follow_actor = actor
	effect.direction = -1.0 if step == 2 else 1.0
	# 保持起手角度与半径，让竖向收刀角度关于攻击轴与起手对称。
	effect.symmetric_sweep = direction.y != 0.0
	if step == 3:
		_setup_cross_visual(effect, -1.0)
	effect.slash_scale = slash_scale * attack_range_scale * (riposte_scale_multiplier if riposte else 1.0)
	effect.fade_duration = trail_fade_duration
	effect.distortion_strength = distortion_strength * effect_intensity
	effect.sweep_particle_count = roundi(sweep_particle_count * effect_intensity)
	effect.rotation = slashes[i].rotation
	effect.scale = slashes[i].scale
	get_tree().current_scene.add_child(effect)
	if riposte:
		(effect.material as ShaderMaterial).set_shader_parameter("color_palette", RIPOSTE_PALETTE)
		effect.light_color = Color(1.0, 0.78, 0.28, 1.0)
	visuals[i] = effect
	effect.start(attack_duration(), slash_glow_energy * effect_intensity)
	if step == 3:
		cross_visual = SLASH_SCENE.instantiate() as SlashVisual
		_setup_cross_visual(cross_visual, 1.0)
		cross_visual.follow_actor = actor
		cross_visual.direction = 1.0
		cross_visual.slash_scale = effect.slash_scale
		cross_visual.fade_duration = trail_fade_duration
		cross_visual.distortion_strength = distortion_strength * effect_intensity
		cross_visual.sweep_particle_count = roundi(sweep_particle_count * effect_intensity)
		cross_visual.scale = Vector2(facing, 1.0)
		get_tree().current_scene.add_child(cross_visual)
		cross_visual.start(attack_duration(), slash_glow_energy * effect_intensity)
	_strike_cancelled[i] = false
	hitboxes[i].attack_direction = direction
	hitboxes[i].activate(attack_data)
	if step == 3:
		cross_hitbox.attack_direction = direction
		cross_hitbox.activate(attack_data)
		_cross_hits.clear()
		hitboxes[i]._hit_targets = _cross_hits
		cross_hitbox._hit_targets = _cross_hits
	_update_sword_hitbox(i)
	if is_attacking:
		attack_started.emit(step)


func _update_sword_hitbox(i: int) -> void:
	_update_blade_hitbox(hitboxes[i], visuals[i], i)
	if i == 2:
		_update_blade_hitbox(cross_hitbox, cross_visual, i)


func _update_blade_hitbox(box: Hitbox, visual: SlashVisual, i: int) -> void:
	# 使用本次刀光的尺寸快照，避免运行中调参导致视觉与判定错位。
	var size_ratio := visual.slash_scale / SlashVisual.DEFAULT_SLASH_SCALE
	var vector := visual.main_vector * visual.slash_scale
	var length := vector.length() * 0.9
	if i == 2:
		var previous := visual.raw_vector_at(visual.source_tick - 1) * visual.slash_scale
		box.position = (previous + vector) * 0.5
		box.rotation = (vector - previous).angle() - PI / 2.0
		length = previous.distance_to(vector)
	else:
		# 从躯干中心连到原来的刀尖，补上持握点附近的近身盲区。
		# 保留刀尖与判定宽度，前后方向仍由 Hitbox 的单向过滤控制。
		var tip := visual.center_offset + vector
		box.position = tip * 0.5
		box.rotation = tip.angle() - PI / 2.0
		length = tip.length()
	var capsule := box.get_node("CollisionShape2D").shape as CapsuleShape2D
	capsule.radius = 11.25 * size_ratio
	capsule.height = maxf(capsule.radius * 2.0, length + capsule.radius * 2.0)
	box.active = (i == current_step - 1 and is_attacking
		and visual.is_active_pose() and not _strike_cancelled[i])
	if box.active:
		box._physics_process(0.0)


func _on_hit_confirmed(_data: AttackData, _target: Node2D, hit_pos: Vector2) -> void:
	visuals[current_step - 1].flash_hit()
	if current_step == 3 and is_instance_valid(cross_visual):
		cross_visual.flash_hit()
	# 仅空中向下普攻命中时反弹；共享命中反馈不施加速度，避免影响突刺与飞刀。
	if attack_direction == Vector2.DOWN and not actor.is_on_floor() and actor._enemy_impulse_left <= 0.0:
		actor.velocity.y = -220.0
		actor.can_cut_jump = false
	play_hit_feedback(hit_pos, (attack_direction + Vector2(0, -0.2)).normalized())


func play_hit_feedback(hit_pos: Vector2, direction: Vector2, stop_duration: float = -1.0) -> void:
	var impact := IMPACT_SCENE.instantiate() as AttackImpact
	impact.particle_count = maxi(1, roundi(impact_particle_count * effect_intensity))
	impact.glow_energy = impact_glow_energy * effect_intensity
	impact.direction = direction
	get_tree().current_scene.add_child(impact)
	impact.global_position = hit_pos
	actor.restore_dash_on_hit()
	juice.hitstop(hitstop_duration if stop_duration < 0.0 else stop_duration)
	juice.shake(hit_shake_intensity, hit_shake_duration)


func _setup_cross_visual(effect: SlashVisual, lane: float) -> void:
	effect.cross_lane = lane
	effect.cross_center = cross_forward
	effect.cross_half_width = cross_half_width
	effect.cross_half_height = cross_half_height


func _release_current_visuals() -> void:
	if current_step != 0 and is_instance_valid(visuals[current_step - 1]):
		visuals[current_step - 1].release()
	if current_step == 3 and is_instance_valid(cross_visual):
		cross_visual.release()


func _launch_knives() -> void:
	_release_current_visuals()
	for box in hitboxes:
		box.deactivate()
	cross_hitbox.deactivate()
	current_step = 3
	is_attacking = true
	knives_in_flight = true
	_queued = false
	_pending_attack = 0.0
	_followup_left = 0.0
	flying_knives = FlyingKnives.new()
	flying_knives.actor = actor
	flying_knives.combat = self
	flying_knives.travel_direction = Vector2.RIGHT if body_sprite.flip_h else Vector2.LEFT
	var camera := get_viewport().get_camera_2d()
	var zoom_x := camera.zoom.x if camera != null else 1.0
	var playfield := get_tree().get_first_node_in_group(&"playfield_frame") as Control
	# 投掷距离按地图可见宽度计算，左右 HUD 空间不计入。
	var playfield_width := playfield.size.x if playfield != null else get_viewport_rect().size.x
	flying_knives.travel_distance = playfield_width / maxf(zoom_x, 0.01) * 0.5 * knife_distance_scale * attack_range_scale
	flying_knives.hold_duration = knife_hold_duration
	flying_knives.outbound_duration = knife_outbound_duration
	flying_knives.return_speed = knife_return_speed
	flying_knives.knife_scale = knife_scale * attack_range_scale
	flying_knives.sweep_particle_rate = knife_sweep_particle_rate
	flying_knives.tip_glow_energy = knife_tip_glow_energy
	flying_knives.attack_data = attack_data
	flying_knives.position = actor.global_position + Vector2(0,-28) \
		+ flying_knives.travel_direction * flying_knives.spawn_forward_offset()
	flying_knives.returned.connect(_on_knives_returned)
	get_tree().current_scene.add_child(flying_knives)
	attack_started.emit(3)


func _on_knives_returned() -> void:
	knives_in_flight = false
	is_attacking = false
	_elapsed = attack_duration()
	_followup_left = combo_followup_window
	_recovery_left = attack_recovery
	attack_finished.emit(3)
