class_name KisumeBoss
extends EnemyBase

## Boss 琪斯美（Kisume）：一/二阶段状态机、尖刺下砸、弹墙滚动、弹力球弹射与带权刷怪。

signal phase_changed(new_phase: int)
signal action_started(action_kind: int)
signal minion_spawned(minion: Node)
signal debris_spawned(debris_nodes: Array)

enum ActionKind { NONE, SLAM, ROLL, RICOCHET, ZIGZAG_DASH, SPIRAL_WISP, SWOOP_COMBO }
const ACTION_LIST: Array[ActionKind] = [
	ActionKind.SLAM,
	ActionKind.ROLL,
	ActionKind.RICOCHET,
	ActionKind.ZIGZAG_DASH,
	ActionKind.SPIRAL_WISP,
	ActionKind.SWOOP_COMBO,
]
enum BossState {
	IDLE,
	TUCK_IN,
	SLAM_RISE,
	SLAM_LOCK,
	SLAM_FALL,
	SLAM_STUCK,
	SLAM_RECOVER,
	ROLL_WINDUP,
	ROLL_ACTIVE,
	ROLL_WALL_BOUNCE,
	RICOCHET_WINDUP,
	RICOCHET_ACTIVE,
	ZIGZAG_POSITION,
	ZIGZAG_WARN,
	ZIGZAG_DASH,
	SPIRAL_POSITION,
	SPIRAL_ORBIT,
	SPIRAL_CHARGE,
	SPIRAL_WAIT,
	SWOOP_POSITION,
	SWOOP_HOVER,
	SWOOP_FLASH,
	SWOOP_DASH,
	SWOOP_RETURN,
	STUNNED,
	PHASE_TRANSITION,
}

const BARREL_TEX := preload("res://assets/characters/kisume/barrel.png")
const BARREL_ROLL_TEX := preload("res://assets/characters/kisume/barrel_roll.png")
const SPIKE_TEX := preload("res://assets/spike.png")
const FRAMED_PROGRESS_BAR := preload("res://ui/framed_progress_bar.gd")
const DEBRIS_WAVE_SCRIPT := preload("res://enemies/kisume_debris_wave.gd")
const WISP_BULLET_SCRIPT := preload("res://enemies/kisume_wisp_bullet.gd")
const AFTERIMAGE := preload("res://common/afterimage.gd")
const DASH_TRAIL := preload("res://enemies/muramasa_dash_trail.gd")
const SLAM_FLASH_VFX := preload("res://enemies/muramasa_flash_vfx.gd")
const KEDAMA_SCENE := preload("res://enemies/kedama.tscn")
const RUIN_HAZARD_SCENE := preload("res://enemies/ruin_hazard.tscn")
const RUIN_FIGHTER_SCENE := preload("res://enemies/ruin_fighter.tscn")
const RUIN_SWORD_SCENE := preload("res://enemies/ruin_sword.tscn")
const RUIN_FIGHTER_SCRIPT := preload("res://enemies/ruin_fighter.gd")
const RUIN_SWORD_SCRIPT := preload("res://enemies/ruin_sword.gd")
const HEART_PICKUP_SCRIPT := preload("res://common/heart_pickup.gd")
const HEART_PICKUP_SCENE := preload("res://common/heart_pickup.tscn")
const OUTLINE_SHADER := preload("res://assets/shaders/kisume_outline_unshaded.gdshader")
const ZIGZAG_WARNING_TRAIL_SHADER := preload("res://assets/shaders/zigzag_warning_trail.gdshader")
const TIP_GLOW_SHADER := preload("res://assets/shaders/knife_tip_glow.gdshader")
const MEAC_TRAIL_SHAPE := preload("res://assets/vfx/meac/thrust_shape.png")
const MEAC_LIGHT_POINT_TEX := preload("res://assets/vfx/meac/light_point.png")
const MEAC_LIGHT_HALO_TEX := preload("res://assets/vfx/meac/light_point_soft.png")

const BARREL_VISUAL_OFFSET := Vector2(0.0, -28.0)
const BARREL_ROLL_FRAMES := 12
const PEEK_INTRO_FRAMES := 32
const PEEK_INTRO_FPS := 16.0
const PEEK_INTRO_DURATION := PEEK_INTRO_FRAMES / PEEK_INTRO_FPS
const PEEK_INTRO_OFFSET := Vector2(0.0, -8.0)
const DEFEAT_VISUAL_GROUP := &"kisume_defeat_animations"
const DEFEAT_COLUMNS := 20
const DEFEAT_ROWS := 2
const DEFEAT_FRAMES := DEFEAT_COLUMNS * DEFEAT_ROWS
const DEFEAT_FPS := 16.0
const SPIKE_COUNT_PER_RING := 6
const TERRAIN_MASK := 1

@export_group("Boss Core")
@export_range(0.1, 0.9, 0.05) var phase2_hp_ratio: float = 0.5
@export_range(0.2, 2.0, 0.05, "suffix:s") var phase_transition_duration: float = 0.85
@export_range(0.0, 2.0, 0.05, "suffix:s") var action_cooldown: float = 0.35
@export_range(0.0, 1.0, 0.05) var repeat_action_chance: float = 0.45
@export_range(1, 5, 1) var max_consecutive_same_action: int = 2
@export_range(0.2, 3.0, 0.1, "suffix:s") var stun_duration: float = 1.0
@export var show_boss_hp_bar: bool = true
## 32 张横排的 48×64 登场帧，桶底与原木桶贴图对齐。
@export var peek_intro_texture: Texture2D
## 20 列 2 行的 152×64 击败帧，与登场共用桶底锚点。
@export var defeat_texture: Texture2D

@export_group("Tuck-In Reserve")
## 预留缩进木桶动画时长；设为 0 时直接跳过动画，仍会经过 TUCK_IN 状态槽位。
@export_range(0.0, 1.0, 0.01, "suffix:s") var tuck_in_duration: float = 0.0
@export var idle_texture: Texture2D = BARREL_TEX
@export var tuck_in_texture: Texture2D

@export_group("Arena Bounds")
## 井室边界（留空时自动沿四向地形射线探测井室壁）。
@export var arena_rect_override: Rect2 = Rect2()
@export_range(160.0, 720.0, 16.0) var max_arena_height: float = 340.0
@export_range(16.0, 64.0, 2.0) var barrel_half_extent: float = 23.0

@export_group("Action 1 - Slam (Phase 1)")
@export_range(64.0, 320.0, 8.0) var slam_hover_height: float = 176.0
@export_range(0.1, 2.0, 0.05, "suffix:s") var p1_slam_windup_time: float = 0.48
@export_range(0.05, 1.5, 0.05, "suffix:s") var p1_slam_lock_time: float = 0.18
@export_range(200.0, 2000.0, 20.0) var p1_slam_fall_speed: float = 900.0
@export_range(0.2, 3.0, 0.05, "suffix:s") var p1_slam_stuck_time: float = 1.0
@export_range(0.1, 1.5, 0.05, "suffix:s") var p1_slam_recover_time: float = 0.35
@export_range(40.0, 600.0, 10.0) var p1_slam_track_start_speed: float = 260.0
@export_range(120.0, 1400.0, 20.0) var p1_slam_track_max_speed: float = 820.0
@export_range(200.0, 5000.0, 50.0) var p1_slam_track_accel: float = 2200.0

@export_group("Action 1 - Slam (Phase 2)")
@export_range(0.1, 2.0, 0.05, "suffix:s") var p2_slam_windup_time: float = 0.32
@export_range(0.05, 1.5, 0.05, "suffix:s") var p2_slam_lock_time: float = 0.11
@export_range(200.0, 2400.0, 20.0) var p2_slam_fall_speed: float = 1180.0
@export_range(0.1, 2.0, 0.05, "suffix:s") var p2_slam_stuck_time: float = 0.60
@export_range(0.05, 1.5, 0.05, "suffix:s") var p2_slam_recover_time: float = 0.22
@export_range(60.0, 800.0, 10.0) var p2_slam_track_start_speed: float = 360.0
@export_range(160.0, 1600.0, 20.0) var p2_slam_track_max_speed: float = 1040.0
@export_range(200.0, 6000.0, 50.0) var p2_slam_track_accel: float = 3200.0
@export_range(16.0, 160.0, 4.0) var slam_track_slow_radius: float = 52.0

@export_group("Action 1 - Debris Wave")
@export_range(14.0, 64.0, 2.0) var debris_step_distance: float = 32.0
@export_range(0.02, 0.5, 0.005, "suffix:s") var p1_debris_wave_interval: float = 0.14
@export_range(0.02, 0.5, 0.005, "suffix:s") var p2_debris_wave_interval: float = 0.099
@export_range(1.0, 30.0, 0.5) var debris_max_range_tiles: float = 7.0
@export_range(1, 30, 1) var debris_reflected_damage: int = 5
@export_range(0.5, 10.0, 0.25, "suffix:s") var debris_dr_window: float = 3.0
@export_range(0.2, 1.0, 0.05) var debris_dr_decay: float = 0.80
@export_range(0.5, 6.0, 0.25) var debris_dr_max_basic_attacks: float = 2.0
@export_range(0.0, 2.0, 0.05, "suffix:s") var debris_parry_immunity_duration: float = 0.50

@export_group("Action 2 - Barrel Roll")
@export_range(0.1, 2.0, 0.05, "suffix:s") var roll_windup_time: float = 0.45
@export_range(40.0, 400.0, 10.0) var roll_start_speed: float = 120.0
@export_range(160.0, 900.0, 10.0) var roll_max_speed: float = 460.0
@export_range(80.0, 2000.0, 20.0) var roll_acceleration: float = 420.0
@export_range(1, 6, 1) var roll_min_bounces: int = 2
@export_range(1, 8, 1) var roll_max_bounces: int = 3
@export_range(0.5, 14.0, 0.2, "suffix:s") var roll_max_duration: float = 8.0
@export_range(100.0, 600.0, 10.0) var roll_bounce_up_speed: float = 310.0
@export_range(60.0, 500.0, 10.0) var roll_bounce_horiz_speed: float = 195.0
@export_range(20.0, 250.0, 5.0) var roll_mini_hop_speed: float = 95.0
@export_range(0.0, 4.0, 0.05) var roll_rumble_shake_intensity: float = 0.55
@export_range(0.04, 0.4, 0.01, "suffix:s") var roll_rumble_shake_duration: float = 0.12
@export_range(0.1, 2.0, 0.05) var roll_rumble_shake_freq_scale: float = 0.45
@export_range(0.0, 12.0, 0.2) var roll_wall_shake_intensity: float = 5.8
@export_range(0.05, 0.6, 0.01, "suffix:s") var roll_wall_shake_duration: float = 0.24

@export_group("Action 3 - Ricochet (Phase 2)")
@export_range(0.1, 2.0, 0.05, "suffix:s") var ricochet_windup_time: float = 0.40
@export_range(200.0, 1200.0, 10.0) var ricochet_speed: float = 520.0
@export_range(2, 20, 1) var ricochet_max_bounces: int = 8
@export_range(1.0, 12.0, 0.5, "suffix:s") var ricochet_max_duration: float = 5.0
@export_range(0.0, 1.0, 0.05) var p2_ricochet_from_slam_chance: float = 0.85
@export_range(0.0, 1.0, 0.05) var p2_ricochet_repeat_chance: float = 0.25

@export_group("Action 4 - Zigzag Dash (Phase 2)")
@export_range(200.0, 1400.0, 20.0) var zigzag_reposition_speed: float = 640.0
@export_range(0.2, 3.0, 0.05, "suffix:s") var zigzag_warn_duration: float = 1.2
@export_range(0.1, 1.0, 0.05, "suffix:s") var zigzag_warn_extend_duration: float = 0.50
@export_range(2.0, 20.0, 0.5) var zigzag_warning_half_width: float = 7.0
@export_range(0.5, 12.0, 0.2) var zigzag_warning_flow_speed: float = 4.2
@export_range(0.5, 5.0, 0.1) var zigzag_warning_energy: float = 2.2
@export_range(0.0, 1.0, 0.05) var zigzag_warning_opacity: float = 0.6
@export_range(300.0, 3600.0, 20.0) var zigzag_dash_speed: float = 2200.0
@export_range(1.0, 16.0, 0.1) var zigzag_slope: float = 6.0
@export_range(1, 12, 1) var zigzag_min_floor_bounces: int = 6
@export_range(0.0, 2.0, 0.05) var p2_slam_weight: float = 0.20
@export_range(0.0, 2.0, 0.05) var p2_ricochet_weight: float = 0.30
@export_range(0.0, 2.0, 0.05) var p2_zigzag_weight: float = 0.20

@export_group("Action 5 - Spiral Wisp (Phase 2)")
@export_range(200.0, 1400.0, 20.0) var spiral_reposition_speed: float = 640.0
@export_range(1.0, 6.0, 0.5) var spiral_turns: float = 3.0
@export_range(0.6, 5.0, 0.1, "suffix:s") var spiral_duration: float = 2.1
@export_range(24.0, 140.0, 4.0) var spiral_wisp_spacing: float = 56.0
@export_range(0.2, 3.0, 0.05, "suffix:s") var spiral_charge_duration: float = 1.2
@export_range(0.2, 3.0, 0.05, "suffix:s") var spiral_post_launch_wait: float = 1.2
@export_range(100.0, 700.0, 10.0) var spiral_wisp_max_speed: float = 300.0
@export_range(80.0, 1600.0, 20.0) var spiral_wisp_accel: float = 420.0
@export_range(0.0, 2.0, 0.05) var p2_spiral_wisp_weight: float = 0.20

@export_group("Action 6 - Triple Swoop Combo (Phase 2)")
@export_range(200.0, 1600.0, 20.0) var swoop_reposition_speed: float = 720.0
@export_range(120.0, 320.0, 8.0) var swoop_hover_distance: float = 220.0
@export_range(0.2, 3.0, 0.01, "suffix:s") var swoop_first_hover_duration: float = 0.84
@export_range(0.2, 3.0, 0.01, "suffix:s") var swoop_followup_hover_duration: float = 0.56
@export_range(1.0, 20.0, 0.5) var swoop_hover_follow_rate: float = 7.0
@export_range(60.0, 800.0, 20.0) var swoop_hover_max_speed: float = 380.0
@export_range(0.0, 80.0, 2.0) var swoop_hover_sway_amplitude: float = 28.0
@export_range(0.0, 80.0, 2.0) var swoop_hover_sway_y_amplitude: float = 18.0
@export_range(0.5, 10.0, 0.2) var swoop_hover_sway_speed: float = 3.8
@export_range(0.5, 4.0, 0.1) var swoop_hover_sway_y_freq_ratio: float = 2.0
@export_range(0.02, 0.30, 0.01, "suffix:s") var swoop_flash_lead_time: float = 0.08
@export_range(0.08, 0.60, 0.01, "suffix:s") var swoop_dash_duration: float = 0.22
@export_range(20.0, 140.0, 4.0) var swoop_curve_bulge: float = 68.0
@export_range(400.0, 2400.0, 20.0) var swoop_return_speed: float = 1350.0
@export_range(0.0, 2.0, 0.05) var p2_swoop_combo_weight: float = 0.22

@export_group("Minion Spawning")
@export var minion_spawn_table: Array[KisumeSpawnEntry] = []
@export_range(0, 12, 1) var max_active_minions: int = 4
@export var despawn_minions_on_death: bool = true
@export var minion_drop_heart_on_death: bool = true
@export_range(0.0, 1.0, 0.05) var p2_sword_spawn_chance: float = 0.5
@export_range(16.0, 240.0, 4.0) var minion_sky_spawn_margin: float = 56.0
@export_range(0.2, 5.0, 0.1) var minion_drop_nocollide_max_time: float = 2.5
@export_range(120.0, 1200.0, 20.0) var minion_sword_drop_speed: float = 520.0

@export_group("VFX")
@export_range(0.0, 2.0, 0.05) var spike_bloom_strength: float = 0.1
@export_range(0.0, 0.25, 0.01, "suffix:s") var spike_retract_duration: float = 0.05
@export var red_outline_color: Color = Color(1.15, 0.22, 0.18, 1.0)
@export_range(0.05, 1.0, 0.01, "suffix:s") var slam_flash_duration: float = 0.18
@export var slam_flash_color: Color = Color(1.0, 0.16, 0.14, 1.0)
@export var slam_flash_core_color: Color = Color(2.4, 0.58, 0.48, 1.0)
@export var zigzag_flash_color: Color = Color(1.0, 0.76, 0.18, 1.0)
@export var zigzag_flash_core_color: Color = Color(2.3, 1.85, 0.65, 1.0)
@export_range(1.0, 40.0, 0.5) var slam_flash_circle_radius: float = 10.0
@export_range(20.0, 400.0, 4.0) var slam_flash_cylinder_length: float = 160.0
@export_range(0.5, 12.0, 0.1) var slam_flash_cylinder_half_height: float = 2.0
@export_range(0.2, 3.0, 0.05) var slam_flash_bloom_scale: float = 1.0
@export_range(0.0, 1.0, 0.02) var slam_flash_bloom_alpha: float = 0.45
@export_range(0.05, 0.5, 0.01) var slam_flash_rise_ratio: float = 0.18
@export_range(0.5, 4.0, 0.1) var slam_flash_decay_power: float = 1.8
@export_range(0.005, 0.1, 0.002, "suffix:s") var afterimage_interval: float = 0.018
@export_range(0.04, 0.5, 0.01, "suffix:s") var afterimage_lifetime: float = 0.14
@export_range(0.0, 1.0, 0.05) var afterimage_opacity: float = 0.78
@export var afterimage_color: Color = Color(1.0, 0.22, 0.20, 1.0)
@export_range(8.0, 120.0, 2.0) var slam_trail_half_width: float = 48.0
@export_range(0.5, 6.0, 0.1) var slam_trail_energy: float = 3.0
@export var slam_trail_color: Color = Color(1.0, 0.24, 0.18, 1.0)

@onready var _sprite: Sprite2D = $Sprite
@onready var _contact_hitbox: Hitbox = $ContactHitbox

var boss_phase: int = 1
var boss_state: BossState = BossState.IDLE
var current_action: ActionKind = ActionKind.NONE
var pending_action: ActionKind = ActionKind.NONE

var _state_time: float = 0.0
var _anim_time: float = 0.0
var _spike_extension: float = 0.0
var _slam_locked_x: float = 0.0
var _slam_target_y: float = 0.0
var _slam_hit_player: bool = false
var _slam_track_speed: float = 0.0
var _slam_current_vx: float = 0.0
var _roll_dir_x: float = 1.0
var _roll_distance: float = 0.0
var _roll_bounces: int = 0
var _roll_target_bounces: int = 2
var _roll_current_speed: float = 0.0
var _roll_bounce_stage: int = 0
var _roll_bounce_left_floor: bool = false
var _roll_bounce_elapsed: float = 0.0
var _roll_bounce_cooldown: float = 0.0
var _ricochet_dir: Vector2 = Vector2(0.707, -0.707)
var _ricochet_bounces: int = 0
var _ricochet_bounce_cooldown: float = 0.0
var _zigzag_pass: int = 0
var _zigzag_dir_x: float = 1.0
var _zigzag_target_pos: Vector2 = Vector2.ZERO
var _zigzag_waypoints: PackedVector2Array = PackedVector2Array()
var _zigzag_cum_lengths: PackedFloat32Array = PackedFloat32Array()
var _zigzag_total_length: float = 0.0
var _zigzag_revealed_length: float = 0.0
var _zigzag_visible_start_world: Vector2 = Vector2.ZERO
var _zigzag_visible_end_world: Vector2 = Vector2.ZERO
var _zigzag_seg_index: int = 0
var _zigzag_seg_dist: float = 0.0
var _zigzag_active_slope: float = 6.0
var _zigzag_flash_fired: bool = false
var _zigzag_line_root: Node2D
var _zigzag_trail_mesh: MeshInstance2D
var _zigzag_trail_material: ShaderMaterial
var _zigzag_corner_points: Array[Node2D] = []
var _zigzag_tip_point: Node2D
var _zigzag_corner_material: ShaderMaterial
var _spiral_center: Vector2 = Vector2.ZERO
var _spiral_start_pos: Vector2 = Vector2.ZERO
var _spiral_start_radius: float = 120.0
var _spiral_progress: float = 0.0
var _spiral_dir: float = 1.0
var _spiral_spawn_dist: float = 0.0
var _spiral_wisps: Array[KisumeWispBullet] = []
var _spiral_wisp_dirs: Array[Vector2] = []
var _swoop_side: float = 1.0
var _swoop_angle_rad: float = PI * 0.28
var _swoop_hover_pos: Vector2 = Vector2.ZERO
var _swoop_hover_phase: float = 0.0
var _swoop_sway_sign: float = 1.0
var _swoop_flash_start_vel: Vector2 = Vector2.ZERO
var _swoop_pass: int = 0
var _swoop_parry_count: int = 0
var _swoop_parried_this_pass: bool = false
var _swoop_third_parried: bool = false
var _swoop_dash_start: Vector2 = Vector2.ZERO
var _swoop_dash_ctrl: Vector2 = Vector2.ZERO
var _swoop_dash_end: Vector2 = Vector2.ZERO
var _swoop_dash_t: float = 0.0
var _last_action: ActionKind = ActionKind.NONE
var _consecutive_same_action: int = 0
var _arena_rect: Rect2 = Rect2(-260.0, -300.0, 520.0, 300.0)
var _arena_initialized: bool = false
var _dropping_minions: Array[Dictionary] = []

var _spikes_container: Node2D
var _spikes_bloom_control: BloomControl
var _top_spikes: Array[Sprite2D] = []
var _bottom_spikes: Array[Sprite2D] = []
var _outline: Sprite2D
var _outline_material: ShaderMaterial
var _afterimage_clock: float = 0.0
var _active_slam_trail: MeshInstance2D
var _roll_arena_particles: CPUParticles2D
var _roll_barrel_particles: CPUParticles2D
var _spawned_minions: Array[Node] = []
var _debris_damage_history: Array[Dictionary] = []

var _hp_canvas: CanvasLayer
var _hp_root: VBoxContainer
var _hp_bar # ProgressBar + framed_progress_bar.gd
var _hp_label: Label
var _phase_label: Label

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	max_hp = 200
	knockback_resistance = 0.0
	rage_reward = 50.0


func _ready() -> void:
	super._ready()
	add_to_group(&"boss")
	process_physics_priority = -1
	_rng.randomize()
	_ensure_default_spawn_table()

	if _sprite.texture == null:
		_sprite.texture = idle_texture if idle_texture != null else BARREL_TEX
	_sprite.hframes = 1
	_sprite.vframes = 1
	_sprite.frame = 0

	_contact_hitbox.owner_actor = self
	_contact_hitbox.use_owner_origin = false
	_contact_hitbox.allows_melee_trade = false
	_contact_hitbox.blocked_by_terrain = false
	_contact_hitbox.deactivate()
	_contact_hitbox.hit_confirmed.connect(_on_contact_hit_confirmed)

	_setup_outline()
	_setup_spikes()
	_setup_boss_hp_bar()
	_refresh_arena_bounds()

	_begin_idle(PEEK_INTRO_DURATION if peek_intro_texture != null else 0.25)
	if peek_intro_texture != null:
		_sprite.texture = peek_intro_texture
		_sprite.hframes = PEEK_INTRO_FRAMES
		_sprite.offset = PEEK_INTRO_OFFSET
		_sync_outline_visual()


func _exit_tree() -> void:
	_release_slam_trail()
	_clear_zigzag_line()
	_clear_roll_particles()
	_stop_roll_rolling_sfx()
	_restore_all_dropping_minions()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	var time_rate := _time_rate()
	var elapsed := delta * time_rate
	if elapsed <= 0.000001:
		if boss_state == BossState.ROLL_ACTIVE:
			_pause_roll_rolling_sfx()
		return
	_anim_time += elapsed
	_roll_bounce_cooldown = maxf(0.0, _roll_bounce_cooldown - elapsed)
	_ricochet_bounce_cooldown = maxf(0.0, _ricochet_bounce_cooldown - elapsed)

	if not _arena_initialized:
		_refresh_arena_bounds()

	_tick_boss_state(elapsed, time_rate)
	_update_dropping_minions(elapsed)
	if boss_state != BossState.ROLL_ACTIVE:
		_set_roll_particles_emitting(false)
		_stop_roll_rolling_sfx()
	_step_afterimages(elapsed)
	_sync_outline_visual()
	_update_boss_hp_bar()
	queue_redraw()


func _tick_boss_state(elapsed: float, time_rate: float) -> void:
	match boss_state:
		BossState.IDLE:
			_apply_gravity(elapsed)
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * elapsed)
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			if _state_time <= 0.0:
				_start_action(_pick_next_action())
			elif peek_intro_texture != null and _sprite.texture == peek_intro_texture:
				var intro_elapsed := PEEK_INTRO_DURATION - _state_time
				_sprite.frame = clampi(int(intro_elapsed * PEEK_INTRO_FPS), 0, PEEK_INTRO_FRAMES - 1)

		BossState.TUCK_IN:
			_apply_gravity(elapsed)
			velocity.x = 0.0
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			var progress := 1.0 - clampf(_state_time / maxf(tuck_in_duration, 0.001), 0.0, 1.0)
			_update_tuck_in_visual(progress)
			if _state_time <= 0.0:
				_enter_action_after_tuck_in(pending_action)

		BossState.SLAM_RISE:
			_state_time -= elapsed
			var windup_total := _slam_windup_time()
			var progress := 1.0 - clampf(_state_time / maxf(windup_total, 0.001), 0.0, 1.0)
			_set_spikes_extension(lerpf(0.25, 1.0, smoothstep(0.0, 0.75, progress)))
			var desired_y := _slam_target_y
			var track_x := _clamped_arena_x(target_player.global_position.x) if _has_alive_player() else global_position.x
			_slam_track_speed = minf(_slam_track_max_speed(), _slam_track_speed + _slam_track_accel() * elapsed)
			var dx := track_x - global_position.x
			var dist := absf(dx)
			var proximity := smoothstep(0.0, maxf(slam_track_slow_radius, 1.0), dist)
			var desired_vx := 0.0 if dist < 0.5 else signf(dx) * _slam_track_speed * proximity
			_slam_current_vx = move_toward(_slam_current_vx, desired_vx, _slam_track_accel() * 3.2 * elapsed)
			var max_vx := dist / maxf(elapsed, 0.0001)
			var step_vx := clampf(_slam_current_vx, -max_vx, max_vx)
			var step_vy := clampf((desired_y - global_position.y) * 12.0, -780.0, 780.0)
			velocity = Vector2(step_vx, step_vy)
			_move_at_time_rate(time_rate)
			if _state_time <= 0.0:
				_begin_slam_lock()

		BossState.SLAM_LOCK:
			_state_time -= elapsed
			_set_spikes_extension(1.0)
			# 锁定已追踪到的位置并悬停蓄力抖动，不再瞬移
			velocity = Vector2.ZERO
			_move_at_time_rate(time_rate)
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(sin(_anim_time * 55.0) * 2.0, -3.0)
			if _state_time <= 0.0:
				_begin_slam_fall()

		BossState.SLAM_FALL:
			_state_time += elapsed
			_set_spikes_extension(1.0)
			velocity = Vector2(0.0, _slam_fall_speed())
			_move_at_time_rate(time_rate)
			if is_on_floor() or _state_time >= 1.5:
				_on_slam_landed()

		BossState.SLAM_STUCK:
			_apply_gravity(elapsed)
			velocity.x = 0.0
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			_step_spike_retract(elapsed)
			var total := _slam_stuck_time()
			var wobble := sin(_anim_time * 32.0) * (1.0 - clampf(1.0 - _state_time / maxf(total, 0.001), 0.0, 1.0))
			_sprite.rotation = wobble * 0.16
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(wobble * 2.5, 4.0)
			if _state_time <= 0.0:
				_sprite.rotation = 0.0
				_sprite.position = BARREL_VISUAL_OFFSET
				_set_spikes_extension(0.0)
				_begin_idle(action_cooldown)

		BossState.SLAM_RECOVER:
			_apply_gravity(elapsed)
			velocity.x = 0.0
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			_step_spike_retract(elapsed)
			if _state_time <= 0.0:
				_set_spikes_extension(0.0)
				_begin_idle(action_cooldown)

		BossState.ROLL_WINDUP:
			_apply_gravity(elapsed)
			velocity.x = 0.0
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(-_roll_dir_x * 2.0, 0.0)
			if _state_time <= 0.0:
				_begin_roll_active()

		BossState.ROLL_ACTIVE:
			_state_time += elapsed
			_apply_gravity(elapsed)
			_roll_current_speed = minf(roll_max_speed, _roll_current_speed + roll_acceleration * elapsed)
			velocity.x = _roll_dir_x * _roll_current_speed
			var before_x := global_position.x
			_move_at_time_rate(time_rate)
			_advance_roll_sprite(global_position.x - before_x, _roll_dir_x)
			if is_on_wall() and _roll_bounce_cooldown <= 0.0:
				var wall_n := get_wall_normal()
				if absf(wall_n.x) > 0.2 and signf(wall_n.x) != signf(_roll_dir_x):
					_on_roll_wall_bounce(signf(wall_n.x))
					return
			_update_roll_ground_feedback(time_rate)
			if _state_time >= roll_max_duration:
				_end_roll_naturally()

		BossState.ROLL_WALL_BOUNCE:
			_state_time += elapsed
			_roll_bounce_elapsed += elapsed
			_apply_gravity(elapsed)
			var horiz_mult := 0.85 if _roll_bounce_stage == 1 else 1.0
			velocity.x = _roll_dir_x * roll_bounce_horiz_speed * horiz_mult
			var before_x := global_position.x
			_move_at_time_rate(time_rate)
			_advance_roll_sprite(global_position.x - before_x, _roll_dir_x)
			if is_on_wall() and _roll_bounce_cooldown <= 0.0:
				var wall_n := get_wall_normal()
				if absf(wall_n.x) > 0.2 and signf(wall_n.x) != signf(_roll_dir_x):
					_roll_dir_x = signf(wall_n.x)
					_roll_bounce_cooldown = 0.08
					_contact_hitbox.impact_direction = Vector2(_roll_dir_x, -0.25).normalized()
					_trigger_roll_wall_impact_feedback(_roll_dir_x)
			if not is_on_floor():
				_roll_bounce_left_floor = true
			if _roll_bounces >= _roll_target_bounces:
				if (_roll_bounce_left_floor or _roll_bounce_elapsed >= 0.05) and (velocity.y >= -40.0 or _roll_bounce_elapsed >= 0.18):
					_finish_roll_in_air()
					return
			elif _roll_bounce_stage == 0:
				if is_on_floor() and (_roll_bounce_left_floor or _roll_bounce_elapsed >= 0.08):
					_roll_bounce_stage = 1
					_roll_bounce_left_floor = false
					_roll_bounce_elapsed = 0.0
					velocity.y = -roll_mini_hop_speed
			else:
				if is_on_floor() and (_roll_bounce_left_floor or _roll_bounce_elapsed >= 0.05):
					boss_state = BossState.ROLL_ACTIVE
					_roll_current_speed = maxf(roll_start_speed, roll_bounce_horiz_speed * 0.85)
					_contact_hitbox._hit_targets.clear()
			if _state_time >= roll_max_duration:
				_end_roll_naturally()

		BossState.RICOCHET_WINDUP:
			_state_time -= elapsed
			var target_lift_y := _arena_floor_y() - 24.0
			velocity = Vector2(0.0, clampf((target_lift_y - global_position.y) * 8.0, -240.0, 240.0))
			_move_at_time_rate(time_rate)
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(sin(_anim_time * 48.0) * 1.5, cos(_anim_time * 48.0) * 1.5)
			if _state_time <= 0.0:
				_begin_ricochet_active()

		BossState.RICOCHET_ACTIVE:
			_state_time += elapsed
			_step_ricochet_motion(elapsed)
			if _ricochet_bounces >= ricochet_max_bounces or _state_time >= ricochet_max_duration:
				_end_ricochet_naturally()

		BossState.ZIGZAG_POSITION:
			_state_time -= elapsed
			var to_target := _zigzag_target_pos - global_position
			var dist := to_target.length()
			if dist <= 2.0 or _state_time <= 0.0:
				global_position = _zigzag_target_pos
				velocity = Vector2.ZERO
				_begin_zigzag_warn()
			else:
				var step_dir := to_target / dist
				velocity = step_dir * zigzag_reposition_speed
				global_position = global_position.move_toward(_zigzag_target_pos, zigzag_reposition_speed * elapsed)

		BossState.ZIGZAG_WARN:
			_state_time -= elapsed
			velocity = Vector2.ZERO
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(sin(_anim_time * 42.0) * 1.2, 0.0)
			_update_zigzag_line_visual()
			if not _zigzag_flash_fired and _state_time <= minf(slam_flash_duration, zigzag_warn_duration):
				_zigzag_flash_fired = true
				_spawn_zigzag_flash()
			if _state_time <= 0.0:
				_sprite.position = BARREL_VISUAL_OFFSET
				_begin_zigzag_dash_move()

		BossState.ZIGZAG_DASH:
			_step_zigzag_dash(elapsed)

		BossState.SPIRAL_POSITION:
			_state_time -= elapsed
			var to_start := _spiral_start_pos - global_position
			var dist := to_start.length()
			if dist <= 2.0 or _state_time <= 0.0:
				global_position = _spiral_start_pos
				velocity = Vector2.ZERO
				_begin_spiral_orbit()
			else:
				var prev := global_position
				var step_dir := to_start / dist
				velocity = step_dir * spiral_reposition_speed
				global_position = global_position.move_toward(_spiral_start_pos, spiral_reposition_speed * elapsed)
				_advance_roll_sprite(global_position.distance_to(prev), _spiral_dir)

		BossState.SPIRAL_ORBIT:
			_step_spiral_orbit(elapsed)

		BossState.SPIRAL_CHARGE:
			_state_time -= elapsed
			velocity = Vector2.ZERO
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(sin(_anim_time * 42.0) * 1.2, 0.0)
			if _state_time <= 0.0:
				_sprite.position = BARREL_VISUAL_OFFSET
				_spawn_slam_flash()
				_launch_spiral_wisps()
				_begin_spiral_wait()

		BossState.SPIRAL_WAIT:
			_state_time -= elapsed
			velocity = Vector2.ZERO
			_sprite.position = BARREL_VISUAL_OFFSET
			if _state_time <= 0.0:
				_begin_idle(action_cooldown)

		BossState.SWOOP_POSITION:
			_state_time -= elapsed
			_swoop_hover_pos = _compute_swoop_anchor()
			var to_hover := _swoop_hover_pos - global_position
			var dist := to_hover.length()
			if dist <= 2.0 or _state_time <= 0.0:
				global_position = _swoop_hover_pos
				velocity = Vector2.ZERO
				_begin_swoop_hover()
			else:
				var prev := global_position
				var step_dir := to_hover / dist
				velocity = step_dir * swoop_reposition_speed
				global_position = global_position.move_toward(_swoop_hover_pos, swoop_reposition_speed * elapsed)
				_advance_roll_sprite(global_position.distance_to(prev), -_swoop_side)

		BossState.SWOOP_HOVER:
			_state_time -= elapsed
			_step_swoop_hover(elapsed)
			if _state_time <= 0.0:
				_begin_swoop_flash()

		BossState.SWOOP_FLASH:
			_step_swoop_flash(elapsed)

		BossState.SWOOP_DASH:
			_step_swoop_dash(elapsed)

		BossState.SWOOP_RETURN:
			var prev := global_position
			var to_hover := _swoop_hover_pos - global_position
			var dist := to_hover.length()
			var step := swoop_return_speed * elapsed
			if dist <= maxf(2.0, step):
				global_position = _swoop_hover_pos
				velocity = Vector2.ZERO
				_finish_swoop_return()
			else:
				var dir := to_hover / dist
				velocity = dir * swoop_return_speed
				global_position += dir * step
				_advance_roll_sprite(global_position.distance_to(prev), _swoop_side)

		BossState.STUNNED:
			_apply_gravity(elapsed)
			velocity.x = move_toward(velocity.x, 0.0, 1100.0 * elapsed)
			_move_at_time_rate(time_rate)
			stagger_time_left = maxf(0.0, stagger_time_left - elapsed)
			_sprite.rotation = sin(_anim_time * 24.0) * 0.1
			if stagger_time_left <= 0.0:
				state = State.IDLE
				_sprite.rotation = 0.0
				_begin_idle(action_cooldown)

		BossState.PHASE_TRANSITION:
			_apply_gravity(elapsed)
			velocity.x = 0.0
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(sin(_anim_time * 64.0) * 3.0, 0.0)
			if _state_time <= 0.0:
				hurtbox.is_invincible = false
				_sprite.position = BARREL_VISUAL_OFFSET
				_start_action(ActionKind.SLAM)


func _begin_idle(wait_time: float) -> void:
	boss_state = BossState.IDLE
	current_action = ActionKind.NONE
	_state_time = wait_time
	_contact_hitbox.deactivate()
	_clear_zigzag_line()
	_set_roll_particles_emitting(false)
	_set_spikes_extension(0.0)
	_use_barrel_idle_sprite()


func _pick_next_action() -> ActionKind:
	if boss_phase == 1:
		var pool1: Array[ActionKind] = [ActionKind.SLAM, ActionKind.ROLL]
		if _last_action == ActionKind.NONE or not (_last_action in pool1):
			return ActionKind.SLAM
		var other: ActionKind = pool1[1] if _last_action == pool1[0] else pool1[0]
		if _consecutive_same_action >= max_consecutive_same_action:
			return other
		if _rng.randf() < repeat_action_chance:
			return _last_action
		return other

	var pool2: Array[ActionKind] = [ActionKind.SLAM, ActionKind.RICOCHET, ActionKind.ZIGZAG_DASH, ActionKind.SPIRAL_WISP, ActionKind.SWOOP_COMBO]
	if _last_action == ActionKind.NONE or not (_last_action in pool2):
		return ActionKind.SLAM
	var weights: Array[float] = [
		maxf(0.0, p2_slam_weight),
		maxf(0.0, p2_ricochet_weight),
		maxf(0.0, p2_zigzag_weight),
		maxf(0.0, p2_spiral_wisp_weight),
		maxf(0.0, p2_swoop_combo_weight),
	]
	var total := 0.0
	for i in range(pool2.size()):
		var kind := pool2[i]
		if kind == _last_action:
			if _consecutive_same_action >= max_consecutive_same_action:
				weights[i] = 0.0
			else:
				var rep_mult := p2_ricochet_repeat_chance if kind == ActionKind.RICOCHET else repeat_action_chance
				weights[i] *= rep_mult
		total += weights[i]
	if total <= 0.0001:
		for kind in pool2:
			if kind != _last_action:
				return kind
		return ActionKind.SLAM
	var roll := _rng.randf() * total
	var acc := 0.0
	for i in range(pool2.size()):
		acc += weights[i]
		if roll <= acc:
			return pool2[i]
	return pool2[pool2.size() - 1]


func _start_action(kind: ActionKind) -> void:
	_refresh_arena_bounds()
	if kind == _last_action:
		_consecutive_same_action += 1
	else:
		_last_action = kind
		_consecutive_same_action = 1
	current_action = kind
	pending_action = kind
	action_started.emit(kind)

	if tuck_in_duration > 0.0:
		boss_state = BossState.TUCK_IN
		_state_time = tuck_in_duration
		_contact_hitbox.deactivate()
		_update_tuck_in_visual(0.0)
		return
	_enter_action_after_tuck_in(kind)


func _enter_action_after_tuck_in(kind: ActionKind) -> void:
	_use_barrel_idle_sprite()
	match kind:
		ActionKind.SLAM:
			_begin_slam_rise()
		ActionKind.ROLL:
			_begin_roll_windup()
		ActionKind.RICOCHET:
			_begin_ricochet_windup()
		ActionKind.ZIGZAG_DASH:
			_begin_zigzag_dash()
		ActionKind.SPIRAL_WISP:
			_begin_spiral_wisp()
		ActionKind.SWOOP_COMBO:
			_begin_swoop_combo()


static func get_action_display_name(kind: ActionKind) -> String:
	match kind:
		ActionKind.SLAM:
			return "尖刺下砸"
		ActionKind.ROLL:
			return "弹墙滚动"
		ActionKind.RICOCHET:
			return "弹射冲击"
		ActionKind.ZIGZAG_DASH:
			return "折线冲刺"
		ActionKind.SPIRAL_WISP:
			return "螺旋鬼火"
		ActionKind.SWOOP_COMBO:
			return "三连俯冲"
	return ""


func get_active_action() -> ActionKind:
	if state == State.DEAD:
		return ActionKind.NONE
	if boss_state == BossState.IDLE or boss_state == BossState.STUNNED \
			or boss_state == BossState.PHASE_TRANSITION:
		return ActionKind.NONE
	return current_action


func force_action(kind: ActionKind) -> bool:
	if state == State.DEAD or kind == ActionKind.NONE:
		return false
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_clear_zigzag_line()
	_set_roll_particles_emitting(false)
	_stop_roll_rolling_sfx()
	_clear_unlaunched_spiral_wisps()
	_set_spikes_extension(0.0)
	_use_barrel_idle_sprite()
	_sprite.rotation = 0.0
	_sprite.position = BARREL_VISUAL_OFFSET
	velocity = Vector2.ZERO
	state = State.IDLE
	stagger_time_left = 0.0
	hurtbox.is_invincible = false
	_afterimage_clock = 0.0
	_start_action(kind)
	_sync_outline_visual()
	queue_redraw()
	return true


func _update_tuck_in_visual(_progress: float) -> void:
	if tuck_in_texture != null:
		_sprite.texture = tuck_in_texture
		_sprite.hframes = 1
		_sprite.vframes = 1
		_sprite.frame = 0
		_sprite.offset = Vector2.ZERO
	else:
		_use_barrel_idle_sprite()


func _begin_slam_rise() -> void:
	boss_state = BossState.SLAM_RISE
	_state_time = _slam_windup_time()
	_slam_hit_player = false
	_slam_track_speed = _slam_track_start_speed()
	_slam_current_vx = 0.0
	_afterimage_clock = 0.0
	_contact_hitbox.deactivate()
	_set_spikes_extension(0.25)
	var floor_y := _arena_floor_y()
	var min_ceiling_y := _arena_rect.position.y + barrel_half_extent + 24.0
	_slam_target_y = maxf(min_ceiling_y, floor_y - slam_hover_height)


func _begin_slam_lock() -> void:
	boss_state = BossState.SLAM_LOCK
	_state_time = _slam_lock_time()
	_slam_current_vx = 0.0
	_slam_locked_x = _clamped_arena_x(global_position.x)
	_spawn_slam_flash()


func _begin_slam_fall() -> void:
	boss_state = BossState.SLAM_FALL
	_state_time = 0.0
	_afterimage_clock = 0.0
	_sprite.position = BARREL_VISUAL_OFFSET
	var data := AttackData.new()
	data.damage = 10
	data.is_parryable = false
	data.is_clashable = false
	data.knockback = Vector2(180.0, -140.0)
	_contact_hitbox.attack_direction = Vector2.DOWN
	_contact_hitbox.impact_direction = Vector2.DOWN
	_contact_hitbox.activate(data)
	_spawn_slam_trail()


func _on_slam_landed() -> void:
	# 保证落地帧精确结算一次重叠伤害后再关闭判定。
	if _contact_hitbox.active:
		_contact_hitbox._physics_process(0.0)
	_contact_hitbox.deactivate()
	_release_slam_trail()
	if spike_retract_duration <= 0.001:
		_set_spikes_extension(0.0)
	velocity = Vector2.ZERO
	_spawn_slam_debris()

	var juice := get_node_or_null("/root/Juice")
	if juice != null:
		juice.shake(3.8, 0.16, Vector2.DOWN)
	_play_sfx(&"barrel_hit_wall", 0.82, 1.0)

	if not _slam_hit_player:
		boss_state = BossState.SLAM_STUCK
		_state_time = _slam_stuck_time()
	else:
		boss_state = BossState.SLAM_RECOVER
		_state_time = _slam_recover_time()


func _spawn_slam_debris() -> void:
	var parent_node := _spawn_parent()
	if parent_node == null:
		return
	var wave_interval := p2_debris_wave_interval if boss_phase >= 2 else p1_debris_wave_interval
	var floor_y := _arena_floor_y()
	var spawned: Array = []
	for dir in [-1.0, 1.0]:
		var wave := Node2D.new()
		wave.set_script(DEBRIS_WAVE_SCRIPT)
		wave.direction = dir
		wave.source_boss = self
		wave.arena_rect = _arena_rect
		wave.origin_x = global_position.x
		wave.max_travel_distance = debris_max_range_tiles * 32.0
		wave.step_distance = debris_step_distance
		wave.step_interval = wave_interval
		wave.reflected_damage = debris_reflected_damage
		wave.parry_debris_immunity_duration = debris_parry_immunity_duration
		var world_pos := Vector2(global_position.x + dir * debris_step_distance, floor_y)
		wave.position = parent_node.to_local(world_pos) if parent_node is Node2D else world_pos
		parent_node.add_child(wave)
		spawned.append(wave)
	debris_spawned.emit(spawned)


func _begin_roll_windup() -> void:
	boss_state = BossState.ROLL_WINDUP
	_state_time = roll_windup_time
	_roll_bounces = 0
	var lo := mini(roll_min_bounces, roll_max_bounces)
	var hi := maxi(roll_min_bounces, roll_max_bounces)
	_roll_target_bounces = _rng.randi_range(lo, hi)
	_roll_current_speed = roll_start_speed
	_roll_distance = 0.0
	_roll_bounce_cooldown = 0.0
	_roll_dir_x = _resolve_sakuya_attack_dir_x()
	_contact_hitbox.deactivate()
	_set_spikes_extension(0.0)


func _begin_roll_active() -> void:
	boss_state = BossState.ROLL_ACTIVE
	_state_time = 0.0
	_roll_current_speed = roll_start_speed
	_afterimage_clock = 0.0
	_use_barrel_roll_sprite()
	var data := AttackData.new()
	data.damage = 10
	data.is_parryable = true
	data.is_clashable = false
	data.knockback = Vector2(210.0, -130.0)
	# attack_direction 置零，保证玩家面向任意一侧在碰撞瞬间都能完美弹反。
	_contact_hitbox.attack_direction = Vector2.ZERO
	_contact_hitbox.impact_direction = Vector2(_roll_dir_x, -0.15).normalized()
	_contact_hitbox.activate(data)


func _on_roll_wall_bounce(new_dir_x: float) -> void:
	_roll_dir_x = new_dir_x
	_roll_bounces += 1
	_roll_bounce_cooldown = 0.08
	_roll_bounce_stage = 0
	_roll_bounce_left_floor = false
	_roll_bounce_elapsed = 0.0
	boss_state = BossState.ROLL_WALL_BOUNCE
	_set_roll_particles_emitting(false)
	_stop_roll_rolling_sfx()
	velocity = Vector2(_roll_dir_x * roll_bounce_horiz_speed, -roll_bounce_up_speed)
	_contact_hitbox._hit_targets.clear()
	_contact_hitbox.impact_direction = Vector2(_roll_dir_x, -0.25).normalized()
	_trigger_roll_wall_impact_feedback(_roll_dir_x)
	# 撞墙反弹后在另一侧刷新随机小怪（撞右墙向左弹 -> new_dir_x < 0，则在左侧刷新）。
	spawn_random_minion(new_dir_x)


const ROLL_STONE_PARTICLE_COLOR := Color("#404839")


func _build_stone_color_initial_ramp() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([
		ROLL_STONE_PARTICLE_COLOR,
		ROLL_STONE_PARTICLE_COLOR,
	])
	return g


func _build_stone_alpha_ramp() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.72, 1.0])
	g.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.92),
		Color(1.0, 1.0, 1.0, 0.80),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	return g


func _ensure_roll_particles() -> void:
	var parent := _spawn_parent()
	if parent == null:
		return
	var init_ramp := _build_stone_color_initial_ramp()
	var fade_ramp := _build_stone_alpha_ramp()
	if not is_instance_valid(_roll_arena_particles):
		var p := CPUParticles2D.new()
		p.name = "RollArenaStoneParticles"
		p.add_to_group(&"kisume_roll_stone_particles")
		p.z_as_relative = false
		p.z_index = z_index + 1
		p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		p.local_coords = false
		p.emitting = false
		p.amount = 28
		p.lifetime = 0.55
		p.preprocess = 0.0
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		p.emission_rect_extents = Vector2(maxf(40.0, _arena_rect.size.x * 0.46), 3.0)
		p.direction = Vector2(0.0, -1.0)
		p.spread = 38.0
		p.gravity = Vector2(0.0, 380.0)
		p.initial_velocity_min = 40.0
		p.initial_velocity_max = 115.0
		p.scale_amount_min = 1.8
		p.scale_amount_max = 3.8
		p.color_initial_ramp = init_ramp
		p.color_ramp = fade_ramp
		parent.add_child(p)
		_roll_arena_particles = p
	if not is_instance_valid(_roll_barrel_particles):
		var b := CPUParticles2D.new()
		b.name = "RollBarrelStoneParticles"
		b.add_to_group(&"kisume_roll_stone_particles")
		b.z_as_relative = false
		b.z_index = z_index + 1
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		b.local_coords = false
		b.emitting = false
		b.amount = 16
		b.lifetime = 0.42
		b.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		b.emission_rect_extents = Vector2(10.0, 2.0)
		b.direction = Vector2(-_roll_dir_x * 0.78, -0.62).normalized()
		b.spread = 32.0
		b.gravity = Vector2(0.0, 420.0)
		b.initial_velocity_min = 55.0
		b.initial_velocity_max = 140.0
		b.scale_amount_min = 1.6
		b.scale_amount_max = 3.2
		b.color_initial_ramp = init_ramp
		b.color_ramp = fade_ramp
		parent.add_child(b)
		_roll_barrel_particles = b


func _update_roll_ground_feedback(time_rate: float) -> void:
	if not is_on_floor():
		_set_roll_particles_emitting(false)
		_stop_roll_rolling_sfx()
		return
	_ensure_roll_particles()
	_update_roll_rolling_sfx(time_rate)
	var parent := _spawn_parent()
	if is_instance_valid(_roll_arena_particles):
		var floor_center := Vector2(_arena_rect.get_center().x, _arena_floor_y() - 2.0)
		_roll_arena_particles.position = parent.to_local(floor_center) if parent is Node2D else floor_center
		_roll_arena_particles.emission_rect_extents = Vector2(maxf(40.0, _arena_rect.size.x * 0.46), 3.0)
		_roll_arena_particles.speed_scale = time_rate
		_roll_arena_particles.emitting = true
	if is_instance_valid(_roll_barrel_particles):
		var contact_pos := global_position + Vector2(-_roll_dir_x * 12.0, -2.0)
		_roll_barrel_particles.position = parent.to_local(contact_pos) if parent is Node2D else contact_pos
		_roll_barrel_particles.direction = Vector2(-_roll_dir_x * 0.78, -0.62).normalized()
		_roll_barrel_particles.speed_scale = time_rate
		_roll_barrel_particles.emitting = true
	var juice := get_node_or_null("/root/Juice")
	if juice != null and roll_rumble_shake_intensity > 0.0 and roll_rumble_shake_duration > 0.0:
		juice.shake(
			roll_rumble_shake_intensity,
			roll_rumble_shake_duration,
			Vector2.DOWN,
			&"kisume_roll_rumble",
			roll_rumble_shake_freq_scale
		)


func _trigger_roll_wall_impact_feedback(bounce_dir_x: float) -> void:
	var dir_sign := 1.0 if bounce_dir_x >= 0.0 else -1.0
	_play_sfx(&"barrel_hit_wall", 1.0, 0.0)
	var juice := get_node_or_null("/root/Juice")
	if juice != null and roll_wall_shake_intensity > 0.0 and roll_wall_shake_duration > 0.0:
		juice.shake(roll_wall_shake_intensity, roll_wall_shake_duration, Vector2(dir_sign, 0.0))
	var parent := _spawn_parent()
	if parent == null:
		return
	var burst := CPUParticles2D.new()
	burst.name = "RollWallStoneBurst"
	burst.add_to_group(&"kisume_roll_stone_particles")
	burst.z_as_relative = false
	burst.z_index = z_index + 1
	burst.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	burst.one_shot = true
	burst.explosiveness = 0.92
	burst.amount = 14
	burst.lifetime = 0.45
	burst.direction = Vector2(dir_sign * 0.85, -0.45).normalized()
	burst.spread = 46.0
	burst.gravity = Vector2(0.0, 420.0)
	burst.initial_velocity_min = 70.0
	burst.initial_velocity_max = 175.0
	burst.scale_amount_min = 2.0
	burst.scale_amount_max = 4.0
	burst.color_initial_ramp = _build_stone_color_initial_ramp()
	burst.color_ramp = _build_stone_alpha_ramp()
	var wall_pos := global_position + Vector2(-dir_sign * barrel_half_extent, -24.0)
	burst.position = parent.to_local(wall_pos) if parent is Node2D else wall_pos
	parent.add_child(burst)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


func _set_roll_particles_emitting(active: bool) -> void:
	if is_instance_valid(_roll_arena_particles):
		_roll_arena_particles.emitting = active
	if is_instance_valid(_roll_barrel_particles):
		_roll_barrel_particles.emitting = active


func _clear_roll_particles() -> void:
	if is_instance_valid(_roll_arena_particles):
		_roll_arena_particles.queue_free()
	_roll_arena_particles = null
	if is_instance_valid(_roll_barrel_particles):
		_roll_barrel_particles.queue_free()
	_roll_barrel_particles = null


func _finish_roll_in_air() -> void:
	_contact_hitbox.deactivate()
	_set_roll_particles_emitting(false)
	_stop_roll_rolling_sfx()
	_use_barrel_idle_sprite()
	_start_action(_pick_next_action())


func _end_roll_naturally() -> void:
	_contact_hitbox.deactivate()
	_set_roll_particles_emitting(false)
	_stop_roll_rolling_sfx()
	velocity.x = 0.0
	_use_barrel_idle_sprite()
	_begin_idle(action_cooldown)


func _begin_ricochet_windup() -> void:
	boss_state = BossState.RICOCHET_WINDUP
	_state_time = ricochet_windup_time
	_ricochet_bounces = 0
	_roll_distance = 0.0
	_ricochet_bounce_cooldown = 0.0
	var horiz := -1.0 if _rng.randf() < 0.5 else 1.0
	var angle := _rng.randf_range(0.49, 0.91) # ~28° ~ 52° 斜向初角
	_ricochet_dir = Vector2(horiz * cos(angle), -sin(angle)).normalized()
	_contact_hitbox.deactivate()
	_set_spikes_extension(0.0)
	# 二阶段弹射启动时：一次出两只持剑骷髅，或出一只古剑。
	spawn_phase2_wave()


func _begin_ricochet_active() -> void:
	boss_state = BossState.RICOCHET_ACTIVE
	_state_time = 0.0
	_afterimage_clock = 0.0
	_use_barrel_roll_sprite()
	var data := AttackData.new()
	data.damage = 10
	data.is_parryable = true
	data.is_clashable = false
	data.knockback = Vector2(220.0, -140.0)
	_contact_hitbox.attack_direction = Vector2.ZERO
	_contact_hitbox.impact_direction = _ricochet_dir
	_contact_hitbox.activate(data)


func _step_ricochet_motion(elapsed: float) -> void:
	var remaining := _ricochet_dir * (ricochet_speed * elapsed)
	var bounced := false
	for _step in range(3):
		if remaining.length_squared() < 0.0001:
			break
		var collision := move_and_collide(remaining)
		if collision != null:
			var normal := collision.get_normal()
			var reflected := _ricochet_dir.bounce(normal)
			_ricochet_dir = _clamp_diagonal_dir(reflected)
			remaining = _ricochet_dir * collision.get_remainder().length()
			bounced = true
		else:
			# 兼顾未放置实体天花板时的井室虚拟顶壁边界反弹
			var top_limit := _arena_rect.position.y + barrel_half_extent * 2.0
			if global_position.y < top_limit and _ricochet_dir.y < 0.0:
				global_position.y = top_limit
				_ricochet_dir = _clamp_diagonal_dir(Vector2(_ricochet_dir.x, absf(_ricochet_dir.y)))
				bounced = true
			break

	_advance_roll_sprite(ricochet_speed * elapsed * signf(_ricochet_dir.x), signf(_ricochet_dir.x))
	if bounced and _ricochet_bounce_cooldown <= 0.0:
		_ricochet_bounces += 1
		_ricochet_bounce_cooldown = 0.04
		_contact_hitbox._hit_targets.clear()
		_contact_hitbox.impact_direction = _ricochet_dir
		_play_sfx(&"barrel_hit_wall", 1.08, -2.5)
		var juice := get_node_or_null("/root/Juice")
		if juice != null:
			juice.shake(2.4, 0.10, _ricochet_dir)


func _clamp_diagonal_dir(dir: Vector2) -> Vector2:
	var norm := dir.normalized()
	if norm.is_zero_approx():
		norm = Vector2(0.707, -0.707)
	var sx := 1.0 if norm.x >= 0.0 else -1.0
	var sy := 1.0 if norm.y >= 0.0 else -1.0
	var ax := maxf(absf(norm.x), 0.35)
	var ay := maxf(absf(norm.y), 0.35)
	return Vector2(sx * ax, sy * ay).normalized()


func _end_ricochet_naturally() -> void:
	_contact_hitbox.deactivate()
	velocity = Vector2.ZERO
	_use_barrel_idle_sprite()
	_begin_idle(action_cooldown)


func _zigzag_bounds() -> Dictionary:
	var min_x := _arena_rect.position.x + barrel_half_extent + 6.0
	var max_x := _arena_rect.end.x - barrel_half_extent - 6.0
	var floor_y := _arena_rect.end.y
	var ceiling_y := minf(_arena_rect.position.y + barrel_half_extent * 2.0 + 4.0, floor_y - 96.0)
	return {
		"min_x": min_x,
		"max_x": max_x,
		"ceiling_y": ceiling_y,
		"floor_y": floor_y,
	}


func _build_zigzag_waypoints(start_pos: Vector2, target_x: float, dir_x: float, ceiling_y: float, floor_y: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(start_pos)
	var span_x := maxf(absf(target_x - start_pos.x), 1.0)
	var span_y := maxf(absf(floor_y - ceiling_y), 1.0)
	var min_slope := float(maxi(zigzag_min_floor_bounces, 1) * 2) * span_y / span_x
	_zigzag_active_slope = maxf(zigzag_slope, min_slope)
	var p := start_pos
	var dir_y := 1.0
	for _i in range(64):
		if dir_x * (target_x - p.x) <= 0.5:
			break
		var rem_x := absf(target_x - p.x)
		var bound_y := floor_y if dir_y > 0.0 else ceiling_y
		var rem_y := absf(bound_y - p.y)
		var dx_to_y := rem_y / _zigzag_active_slope
		if dx_to_y <= rem_x:
			var next_p := Vector2(p.x + dir_x * dx_to_y, bound_y)
			pts.append(next_p)
			p = next_p
			dir_y = -dir_y
		else:
			var final_p := Vector2(target_x, p.y + dir_y * (rem_x * _zigzag_active_slope))
			pts.append(final_p)
			break
	return pts


func _begin_zigzag_dash() -> void:
	_zigzag_pass = 0
	var b := _zigzag_bounds()
	var dist_left := absf(global_position.x - float(b["min_x"]))
	var dist_right := absf(global_position.x - float(b["max_x"]))
	if dist_left <= dist_right:
		_zigzag_dir_x = 1.0
		_zigzag_target_pos = Vector2(float(b["min_x"]), float(b["ceiling_y"]))
	else:
		_zigzag_dir_x = -1.0
		_zigzag_target_pos = Vector2(float(b["max_x"]), float(b["ceiling_y"]))
	_begin_zigzag_position()


func _begin_zigzag_position() -> void:
	boss_state = BossState.ZIGZAG_POSITION
	_state_time = 2.0
	_contact_hitbox.deactivate()
	_set_spikes_extension(0.0)
	_release_slam_trail()
	_clear_zigzag_line()
	_use_barrel_roll_sprite()
	_roll_distance = 0.0
	_sprite.frame = 0


func _begin_zigzag_warn() -> void:
	boss_state = BossState.ZIGZAG_WARN
	_state_time = zigzag_warn_duration
	_zigzag_flash_fired = false
	_use_barrel_roll_sprite()
	var b := _zigzag_bounds()
	var end_x: float = float(b["max_x"]) if _zigzag_dir_x > 0.0 else float(b["min_x"])
	_zigzag_waypoints = _build_zigzag_waypoints(_zigzag_target_pos, end_x, _zigzag_dir_x, float(b["ceiling_y"]), float(b["floor_y"]))
	_recompute_zigzag_lengths()
	_zigzag_seg_index = 0
	_zigzag_seg_dist = 0.0
	_zigzag_revealed_length = 0.0
	_ensure_zigzag_line_node()
	_update_zigzag_line_visual()


func _recompute_zigzag_lengths() -> void:
	_zigzag_cum_lengths = PackedFloat32Array()
	var acc := 0.0
	for i in range(_zigzag_waypoints.size()):
		if i > 0:
			acc += _zigzag_waypoints[i - 1].distance_to(_zigzag_waypoints[i])
		_zigzag_cum_lengths.append(acc)
	_zigzag_total_length = acc


func _begin_zigzag_dash_move() -> void:
	if _zigzag_waypoints.size() < 2:
		_finish_zigzag_pass()
		return
	if not _zigzag_flash_fired:
		_zigzag_flash_fired = true
		_spawn_zigzag_flash()
	boss_state = BossState.ZIGZAG_DASH
	_afterimage_clock = 0.0
	_use_barrel_roll_sprite()
	var init_dir := (_zigzag_waypoints[1] - _zigzag_waypoints[0]).normalized()
	var data := AttackData.new()
	data.damage = 10
	data.is_parryable = true
	data.is_clashable = false
	data.ignores_dodge_invincibility = true
	data.knockback = Vector2(_zigzag_dir_x * 200.0, -140.0)
	_contact_hitbox.attack_direction = Vector2.ZERO
	_contact_hitbox.impact_direction = init_dir
	_contact_hitbox.activate(data)
	_spawn_slam_trail(BARREL_VISUAL_OFFSET, init_dir, true)


func _step_zigzag_dash(elapsed: float) -> void:
	if _zigzag_waypoints.size() < 2:
		_finish_zigzag_pass()
		return
	var start_dist := zigzag_dash_speed * elapsed
	var dist_rem := start_dist
	while dist_rem > 0.0001 and _zigzag_seg_index < _zigzag_waypoints.size() - 1:
		var a := _zigzag_waypoints[_zigzag_seg_index]
		var b := _zigzag_waypoints[_zigzag_seg_index + 1]
		var seg_vec := b - a
		var seg_len := seg_vec.length()
		if seg_len <= 0.001:
			_zigzag_seg_index += 1
			_zigzag_seg_dist = 0.0
			continue
		var seg_left := seg_len - _zigzag_seg_dist
		if dist_rem >= seg_left:
			dist_rem -= seg_left
			_zigzag_seg_index += 1
			_zigzag_seg_dist = 0.0
			global_position = b
			if _zigzag_seg_index < _zigzag_waypoints.size() - 1:
				_contact_hitbox._hit_targets.clear()
				var next_dir := (_zigzag_waypoints[_zigzag_seg_index + 1] - b).normalized()
				_contact_hitbox.impact_direction = next_dir
				# 在锐角拐弯点用闪光掩盖并重新起段拖尾，避免拖尾网格折返畸变。
				_spawn_zigzag_corner_flash(b + BARREL_VISUAL_OFFSET)
				_spawn_slam_trail(BARREL_VISUAL_OFFSET, next_dir, true)
				_play_sfx(&"barrel_hit_wall", 1.18, -4.5)
				var juice := get_node_or_null("/root/Juice")
				if juice != null:
					juice.shake(2.4, 0.10, next_dir)
		else:
			_zigzag_seg_dist += dist_rem
			dist_rem = 0.0
			var dir := seg_vec / seg_len
			global_position = a + dir * _zigzag_seg_dist
			velocity = dir * zigzag_dash_speed
			_contact_hitbox.impact_direction = dir

	var moved_dist := start_dist - dist_rem
	_advance_roll_sprite(moved_dist * 0.5, _zigzag_dir_x)

	if _zigzag_seg_index >= _zigzag_waypoints.size() - 1:
		global_position = _zigzag_waypoints[_zigzag_waypoints.size() - 1]
		velocity = Vector2.ZERO
		_finish_zigzag_pass()
		return
	_update_zigzag_line_visual()


func _finish_zigzag_pass() -> void:
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_clear_zigzag_line()
	if _zigzag_pass == 0:
		_zigzag_pass = 1
		_zigzag_dir_x = -_zigzag_dir_x
		var b := _zigzag_bounds()
		var start_x: float = float(b["min_x"]) if _zigzag_dir_x > 0.0 else float(b["max_x"])
		_zigzag_target_pos = Vector2(start_x, float(b["ceiling_y"]))
		_begin_zigzag_position()
	else:
		_begin_idle(action_cooldown)


func _build_zigzag_warning_palette() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.60, 0.88, 1.0])
	g.colors = PackedColorArray([
		Color(0.45, 0.04, 0.04, 0.0),
		Color(0.86, 0.10, 0.09, 0.58),
		Color(1.0, 0.18, 0.15, 0.90),
		Color(1.0, 0.36, 0.30, 0.96),
		Color(1.0, 0.58, 0.50, 1.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 128
	tex.height = 3
	return tex


func _build_white_light_palette() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color.WHITE])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 16
	tex.height = 2
	return tex


func _create_meac_white_light_point(node_name: String, mat: ShaderMaterial, scale_mult: float = 1.0) -> Node2D:
	var node := Node2D.new()
	node.name = node_name
	var specs := [
		[MEAC_LIGHT_HALO_TEX, Vector2(34.0, 34.0) * scale_mult, 0.72],
		[MEAC_LIGHT_POINT_TEX, Vector2(32.0, 8.0) * scale_mult, 0.95],
		[MEAC_LIGHT_POINT_TEX, Vector2(8.0, 32.0) * scale_mult, 0.95],
	]
	for spec in specs:
		var sp := Sprite2D.new()
		var tex: Texture2D = spec[0]
		var dims: Vector2 = spec[1]
		var alpha: float = spec[2]
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sp.material = mat
		sp.scale = dims / tex.get_size()
		sp.modulate = Color(1.0, 1.0, 1.0, alpha)
		node.add_child(sp)
	return node


func _ensure_zigzag_line_node() -> void:
	_clear_zigzag_line()
	var parent := _spawn_parent()
	if parent == null:
		return
	var root := Node2D.new()
	root.name = "KisumeZigzagWarning"
	root.z_as_relative = false
	root.z_index = z_index - 1
	root.add_to_group(&"kisume_warning_lines")
	parent.add_child(root)

	var trail_mat := ShaderMaterial.new()
	trail_mat.shader = ZIGZAG_WARNING_TRAIL_SHADER
	trail_mat.set_shader_parameter(&"trail_shape", MEAC_TRAIL_SHAPE)
	trail_mat.set_shader_parameter(&"color_palette", _build_zigzag_warning_palette())
	trail_mat.set_shader_parameter(&"effect_time", _anim_time)
	trail_mat.set_shader_parameter(&"flow_speed", zigzag_warning_flow_speed)
	trail_mat.set_shader_parameter(&"trail_opacity", zigzag_warning_opacity)
	trail_mat.set_shader_parameter(&"energy", zigzag_warning_energy)

	var trail_mesh := MeshInstance2D.new()
	trail_mesh.name = "WarningTrail"
	trail_mesh.material = trail_mat
	root.add_child(trail_mesh)

	var corner_mat := ShaderMaterial.new()
	corner_mat.shader = TIP_GLOW_SHADER
	corner_mat.set_shader_parameter(&"color_palette", _build_white_light_palette())
	corner_mat.set_shader_parameter(&"energy", 2.4)

	_zigzag_corner_points.clear()
	for i in range(1, _zigzag_waypoints.size()):
		var is_end := i == _zigzag_waypoints.size() - 1
		var point_name := "EndLightPoint" if is_end else "CornerLightPoint%d" % i
		var corner := _create_meac_white_light_point(point_name, corner_mat, 1.0)
		corner.position = root.to_local(_zigzag_waypoints[i] + BARREL_VISUAL_OFFSET)
		corner.visible = false
		root.add_child(corner)
		_zigzag_corner_points.append(corner)

	var tip := _create_meac_white_light_point("ExtendTipLightPoint", corner_mat, 0.85)
	tip.visible = false
	root.add_child(tip)

	_zigzag_line_root = root
	_zigzag_trail_mesh = trail_mesh
	_zigzag_trail_material = trail_mat
	_zigzag_corner_material = corner_mat
	_zigzag_tip_point = tip


func _update_zigzag_line_visual() -> void:
	if not is_instance_valid(_zigzag_line_root) or _zigzag_trail_mesh == null or _zigzag_trail_material == null:
		return
	if _zigzag_waypoints.size() < 2 or _zigzag_cum_lengths.size() != _zigzag_waypoints.size():
		_zigzag_trail_mesh.mesh = null
		return

	_zigzag_trail_material.set_shader_parameter(&"effect_time", _anim_time)
	_zigzag_trail_material.set_shader_parameter(&"flow_speed", zigzag_warning_flow_speed)
	_zigzag_trail_material.set_shader_parameter(&"trail_opacity", zigzag_warning_opacity)
	_zigzag_trail_material.set_shader_parameter(&"energy", zigzag_warning_energy)
	if is_instance_valid(_zigzag_tip_point):
		_zigzag_tip_point.modulate.a = zigzag_warning_opacity
	for corner in _zigzag_corner_points:
		if is_instance_valid(corner):
			corner.modulate.a = zigzag_warning_opacity

	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var repeat_len := 128.0
	var hw := zigzag_warning_half_width
	var seg_count := 0

	if boss_state == BossState.ZIGZAG_WARN:
		var warn_elapsed := clampf(zigzag_warn_duration - _state_time, 0.0, zigzag_warn_duration)
		var extend_ratio := clampf(warn_elapsed / maxf(zigzag_warn_extend_duration, 0.01), 0.0, 1.0)
		var revealed_dist := _zigzag_total_length * extend_ratio
		_zigzag_revealed_length = revealed_dist
		_zigzag_visible_start_world = _zigzag_waypoints[0] + BARREL_VISUAL_OFFSET
		_zigzag_visible_end_world = _zigzag_visible_start_world

		for i in range(_zigzag_waypoints.size() - 1):
			var d0 := _zigzag_cum_lengths[i]
			if d0 >= revealed_dist:
				break
			var d1 := _zigzag_cum_lengths[i + 1]
			var a := _zigzag_waypoints[i]
			var b := _zigzag_waypoints[i + 1]
			if d1 > revealed_dist:
				var frac := clampf((revealed_dist - d0) / maxf(d1 - d0, 0.0001), 0.0, 1.0)
				b = a.lerp(b, frac)
				d1 = revealed_dist
			_zigzag_visible_end_world = b + BARREL_VISUAL_OFFSET
			seg_count += _append_warning_trail_quad(
				vertices, uvs, indices,
				_zigzag_line_root.to_local(a + BARREL_VISUAL_OFFSET),
				_zigzag_line_root.to_local(b + BARREL_VISUAL_OFFSET),
				d0 / repeat_len, d1 / repeat_len, hw
			)

		for c in range(_zigzag_corner_points.size()):
			var corner := _zigzag_corner_points[c]
			if not is_instance_valid(corner):
				continue
			var wp_idx := c + 1
			var reached := revealed_dist >= _zigzag_cum_lengths[wp_idx] - 0.5
			corner.visible = reached
			if reached:
				var pulse := 0.92 + 0.14 * sin(_anim_time * 16.0 + float(c) * 1.1)
				corner.scale = Vector2.ONE * pulse

		if is_instance_valid(_zigzag_tip_point):
			_zigzag_tip_point.visible = extend_ratio < 1.0 and revealed_dist > 1.0
			if _zigzag_tip_point.visible:
				_zigzag_tip_point.position = _zigzag_line_root.to_local(_zigzag_visible_end_world)
	elif boss_state == BossState.ZIGZAG_DASH and _zigzag_seg_index < _zigzag_waypoints.size() - 1:
		if is_instance_valid(_zigzag_tip_point):
			_zigzag_tip_point.visible = false
		var boss_dist := _zigzag_cum_lengths[_zigzag_seg_index] + _zigzag_seg_dist
		_zigzag_revealed_length = maxf(0.0, _zigzag_total_length - boss_dist)
		_zigzag_visible_start_world = global_position + BARREL_VISUAL_OFFSET
		_zigzag_visible_end_world = _zigzag_waypoints[_zigzag_waypoints.size() - 1] + BARREL_VISUAL_OFFSET

		for i in range(_zigzag_seg_index, _zigzag_waypoints.size() - 1):
			var a := global_position if i == _zigzag_seg_index else _zigzag_waypoints[i]
			var b := _zigzag_waypoints[i + 1]
			var d0 := boss_dist if i == _zigzag_seg_index else _zigzag_cum_lengths[i]
			var d1 := _zigzag_cum_lengths[i + 1]
			seg_count += _append_warning_trail_quad(
				vertices, uvs, indices,
				_zigzag_line_root.to_local(a + BARREL_VISUAL_OFFSET),
				_zigzag_line_root.to_local(b + BARREL_VISUAL_OFFSET),
				d0 / repeat_len, d1 / repeat_len, hw
			)

		for c in range(_zigzag_corner_points.size()):
			var corner := _zigzag_corner_points[c]
			if not is_instance_valid(corner):
				continue
			var wp_idx := c + 1
			var ahead := wp_idx > _zigzag_seg_index
			corner.visible = ahead
			if ahead:
				var pulse := 0.92 + 0.14 * sin(_anim_time * 16.0 + float(c) * 1.1)
				corner.scale = Vector2.ONE * pulse

	if seg_count <= 0:
		_zigzag_trail_mesh.mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var ribbon := ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_zigzag_trail_mesh.mesh = ribbon


func _append_warning_trail_quad(
	vertices: PackedVector2Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	a: Vector2,
	b: Vector2,
	u0: float,
	u1: float,
	half_width: float
) -> int:
	var seg := b - a
	if seg.length_squared() <= 0.25:
		return 0
	var normal := seg.normalized().orthogonal() * half_width
	var base := vertices.size()
	vertices.append(a - normal)
	vertices.append(a + normal)
	vertices.append(b - normal)
	vertices.append(b + normal)
	uvs.append(Vector2(u0, 0.0))
	uvs.append(Vector2(u0, 1.0))
	uvs.append(Vector2(u1, 0.0))
	uvs.append(Vector2(u1, 1.0))
	indices.append_array(PackedInt32Array([base, base + 1, base + 2, base + 1, base + 3, base + 2]))
	return 1


func _clear_zigzag_line() -> void:
	if is_instance_valid(_zigzag_line_root):
		_zigzag_line_root.queue_free()
	_zigzag_line_root = null
	_zigzag_trail_mesh = null
	_zigzag_trail_material = null
	_zigzag_corner_material = null
	_zigzag_tip_point = null
	_zigzag_corner_points.clear()


func _begin_spiral_wisp() -> void:
	var b := _zigzag_bounds()
	var min_x: float = float(b["min_x"])
	var max_x: float = float(b["max_x"])
	var ceiling_y: float = float(b["ceiling_y"])
	var floor_y: float = float(b["floor_y"])
	_spiral_center = Vector2((min_x + max_x) * 0.5, (ceiling_y + floor_y) * 0.5)
	var max_rx := maxf(24.0, (max_x - min_x) * 0.5 - 12.0)
	var max_ry := maxf(24.0, (floor_y - ceiling_y) * 0.5)
	_spiral_start_radius = minf(max_rx, max_ry)
	_spiral_start_pos = _spiral_center + Vector2(0.0, -_spiral_start_radius)
	_spiral_dir = 1.0
	_spiral_progress = 0.0
	_spiral_spawn_dist = 0.0
	_clear_unlaunched_spiral_wisps()

	boss_state = BossState.SPIRAL_POSITION
	_state_time = 2.0
	_contact_hitbox.deactivate()
	_set_spikes_extension(0.0)
	_release_slam_trail()
	_clear_zigzag_line()
	_use_barrel_roll_sprite()
	_roll_distance = 0.0
	_sprite.frame = 0


func _begin_spiral_orbit() -> void:
	boss_state = BossState.SPIRAL_ORBIT
	_spiral_progress = 0.0
	_spiral_spawn_dist = spiral_wisp_spacing
	_use_barrel_roll_sprite()
	_spawn_spiral_wisp(global_position + BARREL_VISUAL_OFFSET, Vector2(0.0, -1.0))
	_spiral_spawn_dist = 0.0


func _step_spiral_orbit(elapsed: float) -> void:
	var prev_pos := global_position
	_spiral_progress = minf(1.0, _spiral_progress + elapsed / maxf(spiral_duration, 0.1))
	var r := _spiral_start_radius * (1.0 - _spiral_progress)
	var theta := -PI * 0.5 + _spiral_dir * _spiral_progress * spiral_turns * TAU
	var next_pos := _spiral_center + Vector2(cos(theta), sin(theta)) * r
	var moved := next_pos - prev_pos
	var moved_dist := moved.length()
	global_position = next_pos
	velocity = moved / maxf(elapsed, 0.0001)
	_advance_roll_sprite(moved_dist, _spiral_dir)

	_spiral_spawn_dist += moved_dist
	while _spiral_spawn_dist >= spiral_wisp_spacing:
		_spiral_spawn_dist -= spiral_wisp_spacing
		var out_dir := Vector2(cos(theta), sin(theta))
		_spawn_spiral_wisp(global_position + BARREL_VISUAL_OFFSET, out_dir)

	if _spiral_progress >= 1.0:
		global_position = _spiral_center
		velocity = Vector2.ZERO
		_begin_spiral_charge()


func _spawn_spiral_wisp(world_pos: Vector2, out_dir: Vector2) -> void:
	var parent := _spawn_parent()
	if parent == null:
		return
	var wisp := WISP_BULLET_SCRIPT.new() as KisumeWispBullet
	wisp.max_speed = spiral_wisp_max_speed
	wisp.acceleration = spiral_wisp_accel
	wisp.position = parent.to_local(world_pos) if parent is Node2D else world_pos
	parent.add_child(wisp)
	_spiral_wisps.append(wisp)
	_spiral_wisp_dirs.append(out_dir.normalized())
	_play_sfx(&"generate_fire")


func _begin_spiral_charge() -> void:
	boss_state = BossState.SPIRAL_CHARGE
	_state_time = spiral_charge_duration
	_use_barrel_roll_sprite()


func _launch_spiral_wisps() -> void:
	var count := mini(_spiral_wisps.size(), _spiral_wisp_dirs.size())
	for i in range(count):
		var wisp := _spiral_wisps[i]
		if is_instance_valid(wisp):
			wisp.launch(_spiral_wisp_dirs[i], spiral_wisp_max_speed, spiral_wisp_accel)
	_spiral_wisps.clear()
	_spiral_wisp_dirs.clear()


func _begin_spiral_wait() -> void:
	boss_state = BossState.SPIRAL_WAIT
	_state_time = spiral_post_launch_wait
	_use_barrel_roll_sprite()


func _clear_unlaunched_spiral_wisps() -> void:
	for wisp in _spiral_wisps:
		if is_instance_valid(wisp) and wisp.wisp_state == KisumeWispBullet.WispState.CHARGING:
			wisp.queue_free()
	_spiral_wisps.clear()
	_spiral_wisp_dirs.clear()


func _compute_swoop_anchor() -> Vector2:
	var b := _zigzag_bounds()
	var min_x: float = float(b["min_x"])
	var max_x: float = float(b["max_x"])
	var ceiling_y: float = float(b["ceiling_y"])
	var floor_y: float = float(b["floor_y"])
	var p_pos := target_player.global_position if is_instance_valid(target_player) else Vector2((min_x + max_x) * 0.5, floor_y)
	var avail_x := maxf(32.0, (max_x - p_pos.x) if _swoop_side > 0.0 else (p_pos.x - min_x))
	var avail_y := maxf(64.0, p_pos.y - ceiling_y)
	var max_r := minf(avail_x / cos(_swoop_angle_rad), avail_y / sin(_swoop_angle_rad))
	var r := minf(swoop_hover_distance, max_r)
	var anchor := p_pos + Vector2(_swoop_side * cos(_swoop_angle_rad) * r, -sin(_swoop_angle_rad) * r)
	anchor.x = clampf(anchor.x, min_x, max_x)
	anchor.y = clampf(anchor.y, ceiling_y, floor_y)
	return anchor


func _begin_swoop_combo() -> void:
	var b := _zigzag_bounds()
	var min_x: float = float(b["min_x"])
	var max_x: float = float(b["max_x"])
	var floor_y: float = float(b["floor_y"])
	var p_pos := target_player.global_position if is_instance_valid(target_player) else Vector2((min_x + max_x) * 0.5, floor_y)

	var angle_deg := _rng.randf_range(45.0, 60.0)
	_swoop_angle_rad = deg_to_rad(angle_deg)
	var avail_r := max_x - p_pos.x
	var avail_l := p_pos.x - min_x
	if avail_r < 110.0 and avail_l >= avail_r:
		_swoop_side = -1.0
	elif avail_l < 110.0 and avail_r >= avail_l:
		_swoop_side = 1.0
	else:
		_swoop_side = 1.0 if _rng.randf() < 0.5 else -1.0

	_swoop_hover_pos = _compute_swoop_anchor()
	_swoop_hover_phase = 0.0
	_swoop_sway_sign = 1.0
	_swoop_flash_start_vel = Vector2.ZERO

	_swoop_pass = 0
	_swoop_parry_count = 0
	_swoop_parried_this_pass = false
	_swoop_third_parried = false

	boss_state = BossState.SWOOP_POSITION
	_state_time = 2.0
	_contact_hitbox.deactivate()
	_set_spikes_extension(0.0)
	_release_slam_trail()
	_clear_zigzag_line()
	_use_barrel_roll_sprite()
	_roll_distance = 0.0
	_sprite.frame = 0
	_sprite.position = BARREL_VISUAL_OFFSET


func _begin_swoop_hover() -> void:
	boss_state = BossState.SWOOP_HOVER
	_state_time = swoop_first_hover_duration if _swoop_pass == 0 else swoop_followup_hover_duration
	_swoop_hover_phase = 0.0
	_swoop_sway_sign = -1.0 if (_swoop_pass % 2 == 1) else 1.0
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_use_barrel_roll_sprite()
	_sprite.position = BARREL_VISUAL_OFFSET


func _step_swoop_hover(elapsed: float) -> void:
	var b := _zigzag_bounds()
	var anchor := _compute_swoop_anchor()
	_swoop_hover_pos = anchor
	_swoop_hover_phase += elapsed * swoop_hover_sway_speed
	var sway_x := sin(_swoop_hover_phase) * swoop_hover_sway_amplitude * _swoop_sway_sign
	var sway_y := sin(_swoop_hover_phase * swoop_hover_sway_y_freq_ratio) * swoop_hover_sway_y_amplitude
	var desired := Vector2(
		clampf(anchor.x + sway_x, float(b["min_x"]), float(b["max_x"])),
		clampf(anchor.y + sway_y, float(b["ceiling_y"]), float(b["floor_y"]))
	)
	# 临界阻尼渐进追随：靠近目标点时平滑收敛无过冲抖动，玩家静止时亦可平滑左右晃动
	var omega := maxf(swoop_hover_follow_rate, 0.5)
	var spring_accel := (desired - global_position) * (omega * omega) - velocity * (2.0 * omega)
	velocity += spring_accel * elapsed
	var max_spd := maxf(swoop_hover_max_speed, 10.0)
	if velocity.length_squared() > max_spd * max_spd:
		velocity = velocity.normalized() * max_spd
	global_position += velocity * elapsed
	var clamped_x := clampf(global_position.x, float(b["min_x"]), float(b["max_x"]))
	var clamped_y := clampf(global_position.y, float(b["ceiling_y"]), float(b["floor_y"]))
	if not is_equal_approx(clamped_x, global_position.x):
		global_position.x = clamped_x
		velocity.x = 0.0
	if not is_equal_approx(clamped_y, global_position.y):
		global_position.y = clamped_y
		velocity.y = 0.0
	_sprite.position = BARREL_VISUAL_OFFSET


func _begin_swoop_flash() -> void:
	boss_state = BossState.SWOOP_FLASH
	_state_time = swoop_flash_lead_time
	_swoop_flash_start_vel = velocity
	_contact_hitbox.deactivate()
	_use_barrel_roll_sprite()
	_sprite.position = BARREL_VISUAL_OFFSET
	_spawn_zigzag_flash()


func _step_swoop_flash(elapsed: float) -> void:
	_state_time = maxf(0.0, _state_time - elapsed)
	var frac := clampf(_state_time / maxf(swoop_flash_lead_time, 0.001), 0.0, 1.0)
	velocity = _swoop_flash_start_vel * (frac * frac)
	global_position += velocity * elapsed
	var b := _zigzag_bounds()
	global_position.x = clampf(global_position.x, float(b["min_x"]), float(b["max_x"]))
	global_position.y = clampf(global_position.y, float(b["ceiling_y"]), float(b["floor_y"]))
	_sprite.position = BARREL_VISUAL_OFFSET
	if _state_time <= 0.0:
		velocity = Vector2.ZERO
		_begin_swoop_dash()


func _update_swoop_dash_curve() -> void:
	if is_instance_valid(target_player):
		_swoop_dash_end = target_player.global_position
	else:
		var b := _zigzag_bounds()
		_swoop_dash_end = Vector2(_arena_rect.get_center().x, float(b["floor_y"]))

	var chord := _swoop_dash_end - _swoop_dash_start
	var mid := (_swoop_dash_start + _swoop_dash_end) * 0.5
	var up_perp := Vector2(0.0, -1.0)
	if chord.length_squared() > 1.0:
		# 保持与起手侧一致的法向朝向，避免玩家跨过正下方时控制点瞬间翻转
		up_perp = (Vector2(-chord.y, chord.x) if _swoop_side > 0.0 else Vector2(chord.y, -chord.x)).normalized()
	if _swoop_pass == 0:
		# 第一次：向斜向上凸的曲线
		_swoop_dash_ctrl = mid + up_perp * (swoop_curve_bulge * 2.0)
	elif _swoop_pass == 1:
		# 第二次：向斜向下凸的曲线
		_swoop_dash_ctrl = mid - up_perp * (swoop_curve_bulge * 2.0)
	else:
		# 第三次：直线
		_swoop_dash_ctrl = mid


func _begin_swoop_dash() -> void:
	boss_state = BossState.SWOOP_DASH
	_swoop_dash_t = 0.0
	_swoop_parried_this_pass = false
	_afterimage_clock = 0.0
	_use_barrel_roll_sprite()
	_sprite.position = BARREL_VISUAL_OFFSET

	_swoop_dash_start = global_position
	_update_swoop_dash_curve()

	var chord := _swoop_dash_end - _swoop_dash_start
	var init_tan := (_swoop_dash_ctrl - _swoop_dash_start)
	var init_dir := init_tan.normalized() if init_tan.length_squared() > 0.01 else chord.normalized()
	var data := AttackData.new()
	data.damage = 10
	data.is_parryable = true
	data.is_clashable = false
	data.ignores_dodge_invincibility = true
	data.knockback = Vector2(-_swoop_side * 200.0, -140.0)
	_contact_hitbox.attack_direction = Vector2.ZERO
	_contact_hitbox.impact_direction = init_dir
	_contact_hitbox.activate(data)
	_spawn_slam_trail(BARREL_VISUAL_OFFSET, init_dir, true)


func _eval_swoop_bezier(t: float) -> Vector2:
	var u := 1.0 - t
	return (u * u) * _swoop_dash_start + (2.0 * u * t) * _swoop_dash_ctrl + (t * t) * _swoop_dash_end


func _step_swoop_dash(elapsed: float) -> void:
	if _swoop_dash_t >= 1.0:
		_begin_swoop_return()
		return
	var prev := global_position
	_update_swoop_dash_curve()
	_swoop_dash_t = minf(1.0, _swoop_dash_t + elapsed / maxf(swoop_dash_duration, 0.05))
	var next_pos := _eval_swoop_bezier(_swoop_dash_t)
	var moved := next_pos - prev
	var moved_dist := moved.length()
	global_position = next_pos
	velocity = moved / maxf(elapsed, 0.0001)
	if moved_dist > 0.01:
		_contact_hitbox.impact_direction = moved / moved_dist
	_advance_roll_sprite(moved_dist, -_swoop_side)


func _begin_swoop_return() -> void:
	boss_state = BossState.SWOOP_RETURN
	_swoop_hover_pos = _compute_swoop_anchor()
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_use_barrel_roll_sprite()
	_sprite.position = BARREL_VISUAL_OFFSET


func _finish_swoop_return() -> void:
	if _swoop_pass < 2:
		_swoop_pass += 1
		_begin_swoop_hover()
	else:
		_begin_idle(action_cooldown)


func _on_swoop_dash_parried() -> void:
	if not _swoop_parried_this_pass:
		_swoop_parried_this_pass = true
		_swoop_parry_count += 1
		if _swoop_pass == 2:
			_swoop_third_parried = true
	if _swoop_pass == 2 and _swoop_third_parried and _swoop_parry_count >= 2:
		_enter_parry_stun()
		return
	_begin_swoop_return()


func _resolve_sakuya_attack_dir_x() -> float:
	if is_instance_valid(target_player):
		var basic := target_player.get_node_or_null(^"BasicAttack")
		if basic != null and (basic.is_attacking or basic.is_winding_up() or basic.is_recovering()):
			var atk_dir: Vector2 = basic.attack_direction
			if not is_zero_approx(atk_dir.x):
				return signf(atk_dir.x)
		var player_sprite := target_player.get_node_or_null(^"Sprite") as Sprite2D
		if player_sprite != null:
			# player/player.gd 约定：Sprite.flip_h == true 表示朝右
			return 1.0 if player_sprite.flip_h else -1.0
	return -1.0 if global_position.x > _arena_rect.get_center().x else 1.0


func phase2_hp_threshold() -> int:
	return maxi(1, int(ceil(float(max_hp) * phase2_hp_ratio)))


func _resolve_basic_attack_damage() -> int:
	if is_instance_valid(target_player):
		var basic := target_player.get_node_or_null(^"BasicAttack")
		if basic != null and "attack_data" in basic and basic.attack_data != null:
			return maxi(1, int(basic.attack_data.damage))
	return 10


func debris_window_damage_cap() -> int:
	return maxi(1, int(floor(float(_resolve_basic_attack_damage()) * debris_dr_max_basic_attacks + 0.0001)))


func _prune_debris_damage_history() -> void:
	if _debris_damage_history.is_empty():
		return
	var cutoff := _anim_time - maxf(debris_dr_window, 0.05)
	var kept: Array[Dictionary] = []
	for entry in _debris_damage_history:
		if float(entry["time"]) > cutoff:
			kept.append(entry)
	_debris_damage_history = kept


func debris_recent_damage() -> int:
	_prune_debris_damage_history()
	var total := 0
	for entry in _debris_damage_history:
		total += int(entry["damage"])
	return total


func _apply_debris_dynamic_dr(raw_damage: int) -> int:
	_prune_debris_damage_history()
	var cap := debris_window_damage_cap()
	var recent_total := 0
	for entry in _debris_damage_history:
		recent_total += int(entry["damage"])
	var remaining := maxi(0, cap - recent_total)
	if remaining <= 0 or raw_damage <= 0:
		return 0
	var recent_hits := _debris_damage_history.size()
	var decay := clampf(debris_dr_decay, 0.2, 1.0)
	var scaled := roundi(float(raw_damage) * pow(decay, float(recent_hits)))
	if scaled <= 0:
		return 0
	return mini(scaled, remaining)


func _record_debris_damage(actual_damage: int) -> void:
	if actual_damage <= 0:
		return
	_debris_damage_history.append({
		"time": _anim_time,
		"damage": actual_damage,
	})


func take_damage(attack_data: AttackData, attacker: Node2D) -> void:
	if state == State.DEAD or boss_state == BossState.PHASE_TRANSITION:
		return
	var damage := attack_data.damage
	if state == State.STAGGERED:
		damage = roundi(damage * 1.5)

	var is_debris: bool = attack_data.get_meta(&"damage_source", &"") == &"kisume_debris"
	if is_debris:
		damage = _apply_debris_dynamic_dr(damage)
		if damage <= 0:
			# 3s 内碎石伤害已达上限：仍保留受击闪白与位移反馈，但不扣除血量。
			show_hit_reaction(attacker, false)
			hit_received.emit(attack_data, attacker)
			return

	var threshold := phase2_hp_threshold()
	if boss_phase == 1 and current_hp - damage <= threshold:
		# 一阶段在 50% 血量强制锁血并进入二阶段。
		var actual_dealt := maxi(0, current_hp - threshold)
		if is_debris and actual_dealt > 0:
			_record_debris_damage(actual_dealt)
		current_hp = threshold
		show_hit_reaction(attacker, false)
		hit_received.emit(attack_data, attacker)
		_enter_phase_two()
		return

	var applied := mini(current_hp, damage)
	if is_debris and applied > 0:
		_record_debris_damage(applied)
	current_hp = maxi(0, current_hp - damage)
	if current_hp > 0 or defeat_texture == null:
		show_hit_reaction(attacker, current_hp <= 0)
	hit_received.emit(attack_data, attacker)
	if current_hp <= 0:
		die()


func _enter_phase_two() -> void:
	boss_phase = 2
	boss_state = BossState.PHASE_TRANSITION
	current_action = ActionKind.NONE
	state = State.IDLE
	stagger_time_left = 0.0
	_state_time = phase_transition_duration
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_clear_zigzag_line()
	_set_roll_particles_emitting(false)
	_stop_roll_rolling_sfx()
	_set_spikes_extension(0.0)
	_use_barrel_idle_sprite()
	_sprite.rotation = 0.0
	velocity = Vector2.ZERO
	hurtbox.is_invincible = true
	_last_action = ActionKind.NONE
	_consecutive_same_action = 0

	_play_sfx(&"barrel_break", 0.92, 0.5)
	var juice := get_node_or_null("/root/Juice")
	if juice != null:
		juice.shake(4.5, 0.25)
	_spawn_phase2_hearts()

	phase_changed.emit(2)


func _spawn_phase2_hearts() -> void:
	var parent_node := _spawn_parent()
	if parent_node == null:
		return
	var origin := global_position + BARREL_VISUAL_OFFSET
	for vx in [-130.0, 130.0]:
		var heart := HEART_PICKUP_SCRIPT.new() as CharacterBody2D
		heart.position = parent_node.to_local(origin) if parent_node is Node2D else origin
		heart.velocity = Vector2(vx, -300.0)
		parent_node.add_child(heart)


func on_parried(_parrier: Node2D) -> void:
	if state == State.DEAD or boss_state == BossState.PHASE_TRANSITION:
		return
	if boss_state == BossState.SWOOP_DASH:
		_on_swoop_dash_parried()
		return
	if boss_state != BossState.ROLL_ACTIVE and boss_state != BossState.ROLL_WALL_BOUNCE \
			and boss_state != BossState.RICOCHET_ACTIVE \
			and boss_state != BossState.ZIGZAG_DASH:
		return
	_enter_parry_stun()


func _enter_parry_stun() -> void:
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_clear_zigzag_line()
	_set_roll_particles_emitting(false)
	_stop_roll_rolling_sfx()
	_set_spikes_extension(0.0)
	_use_barrel_idle_sprite()
	_sprite.rotation = 0.0
	velocity = Vector2.ZERO
	state = State.STAGGERED
	stagger_time_left = stun_duration
	boss_state = BossState.STUNNED
	_play_sfx(&"barrel_break", 1.06, -2.0)
	queue_redraw()


func _on_contact_hit_confirmed(_data: AttackData, target: Node2D, _hit_pos: Vector2) -> void:
	if target == target_player and boss_state == BossState.SLAM_FALL:
		_slam_hit_player = true
	# 持续运动招式（滚动/弹射/折线冲刺）允许反弹或跨帧后再次判定（玩家自有 0.2s 受击保护）。
	if boss_state == BossState.ROLL_ACTIVE or boss_state == BossState.ROLL_WALL_BOUNCE \
			or boss_state == BossState.RICOCHET_ACTIVE or boss_state == BossState.ZIGZAG_DASH:
		_contact_hitbox._hit_targets.clear()


func die() -> void:
	if state == State.DEAD:
		return
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_clear_zigzag_line()
	_clear_roll_particles()
	_stop_roll_rolling_sfx()
	_clear_unlaunched_spiral_wisps()
	_set_spikes_extension(0.0)
	_play_sfx(&"barrel_break", 0.85, 1.5)
	_restore_all_dropping_minions()
	if despawn_minions_on_death:
		for minion in _spawned_minions:
			if is_instance_valid(minion):
				minion.queue_free()
		_spawned_minions.clear()
	if is_instance_valid(_hp_canvas):
		_hp_canvas.queue_free()
	if defeat_texture != null:
		_play_defeat_animation()
	super.die()


func _play_defeat_animation() -> void:
	# 击败演出独立于碰撞体，Boss 与召唤物照常在死亡时清理。
	var pose := Sprite2D.new()
	pose.name = "KisumeDefeatAnimation"
	pose.texture = defeat_texture
	pose.hframes = DEFEAT_COLUMNS
	pose.vframes = DEFEAT_ROWS
	pose.offset = PEEK_INTRO_OFFSET
	pose.texture_filter = _sprite.texture_filter
	pose.light_mask = _sprite.light_mask
	pose.z_index = z_index + _sprite.z_index
	var flash := ShaderMaterial.new()
	flash.shader = HIT_FLASH_SHADER
	pose.material = flash
	pose.add_to_group(DEFEAT_VISUAL_GROUP)
	_spawn_parent().add_child(pose)
	pose.global_position = to_global(BARREL_VISUAL_OFFSET)
	pose.global_scale = _sprite.global_scale
	_damage_reaction.play(pose, Vector2.UP, HIT_FLASH_COLOR, minf(hit_flash_duration, 0.10), 0.0)

	var tween := pose.create_tween()
	tween.tween_property(pose, ^"frame", DEFEAT_FRAMES - 1, (DEFEAT_FRAMES - 1) / DEFEAT_FPS)
	if not is_on_floor():
		var ray := PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2.DOWN * 600.0, TERRAIN_MASK)
		var floor_hit := get_world_2d().direct_space_state.intersect_ray(ray)
		if not floor_hit.is_empty():
			var distance: float = floor_hit.position.y - global_position.y
			if distance > 1.0:
				var fall_time := sqrt(2.0 * distance / maxf(get_gravity().length(), 1.0))
				tween.parallel().tween_property(pose, ^"global_position:y", pose.global_position.y + distance,
					clampf(fall_time, 0.12, 0.85)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_interval(0.18)
	tween.tween_callback(func() -> void:
		var powder := SpritePixelDeathVfx.spawn_from_sprite(pose, pose.get_parent())
		if powder != null:
			powder.add_to_group(DEFEAT_VISUAL_GROUP)
		pose.queue_free()
	)


func _ensure_default_spawn_table() -> void:
	if not minion_spawn_table.is_empty():
		return
	var defaults := [
		[KisumeSpawnEntry.MinionKind.RUIN_SKELETON, 7.0],
		[KisumeSpawnEntry.MinionKind.RUIN_SHIELD, 3.0],
	]
	for spec in defaults:
		var entry := KisumeSpawnEntry.new()
		entry.kind = spec[0]
		entry.weight = spec[1]
		minion_spawn_table.append(entry)


func pick_weighted_spawn_entry() -> KisumeSpawnEntry:
	var total_weight := 0.0
	for entry in minion_spawn_table:
		if entry != null and entry.weight > 0.0:
			total_weight += entry.weight
	if total_weight <= 0.0:
		return null
	var roll := _rng.randf() * total_weight
	var acc := 0.0
	for entry in minion_spawn_table:
		if entry == null or entry.weight <= 0.0:
			continue
		acc += entry.weight
		if roll <= acc:
			return entry
	return minion_spawn_table[minion_spawn_table.size() - 1]


func spawn_minion_kind(kind: KisumeSpawnEntry.MinionKind, side: float) -> Node:
	var entry := KisumeSpawnEntry.new()
	entry.kind = kind
	entry.weight = 1.0
	return _spawn_minion_from_entry(entry, side)


func spawn_random_minion(side: float) -> Node:
	_prune_spawned_minions()
	if _spawned_minions.size() >= max_active_minions:
		return null
	var entry := pick_weighted_spawn_entry()
	if entry == null:
		return null
	return _spawn_minion_from_entry(entry, side)


func is_minion_spawn_blocked() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	var skeleton_count := 0
	var shield_count := 0
	var sword_count := 0
	for enemy in tree.get_nodes_in_group(&"enemies"):
		if enemy == self or not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		if "state" in enemy and int(enemy.get("state")) == State.DEAD:
			continue
		var script: Script = enemy.get_script()
		if script == RUIN_FIGHTER_SCRIPT:
			var kind_val := int(enemy.get("kind"))
			if kind_val == 0:
				skeleton_count += 1
			elif kind_val == 1:
				shield_count += 1
		elif script == RUIN_SWORD_SCRIPT:
			sword_count += 1
	return skeleton_count >= 2 or shield_count >= 1 or sword_count >= 1


func spawn_phase2_wave() -> Array[Node]:
	if is_minion_spawn_blocked():
		return []
	var result: Array[Node] = []
	if _rng.randf() < p2_sword_spawn_chance:
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var sword := spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SWORD, side)
		if sword != null:
			result.append(sword)
	else:
		for side in [-1.0, 1.0]:
			var skel := spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SKELETON, side)
			if skel != null:
				result.append(skel)
	return result


func _spawn_minion_from_entry(entry: KisumeSpawnEntry, side: float) -> Node:
	_prune_spawned_minions()
	if _spawned_minions.size() >= max_active_minions or is_minion_spawn_blocked():
		return null
	var minion := _instantiate_minion(entry)
	if minion == null:
		return null
	var spawn_pos := _find_minion_spawn_position(side)
	var floor_y := _arena_floor_y()
	var parent_node := _spawn_parent()
	if parent_node == null:
		minion.free()
		return null
	minion.position = parent_node.to_local(spawn_pos) if parent_node is Node2D else spawn_pos
	parent_node.add_child(minion)
	_register_dropping_minion(minion, floor_y)
	_spawned_minions.append(minion)
	if minion_drop_heart_on_death and minion.has_signal(&"died"):
		minion.connect(&"died", _spawn_minion_heart_drop.bind(minion, weakref(self)), CONNECT_ONE_SHOT)
	minion_spawned.emit(minion)
	return minion


static func _spawn_minion_heart_drop(minion: Node, boss_ref: WeakRef) -> void:
	if not is_instance_valid(minion) or not (minion is Node2D):
		return
	var boss := boss_ref.get_ref() as KisumeBoss
	if boss != null and not boss.minion_drop_heart_on_death:
		return
	var parent_node: Node = boss._spawn_parent() if boss != null and is_instance_valid(boss) else minion.get_parent()
	if parent_node == null and minion.get_tree() != null:
		parent_node = minion.get_tree().current_scene
	if parent_node == null:
		return
	var world_pos: Vector2
	if minion is EnemyBase and is_instance_valid(minion.hurtbox):
		world_pos = minion.hurtbox.global_position
	else:
		world_pos = (minion as Node2D).global_position + Vector2(0.0, -16.0)
	if minion.get_script() == RUIN_SWORD_SCRIPT and "_dash_dir" in minion:
		var dash_dir: Vector2 = minion.get("_dash_dir")
		if not dash_dir.is_zero_approx():
			world_pos -= dash_dir.normalized() * 16.0
	var heart := HEART_PICKUP_SCENE.instantiate() as CharacterBody2D
	if heart == null:
		return
	heart.position = parent_node.to_local(world_pos) if parent_node is Node2D else world_pos
	heart.velocity = Vector2(randf_range(-40.0, 40.0), -220.0)
	parent_node.add_child(heart)


func _register_dropping_minion(minion: Node2D, floor_y: float) -> void:
	if minion is CharacterBody2D and (minion.collision_mask & TERRAIN_MASK) != 0:
		var original_mask: int = minion.collision_mask
		minion.collision_mask = original_mask & ~TERRAIN_MASK
		minion.velocity = Vector2(0.0, 180.0)
		_dropping_minions.append({
			"node": minion,
			"type": &"body",
			"original_mask": original_mask,
			"reenable_y": floor_y - 36.0,
			"elapsed": 0.0,
		})
	elif "_anchor" in minion and "phase" in minion:
		var target_y := _arena_rect.position.y + minf(110.0, _arena_rect.size.y * 0.4)
		_dropping_minions.append({
			"node": minion,
			"type": &"sword",
			"target_y": target_y,
			"elapsed": 0.0,
		})


func _update_dropping_minions(elapsed: float) -> void:
	if _dropping_minions.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for item in _dropping_minions:
		var raw_node: Variant = item.get("node")
		if not is_instance_valid(raw_node):
			continue
		var node := raw_node as Node2D
		if node == null or node.is_queued_for_deletion():
			continue
		if "state" in node and int(node.get("state")) == State.DEAD:
			if item.get("type") == &"body" and node is CharacterBody2D:
				node.collision_mask = int(item.get("original_mask", node.collision_mask))
			continue
		var age := float(item.get("elapsed", 0.0)) + elapsed
		item["elapsed"] = age
		var drop_type: StringName = item.get("type", &"")
		if drop_type == &"body":
			var body := node as CharacterBody2D
			var reenable_y := float(item.get("reenable_y", _arena_floor_y() - 36.0))
			if body.global_position.y >= reenable_y or age >= minion_drop_nocollide_max_time:
				body.collision_mask = int(item.get("original_mask", body.collision_mask))
			else:
				body.velocity.x = 0.0
				remaining.append(item)
		elif drop_type == &"sword":
			if int(node.get("phase")) != 0 or age >= minion_drop_nocollide_max_time:
				continue
			var anchor: Vector2 = node.get("_anchor")
			var target_y := float(item.get("target_y", _arena_rect.get_center().y))
			anchor.y = move_toward(anchor.y, target_y, minion_sword_drop_speed * elapsed)
			node.set("_anchor", anchor)
			if anchor.y < target_y - 0.5:
				remaining.append(item)
	_dropping_minions = remaining


func _restore_all_dropping_minions() -> void:
	for item in _dropping_minions:
		if item.get("type") == &"body":
			var raw_body: Variant = item.get("node")
			if not is_instance_valid(raw_body):
				continue
			var body := raw_body as CharacterBody2D
			if body != null and not body.is_queued_for_deletion():
				body.collision_mask = int(item.get("original_mask", body.collision_mask))
	_dropping_minions.clear()


func _instantiate_minion(entry: KisumeSpawnEntry) -> Node2D:
	match entry.kind:
		KisumeSpawnEntry.MinionKind.KEDAMA_WHITE:
			var k := KEDAMA_SCENE.instantiate() as Kedama
			k.kind = Kedama.Kind.WHITE
			return k
		KisumeSpawnEntry.MinionKind.KEDAMA_SPIKED:
			var k := KEDAMA_SCENE.instantiate() as Kedama
			k.kind = Kedama.Kind.SPIKED
			return k
		KisumeSpawnEntry.MinionKind.KEDAMA_RED:
			var k := KEDAMA_SCENE.instantiate() as Kedama
			k.kind = Kedama.Kind.RED
			return k
		KisumeSpawnEntry.MinionKind.KEDAMA_ROLLING:
			var k := KEDAMA_SCENE.instantiate() as Kedama
			k.kind = Kedama.Kind.ROLLING
			return k
		KisumeSpawnEntry.MinionKind.RUIN_SPIDER:
			var h := RUIN_HAZARD_SCENE.instantiate()
			h.kind = 0
			h.prepare_variant()
			return h
		KisumeSpawnEntry.MinionKind.RUIN_WISP:
			var h := RUIN_HAZARD_SCENE.instantiate()
			h.kind = 1
			h.prepare_variant()
			return h
		KisumeSpawnEntry.MinionKind.RUIN_BUBBLE:
			var h := RUIN_HAZARD_SCENE.instantiate()
			h.kind = 2
			h.prepare_variant()
			return h
		KisumeSpawnEntry.MinionKind.RUIN_SKELETON:
			var f := RUIN_FIGHTER_SCENE.instantiate()
			f.kind = 0
			f.prepare_variant()
			return f
		KisumeSpawnEntry.MinionKind.RUIN_SHIELD:
			var f := RUIN_FIGHTER_SCENE.instantiate()
			f.kind = 1
			f.prepare_variant()
			return f
		KisumeSpawnEntry.MinionKind.RUIN_SWORD:
			return RUIN_SWORD_SCENE.instantiate() as Node2D
		KisumeSpawnEntry.MinionKind.RUIN_FAIRY:
			var f := RUIN_FIGHTER_SCENE.instantiate()
			f.kind = 2
			f.prepare_variant()
			return f
		KisumeSpawnEntry.MinionKind.CUSTOM_SCENE:
			if entry.custom_scene != null:
				return entry.custom_scene.instantiate() as Node2D
	return null


func _camera_top_y() -> float:
	var viewport := get_viewport()
	if viewport != null:
		var cam := viewport.get_camera_2d()
		if cam != null:
			var view_h := viewport.get_visible_rect().size.y
			if view_h <= 0.0:
				view_h = 640.0
			var half_h := (view_h / maxf(cam.zoom.y, 0.01)) * 0.5
			return cam.get_screen_center_position().y - half_h
	return _arena_rect.position.y


func _find_minion_spawn_position(side: float) -> Vector2:
	_refresh_arena_bounds()
	var side_sign := -1.0 if side < 0.0 else 1.0
	var left_edge := _arena_rect.position.x + 36.0
	var right_edge := _arena_rect.end.x - 36.0
	var candidate_xs := [
		clampf(left_edge if side_sign < 0.0 else right_edge, left_edge, right_edge),
		clampf(left_edge + 32.0 if side_sign < 0.0 else right_edge - 32.0, left_edge, right_edge),
		clampf(left_edge + 68.0 if side_sign < 0.0 else right_edge - 68.0, left_edge, right_edge),
	]
	var chosen_x: float = candidate_xs[0]
	if _has_alive_player():
		for x in candidate_xs:
			if absf(x - target_player.global_position.x) >= 48.0:
				chosen_x = x
				break

	var sky_y := minf(_camera_top_y(), _arena_rect.position.y) - minion_sky_spawn_margin
	return Vector2(chosen_x, sky_y)


func _prune_spawned_minions() -> void:
	var alive: Array[Node] = []
	for minion in _spawned_minions:
		if is_instance_valid(minion) and not minion.is_queued_for_deletion():
			if "state" in minion and int(minion.get("state")) == State.DEAD:
				continue
			alive.append(minion)
	_spawned_minions = alive


func active_minion_count() -> int:
	_prune_spawned_minions()
	return _spawned_minions.size()


func _refresh_arena_bounds() -> void:
	if arena_rect_override.size.x > 0.0 and arena_rect_override.size.y > 0.0:
		_arena_rect = arena_rect_override
		_arena_initialized = true
		return
	var space := get_world_2d().direct_space_state
	if space == null:
		return
	var probe := global_position + Vector2(0.0, -24.0)
	var left_x := probe.x - 280.0
	var right_x := probe.x + 280.0
	var bottom_y := global_position.y
	var top_y := global_position.y - max_arena_height

	var hit_left := space.intersect_ray(PhysicsRayQueryParameters2D.create(probe, probe + Vector2.LEFT * 900.0, TERRAIN_MASK))
	if not hit_left.is_empty():
		left_x = hit_left.position.x
	var hit_right := space.intersect_ray(PhysicsRayQueryParameters2D.create(probe, probe + Vector2.RIGHT * 900.0, TERRAIN_MASK))
	if not hit_right.is_empty():
		right_x = hit_right.position.x
	var hit_down := space.intersect_ray(PhysicsRayQueryParameters2D.create(probe, probe + Vector2.DOWN * 600.0, TERRAIN_MASK))
	if not hit_down.is_empty():
		bottom_y = hit_down.position.y
	var hit_up := space.intersect_ray(PhysicsRayQueryParameters2D.create(probe, probe + Vector2.UP * max_arena_height, TERRAIN_MASK))
	if not hit_up.is_empty():
		top_y = maxf(top_y, hit_up.position.y)

	_arena_rect = Rect2(left_x, top_y, maxf(64.0, right_x - left_x), maxf(120.0, bottom_y - top_y))
	_arena_initialized = true


func _arena_floor_y() -> float:
	return _arena_rect.end.y


func _clamped_arena_x(x: float) -> float:
	return clampf(x, _arena_rect.position.x + barrel_half_extent + 4.0, _arena_rect.end.x - barrel_half_extent - 4.0)


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta


func _has_alive_player() -> bool:
	return is_instance_valid(target_player) and (not "is_dead" in target_player or not target_player.is_dead)


func _spawn_parent() -> Node:
	if get_parent() != null:
		return get_parent()
	return get_tree().current_scene


func _slam_windup_time() -> float:
	return p2_slam_windup_time if boss_phase >= 2 else p1_slam_windup_time


func _slam_lock_time() -> float:
	return p2_slam_lock_time if boss_phase >= 2 else p1_slam_lock_time


func _slam_fall_speed() -> float:
	return p2_slam_fall_speed if boss_phase >= 2 else p1_slam_fall_speed


func _slam_stuck_time() -> float:
	return p2_slam_stuck_time if boss_phase >= 2 else p1_slam_stuck_time


func _slam_recover_time() -> float:
	return p2_slam_recover_time if boss_phase >= 2 else p1_slam_recover_time


func _slam_track_start_speed() -> float:
	return p2_slam_track_start_speed if boss_phase >= 2 else p1_slam_track_start_speed


func _slam_track_max_speed() -> float:
	return p2_slam_track_max_speed if boss_phase >= 2 else p1_slam_track_max_speed


func _slam_track_accel() -> float:
	return p2_slam_track_accel if boss_phase >= 2 else p1_slam_track_accel


func _setup_outline() -> void:
	var outline := Sprite2D.new()
	outline.name = "Outline"
	outline.texture = _sprite.texture
	outline.hframes = _sprite.hframes
	outline.vframes = _sprite.vframes
	outline.frame = _sprite.frame
	outline.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	outline.show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	mat.set_shader_parameter(&"outline_color", red_outline_color)
	mat.set_shader_parameter(&"outline_width", 1.0)
	mat.set_shader_parameter(&"use_8_way", true)
	mat.set_shader_parameter(&"hframes", maxi(_sprite.hframes, 1))
	mat.set_shader_parameter(&"frame_index", _sprite.frame)
	outline.material = mat
	_outline = outline
	_outline_material = mat
	_sprite.add_child(outline)


func _sync_outline_visual() -> void:
	if _outline == null or _outline_material == null:
		return
	if _outline.texture != _sprite.texture:
		_outline.texture = _sprite.texture
	if _outline.hframes != _sprite.hframes:
		_outline.hframes = _sprite.hframes
	if _outline.vframes != _sprite.vframes:
		_outline.vframes = _sprite.vframes
	_outline.frame = _sprite.frame
	_outline.offset = _sprite.offset
	_outline.flip_h = _sprite.flip_h
	_outline.flip_v = _sprite.flip_v
	_outline_material.set_shader_parameter(&"hframes", maxi(_sprite.hframes, 1))
	_outline_material.set_shader_parameter(&"frame_index", _sprite.frame)
	_outline_material.set_shader_parameter(&"outline_color", red_outline_color)


func _step_afterimages(delta: float) -> void:
	var moving_fast := boss_state == BossState.SLAM_RISE \
		or boss_state == BossState.SLAM_FALL \
		or boss_state == BossState.ROLL_ACTIVE \
		or boss_state == BossState.ROLL_WALL_BOUNCE \
		or boss_state == BossState.RICOCHET_ACTIVE \
		or boss_state == BossState.ZIGZAG_POSITION \
		or boss_state == BossState.ZIGZAG_DASH \
		or boss_state == BossState.SPIRAL_POSITION \
		or boss_state == BossState.SPIRAL_ORBIT \
		or boss_state == BossState.SWOOP_POSITION \
		or boss_state == BossState.SWOOP_DASH \
		or boss_state == BossState.SWOOP_RETURN
	if not moving_fast:
		_afterimage_clock = 0.0
		return
	_afterimage_clock -= delta
	while _afterimage_clock <= 0.0:
		_afterimage_clock += maxf(afterimage_interval, 0.005)
		_spawn_afterimage()


func _spawn_afterimage() -> void:
	var parent := _spawn_parent()
	if parent == null or _sprite.texture == null:
		return
	var ghost := AFTERIMAGE.new()
	ghost.texture = _sprite.texture
	ghost.hframes = _sprite.hframes
	ghost.vframes = _sprite.vframes
	ghost.frame = _sprite.frame
	ghost.offset = _sprite.offset
	ghost.centered = _sprite.centered
	ghost.flip_h = _sprite.flip_h
	ghost.flip_v = _sprite.flip_v
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.tint = afterimage_color
	ghost.lifetime = afterimage_lifetime
	ghost.initial_opacity = afterimage_opacity
	ghost.z_as_relative = false
	ghost.z_index = z_index - 1
	parent.add_child(ghost)
	ghost.global_transform = Transform2D(_sprite.global_rotation, _sprite.global_scale, 0.0, _sprite.global_position)


func _build_slam_trail_palette() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.13, 0.35, 0.65, 0.88, 1.0])
	var c := slam_trail_color
	g.colors = PackedColorArray([
		Color(c.r * 0.15, c.g * 0.05, c.b * 0.05, 0.0),
		Color(c.r * 0.48, c.g * 0.12, c.b * 0.10, 0.18),
		Color(c.r * 0.85, c.g * 0.28, c.b * 0.22, 0.42),
		Color(c.r, c.g * 0.55, c.b * 0.45, 0.72),
		Color(1.0, 0.75, 0.68, 0.92),
		Color(1.0, 0.96, 0.94, 1.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 128
	tex.height = 3
	return tex


func _spawn_slam_flash() -> void:
	_spawn_flash_vfx(slam_flash_color, slam_flash_core_color)


func _spawn_zigzag_flash() -> void:
	_spawn_flash_vfx(zigzag_flash_color, zigzag_flash_core_color)


func _spawn_flash_vfx(flash_col: Color, core_col: Color) -> void:
	var parent := _spawn_parent()
	if parent == null:
		return
	var flash := SLAM_FLASH_VFX.new()
	flash.duration = slam_flash_duration
	flash.flash_color = flash_col
	flash.core_color = core_col
	flash.peak_circle_radius = slam_flash_circle_radius
	flash.peak_cylinder_length = slam_flash_cylinder_length
	flash.peak_cylinder_half_height = slam_flash_cylinder_half_height
	flash.bloom_scale = slam_flash_bloom_scale
	flash.bloom_alpha = slam_flash_bloom_alpha
	flash.rise_ratio = slam_flash_rise_ratio
	flash.decay_power = slam_flash_decay_power
	flash.global_position = global_position + BARREL_VISUAL_OFFSET
	parent.add_child(flash)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(&"combat_warning")


func _roll_sfx_key() -> StringName:
	return StringName("kisume_roll_loop_%d" % get_instance_id())


func _play_sfx(id: StringName, pitch_multiplier: float = 1.0, volume_offset_db: float = 0.0) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(id, pitch_multiplier, volume_offset_db)


func _update_roll_rolling_sfx(time_rate: float) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx == null:
		return
	var speed_ratio := clampf((_roll_current_speed - roll_start_speed) / maxf(roll_max_speed - roll_start_speed, 1.0), 0.0, 1.0)
	var pitch := lerpf(0.88, 1.18, speed_ratio) * clampf(time_rate, 0.35, 1.5)
	sfx.play_loop(&"barrel_rolling", _roll_sfx_key(), pitch, 0.0)


func _pause_roll_rolling_sfx() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.update_loop(_roll_sfx_key(), 1.0, 0.0, true)


func _stop_roll_rolling_sfx() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.stop_loop(_roll_sfx_key())


func _spawn_zigzag_corner_flash(world_pos: Vector2) -> void:
	var parent := _spawn_parent()
	if parent == null:
		return
	var flash := SLAM_FLASH_VFX.new()
	flash.duration = 0.10
	flash.flash_color = Color(0.95, 0.72, 0.64, 1.0)
	flash.core_color = Color(1.35, 1.25, 1.20, 1.0)
	flash.peak_circle_radius = 4.5
	flash.peak_cylinder_length = 44.0
	flash.peak_cylinder_half_height = 1.0
	flash.bloom_scale = 0.55
	flash.bloom_alpha = 0.20
	flash.rise_ratio = 0.16
	flash.decay_power = 2.0
	flash.z_as_relative = false
	flash.z_index = z_index + 1
	flash.add_to_group(&"kisume_corner_flashes")
	flash.global_position = world_pos
	parent.add_child(flash)


func _spawn_slam_trail(follow_offset := BARREL_VISUAL_OFFSET + Vector2(0.0, 20.0), initial_dir := Vector2.DOWN, start_collapsed := false) -> void:
	_release_slam_trail()
	var parent := _spawn_parent()
	if parent == null:
		return
	var trail := DASH_TRAIL.new()
	trail.follow_node = self
	trail.follow_offset = follow_offset
	trail.initial_direction = initial_dir
	trail.start_collapsed = start_collapsed
	trail.half_width = slam_trail_half_width
	trail.max_points = 48
	trail.fade_duration = 0.26
	trail.color_palette = _build_slam_trail_palette()
	trail.energy = slam_trail_energy
	trail.global_position = global_position + trail.follow_offset
	parent.add_child(trail)
	_active_slam_trail = trail


func _release_slam_trail() -> void:
	if is_instance_valid(_active_slam_trail):
		_active_slam_trail.release()
	_active_slam_trail = null


func _use_barrel_idle_sprite() -> void:
	var tex := idle_texture if idle_texture != null else BARREL_TEX
	if _sprite.texture != tex:
		_sprite.texture = tex
	_sprite.hframes = 1
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.offset = Vector2.ZERO
	_sprite.flip_h = false


func _use_barrel_roll_sprite() -> void:
	if _sprite.texture != BARREL_ROLL_TEX:
		_sprite.texture = BARREL_ROLL_TEX
	_sprite.hframes = BARREL_ROLL_FRAMES
	_sprite.vframes = 1
	_sprite.frame = clampi(_sprite.frame, 0, BARREL_ROLL_FRAMES - 1)


func _advance_roll_sprite(moved_x: float, fallback_dir: float) -> void:
	_roll_distance += absf(moved_x)
	var frame_idx := posmod(int(floor(_roll_distance / 10.0)), BARREL_ROLL_FRAMES)
	if fallback_dir < 0.0:
		frame_idx = (BARREL_ROLL_FRAMES - frame_idx) % BARREL_ROLL_FRAMES
	_sprite.frame = frame_idx


func _setup_spikes() -> void:
	_spikes_container = Node2D.new()
	_spikes_container.name = "SpikesContainer"
	_spikes_container.z_index = 2
	_spikes_container.visible = false
	add_child(_spikes_container)

	_spikes_bloom_control = BloomControl.new()
	_spikes_bloom_control.name = "BloomControl"
	_spikes_bloom_control.bloom_enabled = true
	_spikes_bloom_control.bloom_strength = spike_bloom_strength
	_spikes_container.add_child(_spikes_bloom_control)

	_top_spikes.clear()
	_bottom_spikes.clear()
	for i in range(SPIKE_COUNT_PER_RING):
		var top_sp := Sprite2D.new()
		top_sp.texture = SPIKE_TEX
		top_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		top_sp.flip_v = false
		top_sp.scale = Vector2(2.0, 2.2)
		top_sp.modulate = Color(1.3, 0.72, 0.72, 1.0)
		_spikes_container.add_child(top_sp)
		_top_spikes.append(top_sp)

		var bot_sp := Sprite2D.new()
		bot_sp.texture = SPIKE_TEX
		bot_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# assets/spike.png 原图朝上，下圈尖刺必须垂直翻转朝下。
		bot_sp.flip_v = true
		bot_sp.scale = Vector2(2.0, 2.2)
		bot_sp.modulate = Color(1.3, 0.72, 0.72, 1.0)
		_spikes_container.add_child(bot_sp)
		_bottom_spikes.append(bot_sp)
	_set_spikes_extension(0.0)


func _set_spikes_extension(amount: float) -> void:
	_spike_extension = clampf(amount, 0.0, 1.0)
	if _spikes_container == null:
		return
	_spikes_container.visible = _spike_extension > 0.01
	if not _spikes_container.visible:
		return
	var center := BARREL_VISUAL_OFFSET
	var span := 17.5
	for i in range(SPIKE_COUNT_PER_RING):
		var u := -1.0 + 2.0 * float(i) / float(SPIKE_COUNT_PER_RING - 1)
		var x := u * span
		var arc := (1.0 - u * u) * 3.0
		var top_sp := _top_spikes[i]
		top_sp.position = center + Vector2(x, -22.0 - arc - _spike_extension * 10.0)
		top_sp.rotation = u * 0.16
		var bot_sp := _bottom_spikes[i]
		bot_sp.position = center + Vector2(x, 22.0 + arc + _spike_extension * 10.0)
		bot_sp.rotation = -u * 0.16


func _step_spike_retract(elapsed: float) -> void:
	if _spike_extension <= 0.0:
		return
	if spike_retract_duration <= 0.001:
		_set_spikes_extension(0.0)
		return
	_set_spikes_extension(_spike_extension - elapsed / spike_retract_duration)


func _setup_boss_hp_bar() -> void:
	if not show_boss_hp_bar:
		return
	_hp_canvas = CanvasLayer.new()
	_hp_canvas.name = "KisumeBossBar"
	_hp_canvas.layer = 6
	add_child(_hp_canvas)

	# 血条固定在屏幕游戏主体（Playfield）下方，宽度与游戏主体一致。
	_hp_root = VBoxContainer.new()
	_hp_root.add_theme_constant_override(&"separation", 2)
	_hp_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_canvas.add_child(_hp_root)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_root.add_child(header)

	_hp_label = Label.new()
	_hp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_label.text = "琪斯美"
	_hp_label.add_theme_font_size_override(&"font_size", 15)
	_hp_label.add_theme_color_override(&"font_color", Color(0.95, 0.9, 0.85))
	_hp_label.add_theme_constant_override(&"outline_size", 4)
	_hp_label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.05, 0.06))
	header.add_child(_hp_label)

	_phase_label = Label.new()
	_phase_label.text = "一阶段"
	_phase_label.add_theme_font_size_override(&"font_size", 13)
	_phase_label.add_theme_color_override(&"font_color", Color(0.75, 0.85, 0.95))
	_phase_label.add_theme_constant_override(&"outline_size", 4)
	_phase_label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.05, 0.06))
	header.add_child(_phase_label)

	# 边框取自 dark_ages_ui_32px.png 像素 (102,172)-(185,178) 的条，
	# 左端、中段、右端三段拼接以占满游戏主体宽度。
	_hp_bar = ProgressBar.new()
	_hp_bar.set_script(FRAMED_PROGRESS_BAR)
	_hp_bar.frame_region = Rect2(102, 172, 84, 7)
	_hp_bar.cap_width = 14
	_hp_bar.center_ornament_width = 0
	_hp_bar.pixel_scale = 2
	_hp_bar.fill_inset_x = 11
	_hp_bar.fill_inset_top = 1
	_hp_bar.fill_inset_bottom = 1
	_hp_bar.fill_region = Rect2(199, 176, 82, 4)
	_hp_bar.fill_cap_width = 2
	_hp_bar.fill_tint = Color(1.0, 1.0, 1.0, 1.0)
	_hp_bar.max_value = 1.0
	_hp_bar.step = 0.0
	_hp_bar.value = 1.0
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar.marker_ratio = phase2_hp_ratio
	_hp_root.add_child(_hp_bar)
	_layout_boss_hp_bar()


func _layout_boss_hp_bar() -> void:
	if _hp_root == null:
		return
	var rect := Rect2()
	var playfield := get_tree().get_first_node_in_group(&"playfield_frame") as Control
	if playfield != null:
		rect = playfield.get_global_rect()
	if rect.size.x <= 1.0:
		var view := get_viewport().get_visible_rect()
		rect = Rect2(view.get_center().x - 320.0, 0.0, 640.0, view.size.y)
	var bar_width := maxf(rect.size.x - 12.0, 84.0)
	_hp_root.size.x = bar_width
	_hp_root.reset_size()
	_hp_root.size.x = bar_width
	_hp_root.position = Vector2(rect.position.x + 6.0, rect.end.y - _hp_root.size.y - 8.0)


func _update_boss_hp_bar() -> void:
	if _hp_bar == null:
		return
	_layout_boss_hp_bar()
	var ratio := clampf(float(current_hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
	_hp_bar.value = ratio
	_hp_bar.set_fill_tint(Color(1.0, 1.0, 1.0, 1.0) if boss_phase == 1 else Color(1.15, 0.72, 1.1, 1.0))
	_phase_label.text = "一阶段" if boss_phase == 1 else "二阶段"
	_hp_bar.set_marker_ratio(phase2_hp_ratio if boss_phase == 1 else -1.0)

func _stagger_clock_offset() -> Vector2:
	return BARREL_VISUAL_OFFSET + Vector2(0.0, -36.0)


func _stagger_clock_radius() -> float:
	return 12.0
