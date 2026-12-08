# 两段普攻与战斗反馈

## 当前表现与输入

- J 对应 `attack`；每次按下触发一条攻击指令。两段按 1→2→1 循环，第一段从上往下，第二段从下往上。
- 无攻击前摇，不渲染泰拉之刃剑身；直接从参考轨迹的第一个有效挥砍姿势开始，只显示刀光和粒子。
- 保留五个时序节拍：前两拍内重复按键忽略，第二拍结束后可缓存一次攻击，第五拍开始接下一段。完整一刀默认 0.175 秒（每拍 0.035 秒）。
- 完整动作结束后，默认仍有 0.1 秒续段窗口。超时从第一段重新开始；没有独立的收尾冷却。
- 每次挥砍都是新建的世界节点 `player/slash_effect.tscn`。挥砍时跟随玩家，进入下一段或结束攻击时解除跟随，留在释放位置继续淡出。它不依赖角色或下一刀的存活。
- 淡出同时降低透明度，并继续用静止剑尖替换最旧历史记录，使拖尾沿路径自然缩短。默认淡出参数为 0.2 秒；节点最多再存活 0.45 秒，让扫掠粒子显示完后自动回收。
- 每刀默认沿实际扫过的区域分布 112 个蓝白色发光 GPU 粒子，既覆盖角度变化，也覆盖刀光内外之间的区域。粒子使用世界坐标，不随玩家移动。

## 突刺：冲刺攻击与输入仲裁

只有在**冲刺的最初几帧**按 J 才会触发突刺；冲刺走过窗口后再按攻击不会有任何动作。冲刺距离由 `Player` 的 `Dash Speed × Dash Duration` 决定，突刺不会延长它：`DashThrust` 只读取冲刺方向和剩余计时，不改写 `dash_timer`、`velocity` 或冲刺资源。

**冲刺方向是四向的**（`player.gd::_get_dash_direction()`），优先级从高到低：

| 输入 | 冲刺方向 |
| --- | --- |
| 按住 A 或 D（无论是否同时按 W/S/空格） | 左 / 右 |
| 无 A/D，按住 W 或空格 | 上 |
| 无 A/D，按住 S | 下 |
| 什么都不按 | 当前面朝方向（左 / 右） |

斜向冲刺被刻意移除：斜下冲刺落地后会保留横向速度，表现为在地面上"滑行"而不是冲刺。四向冲刺每帧只有一个轴上有速度，落地即停。站在地面上按下 S 时无法朝地面里冲，仍沿用旧规则——丢掉向下的分量，改为面朝方向的水平冲刺。

**冲刺反馈**（`Player` 的 Dash 分组）：

| 参数 | 默认值 | 作用 |
| --- | --- | --- |
| Dash Hitstop | 0.025 | 冲刺起手的轻顿帧，设为 0 关闭；只冻结、不缩短冲刺距离 |
| Dash Shake Intensity / Duration | 2.0 / 0.12 | 起手震屏。`Juice.shake()` 新增方向参数后，震动**只沿冲刺轴往返**，不会在另一轴上抖 |

`Juice.shake(intensity, duration, direction)`：传方向时相机只沿该轴做单轴正弦位移，不传则保持原来的双轴抖动（命中震屏仍用后者）。

**冲刺喷气**（`Player → DashJet`，脚本 `player/dash_jet.gd`）：起手时在冲刺起点建立坐标系并沿冲刺方向旋转，三层气波**各自在自己的延迟到点时出现在角色当时的位置**（不是统一从起手点冒出），所以冲刺越快、三层拉得越开，形成层次。

| 层 | 冲刺 | 冲刺攻击 | 说明 |
| --- | --- | --- | --- |
| 三层椭圆气波 | ✓ | ✓ | `dash_ring.gdshader`。细椭圆环从 7 px 涨到 30 px，沿**冲刺反方向**漂移，位移用 `1-(1-t)^2.6` 缓出（先快后慢）；每层生成本身所在位置作为锚点，之后不再跟随角色 |
| 反向蓝色粒子 | ✓ | ✗ | 复用 `common/sweep_particles.tscn`，速度朝冲刺反方向 150–320 px/s，发射点在角色当前位置 |
| 垂直短竖线 | ✓ | ✗ | `dash_bar.gdshader`。细长竖条沿冲刺反方向掠过并收缩、淡出，跟随角色拖尾 |

冲刺攻击不再叠这两层，因为它自己的前刺刀光已经占满了那片空间。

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
  - `BasicAttack` 收到 `attack` → `request_attack()`；`Player` 收到 `dash` → `dash_buffer_timer`、`jump` → `jump_buffer_timer`，在下一个活动帧正常触发。
  - 之所以要「最后采样」：冲刺的轻顿帧是在玩家自己的 `_physics_process` 里触发的，同一物理步中排在后面的 `BasicAttack` 会被暂停跳过；采样点必须在它之后，否则「按下即冻结」这一帧的按键照样会丢。
  - 这是「同帧按攻击 + 冲刺却只出普通冲刺」的根因修复。回归用例 `_test_dash_thrust_through_hitstop` 用真实输入覆盖了这条路径。

**人物残影**（`Player → AfterimageTrail`）：冲刺期间（突刺发生在冲刺内，因此同样有残影）按固定间隔在人物**实际位置**生成残影实例。每个残影是一个独立 `Sprite2D`，生成瞬间复制精灵的 `texture / hframes / vframes / frame / region_rect / flip_h / flip_v / offset`，再用纯色着色器 `assets/shaders/afterimage.gdshader` 丢掉原色、只保留 alpha 形状并涂成蔚蓝，随后按 `lifetime` 淡出、自我回收。

| 参数 | 默认值 | 作用 |
| --- | --- | --- |
| Enabled | true | 总开关 |
| Interval | 0.03 | 生成间隔（秒），一次 0.14 秒的冲刺约 5 个 |
| Lifetime | 0.24 | 单个残影存活时间 |
| Color | #9ED4FF | 残影色。HDR 2D 画布下实际渲染约为 **#59A9FF**，明确的蔚蓝色（偏白会糊成一片，不要调亮） |
| Max Alive | 10 | 同时存在上限，超了就不再生成 |
| Min Travel | 2 | 距上一个残影不足该像素就跳过，避免顶墙时原地叠一摞 |

残影挂在 `current_scene` 下（不是角色子节点），`z_index = 角色 - 1`，所以角色走开后残影留在原地，并且始终在角色身后、在场景之上。

**输入仲裁**（避免普攻与突刺同时出现）。两个方向各有独立的时间窗口，都按秒计，可在 Inspector 里调：

| 窗口 | 位置 | 默认值 | 含义 |
| --- | --- | --- | --- |
| Attack Dash Window | `BasicAttack` | 0.05 | 从**按下攻击那一刻**算起，多少秒内按冲刺仍能把这刀转成突刺 |
| Dash Attack Window | `DashThrust` | 0.05 | 从**冲刺开始那一刻**算起，多少秒内按攻击仍能把它转成突刺 |

规则：

- **冲刺极早期按攻击**（`dash_elapsed ≤ Dash Attack Window`）→ 转突刺。
- **冲刺中途按攻击**（超过窗口）→ 攻击指令**被吞掉**：不出突刺，也不出普攻。
- **攻击极早期按冲刺**（`attack_dash_window` 内，含 `attack_buffer` 缓冲期）→ 转突刺。
- **普攻中途按冲刺**（超过窗口）→ 冲刺**根本不启动**，当前挥砍不受影响继续打完。
- 缓冲期内按下冲刺一定转突刺：此时还没有刀光节点存在，取消的代价为零。
- 每次冲刺最多突刺一次（`dash_sequence` 去重）。

普攻按下后不再立刻出刀，先经过 `attack_buffer`（默认 0.04 秒）缓冲；缓冲本身也算在 `attack_dash_window` 之内，所以「同一帧同时按」和「隔一两帧按」都会稳定转成突刺。

窗口实现位置：`BasicAttack.allows_dash()` 决定冲刺能否启动（由 `player.gd` 的 `_can_dash()` 调用），`DashThrust.can_claim_dash()` 决定攻击能否领取这次冲刺。两者互为镜像，任何一边超时都不会产生「既出刀又出突刺」的状态。

**突刺特效**参考 MEAC 的 `DashingLightEff`：条带**锚定在冲刺实际走过的路径上**——尾端在冲刺起点，前端在角色当前位置。长度不是按 `Dash Speed × Dash Duration` 算出来的，而是每帧读取角色的真实位移，因此：

- 贴着墙冲刺（位移为 0）时条带长度就是 0，**什么都不会画**，也不会冒粒子；三层材质整层隐藏，不会留下一条细缝。
- 被墙斜着卡住、只能贴着墙滑的时候，条带只按真正滑出去的距离画。
- 只挤出一二十像素就撞墙时，条带长度不足 40 px 会按比例变细，读起来是一道细痕而不是一坨光斑。

`Length Per Dash` 是在这条真实路径上做**两端等量延长**：1.0 时条带正好等于冲刺路径（前端就在角色身上，不越出一步）；调到 1.6 时多出来的 40% 一半加在前端（越过角色）、一半加在尾端（退回冲刺起点之前）。

三层共用同一条带，全部跟随角色并按冲刺方向旋转：

| 层 | 实现 | 作用 |
| --- | --- | --- |
| 扰动折射 | `common/attack_distortion.gd` + `assets/shaders/attack_distortion.gdshader` | 采样屏幕纹理并沿条带法线偏移，扭曲背景 |
| 速度线 | `assets/shaders/thrust_speedline.gdshader` | 随机速度/长度/亮度的反向拖线 |
| 主条带 | `assets/shaders/thrust.gdshader` | 白热核心 + 柔和外辉；两端都用 alpha 长距离淡出 |

两端都靠透明度长距离消散，**没有任何硬切**——之前“末端像贴图被裁断的白块”就是因为前端收束过快又叠了一个尖端闪光方块。冲击环与尖端闪光已整体移除。

`Effect Intensity` 是统一强度滑块（0–2，默认 1），一次性缩放条带宽度、亮度、折射强度、速度线透明度与粒子密度。设为 0 时视觉完全隐藏但判定照常工作。渲染回归会输出 `thrust_intensity.png`，把 0.5 / 1.0 / 1.5 三档并排对比。

判定长度由 `Hit Reach`（默认 44 px）单独控制，远短于条带长度——与 MEAC 一致，条带是表现而不是额外攻击距离。

突刺命中顿帧默认 0.07 秒，独立于普攻的 0.035 秒；命中反馈复用普攻的 `play_hit_feedback()`，但传入 `allow_bounce = false`，避免突刺把冲刺弹跳打断。

## 命中反馈与白色拖尾修复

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
| Basic Attack / Frame Duration | 0.035 | 五个时序节拍之一；完整攻击是它的 5 倍 |
| Combo Followup Window | 0.1 | 动作结束后的续段窗口 |
| Attack Buffer | 0.04 | 按下到出刀的缓冲；冲刺可在此窗口内把普攻转为突刺 |
| Attack Dash Window | 0.05 | 按下攻击后多少秒内按冲刺仍可转突刺，超时则冲刺不启动 |
| Attack Data | 资源 | 伤害、空中刷新等通用战斗参数 |
| Slash / Effect Intensity | 1 | **统一特效强度**，缩放刀光亮度、折射、扫掠粒子与命中爆发；0 只保留判定 |
| Slash Scale | 1.2 | 刀光整体尺寸（同时影响判定长度，不是纯视觉参数） |
| Slash Glow Energy | 3.2 | 刀光 HDR 发光强度 |
| Trail Fade Duration | 0.2 | 释放后的透明度淡出时间 |
| Sweep Particle Count | 112 | 每刀扫掠区域的粒子总量，可设为 0 |
| Hit Feedback / Impact Particle Count | 192 | 命中爆发粒子数量 |
| Impact Glow Energy | 5 | 命中粒子亮度 |
| Hitstop Duration | 0.035 | 命中顿帧时长，设为 0 可关闭 |
| Hit Shake Intensity | 1.2 | 细微震屏的像素幅度，设为 0 可关闭 |
| Hit Shake Duration | 0.1 | 震屏持续时间 |

突刺在 `player.tscn → DashThrust` 调整：

| 参数 | 默认值 | 用途 |
| --- | --- | --- |
| Thrust / Effect Intensity | 1 | **统一特效强度**（0–2），缩放条带宽度、亮度、折射、速度线与粒子；0 只保留判定 |
| Length Per Dash | 1.0 | 条带长度 = 实际冲刺位移 × 该倍数，多出的部分**两端各加一半**；1.0 时正好止于角色位置，不向前越界 |
| Thrust Width | 26 | 条带半宽，同时决定胶囊判定半径 |
| Dash Attack Window | 0.05 | 冲刺开始后多少秒内按攻击仍可转突刺，超时则攻击被吞掉 |
| Hit Reach | 44 | 判定在角色前方多远处结束，与条带长度无关 |
| Hitstop Duration | 0.07 | 突刺顿帧，独立于普攻 |
| Glow Energy | 3.0 | 条带 HDR 发光强度 |
| Distortion Strength | 8 | 背景折射像素强度，0 可关闭扰动 |
| Fade Duration | 0.22 | 冲刺结束后的条带淡出时间 |
| Start Shake Intensity / Duration | 1.2 / 0.08 | 突刺起手的轻微震屏，设为 0 可关闭 |

`assets/vfx/combat_palette.tres` 是普攻、突刺与扫掠粒子共用的蓝白色阶图；改它等于同时改这三者的配色。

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

Hitbox 沿挥砍线段的 10%–100% 移动，Godot 用宽 22.5 的胶囊形模拟粗线段。只在有效挥砍期间启用，每刀对同一目标只结算一次。拖尾进入淡出后完全没有伤害；被拼刀或弹反取消的攻击在后续采样中仍保持取消。空中命中仍给予 -220 竖直速度并刷新空中跳跃／冲刺资源。

`common/` 提供 AttackData、Hitbox、Hurtbox，仲裁顺序为弹反、拼刀、伤害。`EnemyBase` 提供血量、击退、死亡、弹反后 1.2 秒硬直及硬直期间 1.5 倍承伤。左侧地面的 `DummyEnemy` 无限存活、没有移动或击退；正面受击播放第 6–11 帧，背面播放第 1–5 帧，再次命中重播相应起始帧，结束保持第 1 帧。

## 验证

Godot 4.7.2 回归检查：

```powershell
& 'C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --headless --path . --script res://tests/combat_test.gd
```

覆盖独立 C# float32 轨迹对照、立即攻击、无剑身、输入、连段、不同 delta 下的命中、独立拖尾与回收、路径粒子预算、真实命中顿帧、暂停期间的预输入和相机恢复；另含突刺部分：普攻缓冲、缓冲期被冲刺消耗、同帧与次帧两种按键顺序、挥砍被冲刺打断后衔接突刺、单次冲刺只突刺一次、光束不延长冲刺、以及光束的回收。新增窗口用例：冲刺超时后按攻击既不突刺也不出刀、普攻超时后按冲刺不启动且挥砍继续、窗口内仍可转突刺；条带用例：1.0 恰好止于角色、1.6 两端等量延长、贴墙零位移时整层不绘制；冲刺用例：四向方向判定与「任何组合都不产生斜向」、冲刺顿帧与单轴震动、顿帧期间的同帧攻击仍能转突刺、顿帧期间的冲刺按下被缓存、残影按间隔生成／属性复制／静止不再生成／到期回收、喷气三层气波与「冲刺攻击只留气波」的分支。参考记录可用 `.\tests\generate_meac_reference.ps1` 重新生成，不加载模组 DLL。

真实图形检查：

```powershell
& 'C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --path . --script res://tests/combat_vfx_preview.gd
```

`.godot/vfx_previews/slash_progression.png` 展示从挥出到停手淡出的过程；`thrust_progression.png` 展示突刺条带随冲刺逐帧生长的四帧，`thrust_intensity.png` 是 Effect Intensity 0.5 / 1.0 / 1.5 的三档并排对比，`thrust_length.png` 是 `length_per_dash` 1.0 / 1.6 的并排对比，`thrust_stage_*.png` 是单帧原图，`afterimages.png` 是冲刺残影逐帧生长的四帧，`dash_jet.png` 是冲刺喷气（气波 + 粒子 + 竖线）的四帧；`color_left.png`、`color_right.png` 是最大命中提亮的左右镜像对照；其余截图展示实际命中、路径粒子、角色移动后留在原地的拖尾和最终回收。
