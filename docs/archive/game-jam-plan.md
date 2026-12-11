# Touhou-Kingekyou 开发总览与进度快照

> [!IMPORTANT]
> 本文件归档 2026-12-10 的进度快照与立项草案。当前场景、工程配置和协作说明见 [工程总览](../doc.md)。

> [!NOTE]
> 本文档后半部分保留了立项初期的 5 天 Game Jam 原始草案。项目在实际迭代中已转向 **Godot 4.7 Forward+（HDR 2D + 2D 法线光照）**、**十六夜咲夜（时能三技 + 两段普攻/四向空战 + 弹反反击）** 以及 **Blender 3D→2D 像素序列帧管线**。具体细则请以各专项文档为准：
> - 工程约定、物理层与按键映射：`docs/const.md`
> - 战斗手感、技能、敌人与调试：`docs/combat.md`
> - 玩家动作集现状：`docs/player-action.md`
> - 3D→2D 像素序列帧与法线管线：`docs/3d-to-2d-pixel-pipeline.md`

## 0. 当前实际架构与进度（2026-12-10）

### 0.1 现行目录结构

```text
res://
├── autoload/               # 全局单例：juice.gd（顿帧/震屏/输入补发）、input_buffer.tscn
├── common/                 # 通用战斗与表现：attack_data、hitbox、hurtbox、damage_reaction、bloom_control、parry_success、特效组件
├── player/                 # 主角咲夜：player.tscn/gd、basic_attack、time_arts、suspended_knife、dash_jet、afterimage_trail、pixel_outline.gdshader
├── enemies/                # 敌人与寻路：enemy_base、dummy_enemy、enemy_melee、kedama（4种）、ruin_fighter/hazard/sword/wave（7种）、platform/air_navigator
├── ui/                     # 流程与界面：start.tscn、level_select.tscn、main.tscn、screen_layout.tscn、duel_hud.tscn、kedama_debug.tscn、vertical_follow_camera.gd
├── tools/                  # Blender 导出与 Godot 批量导入工具、法线图生成脚本
├── tests/                  # 30+ 个无头回归测试与真实渲染预览脚本
└── assets/                 # sakuya/、kedama/、ruins/、vfx/（meac、time_arts）、shaders/、地图与 UI 美术资源
```

### 0.2 模块完成状态

| 模块 | 当前状态 | 说明 |
| --- | --- | --- |
| **启动与选关流程** | 已打通框架 | `ui/start.tscn`（缩放淡出过渡）→ `ui/level_select.tscn`（间歇泉竖井 / 地底风穴 / 灼热地狱）→ `ui/main.tscn`；设置页与制作人员页目前为空白占位。 |
| **主角移动与普攻** | 高完成度 | 两段水平普攻 + 空中上挑/下劈 + 空中惯性/减缓下落 + 八向冲刺 + 自动上台阶 + 踩踏 + 双向预输入 + 顿帧/震屏/受击红闪回弹（已移除旧冲刺突刺与玩家常规防御）。 |
| **弹反与时能技能** | 已实装 | `I` 弹反（重置冷却 + 时能 + 金色强化反击）；`E` 离剑之见、`Q` 停时瞬步、`F` 个人空间（时缓领域）。 |
| **角色美术与光照** | 高完成度 | 咲夜 64px 序列帧（13 组动作）+ OpenGL 2D 法线贴图 + 实时描边 Shader + 逐节点 Bloom 控制。 |
| **敌人与导航系统** | 中后期 | 假人、基础近战怪、4 种毛玉、7 种旧都敌人（蜘蛛/鬼火/鬼火泡/持刀骷髅/刀盾骷髅/古剑/旧都妖精），支持地面/空中寻路与 `F3` 刷怪调试面板。 |
| **正式关卡、机关与 Boss** | 待开发 | 3 个选关入口暂共用 `ui/main.tscn`；尚未拆分独立关卡/流式区块、尖刺/易碎砖/弹簧机关及关底 Boss 战。 |
| **音频与文案收尾** | 待开发 | 音效/BGM、`Settings`/`Credits` 内容与完整通关文案尚未接入。 |

---

# 附：立项初期 5 天规划草案（历史参考）

本开发文档针对 **Godot 4.x** 制定，围绕“**下坠（Fall）+ 东方风格近战拼刀**”核心体验设计。为避免 4 人在 5 天内因合并场景或美术返工卡死，文档采用**场景独占制**，并将关卡拼接与 AI 美术管线合理分摊至代码量较轻的两位成员。

---

## 1. 技术基准与核心玩法闭环

* **引擎与分辨率：** Godot 4.3+（GDScript）。基准分辨率设为 **`384 × 640`**（竖屏 3:5，宽高均为 `32px` 整倍数，方便网格对齐），项目设置开启 `stretch/mode = canvas_items`、`stretch/aspect = keep`。
* **核心玩法循环（契合主题 *Fall*）：**
1. **高速下坠与滞空连击：** 玩家在竖井/深渊中向下突破，空中挥刀命中敌人或可破坏物可**重置二段跳与冲刺冷却**并获得短暂停滞，实现类似《Downwell》的不落地连续斩击。
2. **拼刀与弹反（核心爽点）：** 敌人无弹幕，全部采用带明显前摇的近战/突进招式。
* **拼刀（Clash）：** 双方攻击判定框同时相撞，抵消伤害、爆出火星、双方小幅弹开并增加怒气。
* **弹反（Parry）：** 在受击前 `0.15s` 窗口内按下弹反键，触发**全局顿帧 + 短暂子弹时间（0.4倍速）**、震屏、敌人陷入硬直，同时激活**弹反被动（强化状态）**（持续 3 秒：下次斩击伤害翻倍、附带大型剑气波）。


3. **怒气与符卡奥义（大招）：** 拼刀、弹反、连续击杀积攒怒气（上限 100）。满怒气释放近战奥义（全屏多段瞬斩 + 立绘特写切入），清空怒气并获得短暂无敌。
4. **关底 Boss 战：** 穿过预设的 N 个竖向关卡块（Chunk）后，镜头锁定进入底部 Boss 房，击败双阶段近战 Boss 通关。



---

## 2. 四人详细分工与 AI 美术管线

| 成员 | 核心定位 | 负责模块与独占场景 | 协作与非代码职责 |
| --- | --- | --- | --- |
| **程序 A** | **主角与战斗手感** | `player.tscn`、`player.gd`、`slash_wave.tscn` | 调优移动、蹬墙跳、冲刺、三段连招、空中命中重置滞空、弹反窗口、弹反被动及满怒大招逻辑。 |
| **程序 B** | **敌人、拼刀与 Boss** | `hitbox.gd`、`hurtbox.gd`、`enemy_base.gd`、3 种小怪场景、1 个关底 Boss 场景 | 编写通用判定组件（含拼刀/弹反仲裁）；实现地面刀客、空中追击怪、重甲突进怪及双阶段关底 Boss。 |
| **程序 C** | **关卡系统、机关与关卡设计** | `level_manager.gd`、`camera_controller.gd`、`level_chunk.gd`、机关（尖刺/易碎砖/弹簧）、所有关卡块 `.tscn` | 负责关卡流式加载与旧块自动回收、相机边界锁定；**兼任关卡设计师**，用预制块拼装整局闯关节奏与 Boss 房。 |
| **程序 D** | **视听表现、AI 美术、UI 与集成** | `events.gd`、`juice.gd`、`main.tscn`、`hud.tscn`、着色器与粒子特效 | 管理全局信号与主流程；**兼任 AI 美术与音频整合**，使用 AI 生成角色/Boss 像素立绘与贴图，搜集免费音效，合包导出。 |

### 程序 D 的 1 日 AI 美术极简管线（防拖延方案）

5 天内切忌让 AI 生成多帧逐帧动画（极易肢体崩坏且修图耗时）：

1. **立绘（大招特写 / Boss 登场 / 标题界面）：** 用 AI（如 NovelAI / Midjourney / SD）统一提示词风格（东方Project风格、厚涂或赛博像素风），生成主角与 Boss 半身立绘（1-2 小时内完成），用工具一键抠图导出 PNG。
2. **局内角色与敌人：** 生成 **单张静态战斗立姿/侧身像素图**（统一尺寸 `64×64` 或 `96×96`），导入 Godot 后**不画多帧动画**，直接通过程序 D 提供的 `Tween` 挤压拉伸（起跳拉长、落地压扁、攻击前倾）、白色受击闪光 Shader 和刀光拖尾（`Line2D`）表现动态。
3. **场景与背景：** 生成 1 张竖向暗色调深渊背景图 + 1 套 `32×32` 平台/砖块贴图，设为 `TileSet` 交给程序 C 铺设关卡。

---

## 3. 工程目录与物理层级规范

### 3.1 仓库目录结构（严格隔离，禁止跨目录修改 `.tscn`）

```text
res://
├── autoload/               # [D 独占] 全局单例
│   ├── events.gd           # 全局信号总线
│   └── juice.gd            # 顿帧、震屏、子弹时间、闪白、残影、音效
├── common/                 # [B 编写，A/B 共用] 通用战斗组件
│   ├── attack_data.gd      # 攻击参数 Resource
│   ├── hitbox.gd           # 攻击判定框
│   └── hurtbox.gd          # 受击与弹反判定框
├── player/                 # [A 独占]
│   ├── player.tscn
│   └── player.gd
├── enemies/                # [B 独占]
│   ├── enemy_base.gd
│   ├── enemy_melee.tscn    # 小怪1：地面拼刀近战怪
│   ├── enemy_flyer.tscn    # 小怪2：空中追踪突袭怪
│   ├── enemy_heavy.tscn    # 小怪3：霸体蓄力怪（需弹反破防）
│   └── stage_boss.tscn     # 关底双阶段近战 Boss
├── levels/                 # [C 独占]
│   ├── level_manager.gd    # 关卡流式生成与回收器
│   ├── camera_controller.gd
│   ├── traps/              # spike.tscn, breakable_block.tscn, spring.tscn
│   └── chunks/             # chunk_01.tscn ~ chunk_10.tscn, chunk_boss.tscn
├── ui/                     # [D 独占]
│   ├── main.tscn           # 游戏根节点（含世界容器、相机、UI层）
│   └── hud.tscn            # 血量、怒气条、弹反被动图标、大招立绘切入、Boss血条
└── assets/                 # [D 统一入库] ai_art/, sfx/, shaders/

```

### 3.2 物理碰撞层（Collision Layers）死守表

第一天建项目时立即在 `Project Settings -> Layer Names -> 2D Physics` 配置，**全期严禁修改编号**：

| 层级编号 | 名称 | 用途说明 |
| --- | --- | --- |
| **Layer 1** | `World` | 地形墙体、地板、单向平台、易碎砖实体 |
| **Layer 2** | `PlayerBody` | 主角物理碰撞体（仅与 Layer 1 碰撞，不与敌人发生物理推挤卡死） |
| **Layer 3** | `EnemyBody` | 敌人物理碰撞体（仅与 Layer 1 碰撞） |
| **Layer 4** | `PlayerAttack` | 主角 `Hitbox`（检测 Layer 7 敌人受击 & Layer 5 敌人攻击以触发拼刀） |
| **Layer 5** | `EnemyAttack` | 敌人 `Hitbox`（检测 Layer 6 主角受击 & Layer 4 主角攻击以触发拼刀） |
| **Layer 6** | `PlayerHurtbox` | 主角 `Hurtbox`（接收 Layer 5 攻击与 Layer 8 陷阱伤害） |
| **Layer 7** | `EnemyHurtbox` | 敌人 `Hurtbox`（接收 Layer 4 主角攻击伤害） |
| **Layer 8** | `Traps` | 尖刺、弹簧、关卡触发器区域 |

---

## 4. 完整模块接口规范

所有跨模块交互必须严格遵守以下信号与函数签名，不允许私自使用 `get_node("../../...")` 硬编码路径。

### 4.1 全局单例接口（程序 D 实现）

#### `Events.gd`（Autoload 名：`Events`）

```gdscript
extends Node

# --- 玩家状态信号 ---
signal player_hp_changed(current_hp: int, max_hp: int)
signal player_rage_changed(current_rage: float, max_rage: float)
signal player_parry_buff_changed(is_active: bool, remaining_time: float)
signal player_ultimate_triggered(portrait_texture: Texture2D) # 触发大招立绘切入
signal player_died()

# --- 战斗交互信号 ---
signal blade_clashed(clash_position: Vector2)                 # 双方拼刀成功
signal parry_succeeded(attacker: Node2D, clash_pos: Vector2) # 主角弹反成功
signal enemy_killed(enemy: Node2D, reward_rage: float)

# --- 关卡与 Boss 信号 ---
signal enter_boss_arena(boss_name: String, max_hp: int, boss_node: Node2D)
signal boss_hp_changed(current_hp: int, max_hp: int)
signal stage_cleared()

```

#### `Juice.gd`（Autoload 名：`Juice`）

```gdscript
extends Node

# 全局顿帧（仅冻结战斗逻辑或使用 Engine.time_scale 极短暂停）
func hitstop(duration: float = 0.05) -> void

# 子弹时间（用于弹反成功或极限闪避）
func trigger_bullet_time(time_scale: float = 0.35, duration: float = 0.45) -> void

# 相机震屏（转发给当前激活的 CameraController）
func shake(intensity: float = 6.0, duration: float = 0.15) -> void

# 受击闪白（要求目标 Sprite2D 挂载统一的 hit_flash.gdshader）
func flash_white(sprite: CanvasItem, duration: float = 0.08) -> void

# 生成冲刺/大招残影
func spawn_afterimage(sprite: Sprite2D, tint: Color = Color(0.4, 0.8, 1.0, 0.6)) -> void

# 播放音效（sfx_name 对应 assets/sfx/ 下的预加载字典键名）
func play_sfx(sfx_name: String, pitch_variance: float = 0.08) -> void

```

---

### 4.2 通用战斗判定组件接口（程序 B 实现，A/B 共用）

#### `AttackData.gd`（继承 `Resource`）

```gdscript
class_name AttackData
extends Resource

@export var damage: int = 10
@export var knockback: Vector2 = Vector2(180.0, -120.0) # X方向会自动根据攻击者朝向翻转
@export var hitstop_duration: float = 0.04
@export var shake_intensity: float = 4.0
@export var rage_gain: float = 12.0          # 命中时玩家获得的怒气
@export var is_parryable: bool = true        # 是否可被弹反
@export var is_clashable: bool = true        # 是否可与对方武器拼刀抵消
@export var resets_air_action: bool = true   # 玩家空中命中后是否重置二段跳/冲刺

```

#### `Hitbox.gd`（挂载于 `Area2D`）

```gdscript
class_name Hitbox
extends Area2D

@export var attack_data: AttackData
var owner_actor: Node2D # 归属角色（Player 或 EnemyBase）
var _hit_targets: Array[Node] = [] # 单次挥刀防重复伤害列表

# 每次挥刀开始时调用，清空已命中列表并启用监测
func activate(new_data: AttackData = null) -> void
func deactivate() -> void

# 内部自动处理：若与另一方的 Hitbox 重叠且双方均 is_clashable，触发 Events.blade_clashed

```

#### `Hurtbox.gd`（挂载于 `Area2D`）

```gdscript
class_name Hurtbox
extends Area2D

signal damaged(attack_data: AttackData, attacker: Node2D, hit_pos: Vector2)
signal parried(attack_data: AttackData, attacker: Node2D, hit_pos: Vector2)

# 由拥有者（如 Player）在弹反有效帧内设为 true
var is_parrying: bool = false
var is_invincible: bool = false

```

---

### 4.3 主角模块接口（程序 A 实现）

#### `Player.gd`（根节点 `CharacterBody2D`，加入分组 `"player"`）

* **核心状态机枚举：** `enum State { IDLE, RUN, FALL, WALL_SLIDE, DASH, ATTACK, PARRY, ULTIMATE, HURT, DEAD }`
* **内置能力契约：**
* **竖向移动与蹬墙：** 贴墙下落减速（`WALL_SLIDE`），按跳跃触发斜向蹬墙跳并刷新朝向；空中支持 1 次冲刺（`DASH`，带无敌帧与残影）+ 1 次二段跳。
* **空中连击机制：** 在空中挥刀（普攻/下劈）命中 `EnemyHurtbox` 或 `BreakableBlock` 时，获得向上微弹力（`velocity.y = -220`）并**立即刷新空中冲刺与二段跳次数**。
* **弹反与被动：** 按弹反键进入 `0.15s` 弹反窗口（`hurtbox.is_parrying = true`），冷却 `0.5s`。弹反成功触发 `Juice.trigger_bullet_time()` 并激活**强化被动（3.0 秒）**：下次普攻替换为强化剑气（伤害 ×2、范围 ×1.5、附带穿透剑气波 `slash_wave.tscn`）。
* **怒气大招：** 怒气满 `100` 按大招键触发：发出 `Events.player_ultimate_triggered`，无敌瞬移斩击前方屏幕内所有敌人（造成高额伤害），怒气归零。



```gdscript
class_name Player
extends CharacterBody2D

# 供外部（如弹簧、关卡传送点）调用的标准接口
func apply_bounce(bounce_velocity: Vector2, reset_air_actions: bool = true) -> void
func add_rage(amount: float) -> void
func heal(amount: int) -> void
func reset_player(spawn_pos: Vector2) -> void # 重开或进入Boss房重置位置与状态

```

---

### 4.4 敌人与关底 Boss 接口（程序 B 实现）

#### `EnemyBase.gd`（根节点 `CharacterBody2D`，加入分组 `"enemies"`）

```gdscript
class_name EnemyBase
extends CharacterBody2D

@export var max_hp: int = 30
@export var rage_reward: float = 15.0
@export var knockback_resistance: float = 1.0 # 0.0 为完全霸体，1.0 为正常击退

var current_hp: int
var target_player: Node2D

# 标准受击与被弹反处理（子类可 override 定制特殊行为）
func take_damage(attack_data: AttackData, attacker: Node2D) -> void
func on_parried(parrier: Node2D) -> void # 默认进入 1.2 秒眩晕（STAGGERED），期间受击伤害 +50%
func die() -> void

```

* **3 种差异化小怪规格（均无弹幕，纯近战/体术）：**
1. `enemy_melee.tscn`（巡逻刀客）：平台巡逻，发现玩家后亮起红光预警 `0.4s`，向前突刺挥刀（可拼刀、可弹反）。
2. `enemy_flyer.tscn`（空中追击妖精/乌鸦）：无视重力悬停，锁定玩家坐标进行斜向俯冲爪击（玩家空中踩踏/下劈连击的主要跳板）。
3. `enemy_heavy.tscn`（重甲鬼族）：高血量高霸体，举盾冲撞或重劈（不可拼刀 `is_clashable = false`，但**可弹反 `is_parryable = true**`，弹反后破防）。



#### `StageBoss.gd`（继承 `EnemyBase`，根节点加入分组 `"boss"`）

```gdscript
class_name StageBoss
extends EnemyBase

@export var boss_display_name: String = "深渊守门人"
var current_phase: int = 1 # 血量低于 50% 自动切换至 Phase 2

# 镜头锁定 Boss 房后由 LevelManager 调用启动 AI
func start_battle(player_ref: Node2D) -> void
# 内部机制：Phase 1 使用三连突刺斩 + 跳劈；Phase 2 速度提升，增加残影瞬身背刺（所有斩击均带前摇闪光提示，可弹反）

```

---

### 4.5 关卡块、机关与相机接口（程序 C 实现）

#### 关卡块规范 `LevelChunk.gd`（所有 `chunk_*.tscn` 根节点脚本）

* **尺寸约定：** 所有关卡块宽度固定为 **`384px`**，高度必须为 **`32px` 的整数倍**（推荐 `640px` 或 `960px`）。
* **必备子节点：** 必须包含两个 `Marker2D` 子节点：`TopAnchor`（位于 `(0, 0)`）和 `BottomAnchor`（位于 `(0, chunk_height)`），用于无缝上下拼接。

```gdscript
class_name LevelChunk
extends Node2D

@export var chunk_height: int = 640
@export var is_boss_room: bool = false

func get_bottom_global_y() -> float:
	return global_position.y + chunk_height

```

#### `LevelManager.gd`（关卡流式拼接与旧块回收）

```gdscript
class_name LevelManager
extends Node2D

@export var stage_sequence: Array[PackedScene] # 预设闯关序列（如 8 个普通块 + 1 个 Boss 块）
@export var recycle_distance_above_camera: float = 900.0 # 超出相机顶部该距离即 queue_free() 回收

func build_initial_chunks() -> void
func reset_level() -> void # 玩家死亡重开时清空所有块并从第 1 块重建

```

#### `CameraController.gd`（挂载于 `Camera2D`）

```gdscript
class_name CameraController
extends Camera2D

# 常规下坠模式：水平锁定在地图中心 X=192，垂直平滑跟随玩家（限制最大回溯高度，防止玩家往回爬出屏幕）
func set_follow_mode(player: Node2D) -> void

# 进入 Boss 房后：平滑过渡并锁定相机边界在 Boss 房矩形内
func lock_to_boss_arena(arena_rect: Rect2) -> void

# 供 Juice.shake() 调用
func add_trauma(intensity: float, duration: float) -> void

```

#### 机关节点接口（`levels/traps/`）

* `spike.tscn`（尖刺）：挂载在 Layer 8（`Traps`），接触 `PlayerHurtbox` 造成 `1` 点伤害并将玩家向上弹起至安全高度。
* `breakable_block.tscn`（易碎砖）：同时拥有 Layer 1（站立碰撞）和 Layer 7（`EnemyHurtbox`）。受到玩家任意攻击（尤其是下劈）立即碎裂播放粒子并触发 `resets_air_action`（玩家可借此踩砖连跳）。
* `spring.tscn`（弹簧）：玩家接触后调用 `player.apply_bounce(Vector2(0, -520), true)`，播放压缩回弹动画。

---

### 4.6 主流程与 UI 接口（程序 D 实现）

#### `Main.gd`（`main.tscn` 根节点）

```gdscript
extends Node

# 游戏状态流转：TITLE -> PLAYING -> BOSS_FIGHT -> VICTORY / GAME_OVER
# 监听 Events.player_died：显示极简重开提示，按 R 键在 0.3 秒内调用 level_manager.reset_level() 与 player.reset_player()
# 监听 Events.stage_cleared：弹出通关结算面板（通关时间、最高连击/弹反次数）

```

#### `HUD.gd`（`hud.tscn`，挂载于 `CanvasLayer`）

* **界面元素（极简风）：**
* 左上角：玩家血量图标 + 怒气蓄力条（满 100 时发光闪烁提示可放奥义）+ 弹反强化被动倒计时条。
* 中央切入层（默认隐藏）：监听 `Events.player_ultimate_triggered`，从左侧快速滑入 AI 生成的角色半身立绘 + 符卡名横幅，停留 `0.6s` 淡出。
* 底部（平时隐藏）：监听 `Events.enter_boss_arena`，滑出关底 Boss 名称与横贯底部的 Boss 血条。



---

## 5. 五天极限推进排期

* Day 1: 搭建骨架与灰盒跑通
**上午（全员 30 分钟对齐）：** D 建好仓库、配置 8 个物理层、`Events.gd`、`Juice.gd`；B 写好 `AttackData`、`Hitbox`、`Hurtbox`。
**下午至晚间：** A 跑通玩家移动、蹬墙、冲刺与三段挥刀；B 做出 `EnemyBase` 与 1 号地面刀客（含拼刀/弹反判定）；C 跑通 `LevelManager` 竖向拼接与旧块销毁，做出 3 种机关；D 拼通 `Main.tscn` 与按 R 键极速重开。**晚 22:00 合并出首个灰盒可玩版。**


* Day 2: 核心战斗机制与 AI 美术生成
A 完成空中命中重置滞空、弹反触发子弹时间 + 强化被动、满怒气奥义；B 完成空中追击怪、重甲怪，并搭建 Boss 战斗框架；C 设计并拼装 6 个不同主题与机关组合的关卡块；D **集中用 AI 生成主角/Boss 立绘、角色像素图与深渊背景**，接入顿帧、震屏和刀光拖尾。


* Day 3: Boss 战成型与全游换皮
**本日结束前锁定所有新功能。** B 完成关底 Boss 双阶段 AI 与可弹反连招；C 完成全部 8~10 个预设关卡块及 Boss 房，接入相机锁定；D 替换全部灰盒为 AI 美术资源、挂载受击闪白 Shader、接入 `HUD`（血条/怒气/大招立绘切入/Boss 血条）并导入免费音效。


* Day 4: 文案接入、手感精调与关卡节奏
将第 5 位成员撰写的标题、大招符卡名、Boss 称号及简短开场/通关台词填入 UI；全员高强度试玩，A 与 B 联合精调**弹反窗口宽容度、击退力度、Boss 攻击前摇时长**；C 调整关卡块顺序，确保难度曲线平滑且爽点密集。


* Day 5: 修 Bug、导出打包与提交
集中排查卡墙、旧块误回收、Boss 房边缘穿模、重开后状态未清零等致命问题。提前 3 小时导出 **Web（HTML5）版**与 **Windows 版**（评委通常优先在线游玩 Web 版），录制 15 秒高燃拼刀/弹反 GIF 作为封面上传。


---

### 团队防冲突铁律

1. **场景锁死：** `main.tscn` 仅由程序 D 修改；`player.tscn` 仅由 A 修改；`enemies/*.tscn` 仅由 B 修改；`levels/*.tscn` 仅由 C 修改。
2. **代码通信：** 跨模块调用只允许通过 `Events` 信号或本文件第 4 节列出的公开函数，新增接口需在群内同步后再调用。
3. **每日合包：** 每天 22:00 统一提交代码至主分支并运行完整流程测试，确保随时处于“可交付状态”。
