# 两段普攻与战斗反馈

## 当前表现与输入

- J 对应 `attack`；每次按下触发一条攻击指令。两段按 1→2→1 循环，第一段从上往下，第二段从下往上。
- 地面前摇默认 0.10 秒，角色保持起手姿势。敌人命中、主动冲刺或弹反都可取消前摇。
- 挥砍持续五拍，玩家场景默认 0.175 秒。挥砍中仍会受到伤害，非致命受击、冲刺和弹反不会打断。敌人正面防御会立刻结束命中判定和攻击动画，旧刀光按原时长淡出。
- 玩家与敌人的近战有效帧会同时检查刀刃和自身的物理碰撞箱。背面只有实际碰到身体时才会命中，刀刃仍按出招方向判定。同一刀的刀刃和身体同时碰到一个目标时，只结算一次伤害。
- 地面后摇默认 0.15 秒。第二拍结束后可预输入一次下一段，到收招结束再开始下一段前摇。收招后有 0.30 秒续段窗口，超时从第一段重新开始。
- 地面和空中普攻在缓冲、前摇、挥砍和后摇期间均沿用常规水平速度、加速度和刹车。可反向移动，已确定的出刀方向保持固定。
- 起跳和第一刀可以同一帧输入。空中普攻前摇及出刀时减小下坠加速度，沿用常规下坠速度上限。
- 每次挥砍都是新建的世界节点 `player/slash_effect.tscn`。挥砍时跟随玩家，进入下一段或结束攻击时解除跟随，留在释放位置继续淡出。它不依赖角色或下一刀的存活。
- 淡出同时降低透明度，并继续用静止剑尖替换最旧历史记录，使拖尾沿路径自然缩短。默认淡出参数为 0.2 秒；节点最多再存活 0.45 秒，让扫掠粒子显示完后自动回收。
- 每刀默认沿实际扫过的区域分布 112 个蓝白色发光 GPU 粒子，既覆盖角度变化，也覆盖刀光内外之间的区域。粒子使用世界坐标，不随玩家移动。

## 冲刺与攻击输入

冲刺用于移动。冲刺期间按 J 可在末尾窗口缓存一次攻击，等冲刺结束后出刀。

**冲刺支持八方向**（`player.gd::_get_dash_direction()`），横向和纵向同时读取：

| 输入 | 冲刺方向 |
| --- | --- |
| A / D | 左 / 右 |
| W 或空格 / S | 上 / 下 |
| A/D 与 W/S/空格组合 | 对应斜向 |
| 无方向输入 | 当前面朝方向（左 / 右） |

斜向方向归一化，总速度与轴向相同，不会获得额外距离或额外消耗。方向在冲刺开始时锁定，缓存冲刺也保存完整斜向快照。站在地面时仍移除向下分量，避免朝脚下地面冲刺；关闭地面向上冲刺时同样移除向上分量，之后重新归一化。拖尾、喷气与震屏沿冲刺方向旋转。

**冲刺反馈**（`Player` 的 Dash 分组）：

| 参数 | 默认值 | 作用 |
| --- | --- | --- |
| Dash Hitstop | 0.025 | 冲刺起手的轻顿帧，设为 0 关闭；只冻结、不缩短冲刺距离 |
| Dash Shake Intensity / Duration | 2.0 / 0.12 | 起手震屏。`Juice.shake()` 新增方向参数后，震动**只沿冲刺轴往返**，不会在另一轴上抖 |

`Juice.shake(intensity, duration, direction)`：传方向时相机只沿该轴做单轴正弦位移，不传则保持原来的双轴抖动（命中震屏仍用后者）。

**冲刺喷气**（`Player → DashJet`，脚本 `player/dash_jet.gd`）：起手时在冲刺起点建立坐标系并沿冲刺方向旋转，三层气波**各自在自己的延迟到点时出现在角色当时的位置**（不是统一从起手点冒出），所以冲刺越快、三层拉得越开，形成层次。

| 层 | 说明 |
| --- | --- |
| 三层椭圆气波 | `dash_ring.gdshader`。细椭圆环从 7 px 涨到 30 px，沿**冲刺反方向**漂移，位移用 `1-(1-t)^2.6` 缓出（先快后慢）；每层生成本身所在位置作为锚点，之后不再跟随角色 |
| 反向蓝色粒子 | 复用 `common/sweep_particles.tscn`，速度朝冲刺反方向 150–320 px/s，发射点在角色当前位置 |
| 垂直短竖线 | `dash_bar.gdshader`。细长竖条沿冲刺反方向掠过并收缩、淡出，跟随角色拖尾 |

| 参数 | 默认值 | 作用 |
| --- | --- | --- |
| Air Wave / Ring Duration | 0.3 | 单层气波存活时间 |
| Ring Start / End Radius | 7 / 30 | 气波的起止半径（像素） |
| Ring Drift | 24 | 每层沿反方向漂移的距离 |
| Ring Delay | 0.045 | 三层之间的错开间隔 |
| Ring Speed Spread | 0.35 | **三层速度差**：第 i 层在同一时间内漂移 `Ring Drift × (1 + i × 本值)`。0 = 三层同速叠在一起；0.7 左右会散成明显的扇形 |
| Dash Jet / Bar Interval | 0.022 | 竖线生成间隔 |
| Bar Length / Drift | 36 / 30 | 竖线长度与后退距离 |
| Particle Rate | 240 | 反向粒子每秒发射数 |

特效挂在 `current_scene` 下（不是角色子节点），所以气波留在起手位置、不会跟着角色跑；竖线那一层每帧跟随角色，在它身后拖尾。

### 全局顿帧 / 震屏系统（`/root/Juice`）

所有冻结与震屏都走这一个单例，调用方不需要知道暂停是怎么实现的：

```gdscript
Juice.hitstop(0.035)                        # 冻结整棵树 35 毫秒
Juice.shake(2.0, 0.12, Vector2.RIGHT)       # 沿某轴震屏
Juice.shake(1.2, 0.1)                       # 不给方向 = 双轴抖动
```

- **叠加规则**：冻结进行中再来一次请求，取两者较长的时长，不会重开也不会被缩短——冲刺的轻顿帧永远吃不掉重击的顿帧。
- **不抢暂停所有权**：若树已被菜单等外部系统暂停，`hitstop()` 直接返回 `false`，不会擅自恢复。
- **输入缓冲**（关键）：暂停期间节点的 `_physics_process` 不执行，按下的键会被吞掉。`Juice` 在**物理步的最后**（`process_physics_priority = 100`）统一采样 `attack / dash / jump`，冻结期间的按下记入缓冲区，冻结结束时通过 `actions_flushed(actions)` 一次性发出，每个动作最多一条。
  - `InputBuffer` 按顺序分发 `attack` 与 `dash`，统一进入攻击／冲刺仲裁；`Player` 仍单独处理 `jump` → `jump_buffer_timer`。
  - 之所以要「最后采样」：冲刺的轻顿帧是在玩家自己的 `_physics_process` 里触发的，同一物理步中排在后面的 `BasicAttack` 会被暂停跳过；采样点必须在它之后，否则「按下即冻结」这一帧的按键照样会丢。

**人物残影**（`Player → AfterimageTrail`）：冲刺期间按固定间隔在人物**实际位置**生成残影实例。每个残影是一个独立 `Sprite2D`，生成瞬间复制精灵的 `texture / hframes / vframes / frame / region_rect / flip_h / flip_v / offset`，再用纯色着色器 `assets/shaders/afterimage.gdshader` 丢掉原色、只保留 alpha 形状并涂成蔚蓝，随后按 `lifetime` 淡出、自我回收。

| 参数 | 默认值 | 作用 |
| --- | --- | --- |
| Enabled | true | 总开关 |
| Interval | 0.03 | 生成间隔（秒），一次 0.14 秒的冲刺约 5 个 |
| Lifetime | 0.24 | 单个残影存活时间 |
| Color | #9ED4FF | 残影色。HDR 2D 画布下实际渲染约为 **#59A9FF**，明确的蔚蓝色（偏白会糊成一片，不要调亮） |
| Max Alive | 10 | 同时存在上限，超了就不再生成 |
| Min Travel | 2 | 距上一个残影不足该像素就跳过，避免顶墙时原地叠一摞 |

残影挂在 `current_scene` 下（不是角色子节点），`z_index = 角色 - 1`，所以角色走开后残影留在原地，并且始终在角色身后、在场景之上。

## 命中反馈与白色拖尾修复

玩家实际扣命时短暂红闪，并沿来袭方向偏移精灵和震动镜头；触发 `0.2s` 短暂受击保护避免同一轮重叠攻击连续扣多条命。敌人扣命时闪白并回弹，致命命中会通过 `common/damage_reaction.gd` 在场景中短暂保留一帧淡出的受击姿势。回弹只改变画面，击退、碰撞和死亡时序仍由战斗逻辑处理。闪光时长和偏移量可在角色各自的 `Damage Feedback` 分组调整：

- `Player → Damage Feedback`：`Damage Flash Duration`（默认 `0.16s`）、`Damage Visual Recoil`（默认 `4.0px`）、`Damage Shake Intensity`（默认 `2.8px`）、`Damage Shake Duration`（默认 `0.15s`）。
- `EnemyBase → Damage Feedback`：`Hit Flash Duration`（默认 `0.14s`）、`Hit Visual Recoil`（默认 `4.0px`）。

专项检查：`--headless --path . --script res://tests/damage_feedback_test.gd`。

命中时保留红色血液喷溅、默认 192 个蓝青色发光火花／光屑和命中点十字闪光，同时加入 **0.035 秒顿帧**与 **1.2 像素、0.1 秒震屏**。

先前“左向攻击拖尾大片变白”的原因是命中时把整片刀光颜色混成白色；假人位于左侧，向左命中时尤其明显。现在刀光命中仅小幅提高原色亮度，仍保持蓝白色阶；白色闪光限制在独立的命中点效果内，不再把整条拖尾染白。图形回归直接在左右镜像、最大命中提亮下比较蓝色覆盖，并检查是否出现整片漂白。

`autoload/juice.gd` 以 `Juice` 注册为全局节点：

- `hitstop(duration)` 暂停场景树，使角色、攻击、动画和粒子一同冻结；Juice 本身使用 ALWAYS 模式按真实帧时间恢复。它不修改 Engine.time_scale，也不会解除菜单等外部系统发起的暂停。
- 暂停期间继续接收攻击事件，并转发给普攻预输入规则，防止顿帧吞掉允许窗口内的按键。
- 控制器在实际接触处停止消耗当前帧剩余的 delta，避免子步继续跑过顿帧。
- `shake(intensity, duration)` 只短暂偏移当前 Camera2D，幅度衰减，结束后精确恢复原 offset；连续命中不会无限叠加幅度。

## Inspector 调参

在 `player.tscn → BasicAttack` 调整，不在 main 的玩家实例上覆盖：

| 分组／参数 | 默认值 | 用途 |
| --- | --- | --- |
| Basic Attack / Attack Range Scale | 0.5 | 同步缩放普攻伤害判定和刀光 |
| Attack Windup | 0.10 秒 | 起手到刀光和伤害判定出现的时间 |
| Frame Duration | 0.035 秒 | 挥砍每拍的时长，共五拍 |
| Attack Recovery | 0.15 秒 | 挥砍结束后的收招时长 |
| Combo Followup Window | 0.30 秒 | 收招后的续段窗口 |
| Attack Buffer | 0.04 秒 | 第一段前摇之前的输入缓冲，冲刺可取消这次攻击 |
| Attack Data | 资源 | 伤害、空中刷新等通用战斗参数 |
| Slash / Effect Intensity | 1 | **统一特效强度**，缩放刀光亮度、折射、扫掠粒子与命中爆发；0 只保留判定 |
| Slash Scale | 0.9 | 玩家场景的基础刀光与判定尺寸，再乘以 `Attack Range Scale` |
| Slash Glow Energy | 3.2 | 刀光 HDR 发光强度 |
| Trail Fade Duration | 0.2 | 释放后的透明度淡出时间 |
| Sweep Particle Count | 112 | 每刀扫掠区域的粒子总量，可设为 0 |
| Hit Feedback / Impact Particle Count | 192 | 命中爆发粒子数量 |
| Impact Glow Energy | 5 | 命中粒子亮度 |
| Hitstop Duration | 0.035 | 命中顿帧时长，设为 0 可关闭 |
| Hit Shake Intensity | 1.2 | 细微震屏的像素幅度，设为 0 可关闭 |
| Hit Shake Duration | 0.1 | 震屏持续时间 |

`assets/vfx/combat_palette.tres` 控制普攻刀光和扫掠粒子的蓝白色阶。

项目已开启 HDR 2D，`main.tscn → WorldEnvironment → Environment → Glow` 控制 Bloom 后处理。命中点白光和刀光使用各自的材质，调整其中一个不影响另一个的色彩。

## 参考轨迹与 Godot 适配

运动和拖尾参考用户提供的 `C:/Users/Cyrilly/Documents/My Games/Terraria/tModLoader/ModReader/MEAC` 中普通模式 TerraBlade 第一挥：

| 参考源码 | 保留内容 |
| --- | --- |
| `MEAC.Projectiles.MeleeProj.Vanilla.HardMode/TerraBlade.cs:479–512` | 有效挥砍部分：每次 AI 更新旋转 0.35 弧度，半径参数 120、倾角 -0.8 |
| `MEAC/Helper.cs:565–577,742–765` | FNA 行向量旋转、500 单位视距的三维透视投影 |
| `MEAC.Projectiles.MeleeProj/MeleeProj.cs:183–298,492–558` | 30 条历史的内外顶点条带，内顶点为剑长 15%，外顶点为剑尖 |
| `Effects/KnifeLight.fx` 的 Trail pass | 形状图 × 色阶图(shape.r×weight) × weight，非预乘 alpha |

Terraria 为 60 Hz，但近战弹幕 `extraUpdates=1`，基础 AI 为 120 Hz。`TerraBladeSwing` 保留完整原始轨迹用于数值对照；实际刀光跳过准备，仅播放原第 21–41 次更新，共 21 个采样，默认 21/120 = 0.175 秒。`AnimationPlayer` 接收 delta，控制器处理被跨过的每个采样点，30／60／144 Hz 下的快速挥砍也不会遗漏中间命中。

Godot 用等价索引三角形绘制 FNA TriangleStrip；年龄和径向权重先在顶点计算，再作为 varying 插值。参考着色公式完成运算后转为 HDR 2D 线性颜色，发光强度为独立倍率。每刀新建独立 ShaderMaterial，下一刀不会覆盖旧拖尾的材质或淡出状态。

贴图位于 `assets/vfx/meac/`：`knife1.png`、`color_tera.png` 为实际使用的形状图和色阶图，已与用户提供的文件核对 SHA-256。此前复制的 `terra_blade.png` 保留作参考，运行时不再加载或显示。旧的固定圆弧、噪声消散和剑身渲染均不参与当前效果。

## 通用判定与测试假人

Hitbox 沿挥砍线段的 10%–100% 移动，Godot 用默认宽 22.5 的胶囊形模拟粗线段，尺寸随 Slash Scale 缩放。只在有效挥砍期间启用，每刀对同一目标只结算一次。拖尾进入淡出后完全没有伤害；被拼刀或弹反取消的攻击在后续采样中仍保持取消。空中普攻命中恢复冲刺资源并提供向上反弹，水平和上挑默认 110 px/s，下劈默认 245 px/s。反弹保留横向速度和更强的上升惯性，敌人施加的反冲优先。

`common/` 提供 AttackData、Hitbox、Hurtbox，仲裁顺序为弹反、拼刀、伤害。`EnemyBase` 提供血量、击退、死亡、弹反后 1.2 秒硬直及硬直期间 1.5 倍承伤。左侧地面的 `DummyEnemy` 无限存活、没有移动或击退；正面受击播放第 6–11 帧，背面播放第 1–5 帧，再次命中重播相应起始帧，结束保持第 1 帧。

## 验证

在仓库根目录运行战斗回归。

```sh
godot --headless --path . --script res://tests/combat_test.gd
```

`tests/basic_attack_phase_test.gd` 使用实际玩家与刀盾骷髅场景，覆盖攻击中按正常速度移动、后撤朝向、地面上挑、前摇取消、挥砍中受击、格挡后停止攻击动画，以及普通连段的循环。`tests/dash_chain_frame_test.gd` 验证末尾冲刺预输入等到收招后才执行。轨迹参考记录可用 `.\tests\generate_meac_reference.ps1` 重新生成。

图形模式可检查刀光、喷气和粒子的实际渲染。

```sh
godot --path . --script res://tests/combat_vfx_preview.gd
```

`.godot/vfx_previews/slash_progression.png` 展示从挥出到停手淡出的过程；`afterimages.png` 是冲刺残影逐帧生长的四帧，`dash_jet.png` 是冲刺喷气（气波 + 粒子 + 竖线）的四帧；`color_left.png`、`color_right.png` 是最大命中提亮的左右镜像对照；其余截图展示实际命中、路径粒子、角色移动后留在原地的拖尾和最终回收。


## 三段双刀普攻的历史实现

三段普攻曾按 1→2→3→1 循环。第三段曾使用两个独立实例，从高处沿相反斜度向角色前方劈下，形成斜向 X。当前普通连段只循环前两段。

`BasicAttack → Combo Followup Window` 默认 **0.3 秒**，用于完整动作结束后的连段保持窗口。运行 `--headless --path . --script res://tests/combat_test.gd` 可验证当前连段和保持窗口。


## 共轴旋转双飞刀（独立测试）

旧第三段保留为独立测试可触发的 `FlyingKnives` 实体。两把刀相差 180°，共享物理轴心、飞行状态、命中间隔和目标去重表，各自拥有刀刃、拖尾与 Hitbox。

旋转攻击参考 MEAC `ChlorophytePartisan.cs` 的 `attackType == 100`：每次 AI 更新旋转 0.41 弧度，基础 AI 120 Hz，`Vector2Elipse2(140, rotation, -1.2, 0, 1000)`；拖尾容量 20，长柄内沿为 30%，透明度权重为 factor×1.1。第二份视觉与伤害胶囊均在投影前额外增加 PI 相位，命中间隔仍为共享的 15 次 AI 更新。绘制仍使用统一蓝白色调色盘。

飞行按用户指定的规则：目标在投出位置前方半屏（按当前视口宽度和 Camera2D.zoom 换算世界距离），出程以 cubic-out 先快后慢；到点停留，再以固定速度朝玩家当前位置回收。出程使用真实扫掠物理碰撞，撞墙后在实际碰撞位置进入原地旋转阶段，重新按 `Knife Hold Duration` 计时，结束后才回收；期间保留旋转伤害、路径粒子与刀尖闪光。回收阶段穿过地形，避免武器被墙卡住导致永久锁攻。命中敌人保留血液、命中粒子、顿帧和震屏，不更改飞行状态，也不修改玩家速度与空中动作资源。

`BasicAttack → Flying Knife Finisher`：`Knife Hold Duration` 默认 **0.1s**，可直接在 Inspector 调整；`Knife Outbound Duration` 默认 0.32s；`Knife Return Speed` 默认 1600 世界单位/秒；`Knife Scale` 默认 0.35。先前 X 形第三段说明已由本节替代，前两段与 0.3s 连段窗口保留。

专项检查：`--headless --path . --script res://tests/flying_knives_test.gd`；图形预览：`--path . --script res://tests/flying_knives_preview.gd`。


### 扭曲增强与旋转双刀

保持所有已暴露扭曲参数的范围及场景配置不变，共用扭曲着色器在内部对位移乘以 2.8，并扩展横向／历史采样的有效遮罩。普攻使用此增强。旋转双刀按各自 20 条历史构造覆盖轴心至刀锋外缘的折射网格，位于发光刀光下方；两份网格共用原有 `Distortion Strength × Effect Intensity`，不会增加伤害实体。折射时钟按旋转采样推进，顿帧期间同步冻结，回收后的残留扭曲随刀光淡出并一同回收。

### 冲刺末尾攻击预输入

冲刺结束前可通过 `autoload/input_buffer.tscn → Preinput Window` 缓存一次攻击，设为 0 关闭。冲刺结束后直接进入普攻前摇，跳过 `Attack Buffer`。冲刺初段按键在窗口外会忽略。窗口与缓存有效期均按游戏时间计算，顿帧期间暂停计时。

专项检查：`--headless --path . --script res://tests/dash_attack_buffer_test.gd`。

### 双向预输入与连段 offset

`InputBuffer` 是全局 Autoload，按角色维护有序队列，最多保存一条冲刺及其后的一条攻击，重复按键不刷新有效期。挥砍末尾同一个 **Preinput Window** 内输入冲刺，在收招结束后按保存的方向执行。冲刺资源不足时，指令超时后连同其依赖攻击丢弃。

缓存冲刺携带 `combo_offset`。例如在第一段末尾先按冲刺再按攻击，会执行「第一段完整挥砍与收招 → 普通冲刺 → 第二段」。第二段以相同方式接回第一段。冲刺期间暂停续段计时。

专项检查：`--headless --path . --script res://tests/cross_input_buffer_test.gd`。

挥砍结束时停止伤害判定，刀光独立淡出。最后一拍的已缓存动作在收招结束后执行。

衔接帧专项检查：`--headless --path . --script res://tests/dash_chain_frame_test.gd`。

### 飞刀前置生成与双刀判定

生成轴心移到角色躯干前方 `max(12, 地形碰撞半径 + 2)` 世界单位，左右镜像；偏移随 `Knife Scale` 增大，确保背部贴墙时生成的地形碰撞圆不会嵌入身后的墙。保留原有地形检测尺寸、飞行距离与返回玩家躯干的规则；撞前方墙时先原地旋转停留，再回收。

两个独立胶囊分别按 `project_vector(spin_angle + i × PI)` 更新位置、朝向和长度，覆盖两把实际刀刃；共用一份受击目标记录，每 15 个 AI 采样清空一次，同一轮两箱同时扫中不会重复伤害。回收时同时关闭两箱。

专项检查：`--headless --path . --script res://tests/knife_dual_hitbox_test.gd`（双向背贴墙、多尺寸、第二刀单独命中、重叠去重与回收关闭）。

### 导出参数清理

`AttackData` 删除了 `hitstop_duration`、`shake_intensity` 和 `rage_gain`。命中顿帧由 `BasicAttack.hitstop_duration` 调整，命中震屏由 `BasicAttack.hit_shake_intensity` / `hit_shake_duration` 调整。早期接口可查阅 [Game Jam 策划归档](archive/game-jam-plan.md)。

其余导出变量仍用于运行逻辑或动画轨道；旧 X 斩参数此前已不再导出。当前场景、资源没有上述三个已删除字段的序列化残留。

### 前两段普攻统一尺寸

`BasicAttack → Slash → Slash Scale` 为第一、二段共用的基础尺寸，最终乘以 `Attack Range Scale`。刀光、扰动、路径粒子和伤害胶囊使用同一个倍率。每刀记录生成时的尺寸，旧拖尾淡出不受下一刀调参影响。

专项检查：`--headless --path . --script res://tests/basic_attack_size_test.gd`，包含左右朝向、两段攻击、网格与判定等比例缩放，以及真实物理查询验证扩大的攻击范围。

### 空中上下普攻与方向预输入

地面或空中按住上移动键（W）再攻击可触发上挑，空中按住下移动键（S）再攻击可触发下劈。两者均可同时按 A／D 横移。地面按住 S 时仍使出水平普攻。出刀方向在接受攻击输入时锁定。竖向攻击重复第一段，切回水平攻击也从第一段开始。第二拍结束后可预输入攻击，待收招结束再执行。

`Player → Air Control` 可调整空中加速、松键减速和出刀时的操控与下落速度。`BasicAttack → Air Attack` 可调整空中前后摇倍率及命中反弹。空中前摇和后摇默认是地面的 55%，挥刀伤害窗口沿用五拍。

上下刀光与水平第一段保持相同的局部起手角度和各采样半径，竖向轨迹逐步减少旋转，让收刀角度与起手角度关于攻击轴对称。当前起手约为局部 **-117°**，收刀约 **+117°**，总计比水平少扫约 **42°**。刀光网格、扰动、粒子与伤害判定使用同一修正轨迹，围绕同一个躯干中心旋转。四方向共用 `BasicAttack → Slash → Slash Scale`，不存在竖向额外尺寸倍率。

所有攻击缓冲都保存按键时的方向，包括出刀前缓冲、连段预输入、冲刺后攻击及顿帧输入。冲刺期间预输入攻击时，优先采用当时的移动方向；没有移动方向时继承本次冲刺方向。比如向下冲刺时按住右再按攻击，冲刺结束后向右出刀；不按移动键则向下出刀。之后松键、转向或顿帧解冻均不覆盖已接受的方向。

专项检查：`--headless --path . --script res://tests/directional_attack_test.gd`，覆盖单段重复、地空条件、水平优先、四向尺寸、收尾角度、方向快照与实际顿帧输入。

`BasicAttack → Vertical Attack → Vertical Attack Interval` 控制上下普攻之间的额外间隔，默认 **0.1 秒**，从上一段竖向挥砍结束后开始计时，与收招并行。两段计时都结束后，预输入才开始下一段前摇。上下方向共用该间隔，顿帧期间暂停计时。

间隔专项检查：`--headless --path . --script res://tests/vertical_attack_interval_test.gd`，覆盖边界、刷键、方向保持、30／60／144 帧率、可调间隔及其他动作衔接。

### 旋转飞刀路径粒子与刀尖闪光

出程、停留与回程期间，双刀沿各自相差半周的旋转轨迹持续散出蓝白 GPU 粒子，采样位置覆盖刀刃外段，并在两个旋转采样及飞行位置之间插值，避免快速飞行时只在少数点堆积。发射速率按 120 Hz 游戏采样累积预算结算，粒子大小与速度随 `Knife Scale` 同步调整，仍使用共用蓝白调色盘。世界空间粒子在飞刀回收后继续存活 0.36 秒，并自动清理；顿帧时一起暂停。

两把刀的刀尖分别叠加交叉星芒和柔光晕，参考 MEAC 的 `LightStar` 与 `BloomLight`，采用直接复制的 `Images/LightPoint.png`、`Images/LightPoint2.png`。闪光跟随透视投影后的实际刀尖位置，具有轻微脉动，以中等强度的加法泛光柔化刀光材质裁断边缘，不修改原有旋转轨迹、飞行、碰撞、共享命中间隔或命中反馈。

`BasicAttack → Flying Knife Finisher` 新增 `Knife Sweep Particle Rate`（双刀合计每秒粒子数，默认 480）与 `Knife Tip Glow Energy`（刀尖闪光亮度，默认 2.2）。二者也受 `Effect Intensity` 控制，设为零可分别关闭。

飞刀路径粒子宽度收窄至原来的 55%，长度保持不变；切向与径向合成后的初速度统一提高到原来的 1.8 倍，再按 `Knife Scale` 缩放。共用粒子着色器的宽度参数默认仍为 1，仅飞刀材质覆盖为 0.55。

逻辑检查：`--headless --path . --script res://tests/knife_vfx_test.gd`，覆盖三种帧率、刀尖跟随、总强度关闭和粒子回收。实际渲染检查：`--path . --script res://tests/knife_vfx_preview.gd`，输出 `.godot/knife_vfx_full.png` 及关闭星芒／粒子的同姿态对照，验证两者均确实出现在画面中。

### 逐节点泛光控制

角色 `Player/Sprite/BloomControl` 默认关闭 `Bloom Enabled`。控制器在角色原有材质和光照计算完成后，使用独立合成组限制超过普通白色的 HDR 能量；白色服装保持正常亮度，不再作为泛光光源。描边、动画、受击染色、精灵路径和物理节点不改动。该控制器只作用于身体精灵，刀光、残影、粒子、灯光和命中闪光继续按原设置渲染。

对其他节点使用同一方法：在要控制的 `Sprite2D`、`MeshInstance2D`、粒子或视觉容器节点下添加一个 `BloomControl` 节点（或普通 `Node` 挂载 `common/bloom_control.gd`），然后在检查器切换 **Bloom Enabled**。默认开启且强度为 1，此时不添加合成步骤；关闭或调整强度时控制目标及其绘制子节点。`Target` 留空代表控制父节点，也可指定其他绘制节点。推荐单独控制身体或具体特效，避免把整套攻击放进同一个关闭泛光的容器。运行时可直接设置 `$Sprite/BloomControl.bloom_enabled = false`，重新设为 `true` 即恢复保存的强度，强度为 1 时恢复原渲染路径。

`Bloom Strength` 提供逐节点强度滑块，范围 0–2、默认 1：0 表示不产生自身泛光，1 保持原效果，0.1–0.3 适合受光后仅微弱泛光的物体，大于 1 增强。需保持 `Bloom Enabled` 开启，关闭开关会覆盖强度设置，但保留滑块值以便重新开启。只有开关开启且强度为 1 时完全沿用原始渲染路径，其余值使用独立合成材质。强度调节不创造自发光，只压缩或增强光照后超过泛光阈值的高光余量，普通低亮颜色保持不变；具体光晕亮度也受全局阈值和滤波影响，并非严格的线性百分比。

组件会自动跟随所在视口的 `glow_hdr_threshold`，围绕该阈值调节高光余量，避免低强度稍微一调就完全掉到阈值下。`tests/normal-map-test.tscn` 中的 `Props/TallVase`、`Props/RoundPot`、`Props/TwinPots` 各自添加了组件，强度为 0.2，可独立调整；测试场景也改用 `glow_bloom = 0` 的 HDR 阈值策略。法线贴图和火把照明保持，角色自身泛光仍关闭。

全局 `WorldEnvironment` 保留 `glow_enabled = true`、HDR 阈值 1.2 和原有泛光强度，将 `glow_bloom` 调为 0，避免普通低于阈值的贴图也被强制泛光；攻击特效使用大于 1 的 HDR 能量，仍正常发光。其他场景若复用该组件，也应采用同样的 HDR 阈值策略。关闭节点自身发光不会屏蔽周围特效已经产生的自然光晕覆盖。

检查：`tests/bloom_control_test.gd` 验证默认行为、独立开关、材质与动画路径、绘制顺序及重挂节点；`tests/bloom_control_preview.gd` 用真实渲染比较开关状态，并确认关闭后白色亮度保持 1.0、周围不再产生自身光晕，输出 `.godot/bloom_control_preview.png`。


### 近战小怪攻击视觉更新

普通近战与继承其逻辑的遗迹近战敌人，使用独立的 `enemy_attack_vfx.gd` 和 `enemy_attack_trail.gd` 绘制攻击。前摇出现逐渐增强的交叉星芒，挥砍采用 MEAC `MeleeProj.DrawTrail` 的历史顶点条带思路，复用 `Knife1.png` 与现有刀光着色器，改用暖色渐变以区分玩家。参考 `LightStar.cs` 的交叉亮条；刀刃经过区域生成细长 GPU 碎光，停手后刀光独立淡出，粒子保留至生命周期结束。

视觉轨迹按现有攻击矩形的长宽构造前向扁椭圆，左右镜像，上挑随攻击方向旋转；不改动追击、前摇、伤害窗口、范围、恢复时间或弹反规则。被弹反或取消时停止补画轨迹并从当前姿态淡出。旧的攻击圆弧绘制已移除，生命条、硬直提示与遗迹敌人的翅膀／盾牌保留。

逻辑检查：`tests/enemy_attack_vfx_test.gd`；实际渲染预览：`tests/enemy_attack_vfx_preview.gd`，输出 `.godot/enemy_attack_vfx.png`。


### 八方向冲刺更新

当前八方向输入规则替代前文历史检查中“不产生斜向”的旧要求。支持上下左右及四个斜向，斜向归一化保证冲刺速度和时间消耗不变；空格与横向键也能组合斜上冲刺。未调整冲刺槽、最短启动时间、持续冲刺、命中中断或攻击窗口。专项检查 `tests/eight_way_dash_test.gd` 覆盖八向输入、总速度、冲刺期间的攻击输入、松键后的方向缓存与无输入朝向。


### 玩家防御取消，敌人防御保留

玩家移除 L 键持续防御、防御弧线和方向格挡逻辑，保留 I 键现有弹反窗口、冷却与成功反馈，不增加第二套重复弹反。旧都妖精的远程剑气已改为红色且不可弹反；其余不可防御、不可弹反的攻击保持原规则。废弃的 `AttackData.is_blockable` 已删除。

盾牌怪仍使用正面方向防御，背面与硬直破绽保持，不改成敌方弹反。玩家普攻或双飞刀被防住时，立即取消攻击、关闭伤害判定并清理连段／预输入；双飞刀同时关闭两箱并解除投掷锁。

专项检查：`tests/enemy_guard_interrupt_test.gd`；相关回归：`tests/ruins_test.gd`、`tests/multi_parry_test.gd`。

---

## 弹反、反击与时能技能（Time Arts）

### 弹反与强化反击（Parry & Riposte）

- 按 `I`（`parry`）开启弹反窗口（`Player → Defense → Parry Window`，默认 `0.18s`），冷却 `Parry Cooldown` 默认 `0.6s`；若正处于普攻前摇会先取消前摇，挥砍中不可触发。
- 弹反成功时：
  - 播放 `common/parry_success.gd` 特效，触发 `0.09s` 全局顿帧与 `3.0px / 0.12s` 震屏；
  - 立即重置弹反冷却，获得 `15` 点时能，并激活一次**强化反击（`riposte_ready`）**；
  - 下一次普攻切换至金色反击调色盘（`assets/vfx/riposte_palette.tres`），刀光与判定尺寸额外乘以 `BasicAttack → Parry Riposte → Riposte Scale Multiplier`（默认 `1.6`）。

### 时能三技（`Player → TimeArts`，`player/time_arts.gd`）

时能上限 `100`（开局默认满 `100`），通过弹反（`+15`）与击杀敌人（`+10`）恢复，支持顿帧期间按键缓冲：

| 按键 / Action | 技能名称 | 消耗 | 前摇 | 效果说明 |
| --- | --- | --- | --- | --- |
| `E` / `suspend_knives` | **离剑之见** | `20` 时能 | `0.15s` | 在角色身后 `90°` 扇区展开 3 把悬停飞刀（`player/suspended_knife.gd`），经历展开→回拉瞄准→闪光→高速突刺（`1180 px/s`）。自动锁定最近存活敌人（无目标时瞄准面朝方向 `1.5` 格），可穿地形，同批飞刀共用目标去重表；场上已有飞刀时不可重复释放。 |
| `Q` / `time_step` | **停时瞬步** | `0.3s` 冲刺槽 | `0.10s` | 沿当前八向冲刺方向连续碰撞瞬移 `112 px`（遇障提前停下），清空速度并在起止点播放离场/到达像素特效；普攻挥砍或存在待出刀缓冲时不可释放，地面不允许向下瞬步。 |
| `F` / `private_square` | **个人空间** | `60` 时能 | `0.22s` | 以施法点为中心展开半径 `168 px`、持续 `2.0s` 的时缓领域，区域内敌人移动、攻击计时与动画流速降为 `0.35x`。 |

专项检查：`--headless --path . --script res://tests/time_arts_test.gd`、`tests/multi_parry_test.gd`。

---

## 踩踏机制与现有敌人体系

### 空中踩踏（Stomp）

角色下落经过白色毛玉、翻滚毛玉、青色鬼火或巨大鬼火泡的顶部时，会自动踩踏弹起并中断当前冲刺。基础向上速度为 `235 px/s`，巨大鬼火泡提供两倍弹力。

### 毛玉系列（`enemies/kedama.tscn`、`enemies/kedama.gd`）

共 4 种变体，均受单次有效攻击即死。红色和翻滚毛玉使用 `enemies/air_navigator.gd` 做空中绕障，跨远距离时扩大总搜索预算，维持分帧计算。

| 变体 | 行为与交互特点 |
| --- | --- |
| **白色毛玉**（`WHITE`） | 悬停巡逻，无接触伤害，**可踩踏**。 |
| **带刺毛玉**（`SPIKED`） | 悬停巡逻，带接触伤害，顶部有尖刺**不可踩踏**。 |
| **红色毛玉**（`RED`） | 在 `280 px` 内发现玩家后持续追击，支持空中绕路与跳跃突袭，带接触伤害。 |
| **翻滚毛玉**（`ROLLING`） | 警戒范围 `280 px`，激活后持续追击，可滚地冲撞或起飞绕障。带接触伤害，**可踩踏**，且滚动移动期间可被玩家**弹反并直接击杀**。 |

长距离验证使用 `--headless --fixed-fps 60 --path . --script res://tests/kedama_test.gd` 和 `res://tests/kedama_level_pursuit_test.gd`，覆盖交错平台及第一关的上下层往返。

专项检查：`--headless --path . --script res://tests/kedama_test.gd`。

### 旧都小怪系列（`enemies/ruin_*.gd`）

| 场景 / 变体 | 行为与交互特点 |
| --- | --- |
| **黑谷山女的小蜘蛛**（`ruin_hazard.gd` / `SPIDER`） | `184 px` 内警戒，超过 `224 px` 后恢复巡逻。可以短距离追踪同层玩家，遇悬崖会停下。玩家靠近蛛丝高度时，蜘蛛停步并锁定朝向，前摇 `0.28s` 后向前方第一面墙单向吐丝。玩家触丝会被定身 `0.28s`。本体带接触伤。 |
| **青色鬼火**（`ruin_hazard.gd` / `WISP`） | 空中漂浮、免疫武器伤害、带接触伤。踩踏可驱散鬼火并获得基础弹跳。鬼火也会在 `wisp_lifetime`（默认 `8.0s`）后自动消散。 |
| **巨大鬼火泡**（`ruin_hazard.gd` / `BUBBLE`） | 缓慢漂浮、**无接触伤**；受击破碎并对攻击者施加 `465 px/s` 反冲，**踩踏可获得 `2.0x` 高弹跳**。 |
| **持刀骷髅**（`ruin_fighter.gd` / `SKELETON`） | 继承近战怪寻路与攻击 VFX，使用突刺斩（`RUSH`），可被弹反并打落武器进入硬直。 |
| **刀盾骷髅**（`ruin_fighter.gd` / `SHIELD`） | 正面持盾格挡玩家普攻和飞刀，命中盾牌会立即打断玩家攻击。支持上挑（`UPPERCUT`），可从背面攻击或弹反破防，破防后掉落武器并解除盾防。 |
| **旧都妖精**（`ruin_fighter.gd` / `FAIRY`） | 较大体型近战精英（3 格生命），手持狼牙棒；使用专属 A* 飞行寻路（`enemies/fairy_astar_navigator.gd`，支持双缓冲突进、贴墙/低矮角落攻击范围终点与 `show_navigation_path` 路径绘制），具备振翅飞行追击（高差、绕障或中远距离主动升空，下落时羽翼缓降滑翔）、悬崖边空中悬停出招与完整 8 帧飞行振翅动画；交替使用**重砸**（`HEAVY`，金光蓄力闪光、可弹反，弹反成功后狼牙棒回弹砸晕自己）、**蓄力横扫**（`SWEEP`，红光低姿后蓄不可弹反，同时放出**不可弹反**的红色月牙剑气 `enemies/ruin_wave.gd`）与**快速对空上挑**（`UPPERCUT`，极短前摇、无大预警闪光）。 |
| **怨灵附体的古剑**（`ruin_sword.gd`） | 本体无敌，巡航逼近后蓄力平刺（**金光攻击**，`ignores_dodge_invincibility = true`，无法被冲刺闪避无敌帧免疫，详见 [无敌帧系统](invincibility.md#穿透闪避无敌帧的攻击金光攻击)）；**首次弹反**后震退并悬停玩家头顶竖直下劈，**二次弹反**后化作高速反击飞剑伤害沿途敌人，最终插墙消散。 |

基础近战怪默认在 `512 px` 内进入追击、超过 `640 px` 后脱战；持刀骷髅、刀盾骷髅和旧都妖精同样在 `512 px` 内进入追击，接战后持续追击至距玩家三屏（`_three_screens_away()`）才脱战并清除路线。两个基础距离可在 Inspector 的 Navigation 分组调整。

专项检查：`--headless --path . --script res://tests/ruins_test.gd`、`tests/enemy_navigation_test.gd`。

### 刷怪调试面板（`ui/kedama_debug.tscn`）

在开启 `kedama_enabled` 的世界场景（如 `ui/main.tscn`）中按 **`F3`** 可打开或关闭调试面板，打开时暂停场景。面板包含「毛玉」「旧都小怪」「测试敌人」三页，可调整生成数量和鬼火存活时间，并通过快捷按钮生成旧都小怪各 1 只。

从选关界面进入的三关以底层木门为终点。到达后显示关卡完成，按 `R` 重开或按 `Esc` 返回选关。关卡途中也可以按 `Esc` 返回，若刷怪面板已打开，第一次按键会先关闭面板。
