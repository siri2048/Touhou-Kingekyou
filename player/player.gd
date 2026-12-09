extends CharacterBody2D

## 冲刺实际触发时发出，供攻击控制器决定是否领取攻击并转为突刺。
signal dash_started(direction: Vector2)

# 平台跳跃角色控制器。
# 所有移动共用 CharacterBody2D 的速度，通过计时器和状态标记协调：
# 奔跑具有加速度和摩擦力，空中控制略弱；土狼时间与跳跃缓存提供操作容错。
# 跳跃支持松键截断、较重的下落和较轻的顶点重力；空中跳跃次数在落地时恢复。
# 冲刺以固定速度沿四向移动，横向优先，受冷却和每次腾空的次数限制。
# 贴墙滑落减缓下坠；蹬墙跳向上并远离墙面，短暂锁定转向，同时恢复冲刺与空中跳跃。
# 调节参数均已导出，可在检查器中调整，也支持运行时调试。

# 调参应修改 player.tscn 中 Player 根节点的属性。
# 避免在 main.tscn 的 Player 场景实例上重复覆盖同一属性：实例覆盖值优先于源场景与脚本默认值，容易误以为调参没有生效。

# 水平移动。
@export_group("Run")
@export var speed: float = 130.0
@export var acceleration: float = 1300.0
@export var friction: float = 1600.0

# 跳跃。
@export_group("Jump")
@export var jump_velocity: float = -300.0
@export var double_jump_velocity: float = -260.0  # 第二次空中跳跃的速度，力度略弱。
@export var jump_cut: float = 0.45
@export var max_air_jumps: int = 1       # 离地后额外允许的跳跃次数。

# 冲刺：按住方向键瞄准，以固定速度沿四向突进，受冷却限制，每次腾空可用一次。
@export_group("Dash")
@export var dash_speed: float = 340.0
@export var dash_duration: float = 0.14
@export var dash_cooldown: float = 0.35
## 冲刺结束后保留的竖向速度比例。向上冲刺保留少量上升惯性，向下冲刺几乎不保留，避免猛撞地面。
@export var dash_end_speed_mult: float = 0.5
## 是否允许站在地面时直接向上冲刺；关闭后地面冲刺仅允许水平方向。
@export var allow_ground_up_dash: bool = true
## 冲刺起手的轻顿帧，时长应足以表现冲击而不显得迟滞。
@export_range(0.0, 0.1, 0.005) var dash_hitstop: float = 0.025
## 冲刺起手的镜头冲击，仅沿冲刺方向移动。
@export_range(0.0, 8.0, 0.1) var dash_shake_intensity: float = 2.0
@export_range(0.0, 0.3, 0.01) var dash_shake_duration: float = 0.12

# 贴墙滑落与蹬墙跳。
@export_group("Wall")
@export var wall_slide_speed: float = 55.0    # 贴墙滑落时的最大下坠速度。
@export var wall_jump_velocity: float = -300.0  # 蹬墙跳向上的速度。
@export var wall_jump_push: float = 170.0   # 蹬墙跳远离墙面的横向速度。
@export var wall_jump_lock: float = 0.12    # 蹬墙后的短暂输入锁定，避免立刻抵消蹬出动作。

# 操作容错窗口，单位为秒。
@export_group("Forgiveness")
@export var coyote_time: float = 0.10
@export var jump_buffer: float = 0.10
## 场景因顿帧暂停时，冲刺按键恢复运行后继续保留的时间。
@export var dash_buffer: float = 0.10

# 重力手感。
var base_gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
@export_group("Gravity")
@export var rise_gravity_mult: float = 0.9
@export var fall_gravity_mult: float = 1.5
@export var max_fall_speed: float = 400.0
@export var apex_speed_threshold: float = 45.0
@export var apex_gravity_mult: float = 0.55

# 像素对齐绘制。
@export_group("Pixel Art")
## 一个美术像素对应的世界尺寸。精灵以一比一绘制，12 × 12 的帧占 12 个世界单位宽。
## 设为 1.0 时对齐整像素；若精灵使用两倍像素尺寸绘制，可设为 2.0。
@export var pixel_size: float = 1.0
## 像素对齐只移动绘制精灵，物理角色仍保留亚像素位置，保证移动与碰撞平滑；可关闭以观察差异。
@export var snap_to_pixel_grid: bool = true

@export_group("")

# 运行时状态。
var coyote_timer = 0.0
var jump_buffer_timer = 0.0
var air_jumps_left = 0

# 冲刺与贴墙状态。
var dash_sequence: int = 0
## 仅在发出缓存冲刺的 dash_started 信号期间设为真，用于保留此前挥砍的连段位置。
var buffered_dash_start: bool = false
var dash_combo_offset: int = 0
var is_dashing = false
var dash_timer = 0.0
var dash_cooldown_timer = 0.0
var can_dash = true
var dash_dir = Vector2.RIGHT
var wall_jump_lock_timer = 0.0
var is_wall_sliding = false
var double_jump_timer = 0.0   # 大于零时显示二段跳翻转动画。
var can_cut_jump = false      # 只有实际跳跃可被松键截断，冲刺产生的上升惯性不可截断。
## 保留冻结期间按下的冲刺，使其在恢复运行后的首个有效时机执行，避免被暂停吞掉。
var dash_buffer_timer = 0.0

@onready var animated_sprite = $Sprite
@onready var juice: Node = get_node_or_null("/root/Juice")

# 缓存场景中精灵相对角色的偏移，脚部位于角色原点；避免像素对齐时读回自身修改后的结果。
var _sprite_offset := Vector2.ZERO


func _ready():
	$Hurtbox.owner_actor = self
	_sprite_offset = animated_sprite.position
	get_node("/root/InputBuffer").register_actor(self)
	if juice != null:
		juice.actions_flushed.connect(_on_actions_flushed)


## 顿帧期间按下的输入，在冻结结束后按批次一次性送达。
func _on_actions_flushed(actions: Array) -> void:
	for action in actions:
		match action:
			&"jump":
				jump_buffer_timer = jump_buffer


func _process(_delta):
	_snap_sprite_to_pixel_grid()


# 绘制精灵对齐美术像素网格，物理角色则保留亚像素位置。
# 例如角色横坐标为 12.37 时，若直接绘制，像素会偏离场景网格，产生相对背景漂浮的观感。
func _snap_sprite_to_pixel_grid():
	var target := global_position + _sprite_offset
	if not snap_to_pixel_grid:
		animated_sprite.global_position = target
		return
	var grid := maxf(pixel_size, 0.001)
	animated_sprite.global_position = (target / grid).round() * grid


func _physics_process(delta):
	get_node("/root/InputBuffer").tick(self, delta)
	# 冲刺覆盖常规运动，期间忽略重力与转向，只按冲刺速度移动。
	_tick_dash(delta)
	if double_jump_timer > 0.0:
		double_jump_timer -= delta
	if dash_buffer_timer > 0.0:
		dash_buffer_timer -= delta
	if is_dashing:
		# 冲刺期间继续记录跳跃，保证冲刺接跳跃以及冲刺落地后的跳跃不丢输入。
		if Input.is_action_just_pressed("jump"):
			jump_buffer_timer = jump_buffer
		_update_animation()
		move_and_slide()
		return

	_apply_gravity(delta)
	_handle_wall_slide(delta)
	_handle_jump(delta)
	_handle_horizontal(delta)
	_try_start_dash()
	_update_animation()
	move_and_slide()


func _apply_gravity(delta):
	if not is_on_floor():
		var mult = rise_gravity_mult if velocity.y < 0.0 else fall_gravity_mult
		if absf(velocity.y) < apex_speed_threshold:
			mult *= apex_gravity_mult
		velocity.y += base_gravity * mult * delta
		velocity.y = min(velocity.y, max_fall_speed)


# 跳跃优先级：蹬墙跳、地面跳、空中跳。
func _handle_jump(delta):
	# 落地时恢复土狼时间与空中跳跃次数。
	if is_on_floor():
		coyote_timer = coyote_time
		air_jumps_left = max_air_jumps
	else:
		coyote_timer = max(coyote_timer - delta, 0.0)

	# 跳跃键同时用于向上瞄准冲刺，因此跳跃与冲刺同按时不应额外消耗一次跳跃。
	# 根据 _get_dash_direction() 的结果判断，因为按住横向键时仍优先横向冲刺。
	var aiming_up_dash = _dash_pressed() and _can_dash() \
		and _get_dash_direction().y < 0.0
	if Input.is_action_just_pressed("jump") and not aiming_up_dash:
		jump_buffer_timer = jump_buffer
	else:
		jump_buffer_timer = max(jump_buffer_timer - delta, 0.0)

	# 空中贴墙时缓存的跳跃优先触发蹬墙跳。
	if jump_buffer_timer > 0.0 and is_on_wall_only() and not is_on_floor():
		_do_wall_jump()
		jump_buffer_timer = 0.0
	# 缓存跳跃与土狼时间重叠时，按普通地面跳处理。
	elif jump_buffer_timer > 0.0 and coyote_timer > 0.0:
		velocity.y = jump_velocity
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		can_cut_jump = true
	# 否则消耗一次空中跳跃次数。
	elif jump_buffer_timer > 0.0 and air_jumps_left > 0:
		velocity.y = double_jump_velocity
		air_jumps_left -= 1
		double_jump_timer = 0.45   # 显示二段跳翻转动画。
		jump_buffer_timer = 0.0
		can_cut_jump = true

	# 可变跳高：提前松开跳跃键可缩短跳跃。
	# 只截断真正跳跃的上升速度，向上冲刺后松键不能削掉冲刺保留的上升惯性。
	if Input.is_action_just_released("jump") and velocity.y < 0.0 and can_cut_jump:
		velocity.y *= jump_cut
		can_cut_jump = false
	if velocity.y >= 0.0:
		can_cut_jump = false


# 蹬墙时向上并远离墙面，恢复空中跳跃与冲刺，并短暂锁定转向，便于连续操作。
func _do_wall_jump():
	var wall_normal = get_wall_normal()
	velocity.x = wall_normal.x * wall_jump_push
	velocity.y = wall_jump_velocity
	wall_jump_lock_timer = wall_jump_lock
	can_cut_jump = true
	air_jumps_left = max_air_jumps   # 蹬墙后恢复空中跳跃次数。
	can_dash = true                  # 同时恢复冲刺，支持连续蹬墙操作。
	animated_sprite.flip_h = wall_normal.x > 0.0


# 空中贴墙并持续朝墙输入时减速下滑，而非自由落体，为蹬墙跳提供准备。
func _handle_wall_slide(delta):
	is_wall_sliding = false
	if is_on_floor() or not is_on_wall_only() or velocity.y <= 0.0:
		return
	var direction = Input.get_axis("move_left", "move_right")
	var wall_normal = get_wall_normal()
	# 只有主动朝墙面输入时才允许滑墙。
	if direction != 0.0 and signf(direction) == -signf(wall_normal.x):
		velocity.y = minf(velocity.y, wall_slide_speed)
		is_wall_sliding = true
		animated_sprite.flip_h = wall_normal.x < 0.0


# 更新冲刺与冷却计时，冲刺期间维持固定速度；落地时恢复冲刺次数，每次腾空可用一次。
func _tick_dash(delta):
	if dash_cooldown_timer > 0.0:
		dash_cooldown_timer -= delta
	if is_dashing:
		dash_timer -= delta
		# dash_dir 始终沿坐标轴，冲刺只有一个轴向速度，避免落地后残留横向滑行。
		velocity = dash_dir * dash_speed
		if dash_timer <= 0.0:
			is_dashing = false
			_end_dash()
	if is_on_floor():
		can_dash = true


# 冲刺结束后，横向速度回落到普通奔跑；向上冲刺保留少量惯性，避免突然停滞。
func _end_dash():
	velocity.x = signf(dash_dir.x) * speed if dash_dir.x != 0.0 else 0.0
	if dash_dir.y < 0.0:
		velocity.y = dash_dir.y * dash_speed * dash_end_speed_mult
	else:
		velocity.y = 0.0


# 检查是否按住水平移动键；横向优先于纵向，也用于决定冲刺是否沿水平方向。
func _has_sideways_input() -> bool:
	return Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right")


# 四向冲刺的瞄准优先级：
# 1. 按住左或右时沿该方向冲刺，即使同时按住上或下。
# 2. 否则按住上、下或跳跃键时沿对应竖向冲刺。
# 3. 没有方向输入时沿角色朝向冲刺。
# 禁用斜向冲刺，避免斜向下冲刺落地后保留横向速度而沿地面滑行；
# 沿坐标轴的方向也可防止竖直冲刺因浮点误差产生横向分量。
func _get_dash_direction() -> Vector2:
	if _has_sideways_input():
		return Vector2(1.0 if Input.is_action_pressed("move_right") else -1.0, 0.0)
	# 跳跃键也视为向上，因此跳跃加冲刺仍会瞄准上方。
	if Input.is_action_pressed("jump") or Input.is_action_pressed("move_up"):
		return Vector2(0.0, -1.0)
	if Input.is_action_pressed("move_down"):
		return Vector2(0.0, 1.0)
	# 本项目中 flip_h 为真表示面向右侧，与水平移动及攻击控制器的约定一致。
	return Vector2(1.0 if animated_sprite.flip_h else -1.0, 0.0)


# 返回当前冲刺已运行的时间；非冲刺时返回无穷大，便于直接判断是否处于起步窗口。
func dash_elapsed() -> float:
	if not is_dashing:
		return INF
	return dash_duration - dash_timer


# 判断冲刺当前是否能立即执行。起步阶段可以将攻击转为突刺；
# 末尾预输入通过 InputBuffer 排队，并在连段衔接帧开放后执行。
func _can_dash() -> bool:
	if is_dashing or not can_dash or dash_cooldown_timer > 0.0:
		return false
	var attack := get_node_or_null("BasicAttack") as BasicAttack
	return attack == null or attack.allows_dash()


# 冲刺请求可以来自本帧按键，也可以来自顿帧后保留的按键。
func _dash_pressed() -> bool:
	return Input.is_action_just_pressed("dash") or dash_buffer_timer > 0.0


# 有可用请求与冲刺资源时启动冲刺；优先沿按住的轴向移动，无方向输入时沿角色朝向移动。
func _try_start_dash():
	var inputs := get_node("/root/InputBuffer")
	var buffered: Dictionary = inputs.peek(self)
	var queued_dash: bool = not buffered.is_empty() and buffered.action == &"dash"
	if not _dash_pressed() and not queued_dash:
		return
	if not _can_dash():
		var attack := get_node_or_null("BasicAttack") as BasicAttack
		if not queued_dash and not is_dashing and attack != null \
				and attack.is_attacking and not attack.knives_in_flight \
				and inputs.preinput_window > 0.0 \
				and attack.attack_duration() - attack._elapsed <= inputs.preinput_window + 0.000001:
			inputs.enqueue(self, &"dash", attack.attack_duration() - attack._elapsed
				+ inputs.preinput_window, {"direction": _get_dash_direction(),
				"combo_offset": attack.combo_offset()})
			dash_buffer_timer = 0.0
		return
	# 缓存冲刺与连段共用最后一拍的动作衔接点。
	var attack := get_node_or_null("BasicAttack") as BasicAttack
	if queued_dash and attack != null and attack.is_attacking and not attack.can_chain_action():
		return
	dash_buffer_timer = 0.0
	buffered_dash_start = queued_dash
	dash_combo_offset = int(buffered.payload.get("combo_offset", 0)) if queued_dash else 0
	if not queued_dash and attack != null and attack.can_chain_action():
		dash_combo_offset = attack.combo_offset()
	dash_dir = buffered.payload.direction if queued_dash else _get_dash_direction()
	if queued_dash:
		inputs.consume(self)
	# 不能朝脚下地面冲刺，因此移除向下分量；禁用地面向上冲刺时同样移除向上分量。
	if is_on_floor():
		if dash_dir.y > 0.0 or (dash_dir.y < 0.0 and not allow_ground_up_dash):
			dash_dir.y = 0.0
		if dash_dir == Vector2.ZERO:
			dash_dir = Vector2(1.0 if animated_sprite.flip_h else -1.0, 0.0)
		dash_dir = dash_dir.normalized()
	dash_sequence += 1
	is_dashing = true
	is_wall_sliding = false
	can_cut_jump = false   # 此后冲刺接管竖向速度。
	dash_timer = dash_duration
	dash_cooldown_timer = dash_cooldown
	can_dash = false
	# 仅在冲刺具有水平分量时修改精灵朝向。
	if dash_dir.x != 0.0:
		animated_sprite.flip_h = dash_dir.x > 0.0
	dash_started.emit(dash_dir)
	buffered_dash_start = false
	# 冲刺尾流：所有冲刺均保留空气波环；喷气粒子和垂直短线仅用于普通冲刺，因为突刺刀光已覆盖该区域。
	var jet := get_node_or_null("DashJet") as DashJet
	if jet != null:
		var thrust := get_node_or_null("DashThrust") as DashThrust
		jet.fire(dash_dir, thrust == null or not thrust.active)
	# 冲刺冲击反馈：轻顿帧配合沿冲刺轴的镜头位移，强调移动方向。
	if juice != null:
		juice.hitstop(dash_hitstop)
		juice.shake(dash_shake_intensity, dash_shake_duration, dash_dir)


func _handle_horizontal(delta):
	# 蹬墙后的短时间内忽略转向输入，保留蹬出动作的力度。
	if wall_jump_lock_timer > 0.0:
		wall_jump_lock_timer -= delta
		animated_sprite.flip_h = velocity.x > 0.0
		return

	var direction = Input.get_axis("move_left", "move_right")
	if direction != 0.0:
		var accel = acceleration if is_on_floor() else acceleration * 0.7
		velocity.x = move_toward(velocity.x, direction * speed, accel * delta)
		animated_sprite.flip_h = direction > 0.0
	else:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)


func _update_animation():
	return
	# 若项目配置了冲刺动画，则冲刺期间优先播放。
	if is_dashing and animated_sprite.sprite_frames.has_animation("dash"):
		animated_sprite.play("dash")
	# 贴墙姿态优先，显示贴墙动画。
	elif is_wall_sliding:
		animated_sprite.play("wall_jump")
	elif not is_on_floor():
		if double_jump_timer > 0.0:
			animated_sprite.play("double_jump")
		elif velocity.y < 0.0:
			animated_sprite.play("jump")
		else:
			animated_sprite.play("fall")
	elif abs(velocity.x) > 10.0:
		animated_sprite.play("run")
	else:
		animated_sprite.play("idle")


# 战斗与关卡共用的接口：空中命中后恢复移动资源。
func apply_bounce(bounce_velocity: Vector2, reset_air_actions: bool = true) -> void:
	if is_dashing:
		is_dashing = false
	velocity = bounce_velocity
	can_cut_jump = false
	if reset_air_actions:
		air_jumps_left = max_air_jumps
		can_dash = true
		dash_cooldown_timer = 0.0
