extends Node

# 游戏手感：顿帧、震屏与顿帧输入缓存。
# 此单例统一管理冻结与镜头位移，调用方无需自行处理暂停。
# Juice.hitstop(0.035)：冻结整个游戏 35 毫秒。
# Juice.shake(2.0, 0.12, Vector2.RIGHT)：沿指定轴震屏。
# Juice.shake(1.2, 0.1)：沿两个轴震屏。
# 冻结期间再次请求顿帧时，取剩余时长与新请求中的较大值，避免冲刺的轻顿帧缩短重击顿帧。
# 场景树暂停时，游戏节点不会执行 _physics_process，因此必须额外记录冻结期间的按键。
# 冻结结束时通过 actions_flushed 按顺序一次性分发这些指令，避免冲刺攻击退化为普通冲刺。

## 冻结结束时发出一次信号，包含冻结期间的按键，每种动作最多一次。
## 接收方应将其视为新的缓存请求，而非按键仍被按住。
signal actions_flushed(actions: Array)
## 首次捕获冻结期间的按键时发出，供输入系统同时保存方向快照。
signal action_buffered(action: StringName)

## 冻结期间需要缓存的动作，覆盖玩家在暂停时可以发出的指令。
const TRACKED_ACTIONS: Array[StringName] = [&"attack", &"dash", &"jump", &"parry",
	&"suspend_knives", &"time_step", &"private_square"]

@export var hitstop_enabled: bool = true
@export var screen_shake_enabled: bool = true

var hitstop_remaining: float = 0.0
var shake_remaining: float = 0.0

var _owns_pause: bool = false
var _buffered: Array[StringName] = []
## 上次采样的按键状态。使用边沿检测补充 just_pressed，兼容渲染帧与物理帧之间的按键时序。
var _held: Dictionary = {}

var _camera: Camera2D
var _camera_base_offset := Vector2.ZERO
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _shake_clock: float = 0.0
## 镜头位移的单位轴向；零向量表示沿两个轴抖动。
var _shake_axis := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 在所有游戏节点完成当前物理步后采样输入。
	# 冲刺可能在玩家的 _physics_process 中暂停场景，使后续攻击控制器无法读到按键；
	# 因此采样必须安排在最后，才能保留触发冻结这一帧的输入。
	process_physics_priority = 100


# 顿帧管理。

## 冻结整个场景树 duration 秒，并保留期间的按键，在冻结结束后分发。
## 禁用顿帧、时长无效或其他系统已占用暂停时拒绝请求，返回 false。
func hitstop(duration: float = 0.035) -> bool:
	if not hitstop_enabled or duration <= 0.0:
		return false
	# 不接管菜单或其他系统发起的暂停。
	if get_tree().paused and not _owns_pause:
		return false
	hitstop_remaining = maxf(hitstop_remaining, duration)
	_owns_pause = true
	get_tree().paused = true
	return true


func is_hitstopping() -> bool:
	return _owns_pause and hitstop_remaining > 0.0


# 震屏管理。

## 震动镜头；传入方向时只沿该轴位移，适合表现冲刺的方向性冲击。
## 不传方向时沿两个轴抖动，适合没有明确方向的命中反馈。
func shake(intensity: float = 1.2, duration: float = 0.1,
		direction: Vector2 = Vector2.ZERO) -> void:
	if not screen_shake_enabled or intensity <= 0.0 or duration <= 0.0:
		return
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	if camera != _camera or shake_remaining <= 0.0:
		_restore_camera()
		_camera = camera
		_camera_base_offset = camera.offset
		_shake_clock = 0.0
	_shake_strength = maxf(_shake_strength, intensity)
	_shake_duration = maxf(shake_remaining, duration)
	shake_remaining = _shake_duration
	_shake_axis = direction.normalized() if direction != Vector2.ZERO else Vector2.ZERO


## 当前震屏使用的轴向；零向量表示沿两个轴抖动。
func shake_axis() -> Vector2:
	return _shake_axis


# 逐帧更新。

func _process(delta: float) -> void:
	_tick_hitstop(delta)
	_tick_shake(delta)


func _physics_process(_delta: float) -> void:
	_poll_actions()


func _tick_hitstop(delta: float) -> void:
	if not _owns_pause:
		return
	hitstop_remaining = maxf(0.0, hitstop_remaining - delta)
	if hitstop_remaining > 0.0:
		return
	_owns_pause = false
	get_tree().paused = false
	# 场景恢复运行，将暂停期间收集的指令交还给游戏逻辑。
	_flush_actions()


## 记录会被冻结吞掉的按键；非冻结期间由各节点自行读取输入。
## 此方法在物理步末尾执行，即使场景在当前物理步才被冻结，也能保留同一步中的输入。
func _poll_actions() -> void:
	for action in TRACKED_ACTIONS:
		var held := Input.is_action_pressed(action)
		var was_held: bool = _held.get(action, false)
		var pressed_now := held and not was_held
		_held[action] = held
		if not _owns_pause:
			continue
		if not pressed_now and not Input.is_action_just_pressed(action):
			continue
		if not _buffered.has(action):
			_buffered.append(action)
			action_buffered.emit(action)


func _flush_actions() -> void:
	if _buffered.is_empty():
		return
	var actions := _buffered.duplicate()
	_buffered.clear()
	actions_flushed.emit(actions)


func _tick_shake(delta: float) -> void:
	if shake_remaining <= 0.0:
		return
	shake_remaining = maxf(0.0, shake_remaining - delta)
	_shake_clock += delta
	if is_instance_valid(_camera):
		var envelope := pow(shake_remaining / _shake_duration, 2.0)
		var wave: Vector2
		if _shake_axis == Vector2.ZERO:
			wave = Vector2(sin(_shake_clock * 140.0), cos(_shake_clock * 173.0))
		else:
			# 只沿指定轴位移，使镜头冲击方向与冲刺方向一致。
			wave = _shake_axis * sin(_shake_clock * 130.0)
		_camera.offset = _camera_base_offset + wave * _shake_strength * envelope
		_camera.force_update_scroll()
	if shake_remaining <= 0.0:
		_restore_camera()


func _restore_camera() -> void:
	if is_instance_valid(_camera):
		_camera.offset = _camera_base_offset
		_camera.force_update_scroll()
	_camera = null
	_shake_strength = 0.0
	_shake_axis = Vector2.ZERO


func reset_feedback() -> void:
	_restore_camera()
	shake_remaining = 0.0
	hitstop_remaining = 0.0
	_buffered.clear()
	if _owns_pause:
		_owns_pause = false
		get_tree().paused = false


func _exit_tree() -> void:
	_restore_camera()
	if _owns_pause:
		get_tree().paused = false
