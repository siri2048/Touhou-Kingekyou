extends CharacterBody2D

const PARRY_SUCCESS := preload("res://common/parry_success.gd")
const DamageReaction := preload("res://common/damage_reaction.gd")
const CampaignSave := preload("res://common/campaign_save.gd")
const SakuyaSkinSettings := preload("res://player/sakuya_skin_settings.gd")
const CLASSIC_ANIMATIONS := preload("res://assets/characters/sakuya/classic/sakuya_animations.tres")
const DAMAGE_FLASH_COLOR := Color(1.5, 0.32, 0.22)
const ENEMY_BODY_LAYER := 3
const STEP_FORWARD_MIN := 1.0
const STEP_UP_CLEARANCE := 1.0
const STEP_HEIGHT_EPSILON := 0.05
const STEP_MIN_HEIGHT := 0.05
const JUMP_APEX_PLAYBACK_SPEED := 2.0

## 冲刺实际触发时发出，供攻击控制器取消前摇并记录连段位置。
signal dash_started(direction: Vector2)
signal dash_time_changed(remaining: float, capacity: float)
signal life_lost
signal max_life_gained(pickup_world_pos: Vector2, amount: int, healed: bool)
signal strawberry_collected(pickup_world_pos: Vector2)
signal died

@export_group("Defense")
## 弹反判定窗口时长（秒）。
@export_range(0.05, 0.5, 0.01, "suffix:s") var parry_window: float = 0.18
## 弹反失败后的冷却时间（秒）；弹反成功会立即重置冷却。
@export_range(0.0, 3.0, 0.05, "suffix:s") var parry_cooldown: float = 0.6
## 弹反蓝色圆环在第一帧的起始缩放倍率（基准半径 35 px）。
@export_range(0.5, 2.0, 0.05) var parry_ring_start_scale: float = 0.85
## 弹反蓝色圆环在窗口结束时的目标缩放倍率。
@export_range(1.0, 3.0, 0.05) var parry_ring_end_scale: float = 1.35
## 弹反蓝色圆环放大的先快后慢缓出幂次；越大前期扩张越快。
@export_range(1.0, 8.0, 0.5) var parry_ring_scale_power: float = 3.0
## 弹反蓝色圆环透明度的先慢后快淡出幂次；越大前半段越清晰。
@export_range(1.0, 8.0, 0.5) var parry_ring_fade_power: float = 2.5
## 弹反成功后进入无特效自动弹反状态的持续时长（秒）；期间再次弹反会重置计时。
@export_range(0.0, 1.0, 0.01, "suffix:s") var auto_parry_window: float = 0.2

@export_group("Damage Feedback")
## 受击时角色精灵红闪与回弹复位的持续时长（秒）。
@export_range(0.0, 0.5, 0.01, "suffix:s") var damage_flash_duration: float = 0.16
## 受击时角色精灵沿受击方向的瞬间视觉位移距离（像素）。
@export_range(0.0, 12.0, 0.5, "suffix:px") var damage_visual_recoil: float = 4.0
## 受击时镜头的震屏幅度（像素）。
@export_range(0.0, 8.0, 0.1, "suffix:px") var damage_shake_intensity: float = 2.8
## 受击时镜头的震屏持续时长（秒）。
@export_range(0.0, 0.5, 0.01, "suffix:s") var damage_shake_duration: float = 0.15
## 受击时触发的全屏顿帧时长（秒），默认与普攻命中顿帧一致（0.07s），设为 0 关闭。
@export_range(0.0, 0.5, 0.005, "suffix:s") var damage_hitstop_duration: float = 0.07
## 受击时屏幕四周红边闪烁的最大不透明度（由外向内递减）。
@export_range(0.0, 1.0, 0.02) var damage_vignette_strength: float = 0.34
## 受击时屏幕四周红边闪烁的淡出时长（秒）。
@export_range(0.0, 1.5, 0.02, "suffix:s") var damage_vignette_duration: float = 0.25
## 受击红边开始显现的内半径（0 为画面中心，1 为边缘中点；越大红边越贴近外缘）。
@export_range(0.0, 1.0, 0.02) var damage_vignette_inner_radius: float = 0.62
## 受击红边达到最大强度的外半径（1 为边缘中点，约 1.41 为四角；越大过渡越柔和）。
@export_range(0.2, 1.8, 0.02) var damage_vignette_outer_radius: float = 1.15
## 受击且存活时授予的受击保护无敌帧时长（秒）；认定来源为 damage_protection，设为 0 可关闭。
@export_range(0.0, 2.0, 0.05, "suffix:s") var damage_protection_duration: float = 0.5
## 受击保护无敌帧生效期间人物闪烁的明暗切换间隔（秒）；设为 0 可关闭闪烁。
@export_range(0.0, 0.3, 0.01, "suffix:s") var damage_protection_blink_interval: float = 0.05
## 受击保护无敌帧闪烁暗相时人物精灵的不透明度。
@export_range(0.0, 1.0, 0.05) var damage_protection_blink_min_alpha: float = 0.25

# 平台跳跃角色控制器。
# 所有移动共用 CharacterBody2D 的速度，通过计时器和状态标记协调：
# 地面和空中分别配置加速与松键减速。
# 空格在地面触发跳跃，提前松开可缩短跳跃。
# 冲刺沿八方向移动，持续消耗冲刺时间，停冲时缓慢恢复。
# 调节参数均已导出，可在检查器中调整，也支持运行时调试。

# 调参应修改 player.tscn 中 Player 根节点的属性。
# 避免在 main.tscn 的 Player 场景实例上重复覆盖同一属性：实例覆盖值优先于源场景与脚本默认值，容易误以为调参没有生效。

# 水平移动。
@export_group("Run")
@export var speed: float = 130.0
@export var acceleration: float = 1300.0
@export var friction: float = 1600.0
## 跑步动画 1.0x 播放速率对应的基准水平速度（px/s），用于随移动速度缩放防滑步。
@export_range(10.0, 500.0, 1.0) var run_anim_reference_speed: float = 160.0
## 走路动画 1.0x 播放速率对应的基准水平速度（px/s）。
@export_range(10.0, 300.0, 1.0) var walk_anim_reference_speed: float = 65.0
## 稳态地面移动低于等于该水平速度（px/s）时优先播放 walk 动画。
@export_range(0.0, 200.0, 1.0) var walk_speed_threshold: float = 75.0
@export_range(0.1, 1.0, 0.05) var move_anim_min_speed_scale: float = 0.45
@export_range(1.0, 4.0, 0.05) var move_anim_max_speed_scale: float = 2.5

@export_group("Air Control")
@export_range(0.0, 4000.0, 25.0) var air_acceleration: float = 1900.0
@export_range(0.0, 4000.0, 25.0) var air_brake: float = 1000.0
## 空中出刀时的下坠重力倍率。上升和后摇沿用正常重力。
@export_range(0.2, 1.0, 0.05) var air_attack_fall_gravity_scale: float = 0.55

# 自动上台阶。
@export_group("Step")
## 允许自动跨上的最大台阶高度（像素）；32px 图格半格高为 16px，设为 0 可关闭。
@export_range(0.0, 32.0, 0.5) var step_up_height: float = 16.0
## 上台阶后精灵视觉线性插值追上逻辑位置的时长（秒）；约 0.04s 在 60fps 下呈现一两帧过渡。
@export_range(0.0, 0.2, 0.005) var step_up_visual_duration: float = 0.04

# 跳跃。
@export_group("Jump")
## 地面起跳的初速度（负值向上，px/s）。
@export var jump_velocity: float = -300.0
## 空中二段跳初速度相对地面起跳速度的倍率。
@export_range(0.5, 1.5, 0.02) var double_jump_velocity_scale: float = 0.92
## 离地后允许额外起跳的次数（1 表示二段跳，0 表示禁用空中跳）。
@export_range(0, 3, 1) var max_air_jumps: int = 1
## 提前松开跳跃键时保留的上升速度比例（可变跳高）。
@export var jump_cut: float = 0.45

# 冲刺：按住方向键瞄准，长按冲刺键可持续突进。
@export_group("Dash")
@export var dash_speed: float = 340.0
## 短按或预输入触发的基础冲刺时长，受剩余冲刺时间限制。
@export var dash_duration: float = 0.14
@export_range(0.0, 5.0, 0.05) var dash_capacity: float = 0.8
## 只限制冲刺起手；启动后允许持续消耗到零。
@export_range(0.0, 5.0, 0.05) var dash_min_start_time: float = 0.3
## 站在地面时每秒自然恢复多少秒的冲刺时间。
@export_range(0.0, 2.0, 0.01) var dash_recovery_rate: float = 0.24
## 滞空时每秒自然恢复多少秒的冲刺时间（大幅低于地面回复，鼓励滞空命中续冲刺）。
@export_range(0.0, 2.0, 0.01) var dash_air_recovery_rate: float = 0.04
## 每次确认命中立即恢复的冲刺时间。
@export_range(0.0, 1.0, 0.01) var dash_hit_recovery: float = 0.12
## 冲刺结束后保留的竖向速度比例。向上冲刺保留少量上升惯性，向下冲刺几乎不保留，避免猛撞地面。
@export var dash_end_speed_mult: float = 0.5
## 是否允许站在地面时直接向上冲刺；关闭后地面冲刺仅允许水平方向。
@export var allow_ground_up_dash: bool = true
## 冲刺起手的轻顿帧，时长应足以表现冲击而不显得迟滞。
@export_range(0.0, 0.1, 0.005) var dash_hitstop: float = 0.025
## 冲刺起手的镜头冲击，仅沿冲刺方向移动。
@export_range(0.0, 8.0, 0.1) var dash_shake_intensity: float = 2.0
@export_range(0.0, 0.3, 0.01) var dash_shake_duration: float = 0.12
## 冲刺开头附带的闪避无敌帧时长（秒）；认定来源为 dash_dodge，设为 0 可关闭。
@export_range(0.0, 1.0, 0.01) var dash_dodge_invincibility_duration: float = 0.3

# 操作容错窗口，单位为秒。
@export_group("Forgiveness")
## 地面冲刺或顿帧期间按下跳跃，最多保留这么久。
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
var jump_buffer_timer: float = 0.0
var _ground_jump_requested := false
var _air_jump_requested := false
var air_jumps_left: int = 0
var _air_jumped_this_frame := false
var _web_hold_left := 0.0
var _enemy_impulse_left := 0.0
var _movement_frame := -1
var _movement_origin := Vector2.ZERO
var _movement_end := Vector2.ZERO
var is_dead: bool = false
var invincible_mode: bool = false
var life_count: int = 1
var strawberries := PackedStringArray()
var _max_health_pickups := PackedStringArray()
var lives_left: int = 1
## 受击保护无敌帧的剩余时长兼容属性，底层映射到 Hurtbox 的 damage_protection 来源。
var _damage_protection_left: float:
	get:
		if not is_instance_valid(hurtbox):
			return 0.0
		var remaining := hurtbox.get_invincibility_remaining(Invincibility.SOURCE_DAMAGE_PROTECTION)
		return 0.0 if is_inf(remaining) else remaining
	set(value):
		if not is_instance_valid(hurtbox):
			return
		if value > 0.0:
			hurtbox.grant_invincibility(
				Invincibility.SOURCE_DAMAGE_PROTECTION,
				value,
				Invincibility.RefreshMode.REPLACE
			)
		else:
			hurtbox.revoke_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION)
var _damage_reaction := DamageReaction.new()
var _damage_blink_elapsed: float = 0.0
var _parry_time: float = 0.0
var _auto_parry_time: float = 0.0
var parry_cooldown_left: float = 0.0

# 冲刺与贴墙状态。
## 仅在发出缓存冲刺的 dash_started 信号期间设为真，用于保留此前挥砍的连段位置。
var buffered_dash_start: bool = false
var dash_combo_offset: int = 0
var is_dashing := false:
	set(value):
		is_dashing = value
		_sync_dash_body_collision()
## 短冲剩余时间。长按超过基础时长后继续递减，以便计算起手后经过的时间。
var dash_timer = 0.0
var dash_time_left: float = 0.0
var dash_dir = Vector2.RIGHT
var can_cut_jump = false      # 只有实际跳跃可被松键截断，冲刺产生的上升惯性不可截断。
## 保留冻结期间按下的冲刺，使其在恢复运行后的首个有效时机执行，避免被暂停吞掉。
var dash_buffer_timer = 0.0

@onready var animated_sprite: Sprite2D = $Sprite
@onready var animation_player: AnimationPlayer = get_node_or_null("AnimationPlayer") as AnimationPlayer
@onready var juice: Node = get_node_or_null("/root/Juice")
@onready var sfx: Node = get_node_or_null("/root/Sfx")
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var time_arts: Node2D = $TimeArts

# 缓存场景中精灵相对角色的偏移，脚部位于角色原点；避免像素对齐时读回自身修改后的结果。
var _sprite_offset := Vector2.ZERO
# 上台阶时精灵相对逻辑位置的竖向视觉偏移；逻辑位置瞬移上台阶，精灵在短时间内线性插值归零。
var _step_visual_offset_y: float = 0.0
var _step_visual_start_y: float = 0.0
var _step_visual_elapsed: float = 0.0
# 动画状态追踪：区分一次性过渡动画与循环态，避免过渡播放被打断或接续丢帧。
var _anim_transition: StringName = &""
var _walk_settle_window := Vector2.ZERO
## 玩家进入场景树前可指定皮肤，默认读取标题画面保存的选择。
var use_classic_skin := SakuyaSkinSettings.load_classic()


func _ready():
	hurtbox.owner_actor = self
	hurtbox.damaged.connect(_on_damaged)
	hurtbox.parried.connect(_on_parried)
	hurtbox.invincibility_changed.connect(_on_dash_invincibility_changed)
	_sync_dash_body_collision()
	if use_classic_skin:
		# 场景按站立帧的可见高度将新版从 90 px 缩至 64 px。
		# 经典裁剪帧沿用原来的对齐位置与比例。
		animated_sprite.position.y = -45.0
		animated_sprite.scale = Vector2.ONE
	_sprite_offset = animated_sprite.position
	dash_time_left = dash_capacity
	air_jumps_left = max_air_jumps
	get_node("/root/InputBuffer").register_actor(self)
	if juice != null:
		juice.actions_flushed.connect(_on_actions_flushed)
	if animation_player != null:
		if use_classic_skin:
			animation_player.stop()
			animation_player.remove_animation_library(&"")
			animation_player.add_animation_library(&"", CLASSIC_ANIMATIONS)
			animation_player.play(&"idle")
			animation_player.advance(0.0)
		# 先写入当前动画帧的裁剪偏移，再由角色对齐绘制位置。
		animation_player.process_priority = process_priority - 1
		animation_player.animation_finished.connect(_on_animation_finished)
	var basic_attack := get_node_or_null("BasicAttack") as BasicAttack
	if basic_attack != null:
		basic_attack.attack_started.connect(_on_basic_attack_started)
		basic_attack.attack_buffered.connect(_on_basic_attack_buffered)
		basic_attack.attack_windup_started.connect(_hold_attack_pose)
		basic_attack.attack_finished.connect(_hold_attack_pose.bind(true))
		basic_attack.attack_interrupted.connect(_on_basic_attack_interrupted)
	_update_animation(true)


func _input(event: InputEvent) -> void:
	if not event.is_echo():
		_handle_actions(event.is_action_pressed(&"parry"), event.is_action_pressed(&"jump"))


## 顿帧期间按下的输入，在冻结结束后按批次一次性送达。
func _on_actions_flushed(actions: Array) -> void:
	_handle_actions(actions.has(&"parry"), actions.has(&"jump"))


func _handle_actions(parry_pressed: bool, jump_pressed: bool) -> void:
	if is_dead:
		return
	if parry_pressed:
		_start_parry()
	# 在收到按键时判断落地，避免落地前一瞬的空中输入排成地面跳跃。
	if jump_pressed:
		if is_on_floor():
			_ground_jump_requested = true
		else:
			_air_jump_requested = true


func _start_parry() -> void:
	if is_dead or parry_cooldown_left > 0.0:
		return
	var attack := $BasicAttack as BasicAttack
	if attack.is_attacking:
		return
	attack.interrupt_windup()
	time_arts.begin_parry()
	parry_cooldown_left = parry_cooldown
	_parry_time = parry_window
	hurtbox.is_parrying = true
	queue_redraw()


## World-space player effects must keep running even while the scene is time-stopped.
## PAUSABLE preserves the normal menu pause and short combat hitstop.
func add_player_effect(effect: Node) -> void:
	effect.add_to_group(&"player_time_active")
	effect.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().current_scene.add_child(effect)


func _on_parried(_data: AttackData, _attacker: Node2D, hit_pos: Vector2) -> void:
	parry_cooldown_left = 0.0
	if auto_parry_window > 0.0:
		_auto_parry_time = auto_parry_window
		hurtbox.is_parrying = true
	var basic_attack := get_node_or_null("BasicAttack") as BasicAttack
	if basic_attack != null:
		basic_attack.notify_parry_success()
	# 每次命中都刷新保护和反击窗口，但不能反复暂停场景。
	if not time_arts.reward_parry():
		return
	var effect := PARRY_SUCCESS.new()
	effect.position = hit_pos
	add_player_effect(effect)
	if sfx != null:
		sfx.play(&"combat_parry")
	if juice != null:
		juice.hitstop(0.09)
		juice.shake(3.0, 0.12)


func _on_damaged(_data: AttackData, attacker: Node2D, _hit_pos: Vector2) -> void:
	if is_dead or invincible_mode or _damage_protection_left > 0.0 or time_arts.field_left > 0.0:
		return
	var direction := DamageReaction.hit_direction(self, attacker, hurtbox.impact_direction)
	_damage_reaction.play(animated_sprite, direction, DAMAGE_FLASH_COLOR, damage_flash_duration, damage_visual_recoil)
	if sfx != null:
		sfx.play(&"player_hurt")
	if juice != null:
		juice.hitstop(damage_hitstop_duration)
		juice.shake(damage_shake_intensity, damage_shake_duration, direction)
		juice.flash_damage_vignette(damage_vignette_strength, damage_vignette_duration,
			damage_vignette_inner_radius, damage_vignette_outer_radius)
	($BasicAttack as BasicAttack).interrupt_windup()
	# 普通冲刺受击中断，停时瞬步由 TimeArts 管理。
	_interrupt_dash_on_hit()
	lives_left = maxi(0, lives_left - 1)
	life_lost.emit()
	if lives_left > 0:
		# 保留受击保护无敌帧，防止重叠攻击连续消耗生命，期间触发人物闪烁。
		if damage_protection_duration > 0.0:
			hurtbox.grant_invincibility(
				Invincibility.SOURCE_DAMAGE_PROTECTION,
				damage_protection_duration,
				Invincibility.RefreshMode.REPLACE
			)
			_damage_blink_elapsed = 0.0
			_update_damage_protection_blink(0.0)
		return
	is_dead = true
	hurtbox.clear_invincibility()
	hurtbox.grant_invincibility(Invincibility.SOURCE_DEATH, INF)
	_damage_blink_elapsed = 0.0
	animated_sprite.modulate.a = 1.0
	hurtbox.is_parrying = false
	_parry_time = 0.0
	_auto_parry_time = 0.0
	velocity = Vector2.ZERO
	is_dashing = false
	animated_sprite.self_modulate = Color(0.48, 0.48, 0.54)
	_step_visual_offset_y = 0.0
	_step_visual_start_y = 0.0
	_step_visual_elapsed = 0.0
	queue_redraw()
	_disable_after_death.call_deferred()
	died.emit()


func collect_strawberry(pickup: Node2D) -> bool:
	var id := String(_pickup_root().get_path_to(pickup))
	if is_dead or strawberries.has(id):
		return false
	strawberries.append(id)
	remember_collected_items()
	strawberry_collected.emit(pickup.global_position)
	return true


func collect_max_health(pickup: Node2D, amount: int, heal: bool) -> bool:
	var id := String(_pickup_root().get_path_to(pickup))
	if _max_health_pickups.has(id) or not increase_max_life(amount, heal, pickup.global_position):
		return false
	_max_health_pickups.append(id)
	remember_collected_items()
	return true


func remember_collected_items() -> void:
	if _is_campaign_player():
		CampaignSave.record_collected_items(capture_collected_items())


func _is_campaign_player() -> bool:
	var world := get_parent()
	return "campaign_stage" in world and world.campaign_stage >= 0


func _pickup_root() -> Node:
	var world := get_parent()
	return world.get_parent() if _is_campaign_player() else world


func capture_collected_items() -> Dictionary:
	return {
		"max_lives": life_count,
		"strawberries": strawberries.duplicate(),
		"max_health_pickups": _max_health_pickups.duplicate(),
		"unlocked_skills": time_arts.unlocked_skills,
	}


func capture_progress() -> Dictionary:
	var data := capture_collected_items()
	data.merge({
		"position": position,
		"velocity": velocity,
		"lives": lives_left,
		"energy": time_arts.energy,
		"dash": dash_time_left,
		"face_right": animated_sprite.flip_h,
	})
	return data


func restore_collected_items(data: Dictionary) -> void:
	strawberries = data.get("strawberries", PackedStringArray())
	_max_health_pickups = data.get("max_health_pickups", PackedStringArray())
	life_count = maxi(1, int(data.get("max_lives", life_count)))
	time_arts.unlocked_skills = data.get("unlocked_skills", time_arts.unlocked_skills)
	var pickup_root := _pickup_root()
	for pickup in get_tree().get_nodes_in_group(&"persistent_pickups"):
		if not pickup_root.is_ancestor_of(pickup):
			continue
		var id := String(pickup_root.get_path_to(pickup))
		if strawberries.has(id) or _max_health_pickups.has(id):
			pickup.queue_free()
	for pickup in get_tree().get_nodes_in_group(&"skill_pickups"):
		if pickup_root.is_ancestor_of(pickup) and time_arts.has_skill(pickup.skill):
			pickup.queue_free()


func restore_progress(data: Dictionary) -> void:
	restore_collected_items(data)
	position = data["position"]
	velocity = data["velocity"]
	lives_left = mini(data["lives"], life_count)
	time_arts.energy = clampf(data["energy"], 0.0, time_arts.CAPACITY)
	_set_dash_time(data["dash"])
	animated_sprite.flip_h = data["face_right"]
	reset_physics_interpolation()


func teleport_to(destination: Vector2) -> void:
	juice.reset_feedback()
	($BasicAttack as BasicAttack).cancel_attack()
	is_dashing = false
	dash_timer = 0.0
	dash_buffer_timer = 0.0
	velocity = Vector2.ZERO
	global_position = destination
	reset_physics_interpolation()


func heal_life(amount: int = 1) -> bool:
	if is_dead or amount <= 0 or lives_left >= life_count:
		return false
	lives_left = mini(life_count, lives_left + amount)
	return true


func increase_max_life(amount: int = 1, heal: bool = true, pickup_world_pos: Vector2 = global_position) -> bool:
	if is_dead or amount <= 0:
		return false
	life_count += amount
	if heal:
		lives_left = life_count
	max_life_gained.emit(pickup_world_pos, amount, heal)
	return true


func catch_spider_silk(hold_time: float) -> void:
	if is_dead:
		return
	_interrupt_dash_on_hit()
	velocity = Vector2.ZERO
	can_cut_jump = false
	_web_hold_left = maxf(_web_hold_left, hold_time)


func apply_enemy_impulse(impulse: Vector2) -> void:
	if is_dead:
		return
	_interrupt_dash_on_hit()
	_web_hold_left = 0.0
	velocity = impulse
	can_cut_jump = false
	_enemy_impulse_left = 0.14


func motion_this_physics_frame() -> Vector2:
	if _movement_frame != Engine.get_physics_frames():
		return Vector2.ZERO
	return global_position - _movement_origin


func _interrupt_dash_on_hit() -> void:
	if not is_dashing:
		return
	# 受击立刻停下，不使用正常收招的惯性，也不让预输入自动续冲或补出一刀。
	is_dashing = false
	dash_timer = 0.0
	dash_buffer_timer = 0.0
	buffered_dash_start = false
	dash_combo_offset = 0
	velocity = Vector2.ZERO
	$BasicAttack.cancel_attack()


func _disable_after_death() -> void:
	$BasicAttack.cancel_attack()
	get_node("/root/InputBuffer").clear(self)
	process_mode = Node.PROCESS_MODE_DISABLED


func _parry_ring_progress() -> float:
	if parry_window <= 0.0:
		return 1.0
	return clampf(1.0 - _parry_time / parry_window, 0.0, 1.0)


func _parry_ring_scale(progress: float) -> float:
	var eased := 1.0 - pow(1.0 - progress, parry_ring_scale_power)
	return lerpf(parry_ring_start_scale, parry_ring_end_scale, eased)


func _parry_ring_opacity(progress: float) -> float:
	return maxf(0.0, 1.0 - pow(progress, parry_ring_fade_power))


func _draw() -> void:
	if is_instance_valid(hurtbox) and _parry_time > 0.0:
		var progress := _parry_ring_progress()
		var radius := 35.0 * _parry_ring_scale(progress)
		var opacity := _parry_ring_opacity(progress)
		if opacity > 0.001:
			draw_arc(hurtbox.position, radius, 0.0, TAU, 40, Color(0.48, 1.2, 1.4, opacity), 2.0, true)


func _process(delta: float) -> void:
	_update_damage_protection_blink(delta)
	_tick_step_visual_offset(delta)
	_snap_sprite_to_pixel_grid()


func _update_damage_protection_blink(delta: float) -> void:
	if not is_instance_valid(animated_sprite):
		return
	var active := (not is_dead and is_instance_valid(hurtbox)
		and hurtbox.has_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION)
		and damage_protection_blink_interval > 0.0)
	if not active:
		_damage_blink_elapsed = 0.0
		if animated_sprite.modulate.a != 1.0:
			animated_sprite.modulate.a = 1.0
		return
	_damage_blink_elapsed += delta
	var phase := int(floor(_damage_blink_elapsed / damage_protection_blink_interval))
	animated_sprite.modulate.a = damage_protection_blink_min_alpha if (phase % 2 == 1) else 1.0


# 绘制精灵对齐美术像素网格，物理角色则保留亚像素位置。
# 例如角色横坐标为 12.37 时，若直接绘制，像素会偏离场景网格，产生相对背景漂浮的观感。
func _snap_sprite_to_pixel_grid():
	var frame_offset := animated_sprite.offset * animated_sprite.global_scale
	var mirror_dx := -2.0 * frame_offset.x if animated_sprite.flip_h else 0.0
	var body_position := global_position
	var clip := animation_player.current_animation if animation_player != null else &""
	if (clip == &"jump_fall" or clip == &"jump_land") \
			and _movement_frame == Engine.get_physics_frames() \
			and body_position == _movement_end and _movement_origin.y < _movement_end.y:
		# 快速下落时在两个物理位置间插值，再做像素对齐。瞬移后的坐标直接使用。
		body_position.y = lerpf(_movement_origin.y, _movement_end.y, Engine.get_physics_interpolation_fraction())
	var target := body_position + _sprite_offset + Vector2(mirror_dx, _step_visual_offset_y)
	if not snap_to_pixel_grid:
		animated_sprite.global_position = target
		return
	var grid := maxf(pixel_size, 0.001)
	# 新版帧先合入缩放后的逐帧偏移再对齐，经典裁剪帧保留半像素偏移。
	var draw_offset := Vector2.ZERO if use_classic_skin else frame_offset
	animated_sprite.global_position = ((target + draw_offset) / grid).round() * grid - draw_offset


func _physics_process(delta):
	if is_dead:
		return
	if is_instance_valid(hurtbox):
		hurtbox.tick_invincibility(delta)
	parry_cooldown_left = maxf(0.0, parry_cooldown_left - delta)
	var was_manual_parry := _parry_time > 0.0
	var was_parry_timed := was_manual_parry or _auto_parry_time > 0.0
	if _parry_time > 0.0:
		_parry_time = maxf(0.0, _parry_time - delta)
	if _auto_parry_time > 0.0:
		_auto_parry_time = maxf(0.0, _auto_parry_time - delta)
	if was_parry_timed and _parry_time == 0.0 and _auto_parry_time == 0.0:
		hurtbox.is_parrying = false
	if was_manual_parry:
		queue_redraw()
	get_node("/root/InputBuffer").tick(self, delta)
	if _web_hold_left > 0.0:
		_web_hold_left = maxf(0.0, _web_hold_left - delta)
		_ground_jump_requested = false
		_air_jump_requested = false
		return
	# 冲刺覆盖常规运动，期间忽略重力与转向，只按冲刺速度移动。
	_tick_dash(delta)
	if dash_buffer_timer > 0.0:
		dash_buffer_timer -= delta
	var ground_jump_pressed := _ground_jump_requested
	_ground_jump_requested = false
	var air_jump_pressed := _air_jump_requested
	_air_jump_requested = false
	_air_jumped_this_frame = false
	var was_on_floor := is_on_floor()
	if was_on_floor:
		air_jumps_left = max_air_jumps
	jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta) if was_on_floor else 0.0
	var attack := $BasicAttack as BasicAttack
	var attack_in_progress := attack.locks_movement()
	var attack_requested := attack_in_progress or Input.is_action_just_pressed(&"attack")
	if is_dashing:
		if was_on_floor and ground_jump_pressed:
			jump_buffer_timer = jump_buffer
	elif _enemy_impulse_left > 0.0:
		_enemy_impulse_left = maxf(0.0, _enemy_impulse_left - delta)
		_apply_gravity(delta)
	else:
		_apply_gravity(delta, attack_requested and not attack.is_recovering())
		if was_on_floor and attack_in_progress:
			jump_buffer_timer = 0.0
		else:
			_handle_jump(ground_jump_pressed, air_jump_pressed)
		_handle_horizontal(delta, attack_requested)
		_try_start_dash()
	var pre_pos := global_position
	var pre_vel := velocity
	move_and_slide()
	_try_step_up(was_on_floor, pre_pos, pre_vel, delta)
	if not was_on_floor and is_on_floor():
		air_jumps_left = max_air_jumps
		attack.notify_landed()
	_movement_frame = Engine.get_physics_frames()
	_movement_origin = pre_pos
	_movement_end = global_position
	_try_stomp(pre_pos)
	_update_animation(was_on_floor)
	if not is_dashing:
		var recovery_rate := dash_recovery_rate if is_on_floor() else dash_air_recovery_rate
		_set_dash_time(dash_time_left + delta * recovery_rate)


func _sync_dash_body_collision() -> void:
	if not is_instance_valid(hurtbox):
		return
	# Normal movement keeps the existing terrain-only body mask. A vulnerable
	# dash can be blocked by enemy bodies; invulnerability does not bypass walls.
	set_collision_mask_value(ENEMY_BODY_LAYER, is_dashing and not hurtbox.is_invincible)


func _on_dash_invincibility_changed(_active: bool, _sources: Array) -> void:
	_sync_dash_body_collision()


func _try_stomp(previous_feet: Vector2) -> void:
	# Bouncing would interrupt the dash even if the enemy cannot damage us.
	if is_dashing and hurtbox.is_invincible:
		return
	var descent := global_position.y - previous_feet.y
	if descent <= 0.0:
		return
	var foot_shape := $PhysicsBox.shape as RectangleShape2D
	var half_width := foot_shape.size.x * 0.5
	var first: EnemyBase
	var first_fraction := INF
	for enemy: EnemyBase in get_tree().get_nodes_in_group(&"stompable"):
		if enemy.state == EnemyBase.State.DEAD or not is_instance_valid(enemy.stomp_collider):
			continue
		var collider := enemy.stomp_collider
		var bounds := collider.global_transform * collider.shape.get_rect()
		var enemy_motion := enemy.stomp_motion()
		var relative_descent := descent - enemy_motion.y
		if relative_descent <= 0.0:
			continue
		var previous_top := bounds.position.y - enemy_motion.y
		var fraction := (previous_top - previous_feet.y) / relative_descent
		if fraction < 0.0 or fraction > 1.0 or fraction >= first_fraction:
			continue
		var foot_x := lerpf(previous_feet.x, global_position.x, fraction)
		var enemy_x := bounds.get_center().x - enemy_motion.x * (1.0 - fraction)
		if absf(foot_x - enemy_x) < half_width + bounds.size.x * 0.5:
			first = enemy
			first_fraction = fraction
	if first == null:
		return
	var bounce := first.on_stomped()
	_interrupt_dash_on_hit()
	velocity.y = -235.0 * bounce
	can_cut_jump = false
	air_jumps_left = max_air_jumps


func _apply_gravity(delta: float, soften_fall: bool = false) -> void:
	if not is_on_floor():
		var mult := rise_gravity_mult if velocity.y < 0.0 else fall_gravity_mult
		if soften_fall and velocity.y >= 0.0:
			mult *= air_attack_fall_gravity_scale
		if absf(velocity.y) < apex_speed_threshold:
			mult *= apex_gravity_mult
		velocity.y = minf(velocity.y + base_gravity * mult * delta, max_fall_speed)


func _handle_jump(ground_jump_pressed: bool, air_jump_pressed: bool = false) -> void:
	if is_on_floor() and (ground_jump_pressed or jump_buffer_timer > 0.0):
		jump_buffer_timer = 0.0
		# 空格也可用来瞄准向上冲刺。
		var aiming_up_dash := _dash_pressed() and _can_dash() and _get_dash_direction().y < 0.0
		if not aiming_up_dash:
			velocity.y = jump_velocity
			can_cut_jump = true
	elif not is_on_floor() and air_jump_pressed and air_jumps_left > 0:
		var aiming_up_dash := _dash_pressed() and _can_dash() and _get_dash_direction().y < 0.0
		if not aiming_up_dash:
			air_jumps_left -= 1
			velocity.y = jump_velocity * double_jump_velocity_scale
			can_cut_jump = true
			_air_jumped_this_frame = true

	# 可变跳高：提前松开跳跃键可缩短跳跃。
	# 只截断真正跳跃的上升速度，向上冲刺后松键不能削掉冲刺保留的上升惯性。
	if Input.is_action_just_released("jump") and velocity.y < 0.0 and can_cut_jump:
		velocity.y *= jump_cut
		can_cut_jump = false
	if velocity.y >= 0.0:
		can_cut_jump = false


func _tick_dash(delta):
	if not is_dashing:
		return
	dash_timer -= delta
	if dash_time_left <= 0.000001 or (dash_timer <= 0.0 and not Input.is_action_pressed(&"dash")):
		is_dashing = false
		_end_dash()
		return
	var time_spent := minf(delta, dash_time_left)
	velocity = dash_dir * dash_speed * (time_spent / delta)
	_set_dash_time(dash_time_left - time_spent)


func refill_dash_and_air_jumps() -> void:
	air_jumps_left = max_air_jumps
	_set_dash_time(dash_capacity)


func _set_dash_time(seconds: float) -> void:
	var remaining := clampf(seconds, 0.0, dash_capacity)
	if remaining == dash_time_left:
		return
	dash_time_left = remaining
	dash_time_changed.emit(remaining, dash_capacity)


func restore_dash_on_hit() -> void:
	_set_dash_time(dash_time_left + dash_hit_recovery)


func dash_time_until_end() -> float:
	if Input.is_action_pressed(&"dash"):
		return dash_time_left
	return minf(maxf(0.0, dash_timer), dash_time_left)


# 冲刺结束后，横向速度回落到普通奔跑；向上冲刺保留少量惯性，避免突然停滞。
func _end_dash():
	velocity.x = signf(dash_dir.x) * speed if dash_dir.x != 0.0 else 0.0
	if dash_dir.y < 0.0:
		velocity.y = dash_dir.y * dash_speed * dash_end_speed_mult
	else:
		velocity.y = 0.0


# 检查是否按住水平移动键，供移动与动画逻辑使用。
func _has_sideways_input() -> bool:
	return Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right")


# 同时读取横向和纵向输入，组合为八方向；斜向归一化，保证总速度不变。
# 空格仍可瞄准上方；无方向输入时沿角色朝向冲刺。
func _get_dash_direction() -> Vector2:
	var horizontal := Input.get_axis("move_left", "move_right")
	var vertical := -1.0 if Input.is_action_pressed("jump") else Input.get_axis("move_up", "move_down")
	var direction := Vector2(signf(horizontal), signf(vertical))
	if direction.is_zero_approx():
		return Vector2.RIGHT if animated_sprite.flip_h else Vector2.LEFT
	return direction.normalized()


# 判断冲刺当前是否能立即执行。挥砍末尾的预输入要等收招后执行。
func _can_dash() -> bool:
	if is_dead or is_dashing or dash_time_left <= 0.000001 \
			or dash_time_left + 0.000001 < dash_min_start_time:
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
				+ attack.attack_recovery + inputs.preinput_window, {"direction": _get_dash_direction(),
				"combo_offset": attack.combo_offset()})
			dash_buffer_timer = 0.0
		return
	dash_buffer_timer = 0.0
	buffered_dash_start = queued_dash
	dash_combo_offset = int(buffered.payload.get("combo_offset", 0)) if queued_dash else 0
	dash_dir = buffered.payload.direction if queued_dash else _get_dash_direction()
	if queued_dash:
		inputs.consume(self)
	# 不能朝脚下地面冲刺，因此移除向下分量；禁用地面向上冲刺时同样移除向上分量。
	if is_on_floor():
		if dash_dir.y > 0.0 or (dash_dir.y < 0.0 and not allow_ground_up_dash):
			dash_dir.y = 0.0
		if dash_dir == Vector2.ZERO:
			dash_dir = Vector2(1.0 if animated_sprite.flip_h else -1.0, 0.0)
	# 预输入和实时输入共用归一化，地面方向修正后也保持相同总速度。
	dash_dir = dash_dir.normalized()
	is_dashing = true
	can_cut_jump = false   # 此后冲刺接管竖向速度。
	dash_timer = dash_duration
	if dash_dodge_invincibility_duration > 0.0 and is_instance_valid(hurtbox):
		hurtbox.grant_invincibility(
			Invincibility.SOURCE_DASH_DODGE,
			dash_dodge_invincibility_duration,
			Invincibility.RefreshMode.REPLACE
		)
	# 仅在冲刺具有水平分量时修改精灵朝向。
	if dash_dir.x != 0.0:
		animated_sprite.flip_h = dash_dir.x > 0.0
	dash_started.emit(dash_dir)
	buffered_dash_start = false
	if sfx != null:
		sfx.play(&"move_dash")
	var jet := get_node_or_null("DashJet") as DashJet
	if jet != null:
		jet.fire(dash_dir)
	# 冲刺冲击反馈：轻顿帧配合沿冲刺轴的镜头位移，强调移动方向。
	if juice != null:
		juice.hitstop(dash_hitstop)
		juice.shake(dash_shake_intensity, dash_shake_duration, dash_dir)


func _handle_horizontal(delta: float, hold_attack_facing: bool = false) -> void:
	var direction := Input.get_axis("move_left", "move_right")
	var rate := acceleration if is_on_floor() else air_acceleration
	if is_zero_approx(direction):
		rate = friction if is_on_floor() else air_brake
	velocity.x = move_toward(velocity.x, direction * speed, rate * delta)
	if not hold_attack_facing and not is_zero_approx(direction):
		animated_sprite.flip_h = direction > 0.0


func _has_blocking_horizontal_collision(move_dir_x: float) -> bool:
	for i in range(get_slide_collision_count()):
		var collision := get_slide_collision(i)
		if collision.get_normal().x * move_dir_x < -0.1:
			return true
	return false


func _test_body_motion(from_pos: Vector2, motion: Vector2, result: PhysicsTestMotionResult2D) -> bool:
	var params := PhysicsTestMotionParameters2D.new()
	var xform := global_transform
	xform.origin = from_pos
	params.from = xform
	params.motion = motion
	params.margin = safe_margin
	params.recovery_as_collision = false
	return PhysicsServer2D.body_test_motion(get_rid(), params, result)


## 贴地水平移动遇阻时，探测前方是否存在不超过 step_up_height 的可站立台阶并瞬移上去。
func _try_step_up(was_on_floor: bool, pre_pos: Vector2, pre_vel: Vector2, delta: float) -> bool:
	if step_up_height <= 0.0 or not was_on_floor or pre_vel.y < 0.0 or absf(pre_vel.x) <= 0.01:
		return false
	var move_dir_x := signf(pre_vel.x)
	if not _has_blocking_horizontal_collision(move_dir_x):
		return false
	var blocked_pos := global_position
	var desired_dx := pre_vel.x * delta
	var blocked_dx := blocked_pos.x - pre_pos.x
	if absf(blocked_dx) >= absf(desired_dx) - 0.001 and absf(velocity.x) >= absf(pre_vel.x) - 0.01:
		return false

	# 1. 从受阻位置向上试探抬升高度（留出安全边距与余量，避免在刚好半格高的拐角擦碰）。
	var lift_dist := step_up_height + safe_margin + STEP_UP_CLEARANCE
	var up_result := PhysicsTestMotionResult2D.new()
	var up_hit := _test_body_motion(blocked_pos, Vector2(0.0, -lift_dist), up_result)
	var up_travel := up_result.get_travel() if up_hit else Vector2(0.0, -lift_dist)
	var actual_lift := -up_travel.y
	if actual_lift <= STEP_MIN_HEIGHT:
		return false
	var lifted_pos := blocked_pos + up_travel

	# 2. 在抬升后的高度向前探测，确认上方空间足以跨上台阶。
	var remaining_dx := desired_dx - blocked_dx
	var probe_dist := maxf(absf(remaining_dx), STEP_FORWARD_MIN)
	var forward_motion := Vector2(move_dir_x * probe_dist, 0.0)
	var forward_result := PhysicsTestMotionResult2D.new()
	var forward_hit := _test_body_motion(lifted_pos, forward_motion, forward_result)
	var forward_travel := forward_result.get_travel() if forward_hit else forward_motion
	if forward_travel.x * move_dir_x <= 0.05:
		return false
	var forward_pos := lifted_pos + forward_travel

	# 3. 从前方悬空位置向下吸附到台阶表面，校验坡度与爬升高度。
	var down_result := PhysicsTestMotionResult2D.new()
	var down_hit := _test_body_motion(forward_pos, Vector2(0.0, actual_lift), down_result)
	if not down_hit:
		return false
	var down_normal := down_result.get_collision_normal()
	if down_normal.y >= 0.0 or acos(clampf(down_normal.dot(up_direction), -1.0, 1.0)) > floor_max_angle + 0.001:
		return false
	var landed_pos := forward_pos + down_result.get_travel()
	var climbed := blocked_pos.y - landed_pos.y
	if climbed <= STEP_MIN_HEIGHT or climbed > step_up_height + STEP_HEIGHT_EPSILON:
		return false

	# 4. 逻辑位置瞬移并压实地面状态，再启动精灵视觉平滑补偿。
	var blocked_vel := velocity
	global_position = landed_pos
	var settle_speed := (safe_margin + 1.0) / maxf(delta, 0.001)
	velocity = Vector2(0.0, settle_speed)
	move_and_slide()
	var final_climbed := blocked_pos.y - global_position.y
	if not is_on_floor() or final_climbed <= STEP_MIN_HEIGHT or final_climbed > step_up_height + STEP_HEIGHT_EPSILON:
		global_position = blocked_pos
		velocity = blocked_vel
		return false
	velocity = Vector2(pre_vel.x, 0.0)
	_start_step_visual_smoothing(final_climbed)
	return true


func _start_step_visual_smoothing(climbed_height: float) -> void:
	if climbed_height <= 0.0 or step_up_visual_duration <= 0.0:
		_step_visual_offset_y = 0.0
		_step_visual_start_y = 0.0
		_step_visual_elapsed = 0.0
		_snap_sprite_to_pixel_grid()
		return
	_step_visual_offset_y = minf(_step_visual_offset_y + climbed_height, step_up_height * 2.0)
	_step_visual_start_y = _step_visual_offset_y
	_step_visual_elapsed = 0.0
	_snap_sprite_to_pixel_grid()


func _tick_step_visual_offset(delta: float) -> void:
	if _step_visual_offset_y == 0.0:
		return
	if step_up_visual_duration <= 0.0:
		_step_visual_offset_y = 0.0
		_step_visual_start_y = 0.0
		_step_visual_elapsed = 0.0
		return
	_step_visual_elapsed += delta
	var t := clampf(_step_visual_elapsed / step_up_visual_duration, 0.0, 1.0)
	_step_visual_offset_y = lerpf(_step_visual_start_y, 0.0, t)
	if t >= 1.0:
		_step_visual_offset_y = 0.0
		_step_visual_start_y = 0.0
		_step_visual_elapsed = 0.0


func _calc_locomotion_speed_scale(anim_name: StringName) -> float:
	var vx := absf(velocity.x)
	var run_ref := maxf(run_anim_reference_speed, 1.0)
	var walk_ref := maxf(walk_anim_reference_speed, 1.0)
	match anim_name:
		&"run":
			return clampf(vx / run_ref, move_anim_min_speed_scale, move_anim_max_speed_scale)
		&"walk":
			return clampf(vx / walk_ref, move_anim_min_speed_scale, move_anim_max_speed_scale)
		&"idle_to_run":
			return clampf(vx / run_ref, maxf(move_anim_min_speed_scale, 0.75), move_anim_max_speed_scale)
		_:
			return 1.0


func _apply_anim_speed_scale(anim_name: StringName) -> void:
	if animation_player == null:
		return
	animation_player.speed_scale = _calc_locomotion_speed_scale(anim_name)


func _should_use_walk_anim(target_speed: float = -1.0) -> bool:
	if animation_player == null or not animation_player.has_animation(&"walk"):
		return false
	if is_dashing or walk_speed_threshold <= 0.0:
		return false
	var cur := animation_player.current_animation
	# Braking from run should stay on run -> run_to_idle instead of flashing walk for 2 frames.
	if target_speed >= 0.0 and target_speed <= 1.0 and cur == &"run":
		return false
	return absf(velocity.x) <= walk_speed_threshold


func _play_anim(anim_name: StringName, is_transition: bool = false, restart: bool = false,
		playback_speed: float = 1.0) -> bool:
	if animation_player == null or not animation_player.has_animation(anim_name):
		return false
	_walk_settle_window = Vector2.ZERO
	_apply_anim_speed_scale(anim_name)
	if restart or animation_player.current_animation != anim_name or not animation_player.is_playing():
		if restart and animation_player.current_animation == anim_name:
			animation_player.stop()
		animation_player.play(anim_name, -1.0, playback_speed)
	_anim_transition = anim_name if is_transition else &""
	return true


func _finish_walk_stride() -> bool:
	var position := animation_player.current_animation_position
	if _walk_settle_window == Vector2.ZERO:
		var step := animation_player.get_animation(&"walk").step
		# 两套步行动画收脚的帧不同。
		var stride_windows := [Vector2i(6, 16), Vector2i(21, 31)] if use_classic_skin \
			else [Vector2i(0, 10), Vector2i(16, 27)]
		for frames in stride_windows:
			var window := Vector2(frames) * step
			if position >= window.x and position < window.y:
				_walk_settle_window = window
				animation_player.speed_scale = clampf((window.y - position) / 0.12, 1.35, 3.5)
				break
	return position >= _walk_settle_window.x and position < _walk_settle_window.y


func _on_basic_attack_buffered(direction: Vector2, duration: float) -> void:
	if animation_player == null or is_dead or not is_on_floor() or direction.y != 0.0:
		return
	if animation_player.current_animation != &"idle" or animated_sprite.flip_h != (direction.x > 0.0):
		return
	if _play_anim(&"attack_1_windup", true):
		var length := animation_player.current_animation_length
		animation_player.speed_scale = length / maxf(length, duration)


func _attack_animation_name(step: int) -> StringName:
	if use_classic_skin:
		return StringName("attack_%d" % clampi(step, 1, 3))
	if step == 3:
		return &"attack_3"
	# 上挑和下劈都按第一段结算，动画按这次出刀锁定的方向选择。
	var attack := $BasicAttack as BasicAttack
	var direction := attack._windup_direction if attack.is_winding_up() else attack.attack_direction
	return &"attack_2" if step == 2 or direction.y < 0.0 else &"attack_1"


func _on_basic_attack_started(step: int) -> void:
	if animation_player == null or is_dead:
		return
	var anim_name := _attack_animation_name(step)
	if animation_player.has_animation(anim_name):
		var speed_ratio := 1.0
		if step < 3:
			var clip := animation_player.get_animation(anim_name)
			var attack := $BasicAttack as BasicAttack
			speed_ratio = clip.length / attack.attack_duration()
		_play_anim(anim_name, true, true, speed_ratio)


func _hold_attack_pose(step: int, finishing := false) -> void:
	if animation_player == null or is_dead:
		return
	if finishing and not ($BasicAttack as BasicAttack).is_recovering():
		return
	var anim_name := _attack_animation_name(step)
	if _play_anim(anim_name, true, true, 0.0):
		var clip := animation_player.get_animation(anim_name)
		animation_player.seek(maxf(0.0, clip.length - 0.001) if finishing else 0.0, true)


func _on_basic_attack_interrupted() -> void:
	if animation_player == null or is_dead:
		return
	if not _is_attack_anim(_anim_transition) and _anim_transition != &"attack_1_windup":
		return
	animation_player.stop()
	_anim_transition = &""
	_select_steady_animation()


func _is_attack_anim(anim_name: StringName) -> bool:
	return anim_name == &"attack_1" or anim_name == &"attack_2" or anim_name == &"attack_3"


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == _anim_transition:
		_anim_transition = &""
		_select_steady_animation()


func _select_steady_animation() -> void:
	if animation_player == null:
		return
	if not is_on_floor():
		var rise_threshold := -apex_speed_threshold * 0.35 if use_classic_skin else 0.0
		if not _play_anim(&"jump_rise" if velocity.y < rise_threshold else &"jump_fall"):
			_play_anim(&"idle")
		return
	if absf(velocity.x) > 10.0:
		var move_anim := &"walk" if _should_use_walk_anim() else &"run"
		if not _play_anim(move_anim):
			_play_anim(&"idle")
	else:
		if not _play_anim(&"idle"):
			_play_anim(&"run")


func _update_animation(was_on_floor: bool = true) -> void:
	if animation_player == null:
		return
	if _anim_transition != &"" and not animation_player.is_playing():
		_anim_transition = &""

	if is_dashing:
		_anim_transition = &""
		var dash_anim := &"run"
		if is_zero_approx(dash_dir.x):
			if dash_dir.y < 0.0:
				dash_anim = &"jump_rise"
			elif dash_dir.y > 0.0:
				dash_anim = &"jump_fall"
		if not _play_anim(dash_anim):
			_play_anim(&"idle")
		return

	if _is_attack_anim(_anim_transition):
		var atk := get_node_or_null("BasicAttack") as BasicAttack
		if atk != null and (atk.is_attacking or atk.is_winding_up() or atk.is_recovering()):
			return
		if is_zero_approx(animation_player.get_playing_speed()):
			_on_basic_attack_interrupted()
			return
		# 第1/2段挥砍结束若无下一段输入，或第3段飞刀回收前保持播完动作本身；
		# 若玩家已脱离攻击且开始明显移动/落地，则直接切出恢复正常运动态。
		if not is_on_floor() and not was_on_floor:
			return
		if is_on_floor() and absf(velocity.x) <= 10.0:
			return
		_anim_transition = &""

	var on_floor := is_on_floor()
	var moving := absf(velocity.x) > 10.0
	if _anim_transition == &"attack_1_windup" and on_floor and not moving:
		var atk := get_node_or_null("BasicAttack") as BasicAttack
		if atk != null and atk.has_pending_attack():
			return

	# 新皮肤直接衔接飞行、下落和地面动作，只有经典皮肤播放跳跃过渡。
	if not use_classic_skin and (not on_floor or not was_on_floor):
		_select_steady_animation()
		return

	if not on_floor:
		if _air_jumped_this_frame:
			if not _play_anim(&"jump_start", true, true):
				_play_anim(&"jump_rise", false, true)
			return
		if was_on_floor and velocity.y < 0.0:
			if not _play_anim(&"jump_start", true):
				_play_anim(&"jump_rise")
		elif not was_on_floor and velocity.y < -apex_speed_threshold * 0.35:
			if _anim_transition != &"jump_start":
				_play_anim(&"jump_rise")
		elif was_on_floor or _anim_transition != &"jump_apex":
			# 只有从上升姿势过渡时才播过顶，并在明显下坠前播完。
			var previous := animation_player.current_animation
			if not was_on_floor and (previous == &"jump_start" or previous == &"jump_rise") \
					and _play_anim(&"jump_apex", true, false, JUMP_APEX_PLAYBACK_SPEED):
				return
			_play_anim(&"jump_fall")
		return

	if not was_on_floor:
		if _play_anim(&"jump_land", true):
			return
	elif _anim_transition == &"jump_land":
		if moving and animation_player.current_animation_position >= 0.10:
			_play_anim(&"run")
		return

	var cur := &"idle" if _anim_transition == &"attack_1_windup" else animation_player.current_animation
	if moving:
		if _anim_transition == &"idle_to_run":
			_apply_anim_speed_scale(&"idle_to_run")
			return
		var target_speed := absf(Input.get_axis("move_left", "move_right")) * speed
		var want_walk := _should_use_walk_anim(target_speed)
		var starting_slow_walk := want_walk and target_speed > 0.0 and target_speed <= walk_speed_threshold
		if not starting_slow_walk and (cur == &"idle" or cur == &"run_to_idle" or cur == &"idle_to_run"):
			if _play_anim(&"idle_to_run", true):
				return
		var move_anim := &"walk" if want_walk else &"run"
		if not _play_anim(move_anim):
			_play_anim(&"idle")
	else:
		if cur == &"walk" and _finish_walk_stride():
			return
		if _anim_transition == &"run_to_idle":
			_apply_anim_speed_scale(&"run_to_idle")
			return
		if cur == &"run" or cur == &"idle_to_run" or cur == &"run_to_idle":
			if _play_anim(&"run_to_idle", true):
				return
		if not _play_anim(&"idle"):
			_play_anim(&"run")
