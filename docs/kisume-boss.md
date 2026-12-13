# Boss：琪斯美（Kisume）全解析

本文档记录 Boss 琪斯美的场景结构、核心数值、状态机与两阶段调度、全部 6 种招式、衍生物与召唤系统、视觉特效、Inspector 调参项及测试调试工具。行为以当前仓库中的 [enemies/kisume_boss.gd](../enemies/kisume_boss.gd) 与 [enemies/kisume_boss.tscn](../enemies/kisume_boss.tscn) 为准。

---

## 1. 相关文件总览

| 类别 | 路径 | 说明 |
| --- | --- | --- |
| Boss 本体 | [enemies/kisume_boss.tscn](../enemies/kisume_boss.tscn)、[enemies/kisume_boss.gd](../enemies/kisume_boss.gd) | 继承 `EnemyBase`，包含一/二阶段状态机、全部 6 个招式、召唤、VFX 与底部血条 |
| 碎石冲击波 | [enemies/kisume_debris_wave.gd](../enemies/kisume_debris_wave.gd)、[enemies/kisume_debris.gd](../enemies/kisume_debris.gd) | 尖刺下砸落地生成的贴地碎石波与单个可弹反反弹碎石 |
| 螺旋鬼火弹幕 | [enemies/kisume_wisp_bullet.gd](../enemies/kisume_wisp_bullet.gd) | 二阶段螺旋鬼火专用青色鬼火弹幕（独立于 `ruin_hazard.gd` 小怪） |
| 召唤配置资源 | [enemies/kisume_spawn_entry.gd](../enemies/kisume_spawn_entry.gd) | 带权随机小怪配置资源 `KisumeSpawnEntry` |
| 共享特效脚本 | [enemies/muramasa_dash_trail.gd](../enemies/muramasa_dash_trail.gd)、[enemies/muramasa_flash_vfx.gd](../enemies/muramasa_flash_vfx.gd)、[common/afterimage.gd](../common/afterimage.gd)、[common/bloom_control.gd](../common/bloom_control.gd)、[enemies/sprite_pixel_death_vfx.gd](../enemies/sprite_pixel_death_vfx.gd) | 高速拖尾、共用柔化光学攻击预警闪光（红/金/拐点）、残影、尖刺辉光控制、碎石像素消散 |
| 着色器 | [assets/shaders/kisume_outline_unshaded.gdshader](../assets/shaders/kisume_outline_unshaded.gdshader)、[assets/shaders/zigzag_warning_trail.gdshader](../assets/shaders/zigzag_warning_trail.gdshader)、[assets/shaders/swoop_flash_soft.gdshader](../assets/shaders/swoop_flash_soft.gdshader)、[assets/shaders/ruin_flame.gdshader](../assets/shaders/ruin_flame.gdshader)、[assets/shaders/knife_tip_glow.gdshader](../assets/shaders/knife_tip_glow.gdshader) | 无光序列帧描边、折线流动预警光带、共用柔化光学攻击闪光、青色鬼火火焰与描边、拐点星芒发光 |
| 角色与特效贴图 | `assets/characters/kisume/barrel.png`、`barrel_roll.png`、`peek_intro.png`、`assets/spike.png`、`assets/characters/floating-flame.png`、`assets/vfx/meac/*` | 待机木桶、12 帧滚动木桶、32 帧探头登场、尖刺、鬼火与 MEAC 拖尾/星芒贴图 |
| 测试与调试 | [tests/boss_test.tscn](../tests/boss_test.tscn)、[ui/boss_action_panel.gd](../ui/boss_action_panel.gd)、[ui/world.gd](../ui/world.gd)、[ui/kedama_debug.gd](../ui/kedama_debug.gd)、[tests/kisume_boss_test.gd](../tests/kisume_boss_test.gd) | Boss 专用测试房、右侧 HUD 招式切换器、F3 刷怪面板 Boss 页、161 项回归测试 |

---

## 2. 核心属性、场景结构与接口

### 基础属性

- **继承与分组**：`class_name KisumeBoss extends EnemyBase`，进入场景树时加入 `&"boss"` 分组，`process_physics_priority = -1`。
- **生命与抗性**：`max_hp = 200`，`knockback_resistance = 0.0`（免疫击退位移），`rage_reward = 50.0`。
- **受击与僵直倍率**：处于 `State.STAGGERED`（即 `BossState.STUNNED`）时，受到的所有伤害自动乘以 **1.5 倍**（四舍五入）。
- **时间能力兼容**：Boss 本体、碎石波、单块碎石及螺旋鬼火均按帧采样咲夜的 `TimeArts.rate_at(...)`，完整兼容时缓与时停。

### 场景节点与碰撞层

```text
KisumeBoss (CharacterBody2D, collision_layer = 4)
├── CollisionShape2D       # 46×46 矩形，偏移 (0, -23)
├── Sprite                 # Sprite2D, NEAREST, scale=(1.25, 1.25), offset=(0, -28), 默认 barrel.png
│   ├── BloomControl       # bloom_enabled = false, bloom_strength = 0.0
│   └── Outline (运行时)    # show_behind_parent = true，挂载 kisume_outline_unshaded.gdshader
├── Hurtbox (Area2D)       # 50×50 矩形，偏移 (0, -25)，layer = 64，mask = 8，check_exposed_edges = true
├── ContactHitbox (Area2D) # 48×48 矩形，偏移 (0, -24)，layer = 16，mask = 32，默认关闭
├── SpikesContainer (运行时)# z_index = 2，含 BloomControl 与上下各 6 根尖刺 Sprite2D
└── KisumeBossBar (运行时)  # CanvasLayer (layer = 6)，屏幕底部居中 420×10 血条
```

- **Boss 血条**：由 `show_boss_hp_bar`（默认 `true`）控制；显示名称「琪斯美」、阶段标签（「一阶段」/「二阶段」）与血条。一阶段为橙红配色并显示 50% 锁血刻度线；进入二阶段后转为玫红配色并隐藏刻度线；Boss 死亡时自动释放。
- **井室边界探测**：若 `arena_rect_override` 为空，`_refresh_arena_bounds()` 会以本体中心 `(0, -24)` 向左/右（900 px）、下（600 px）、上（`max_arena_height = 340 px`）发射地形射线（`TERRAIN_MASK = 1`）自动测量封闭井室边界；若无实体天花板则以 `global_position.y - max_arena_height` 作为虚拟顶壁，确保弹射、折线、螺旋和俯冲不会飞出视野。

### 信号与常用公开方法

- **信号**：
  - `phase_changed(new_phase: int)`：进入二阶段时发出 `2`。
  - `action_started(action_kind: int)`：开始执行任意招式时发出对应的 `ActionKind`。
  - `minion_spawned(minion: Node)`：召唤出小怪并加入场景树时发出。
  - `debris_spawned(debris_nodes: Array)`：尖刺下砸落地生成左右碎石波时发出（含两个 `KisumeDebrisWave`）。
- **公开方法**：
  - `force_action(kind: ActionKind) -> bool`：安全清理当前判定、拖尾、预警线与未发射鬼火并强制立即切入指定招式（供测试面板与调试调用）。
  - `get_active_action() -> ActionKind`：返回当前正在执行的招式；在 `IDLE`、`STUNNED`、`PHASE_TRANSITION` 或 `DEAD` 时返回 `ActionKind.NONE`。
  - `get_action_display_name(kind: ActionKind) -> String` / `ACTION_LIST`：返回全部 6 个招式的顺序与中文展示名。
  - `phase2_hp_threshold() -> int`：返回二阶段锁血阈值（`maxi(1, ceil(max_hp * phase2_hp_ratio))`，默认 `100`）。
  - `pick_weighted_spawn_entry()` / `spawn_random_minion(side)` / `active_minion_count()`：小怪带权抽取、生成与存活计数。

---

## 3. 登场、阶段切换与出招调度

### 登场演出

- 若配置了 `peek_intro_texture`（默认 [peek_intro.png](../assets/characters/kisume/peek_intro.png)，32 帧横向图集，单帧 48×64，偏移 `(0, -8)`），生成后会先在 `IDLE` 中以 16 FPS 播放 2.0 秒探头登场动画，播完后开始首招；未配置贴图时等待 0.25 秒后直接出招。

### 缩进木桶预留槽位（`TUCK_IN`）

- 每次出招前都会检查 `tuck_in_duration`（默认 `0.0`）。值为 `0` 时直接进入招式；大于 `0` 时先经 `BossState.TUCK_IN` 并切换到 `tuck_in_texture`（留空则回退待机木桶贴图），方便后续无缝补充缩进动画。

### 阶段划分与锁血规则

| 阶段 | 血量区间 | 可用招式池 | 调度规则 |
| --- | --- | --- | --- |
| **一阶段** | `200 → 100` | `SLAM`、`ROLL` | 首招固定 `SLAM`；之后以 `repeat_action_chance`（默认 `0.45`）概率连发同招，连续达到 `max_consecutive_same_action`（默认 `2`）次时强制切换另一招。 |
| **转阶段** | `100`（锁血） | `PHASE_TRANSITION`（`0.85s`） | 一阶段任何伤害导致 `current_hp - damage <= 100` 时强制锁血于 `100`，立刻清理所有活动判定/拖尾/预警线并开启 `hurtbox.is_invincible = true`（免疫伤害与弹反），高频左右抖动、震屏 `Juice.shake(4.5, 0.25)`，并向左右对称弹出 2 颗可拾取红心（[common/heart_pickup.gd](../common/heart_pickup.gd)，6 帧 `heart_object.png`，满血不吸收，未满血回复 1 血并在玩家碰撞箱内原地生成非像素、无重力的红色光粒子）；结束后解除无敌并**必定立刻释放二阶段加速版 `SLAM`**。 |
| **二阶段** | `100 → 0` | `SLAM`（权 0.20）、`RICOCHET`（权 0.30）、`ZIGZAG_DASH`（权 0.20）、`SPIRAL_WISP`（权 0.20）、`SWOOP_COMBO`（权 0.22） | 每次按权重随机抽取；与上一招相同时，权重乘以重复系数（`RICOCHET` 为 `p2_ricochet_repeat_chance = 0.25`，其余为 `repeat_action_chance = 0.45`）；若连续次数达到 `max_consecutive_same_action`（默认 `2`），则该招权重归零强制换招。 |

---

## 4. 招式总览与反制速查

| 序号 | 枚举 / 中文名 | 阶段 | 使用贴图 | 接触伤害 | 提示闪光 | 能否完美弹反 | 弹反成功结果 | 衍生实体 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `SLAM` 尖刺下砸 | 一 / 二 | `barrel.png` + 12 尖刺 | 10 | 红色 | 本体不可；**碎石可弹** | 碎石变蓝反飞砸 Boss（基础 5 伤，带 3s 动态减伤与 2 倍普攻上限） | 左右贴地碎石波（`KisumeDebrisWave`） |
| 2 | `ROLL` 弹墙滚动 | 一 | `barrel_roll.png` | 10 | 无 | **可弹反**（全向） | 立刻进入 `STUNNED`（1.0s） | 每次撞墙在对侧天降 1 只小怪（70% 持剑骷髅 / 30% 持盾骷髅） |
| 3 | `RICOCHET` 弹射冲击 | 二 | `barrel_roll.png` | 10 | 无 | **可弹反**（全向） | 立刻进入 `STUNNED`（1.0s） | 启动前摇天降 2 只持剑骷髅（左右各 1）或 1 只古剑 |
| 4 | `ZIGZAG_DASH` 折线冲刺 | 二 | `barrel_roll.png` | 10 | 金色 + 流动红预警线 | **可弹反**（全向） | 立刻打断双趟冲刺并进入 `STUNNED` | 流动红预警线 + 白金拐点闪光 |
| 5 | `SPIRAL_WISP` 螺旋鬼火 | 二 | `barrel_roll.png` | 无（本体）；鬼火 10 | 红色（齐射） | **不可弹反** | — | 约 20–24 颗青色鬼火弹幕（`KisumeWispBullet`） |
| 6 | `SWOOP_COMBO` 三连俯冲 | 二 | `barrel_roll.png` | 10（仅冲刺段） | 金色（每段前） | **可弹反**（全向） | 累计弹反 ≥ 2 次 **且** 第 3 次弹反成功才进入 `STUNNED`，否则弹回悬停点继续 | 无 |

> **统一视觉约定**：红色闪光与发射后的红色描边代表**不可弹反**的危险攻击；金色闪光与碎石的金色描边代表**可完美弹反**窗口。

---

## 5. 全 6 种招式详细机制

### 招式 1：尖刺下砸（`SLAM`｜一 / 二阶段）

- **状态流转**：`SLAM_RISE` → `SLAM_LOCK` → `SLAM_FALL` → `SLAM_STUCK`（未命中）或 `SLAM_RECOVER`（命中）→ `IDLE`。
- **上升追踪（`SLAM_RISE`）**：
  - 上升至 `max(ceiling + 47, floor - 176)` 高度，同时伸出上下各 6 根带 `BloomControl`（强度 `0.1`）的尖刺（下圈垂直翻转朝下）。
  - 水平方向实时追踪玩家 X 坐标：追踪速度由起手速度按加速度线性攀升至上限，并在距离玩家小于 `slam_track_slow_radius`（`52 px`）时通过 `smoothstep` 平滑减速，避免在玩家头顶左右高频抽搐。
- **悬停锁定（`SLAM_LOCK`）**：
  - 原地停稳并做小幅高频抖动（不瞬移），立刻触发**红色 `MuramasaFlashVfx` 闪光**提示不可弹反。
- **高速下砸（`SLAM_FALL`）**：
  - 激活接触伤害（10 点、不可弹反、不可拼刀，击退 `(180, -140)`），生成加宽红色 `MuramasaDashTrail`（半宽 `48`，`energy = 3.0`）与红色残影，垂直砸向地面。
  - 二阶段全面提速：上升 `0.48s → 0.32s`、锁定 `0.18s → 0.11s`、下落速度 `900 → 1180 px/s`、砸空卡地 `1.0s → 0.60s`、命中收招 `0.35s → 0.22s`。
- **落地结算与碎石冲击波**：
  - 落地帧立即结算一次重叠伤害后关闭判定与拖尾，尖刺在 `0.05s` 内收回，触发垂直震屏 `Juice.shake(3.8, 0.16, DOWN)` 与低音加重版木桶撞击音效 `barrel_hit_wall`（音高 `0.82`、音量 `+1.0 dB`）。
  - 若未砸中玩家，进入较长的 `SLAM_STUCK` 摇晃硬直（露出安全输出窗口）；若砸中玩家，仅经短暂 `SLAM_RECOVER` 即回归自由态。
  - **左右碎石波（`KisumeDebrisWave` + `KisumeDebris`）**：
    - 落地同时向左右双向发射，每步间隔 `32 px`，最远推进 `debris_max_range_tiles = 7` 格（`224 px`），波速间隔一阶段 `0.14s`、二阶段 `0.099s`。每步通过墙面与地面射线贴合地形，遇墙、断崖或场地边界自动终止。
    - 每块碎石（碰撞 `28×26`，`z_index = 4`）以 `360 ± 28 px/s` 上抛并旋转，附带灰土粒子和**金色外轮廓**，对玩家造成 10 点伤害、**可完美弹反**。
    - 碎石的 `Hitbox.owner_actor` 指向碎石自身，因此弹反碎石只会弹飞碎石，不会误把 Boss 击晕。
    - **弹反后短期碎石免疫**：玩家成功弹反任意一块碎石后，立即获得 `debris_parry_immunity_duration`（默认 `0.50s`）的**仅针对碎石**的短期免疫（使用基于物理帧的 metadata 标记，不开启全局无敌，不影响其他招式或小怪伤害），避免连续跑动吃碎石导致判定重叠或误伤。
    - 被完美弹反后进入 `REFLECTED` 状态：外轮廓转为**亮蓝色**并生成 `0.7` 不透明度蓝色残影，以 `680 px/s` 追踪 Boss `Hurtbox`，撞击后造成基础 `5` 点伤害（不穿透无敌）、触发轻震屏和碎裂粒子；任何方式销毁时都会播放 `SpritePixelDeathVfx` 像素崩散特效（若 Boss 已阵亡则安全沿原方向飞至超时自毁）。
    - **弹反碎石动态减伤与 3 秒伤害上限**：碎石反弹的 `AttackData` 带有 `damage_source = &"kisume_debris"` 标记，仅作用于碎石来源（不影响咲夜普攻与其他技能）。Boss 维护 `debris_dr_window = 3.0s` 的滑动伤害记录窗口，上限动态取玩家普攻伤害的 `debris_dr_max_basic_attacks = 2.0` 倍（默认 `2 × 10 = 20`）；每次连续命中按 `debris_dr_decay ^ recent_hits`（默认 `0.80^n`）递减并受剩余上限严格钳制（默认连砸伤害序列 `5 → 4 → 3 → 3 → 2 → 2 → 1 → 0…`，即便处于 1.5 倍僵直增伤下也绝不超过 20）。达到上限后，后续碎石伤害为 `0`，但**仍保留全部受击特效**（Boss 受击闪白与位移、碎石蓝色碎裂粒子、轻震屏及像素崩散）；超过 3 秒的旧记录滑出窗口后自动恢复。

### 招式 2：弹墙滚动（`ROLL`｜一阶段）

- **状态流转**：`ROLL_WINDUP`（`0.45s`）→ `ROLL_ACTIVE` ⇄ `ROLL_WALL_BOUNCE` → 末次弹起空中切换下一招（或达到最长时长 `8.0s` 回 `IDLE`）。
- **方向与滚帧**：
  - 初始滚动方向优先采用咲夜当前普攻方向，其次取咲夜面朝方向（`Sprite.flip_h == true` 为右）。
  - 进入 `ROLL_ACTIVE` 后切换为 12 帧 `barrel_roll.png`，每横向移动 `10 px` 推进 1 帧（向左反向滚帧），速度由 `120 px/s` 以 `420 px/s²` 加速至 `460 px/s`。
- **地面震动、滚桶音效与石头粒子反馈**：
  - 在 `ROLL_ACTIVE` 贴地滚动期间，循环播放 `barrel_rolling` 音效（音高随滚速在 `0.88–1.18` 间变化并受 `TimeArts` 缩放；时停时自动暂停，离地、撞墙、弹反晕眩、转阶段或死亡时立即停止），以 `source_key = &"kisume_roll_rumble"` 触发持续低频小幅**上下垂直震屏**（`roll_rumble_shake_intensity = 0.55`、`roll_rumble_shake_duration = 0.12s`、`roll_rumble_shake_freq_scale = 0.45`，纯垂直轴 `Vector2.DOWN`，通过多源震屏系统与撞墙水平震屏及受击震屏独立叠加），同时在**场地整个地面范围**（`RollArenaStoneParticles`）与**木桶接地后方**（`RollBarrelStoneParticles`）持续生成小型 `#404839` 石头色像素碎石粒子（受 `TimeArts` 速率缩放，离地、晕眩或收招时立即停止发射让在空粒子自然落下）。
- **撞墙弹跳与召唤**：
  - 本次招式随机抽取目标弹墙次数 `2–3` 次。撞墙时进入 `ROLL_WALL_BOUNCE`：播放 `barrel_hit_wall` 音效（音高 `1.0`），触发**横向中规模震屏**（`roll_wall_shake_intensity = 5.8`、`roll_wall_shake_duration = 0.24s`，纯水平轴 `Vector2(±1, 0)`，与滚动震动平滑叠加）与墙面石头碎屑喷溅，同时以向上 `310`、水平 `195` 弹起，落地后自动追加一次 `95` 初速（水平 `×0.85`）的小跳，再次落地后恢复 `ROLL_ACTIVE` 加速滚动。
  - **每次撞墙重置命中记录**并在**弹射后的反方向场地边缘召唤 1 只随机小怪**。
  - 达到目标弹墙次数的最后一次弹起后，Boss 在空中越过顶点时直接结束滚动并衔接到下一个招式，形成流畅连段。
- **弹反**：接触伤害 10，全向可弹反；完美弹反立即进入 `STUNNED`（`1.0s`）。

### 招式 3：弹射冲击（`RICOCHET`｜二阶段）

- **状态流转**：`RICOCHET_WINDUP`（`0.40s`）→ `RICOCHET_ACTIVE` → `IDLE`。
- **前摇与双侧召唤**：微微悬空至距地 `24 px` 并高频抖动，同时在**场地左侧和右侧各召唤 1 只随机小怪**（受 `max_active_minions` 上限限制）。
- **斜向弹力球运动**：
  - 以 `28°–52°` 随机斜向上方向起射，恒速 `520 px/s`（`barrel_roll.png` 滚动 + 红色残影）。
  - 使用 `move_and_collide` 最多 3 次子步处理墙角连续反弹，并兼顾无实体天花板时的虚拟顶壁反射；每次反射经 `_clamp_diagonal_dir()` 将方向分量下限钳制在 `0.35`，防止出现纯水平或纯垂直死循环。
  - 最多反弹 `8` 次或持续 `5.0s` 后自然结束。每次弹墙重置接触命中表，播放 `barrel_hit_wall` 音效（音高 `1.08`、音量 `-2.5 dB`）并触发轻震屏。
- **弹反与受击**：接触伤害 10，普通攻击命中只扣血不打断；**完美弹反**立即击晕进入 `STUNNED`。

### 招式 4：折线冲刺（`ZIGZAG_DASH`｜二阶段）

- **状态流转**：`ZIGZAG_POSITION` → `ZIGZAG_WARN`（`1.2s`）→ `ZIGZAG_DASH` → 反向执行第二趟 → `IDLE`（共 2 趟）。
- **全程贴图**：全程使用 `barrel_roll.png`，在就位和预警阶段冻结于静帧，高速冲刺时按位移滚动。
- **定位与路径生成**：
  - 第一趟飞向距离当前位置更近的场地左上角或右上角（速度 `640 px/s`），第二趟则飞向另一侧顶角反向折返。
  - 折线斜率取 `max(zigzag_slope, zigzag_min_floor_bounces * 2 * span_y / span_x)`（默认斜率 `6.0`，保底至少 `6` 次触底反弹），在天花板与地面之间反复折返直至抵达对侧边界。
- **流动预警线（`KisumeZigzagWarning`）**：
  - 渲染于 `z_index = z_index - 1`（Boss 后方），由 `ArrayMesh` 拼接半宽 `7 px` 的带状网格，挂接 `zigzag_warning_trail.gdshader`（`blend_add`，无光）呈现沿前进方向高速流动的红光带（`flow_speed = 4.2`、`energy = 2.2`、透明度由 `zigzag_warning_opacity` 控制，代码默认 `0.6`，`kisume_boss.tscn` 场景中设为 `1.0`）。
  - 预警前 `0.50s` 从起点向终点渐进射出，推进前沿附带 `0.85×` MEAC 白色星芒光点；射过每个拐弯点以及最终尾端时逐一点亮脉冲白色星芒光点（`34×34` 柔光晕 + `32×8` 与 `8×32` 交叉星芒，尾端光点用于自然收口）。
- **金闪与高速冲刺**：
  - 预警剩余 `min(slam_flash_duration, zigzag_warn_duration)`（默认 `0.18s`）时触发**金色闪光**。
  - 随后以 `2200 px/s` 严格沿折线推进：已经过的预警线实时裁切消失、已越过的拐点光点隐藏；每抵达一个锐角拐点重置命中表、触发轻量柔化拐点闪光（`kisume_corner_flashes`，`duration = 0.10s`、`peak_circle_radius = 4.5`、`bloom_alpha = 0.20`，避免连续高速反弹晃眼）、重新起段 `MuramasaDashTrail`（`start_collapsed = true`，消除折返拖尾畸变），同时播放清脆轻量的 `barrel_hit_wall`（音高 `1.18`、音量 `-4.5 dB`）并轻震屏。
- **弹反**：接触伤害 10，全向可弹反；属于**金光攻击**（`ignores_dodge_invincibility = true`），无法被玩家的冲刺闪避无敌帧免疫（详见 [无敌帧系统](invincibility.md#穿透闪避无敌帧的攻击金光攻击)）。任意一趟被完美弹反都会立刻清空预警线、结束两趟循环并进入 `STUNNED`。

### 招式 5：螺旋鬼火（`SPIRAL_WISP`｜二阶段）

- **状态流转**：`SPIRAL_POSITION` → `SPIRAL_ORBIT`（`2.1s`）→ `SPIRAL_CHARGE`（`1.2s`）→ `SPIRAL_WAIT`（`1.2s`）→ `IDLE`。
- **全程贴图**：全程使用 `barrel_roll.png`；飞向起点和螺旋期间持续滚动，中心蓄力和齐射后等待期间保持当前帧静止。
- **3 圈向内螺线与鬼火布阵**：
  - 先以 `640 px/s` 飞至场地正上方起点（以场地中心为圆心，初始半径取场地可用半宽与半高的较小值）。
  - 随后沿阿基米德螺线顺时针旋转 `3` 圈收拢至场地中心：
    $$r(p) = R (1 - p), \qquad \theta(p) = -\frac{\pi}{2} + 3 \cdot 2\pi p, \qquad p \in [0, 1]$$
  - 起点处以及之后每沿螺线行进 `spiral_wisp_spacing = 56 px` 生成 1 颗 `KisumeWispBullet`，播放轻柔的 `generate_fire` 音效（`-14.0 dB`），并记录其生成瞬间的径向朝外方向 `Vector2(cos(theta), sin(theta))`（默认井室约生成 20–24 颗）。
- **中心蓄力与齐射**：
  - 抵达中心后原地小幅水平抖动蓄力 `1.2s`（类似折线预警时的抖动），结束时触发**红色闪光**并同时调用所有鬼火的 `launch()`，随后原地停留 `1.2s` 进入 `IDLE`。
- **专用鬼火弹幕（`KisumeWispBullet`）**：
  - 与 `ruin_hazard.gd` 中的青色鬼火小怪完全独立，挂接 `ruin_flame.gdshader`（`use_dark_cyan = true`，`flame_bloom_boost = 4.2`，8 帧 10 FPS 动画，0.12s 从 0.35 缩放弹出至 1.05）与青色点光。
  - **蓄力态（`CHARGING`）**：`outline_enabled = false`（**无红色描边**），碰撞体禁用（**无碰撞体积、不伤人**）。
  - **发射态（`LAUNCHED`）**：`outline_enabled = true`（亮起**红色描边**作为危险标识），开启伤害框（与 [ruin_hazard.tscn](../enemies/ruin_hazard.tscn) 的 `Contact/WispHitbox` 共享对齐焰心的形状与偏移，默认 `12×14`、偏移 `(-1, 10)`；伤害 10、**不可弹反、不可拼刀**），速度从 `0` 以加速度 `420 px/s²` 平滑加速至 `300 px/s` 沿预设径向直线飞出；命中玩家、飞行满 `4.5s` 或飞出 `760 px` 后自动销毁。
  - 若 Boss 死亡或通过 `force_action()` 切招，尚未发射的蓄力鬼火会被即时清理，已发射的鬼火继续完成飞行。

### 招式 6：三连俯冲（`SWOOP_COMBO`｜二阶段）

- **状态流转**：`SWOOP_POSITION` →（`SWOOP_HOVER` → `SWOOP_FLASH` → `SWOOP_DASH` → `SWOOP_RETURN`）循环 3 次 → `IDLE`（或满足条件时直接 `STUNNED`）。
- **全程贴图**：全程使用 `barrel_roll.png`；悬停与闪光阶段静帧，就位、冲刺、返航阶段滚动。
- **悬停锚点与左右侧选择**：
  - 起手在 `45°–60°` 之间随机选取仰角；若玩家右侧距墙不足 `110 px` 且左侧更宽则选左上方，反之选右上方，两侧皆充裕时等概率随机一侧（整套 3 连期间保持同侧）。
  - 锚点距离玩家 `swoop_hover_distance = 220 px`（按场地边缘自动收缩并钳制在井室范围内）。
- **渐进追随悬停与双轴晃动（`SWOOP_HOVER`）**：
  - 悬停时长：第 1 轮默认 **`0.84s`**，第 2、3 轮默认 **`0.56s`**（均无接触伤害）。
  - 锚点每帧跟踪玩家实时位置，并在其上叠加平滑利萨如式双轴晃动：
    $$\Delta x = \pm 28 \sin(\phi), \qquad \Delta y = 18 \sin(2\phi), \qquad \dot{\phi} = 3.8$$
    （奇数轮次反转横向晃动符号，使玩家站立不动时 Boss 也会自然左右上下浮动）。
  - 采用**临界阻尼弹簧模型**追随目标点：
    $$\vec{a} = \omega^2 (\vec{p}_{\text{desired}} - \vec{p}) - 2\omega \vec{v}, \qquad \omega = 7.0, \quad |\vec{v}| \le 380\ \text{px/s}$$
    靠近目标点时平滑收敛无过冲抖动，碰到井室边界时清零对应轴速度。
- **金光闪光与减速归零（`SWOOP_FLASH`）**：
  - 持续 `swoop_flash_lead_time = 0.08s`，通过共用的 `_spawn_zigzag_flash()` 触发增强柔化金色 `MuramasaFlashVfx` 闪光（光学洛伦兹-高斯柔光晕 + 细长十字星芒 + 柔边扩散环，所有同类红/金攻击前摇闪光统一共享该柔化表现），期间无接触伤害，速度按二次衰减公式平滑降至 `Vector2.ZERO`：
    $$\vec{v}(t_{\text{rem}}) = \vec{v}_0 \cdot \left(\frac{t_{\text{rem}}}{T_{\text{flash}}}\right)^2$$
- **实时索敌三段俯冲（`SWOOP_DASH`）**：
  - 持续 `swoop_dash_duration = 0.22s`，从闪光结束位置起冲，开启全向可弹反接触伤害（伤害 10）与红色拖尾、残影；属于**金光攻击**（`ignores_dodge_invincibility = true`），无法被玩家的冲刺闪避无敌帧免疫（详见 [无敌帧系统](invincibility.md#穿透闪避无敌帧的攻击金光攻击)）。
  - **实时索敌**：冲刺过程中**每一物理帧都将贝塞尔终点更新为 `target_player.global_position`**，确保玩家移动或跳跃时依然准确命中；法向量始终依据起手侧 `_swoop_side` 固定朝向，避免玩家跨过 Boss 正下方时曲线控制点突变翻转。
  - **三次不同轨迹**（二次贝塞尔曲线 $B(t) = (1-t)^2 P_0 + 2(1-t)t P_1 + t^2 P_2$，`swoop_curve_bulge = 68 px`）：
    1. **第 1 次**：向斜向上凸的弧线（$P_1 = M + 2 \cdot 68 \cdot \hat{n}_{\text{up}}$）；
    2. **第 2 次**：向斜向下凸的弧线（$P_1 = M - 2 \cdot 68 \cdot \hat{n}_{\text{up}}$）；
    3. **第 3 次**：直线突刺（$P_1 = M$）。
  - **弹反手感**：闪光提前 `0.08s` + 俯冲 `0.22s`（总计约 `0.30s`），考虑人类反应时间，玩家在看到金光后立刻按下弹反即可精准落入完美弹反判定窗口。
- **高速线性返航（`SWOOP_RETURN`）**：
  - 冲刺结束或前两段被弹反后，立刻关闭伤害与拖尾，以 `1350 px/s` 直线返回当前悬停锚点（不造成接触伤害）。
- **特殊完美弹反僵直规则**：
  - 整套三连俯冲期间统计玩家完美弹反的段数 `_swoop_parry_count`（每段最多计 1 次）。
  - 仅当 **累计完美弹反次数 ≥ 2 且第 3 次俯冲被完美弹反** 时，Boss 立即打断返航进入 `STUNNED`（`1.0s`）；否则均不僵直，完成第 3 次返航后恢复 `IDLE`。

---

## 6. 视觉特效与材质细节

- **常驻无光红描边**：`Sprite` 子节点 `Outline`（`show_behind_parent = true`）使用 [kisume_outline_unshaded.gdshader](../assets/shaders/kisume_outline_unshaded.gdshader)，`render_mode unshaded` 确保在暗光照地牢中仍清晰可见；支持 8 邻域描边与按 `hframes / frame_index` 裁切，避免序列帧边缘串帧，且每帧与主贴图同步帧号、偏移与翻转。
- **运动残影**：在 `SLAM_RISE`、`SLAM_FALL`、`ROLL_ACTIVE`、`ROLL_WALL_BOUNCE`、`RICOCHET_ACTIVE`、`ZIGZAG_POSITION`、`ZIGZAG_DASH`、`SPIRAL_POSITION`、`SPIRAL_ORBIT`、`SWOOP_POSITION`、`SWOOP_DASH`、`SWOOP_RETURN` 共 12 个高速状态中，每隔 `0.018s` 生成 `lifetime = 0.14s`、初始不透明度 `0.78` 的红色残影（`z_index = z_index - 1`）。
- **晕眩提示**：`State.STAGGERED` 期间在木桶上方绘制金色圆环，并伴随轻微左右摇晃动画。

---

## 7. 小怪召唤系统

- **触发时机**：
  - 一阶段 `ROLL` 每次撞墙反弹：在弹射后的反方向一侧天降 1 只随机小怪（`spawn_random_minion(side)`）。
  - 二阶段 `RICOCHET` 前摇启动：调用 `spawn_phase2_wave()`，按 `p2_sword_spawn_chance`（默认 `0.5`）天降 **1 只古剑（`RUIN_SWORD`）** 或 **左右各 1 只持剑骷髅（`RUIN_SKELETON`）**。
- **数量、防堆怪与生命周期**：
  - **防堆怪上限（`is_minion_spawn_blocked()`）**：扫描场景中存活的 `enemies` 节点，若已存在 **≥ 2 只持剑骷髅**、**≥ 1 只持盾骷髅** 或 **≥ 1 只古剑**（满足其一），本次直接停止出怪。
  - 同时受 `max_active_minions = 4` 总上限限制（自动剔除已销毁或进入 `State.DEAD` 的节点）。
  - `despawn_minions_on_death = true`：Boss 死亡时自动清理所有由其召唤的小怪（连带清理不会触发红心掉落）。
  - `minion_drop_heart_on_death = true`：由琪斯美召唤的小怪在被击杀时（发出 `died` 信号），会在其受击框位置向上弹出 1 颗回复小红心 [common/heart_pickup.tscn](../common/heart_pickup.tscn)（古剑嵌入地形死亡时会沿冲刺反方向回退 `16 px` 避免卡入墙体）。
- **天降生成与穿墙落入**：
  - X 坐标在目标侧距墙 `36 px`、`68 px`、`104 px` 三个候选点中优先选择距离玩家 ≥ `48 px` 的位置；Y 坐标固定在 `min(camera_top, arena_top) - minion_sky_spawn_margin`（默认 `56 px`），确保小怪从**摄像机上方与井室顶壁之外**落下。
  - **地面实体（持剑/持盾骷髅等）**：生成时临时屏蔽地形碰撞层（`TERRAIN_MASK`）并赋予初始下落速度与垂直锁定，避免被上方墙壁/天花板挡住；下落至距地面 `36 px` 内或超过 `minion_drop_nocollide_max_time`（默认 `2.5s`）时自动恢复原始 `collision_mask` 并稳稳落地（Boss 死亡或退出场景树时也会立即恢复）。
  - **古剑（`RUIN_SWORD`）**：沿目标侧以 `minion_sword_drop_speed`（默认 `520 px/s`）从屏幕上方垂直降入场内待机锚点后接管自身 AI。
- **一阶段默认带权配置表**（配置于 `kisume_boss.tscn` 且在脚本 `_ensure_default_spawn_table()` 中兜底）：

| `KisumeSpawnEntry.MinionKind` | 对应敌人 | 默认权重 | 占比 |
| --- | --- | --- | --- |
| `RUIN_SKELETON` | 持剑骷髅 | `7.0` | 70% |
| `RUIN_SHIELD` | 持盾骷髅 | `3.0` | 30% |

此外，`KisumeSpawnEntry.MinionKind` 还支持配置 `KEDAMA_RED`（红毛玉）、`RUIN_SPIDER`（蜘蛛）、`RUIN_WISP`（青色鬼火）、`RUIN_SHIELD`（刀盾骷髅）、`RUIN_SWORD`（怨灵古剑）、`RUIN_FAIRY`（旧都妖精）以及任意 `CUSTOM_SCENE`。

---

## 8. Inspector 导出参数一览

### Boss Core / Tuck-In Reserve / Arena Bounds

| 分组 | 变量名 | 默认值 | 说明 |
| --- | --- | --- | --- |
| Boss Core | `phase2_hp_ratio` | `0.5` | 进入二阶段的锁血比例（200 HP 时为 100） |
| Boss Core | `phase_transition_duration` | `0.85s` | 转阶段无敌演出时长 |
| Boss Core | `action_cooldown` | `0.35s` | 招式间默认 `IDLE` 间隔 |
| Boss Core | `repeat_action_chance` | `0.45` | 连续出同一招的概率 / 权重系数 |
| Boss Core | `max_consecutive_same_action` | `2` | 同一招最多连续次数 |
| Boss Core | `stun_duration` | `1.0s` | 弹反成功后的晕眩时长 |
| Boss Core | `show_boss_hp_bar` | `true` | 是否显示底部 Boss 血条 |
| Boss Core | `peek_intro_texture` | `peek_intro.png` | 32 帧登场动画贴图 |
| Tuck-In Reserve | `tuck_in_duration` | `0.0s` | 缩进木桶预留动画时长（0 跳过） |
| Tuck-In Reserve | `idle_texture` / `tuck_in_texture` | `barrel.png` / `null` | 待机贴图与缩进贴图槽位 |
| Arena Bounds | `arena_rect_override` | `Rect2()` | 手动覆盖井室矩形（空则射线自动探测） |
| Arena Bounds | `max_arena_height` | `340.0` | 自动探测最大井室高度 |
| Arena Bounds | `barrel_half_extent` | `23.0` | 木桶半宽（用于边界安全余量） |

### Action 1 — Slam & Debris Wave

| 变量名 | 一阶段默认 | 二阶段默认 | 说明 |
| --- | --- | --- | --- |
| `slam_hover_height` | `176.0` | 同左 | 下砸悬停离地高度 |
| `p1 / p2_slam_windup_time` | `0.48s` | `0.32s` | 上升追踪时长 |
| `p1 / p2_slam_lock_time` | `0.18s` | `0.11s` | 悬停锁定闪光时长 |
| `p1 / p2_slam_fall_speed` | `900.0` | `1180.0` | 垂直下砸速度 |
| `p1 / p2_slam_stuck_time` | `1.0s` | `0.60s` | 砸空卡地硬直时长 |
| `p1 / p2_slam_recover_time` | `0.35s` | `0.22s` | 砸中玩家收招时长 |
| `p1 / p2_slam_track_start_speed` | `260.0` | `360.0` | 水平追踪起始速度 |
| `p1 / p2_slam_track_max_speed` | `820.0` | `1040.0` | 水平追踪最大速度 |
| `p1 / p2_slam_track_accel` | `2200.0` | `3200.0` | 水平追踪加速度 |
| `slam_track_slow_radius` | `52.0` | 同左 | 靠近目标平滑减速半径 |
| `debris_step_distance` | `32.0` | 同左 | 碎石波单步间距 |
| `p1 / p2_debris_wave_interval` | `0.14s` | `0.099s` | 碎石波推进间隔 |
| `debris_max_range_tiles` | `7.0` | 同左 | 碎石波最远格数（×32 px） |
| `debris_reflected_damage` | `5` | 同左 | 弹反碎石击中 Boss 基础伤害 |
| `debris_dr_window` | `3.0s` | 同左 | 弹反碎石动态减伤与上限统计窗口 |
| `debris_dr_decay` | `0.80` | 同左 | 窗口内每次连续命中后的动态减伤衰减系数 |
| `debris_dr_max_basic_attacks` | `2.0` | 同左 | 窗口内碎石总伤上限（相对玩家普攻伤害的倍率，默认 20） |
| `debris_parry_immunity_duration` | `0.50s` | 同左 | 玩家成功弹反碎石后获得的短期碎石专属免疫时长 |

### Action 2 — Barrel Roll / Action 3 — Ricochet

| 分组 | 变量名 | 默认值 | 说明 |
| --- | --- | --- | --- |
| Barrel Roll | `roll_windup_time` | `0.45s` | 滚动前摇 |
| Barrel Roll | `roll_start_speed` / `roll_max_speed` / `roll_acceleration` | `120.0` / `460.0` / `420.0` | 滚地初速、上限与加速度 |
| Barrel Roll | `roll_min_bounces` / `roll_max_bounces` | `2` / `3` | 随机目标弹墙次数区间 |
| Barrel Roll | `roll_max_duration` | `8.0s` | 滚动兜底最长时长 |
| Barrel Roll | `roll_bounce_up_speed` / `roll_bounce_horiz_speed` / `roll_mini_hop_speed` | `310.0` / `195.0` / `95.0` | 撞墙弹起初速、水平速度与落地小跳初速 |
| Barrel Roll | `roll_rumble_shake_intensity` / `duration` / `freq_scale` | `0.55` / `0.12s` / `0.45` | 贴地滚动持续低频小幅垂直震屏强度、刷新时长与频率倍率 |
| Barrel Roll | `roll_wall_shake_intensity` / `roll_wall_shake_duration` | `5.8` / `0.24s` | 撞墙横向中规模震屏强度与时长 |
| Ricochet | `ricochet_windup_time` | `0.40s` | 弹射前摇 |
| Ricochet | `ricochet_speed` | `520.0` | 弹射恒定速度 |
| Ricochet | `ricochet_max_bounces` / `ricochet_max_duration` | `8` / `5.0s` | 最大弹墙次数与最长时长 |
| Ricochet | `p2_ricochet_from_slam_chance` / `p2_ricochet_repeat_chance` | `0.85` / `0.25` | 历史保留项 / 二阶段弹射连发权重系数 |

### Action 4 — Zigzag Dash / Action 5 — Spiral Wisp / Action 6 — Triple Swoop Combo

| 分组 | 变量名 | 默认值 | 说明 |
| --- | --- | --- | --- |
| Zigzag Dash | `zigzag_reposition_speed` | `640.0` | 飞往顶角起点速度 |
| Zigzag Dash | `zigzag_warn_duration` / `zigzag_warn_extend_duration` | `1.2s` / `0.50s` | 预警总时长与光带射出时长 |
| Zigzag Dash | `zigzag_warning_half_width` / `flow_speed` / `energy` | `7.0` / `4.2` / `2.2` | 预警光带半宽、流动速度与发光强度 |
| Zigzag Dash | `zigzag_warning_opacity` | `0.6`（场景覆写 `1.0`） | 预警光带与光点不透明度 |
| Zigzag Dash | `zigzag_dash_speed` | `2200.0` | 沿折线高速冲刺速度 |
| Zigzag Dash | `zigzag_slope` / `zigzag_min_floor_bounces` | `6.0` / `6` | 默认斜率与最少触底折返次数 |
| Zigzag Dash | `p2_slam_weight` / `p2_ricochet_weight` / `p2_zigzag_weight` | `0.20` / `0.30` / `0.20` | 二阶段权重 |
| Spiral Wisp | `spiral_reposition_speed` | `640.0` | 飞往螺线顶部起点速度 |
| Spiral Wisp | `spiral_turns` / `spiral_duration` | `3.0` / `2.1s` | 螺线圈数与旋转总时长 |
| Spiral Wisp | `spiral_wisp_spacing` | `56.0` | 沿螺线每生成一颗鬼火的间距 |
| Spiral Wisp | `spiral_charge_duration` / `spiral_post_launch_wait` | `1.2s` / `1.2s` | 中心抖动蓄力时长 / 齐射后等待时长 |
| Spiral Wisp | `spiral_wisp_max_speed` / `spiral_wisp_accel` | `300.0` / `420.0` | 鬼火飞行上限速度与加速度 |
| Spiral Wisp | `p2_spiral_wisp_weight` | `0.20` | 二阶段权重 |
| Triple Swoop | `swoop_reposition_speed` / `swoop_hover_distance` | `720.0` / `220.0` | 飞往悬停锚点速度 / 与玩家距离 |
| Triple Swoop | `swoop_first_hover_duration` / `swoop_followup_hover_duration` | `0.84s` / `0.56s` | 第 1 次 / 第 2、3 次悬停准备时长 |
| Triple Swoop | `swoop_hover_follow_rate` / `swoop_hover_max_speed` | `7.0` / `380.0` | 临界阻尼弹簧自然频率 / 追随最大速度 |
| Triple Swoop | `swoop_hover_sway_amplitude` / `swoop_hover_sway_y_amplitude` | `28.0` / `18.0` | 悬停 X / Y 轴晃动振幅 |
| Triple Swoop | `swoop_hover_sway_speed` / `swoop_hover_sway_y_freq_ratio` | `3.8` / `2.0` | 悬停晃动角速度 / Y 轴频率倍率 |
| Triple Swoop | `swoop_flash_lead_time` | `0.08s` | 金光闪烁并减速至 0 的提前量 |
| Triple Swoop | `swoop_dash_duration` / `swoop_curve_bulge` | `0.22s` / `68.0` | 单次俯冲时长 / 曲线凸起幅度 |
| Triple Swoop | `swoop_return_speed` | `1350.0` | 线性返航速度 |
| Triple Swoop | `p2_swoop_combo_weight` | `0.22` | 二阶段权重 |

### Minion Spawning & VFX

| 分组 | 变量名 | 默认值 | 说明 |
| --- | --- | --- | --- |
| Minion Spawning | `minion_spawn_table` | 见第 7 节 | 一阶段带权小怪列表（默认 70% 持剑骷髅 / 30% 持盾骷髅） |
| Minion Spawning | `max_active_minions` / `despawn_minions_on_death` | `4` / `true` | 同时存活上限与死后清怪开关 |
| Minion Spawning | `minion_drop_heart_on_death` | `true` | 召唤小怪被击杀时掉落 1 颗 `common/heart_pickup.tscn` |
| Minion Spawning | `p2_sword_spawn_chance` | `0.5` | 二阶段刷出 1 只古剑（而非 2 只持剑骷髅）的概率 |
| Minion Spawning | `minion_sky_spawn_margin` / `minion_drop_nocollide_max_time` | `56.0` / `2.5s` | 天降生成高于镜头/顶壁的余量与临时穿墙最大保护时长 |
| Minion Spawning | `minion_sword_drop_speed` | `520.0` | 古剑从天降入场内的垂直速度 |
| VFX | `spike_bloom_strength` / `spike_retract_duration` | `0.1` / `0.05s` | 尖刺辉光强度与落地收回时长 |
| VFX | `red_outline_color` | `(1.15, 0.22, 0.18, 1.0)` | 常驻外轮廓红光颜色 |
| VFX | `slam_flash_duration` / `slam_flash_color` / `slam_flash_core_color` | `0.18s` / 红 / 高亮红白 | 不可弹反红色闪光参数 |
| VFX | `zigzag_flash_color` / `zigzag_flash_core_color` | 金 / 高亮金白 | 可弹反金色闪光参数 |
| VFX | `slam_flash_circle_radius` / `cylinder_length` / `cylinder_half_height` | `10.0` / `160.0` / `2.0` | 闪光中心圆与横向光柱尺寸 |
| VFX | `slam_flash_bloom_scale` / `bloom_alpha` / `rise_ratio` / `decay_power` | `1.0` / `0.45` / `0.18` / `1.8` | 闪光泛光与包络曲线 |
| VFX | `afterimage_interval` / `lifetime` / `opacity` / `color` | `0.018s` / `0.14s` / `0.78` / 红 | 运动残影参数 |
| VFX | `slam_trail_half_width` / `energy` / `color` | `48.0` / `3.0` / 红 | 高速拖尾参数 |

### 木桶音效映射（[autoload/sfx.gd](../autoload/sfx.gd)）

| 音效 ID | 源文件 | 触发时机 | 播放参数 |
| --- | --- | --- | --- |
| `barrel_rolling` | `assets/sfx/barrel_rolling.mp3` | `ROLL` 贴地滚动期间（`ROLL_ACTIVE`） | 循环播放；音高随滚速 `0.88–1.18` × `TimeArts` 缩放，时停自动暂停，离地/撞墙/晕眩/转阶段/死亡停止 |
| `barrel_hit_wall` | `assets/sfx/barrel_hit_wall.wav` | `ROLL` 撞墙 / `SLAM` 落地 / `RICOCHET` 弹墙 / `ZIGZAG_DASH` 拐点 | `1.0 (0 dB)` / `0.82 (+1.0 dB)` / `1.08 (-2.5 dB)` / `1.18 (-4.5 dB)` |
| `barrel_break` | `assets/sfx/barrel_break.wav` | 弹反破防晕眩 / 转入二阶段 / Boss 死亡 | `1.06 (-2.0 dB)` / `0.92 (+0.5 dB)` / `0.85 (+1.5 dB)` |
| `generate_fire` | `assets/sfx/generate_fire.wav` | `SPIRAL_WISP` 每次生成鬼火 | `-24.0 dB`（轻柔防叠音），音高 `0.94–1.12`，最小间隔 `0.04s` |
| `fire_burning` | `assets/sfx/fire_burning.wav` | 螺旋鬼火 / 怪物鬼火 / 鬼火泡常驻 | 2D 中心音源循环播放，随机相位防叠加；怪物鬼火 `-18.0 dB`、鬼火泡 `-19.0 dB`、螺旋鬼火 `-28.0 dB`（随 `TimeArts` 暂停/变速） |
| `heart_pickup` | `assets/sfx/heart_pickup.wav` | 玩家拾取转阶段红心回复生命 | `-3.0 dB`，音高 `0.96–1.05` |

---

## 9. 测试场景、调试面板与回归验证

### Boss 专用测试房（[tests/boss_test.tscn](../tests/boss_test.tscn)）

基于 [ui/main.tscn](../ui/main.tscn) 派生，预配置以下调试开关：

- `opponent_scene = res://enemies/kisume_boss.tscn`，`opponent_spawn = Vector2(160, 0)`；
- `start_invincible_mode = true`（玩家默认开启无敌，方便反复练习弹反与观察招式）；
- `remove_dummy_enemy = true`、`kedama_enabled = false`、`hide_victory_ui = false`；
- `show_boss_action_panel = true`（启用右侧 HUD 招式列表面板）。

### 右侧 HUD 招式切换面板（[ui/boss_action_panel.gd](../ui/boss_action_panel.gd)）

- 由 [ui/world.gd](../ui/world.gd) 在 `show_boss_action_panel = true` 时动态挂载至 `ScreenLayout/Columns/RightHUD/Stats` 下方（普通关卡与 `ui/main.tscn` 中默认关闭）。
- 列出全部 6 个招式按钮，实时以金色高亮与 `▶` 标记当前正在施展的招式；所有按钮设为 `FOCUS_NONE` 不抢占键盘战斗焦点。
- **鼠标点击**任意招式按钮可直接调用 `KisumeBoss.force_action()` 切入对应招式。
- **键盘 `[` / `]`**：向前 / 向后循环切换列表中的招式（支持首尾回绕，同时匹配 `keycode`、`physical_keycode` 与 Unicode，不受中文输入法干扰）。

### F3 刷怪面板（[ui/kedama_debug.gd](../ui/kedama_debug.gd)）

- 在开启 `kedama_enabled` 的战斗调试场景（如 [ui/main.tscn](../ui/main.tscn)）中按 **F3**，切换至「Boss」标签页可独立生成或清除 `0–1` 只琪斯美。

### 自动化回归测试（[tests/kisume_boss_test.gd](../tests/kisume_boss_test.gd)）

在仓库根目录运行：

```sh
godot --headless --path . --script res://tests/kisume_boss_test.gd
```

当前覆盖 14 组完整回归（共 **174 项断言**）：

1. F3 调试面板 Boss 标签页生成与清除；
2. `tests/boss_test.tscn` 场景加载、右侧招式列表高亮、按钮点击切招及 `[` / `]` 键盘循环切换；
3. 动作 1 尖刺下砸砸空卡地、左右碎石波贴地推进与可弹反性；
4. 碎石弹反后变蓝残影反飞命中 Boss 扣 5 血及安全销毁；
5. 弹反碎石动态减伤与 3 秒 2 倍普攻上限（`[5, 4, 3, 3, 2, 2, 1, 0…]`）、0 伤仍保留受击/碎裂特效、普攻不受影响、僵直下严格守上限及 3 秒后恢复；
6. 尖刺下砸无瞬移、红色闪光、加宽拖尾与残影表现；
7. 尖刺下砸命中玩家不可弹反及较短收招；
8. 动作 2 弹墙滚动 12 帧滚图、撞墙反弹小跳、对侧刷怪与完美弹反击晕；
9. 50% 锁血转阶段无敌与二阶段加速下砸；
10. 动作 3 弹射冲击双侧刷怪、斜向弹墙、普攻不打断与完美弹反击晕；
11. 动作 4 折线冲刺双趟往返、流动预警线透明度/延伸/擦除、拐点与尾端光点、金闪、拐点闪光与弹反打断；
12. 动作 5 螺旋鬼火 3 圈布阵、蓄力期无描边无碰撞、中心红闪齐射后开启红描边与不可弹反加速飞行；
13. 动作 6 三连俯冲 45°–60° 悬停渐进追随、X/Y 轴晃动、金闪减速至 0、三次曲线/直线实时追踪移动玩家必中，以及「总弹反 ≥ 2 且第 3 段弹反」才触发僵直的条件矩阵；
14. 带权小怪抽取分布与招式连续上限防重复校验。
