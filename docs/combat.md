# 两段普攻与战斗反馈

## 当前表现与输入

- J 对应 `attack`；每次按下触发一条攻击指令。两段按 1→2→1 循环，第一段从上往下，第二段从下往上。
- 前摇默认 0.10 秒，角色保持起手姿势。敌人命中、主动冲刺或弹反都可取消前摇。
- 挥砍持续五拍，玩家场景默认 0.175 秒。挥砍中仍会受到伤害，非致命受击、冲刺和弹反不会打断。敌人正面防御会立刻结束命中判定和攻击动画，旧刀光按原时长淡出。
- 后摇默认 0.15 秒。第二拍结束后可预输入一次下一段，到收招结束再开始下一段前摇。收招后有 0.30 秒续段窗口，超时从第一段重新开始。
- 前摇、挥砍和后摇期间锁住走路、起跳和飞行。重力和敌人施加的反冲继续生效。
- 每次挥砍都是新建的世界节点 `player/slash_effect.tscn`。挥砍时跟随玩家，进入下一段或结束攻击时解除跟随，留在释放位置继续淡出。它不依赖角色或下一刀的存活。
- 淡出同时降低透明度，并继续用静止剑尖替换最旧历史记录，使拖尾沿路径自然缩短。默认淡出参数为 0.2 秒；节点最多再存活 0.45 秒，让扫掠粒子显示完后自动回收。
- 每刀默认沿实际扫过的区域分布 112 个蓝白色发光 GPU 粒子，既覆盖角度变化，也覆盖刀光内外之间的区域。粒子使用世界坐标，不随玩家移动。

## 突刺：冲刺攻击与输入仲裁

只有在**冲刺的最初几帧**按 J 才会触发突刺；末尾预输入窗口内按攻击会在冲刺结束后接普攻。冲刺距离由 `Player` 的 `Dash Speed × Dash Duration` 决定，突刺不会延长它：`DashThrust` 只读取冲刺方向和剩余计时，不改写 `dash_timer`、`velocity` 或冲刺资源。

**冲刺支持八方向**（`player.gd::_get_dash_direction()`），横向和纵向同时读取：

| 输入 | 冲刺方向 |
| --- | --- |
| A / D | 左 / 右 |
| W 或空格 / S | 上 / 下 |
| A/D 与 W/S/空格组合 | 对应斜向 |
| 无方向输入 | 当前面朝方向（左 / 右） |

斜向方向归一化，总速度与轴向相同，不会获得额外距离或额外消耗。方向在冲刺开始时锁定，缓存冲刺也保存完整斜向快照。站在地面时仍移除向下分量，避免朝脚下地面冲刺；关闭地面向上冲刺时同样移除向上分量，之后重新归一化。冲刺攻击、拖尾、喷气与震屏沿同一方向旋转。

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
  - `InputBuffer` 按顺序分发 `attack` 与 `dash`，统一进入攻击／冲刺仲裁；`Player` 仍单独处理 `jump` → `jump_buffer_timer`。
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
- **冲刺中途按攻击**（超过起步窗口）→ 末尾统一窗口内缓存一次普攻，在冲刺结束后执行；窗口外丢弃。
- **攻击输入缓冲内按冲刺**（且仍在 `attack_dash_window` 内）→ 转突刺。
- **前摇中按冲刺** → 取消普攻并开始普通冲刺。
- **挥砍中按冲刺** → 末尾窗口内缓存冲刺，收招结束后执行。窗口外丢弃。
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

突刺命中顿帧默认 0.07 秒，独立于普攻的 0.035 秒；命中反馈复用普攻的 `play_hit_feedback()`，但传入 `allow_air_action_refresh = false`，保留冲刺原有资源限制。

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
| Basic Attack / Attack Range Scale | 0.5 | 同步缩放普攻伤害判定和刀光 |
| Attack Windup | 0.10 秒 | 起手到刀光和伤害判定出现的时间 |
| Frame Duration | 0.035 秒 | 挥砍每拍的时长，共五拍 |
| Attack Recovery | 0.15 秒 | 挥砍结束后的收招时长 |
| Combo Followup Window | 0.30 秒 | 收招后的续段窗口 |
| Attack Buffer | 0.04 秒 | 第一段前摇之前的输入缓冲，可用冲刺把攻击转为突刺 |
| Attack Dash Window | 0.05 秒 | 输入缓冲内允许攻击转突刺的时限 |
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

Hitbox 沿挥砍线段的 10%–100% 移动，Godot 用默认宽 22.5 的胶囊形模拟粗线段，尺寸随 Slash Scale 缩放。只在有效挥砍期间启用，每刀对同一目标只结算一次。拖尾进入淡出后完全没有伤害；被拼刀或弹反取消的攻击在后续采样中仍保持取消。普通空中命中刷新跳跃／冲刺资源；仅向下普攻命中时将竖直速度设为 -220，横向速度不变，并禁止松开跳跃键截断反弹。向上、水平普攻、突刺与飞刀不产生此反弹。

`common/` 提供 AttackData、Hitbox、Hurtbox，仲裁顺序为弹反、拼刀、伤害。`EnemyBase` 提供血量、击退、死亡、弹反后 1.2 秒硬直及硬直期间 1.5 倍承伤。左侧地面的 `DummyEnemy` 无限存活、没有移动或击退；正面受击播放第 6–11 帧，背面播放第 1–5 帧，再次命中重播相应起始帧，结束保持第 1 帧。

## 验证

Godot 4.7.2 回归检查：

```powershell
& 'C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --headless --path . --script res://tests/combat_test.gd
```

`tests/basic_attack_phase_test.gd` 使用实际玩家与刀盾骷髅场景，覆盖移动锁定、前摇取消、挥砍中受击、格挡后停止攻击动画，以及普通连段的循环。`tests/dash_chain_frame_test.gd` 验证末尾冲刺预输入等到收招后才执行。轨迹参考记录可用 `.\tests\generate_meac_reference.ps1` 重新生成。

真实图形检查：

```powershell
& 'C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --path . --script res://tests/combat_vfx_preview.gd
```

`.godot/vfx_previews/slash_progression.png` 展示从挥出到停手淡出的过程；`thrust_progression.png` 展示突刺条带随冲刺逐帧生长的四帧，`thrust_intensity.png` 是 Effect Intensity 0.5 / 1.0 / 1.5 的三档并排对比，`thrust_length.png` 是 `length_per_dash` 1.0 / 1.6 的并排对比，`thrust_stage_*.png` 是单帧原图，`afterimages.png` 是冲刺残影逐帧生长的四帧，`dash_jet.png` 是冲刺喷气（气波 + 粒子 + 竖线）的四帧；`color_left.png`、`color_right.png` 是最大命中提亮的左右镜像对照；其余截图展示实际命中、路径粒子、角色移动后留在原地的拖尾和最终回收。


## 三段双刀普攻的历史实现

三段普攻曾按 1→2→3→1 循环。第三段曾使用两个独立实例，从高处沿相反斜度向角色前方劈下，形成斜向 X。当前普通连段只循环前两段。

`BasicAttack → Combo Followup Window` 默认 **0.3 秒**，用于完整动作结束后的连段保持窗口。`Cross Finisher` 下的 `Cross Forward`、`Cross Half Width`、`Cross Half Height` 分别控制交叉点前伸距离、横向张角与纵向范围。两束刀光的攻击判定跟随各自实际路径，共用一份目标去重表，单次第三段对同一敌人只结算一次伤害和命中反馈。

专项验证：`--headless --path . --script res://tests/cross_finisher_test.gd`。
图形预览：`--path . --script res://tests/cross_finisher_preview.gd`，输出 `.godot/cross_finisher_preview.png`。


## 第三段：共轴旋转双飞刀（替换 X 形斩）

旧第三段保留为独立测试可触发的 `FlyingKnives` 实体。两把刀相差 180°，共享物理轴心、飞行状态、命中间隔和目标去重表，各自拥有刀刃、拖尾与 Hitbox。

旋转攻击参考 MEAC `ChlorophytePartisan.cs` 的 `attackType == 100`：每次 AI 更新旋转 0.41 弧度，基础 AI 120 Hz，`Vector2Elipse2(140, rotation, -1.2, 0, 1000)`；拖尾容量 20，长柄内沿为 30%，透明度权重为 factor×1.1。第二份视觉与伤害胶囊均在投影前额外增加 PI 相位，命中间隔仍为共享的 15 次 AI 更新。绘制仍使用统一蓝白色调色盘。

飞行按用户指定的规则：目标在投出位置前方半屏（按当前视口宽度和 Camera2D.zoom 换算世界距离），出程以 cubic-out 先快后慢；到点停留，再以固定速度朝玩家当前位置回收。出程使用真实扫掠物理碰撞，撞墙后在实际碰撞位置进入原地旋转阶段，重新按 `Knife Hold Duration` 计时，结束后才回收；期间保留旋转伤害、路径粒子与刀尖闪光。回收阶段穿过地形，避免武器被墙卡住导致永久锁攻。命中敌人保留血液、命中粒子、顿帧和震屏，不更改飞行状态，也不修改玩家速度与空中动作资源。

`BasicAttack → Flying Knife Finisher`：`Knife Hold Duration` 默认 **0.1s**，可直接在 Inspector 调整；`Knife Outbound Duration` 默认 0.32s；`Knife Return Speed` 默认 1600 世界单位/秒；`Knife Scale` 默认 0.35。先前 X 形第三段说明已由本节替代，前两段与 0.3s 连段窗口保留。

专项检查：`--headless --path . --script res://tests/flying_knives_test.gd`；图形预览：`--path . --script res://tests/flying_knives_preview.gd`。


### 扭曲增强与旋转双刀

保持所有已暴露扭曲参数的范围及场景配置不变，共用扭曲着色器在内部对位移乘以 2.8，并扩展横向／历史采样的有效遮罩。普攻与冲刺突刺共用此增强。旋转双刀按各自 20 条历史构造覆盖轴心至刀锋外缘的折射网格，位于发光刀光下方；两份网格共用原有 `Distortion Strength × Effect Intensity`，不会增加伤害实体。折射时钟按旋转采样推进，顿帧期间同步冻结，回收后的残留扭曲随刀光淡出并一同回收。

### 冲刺末尾攻击预输入

普通冲刺和冲刺攻击结束前可通过 `autoload/input_buffer.tscn → Preinput Window` 缓存一次攻击，设为 0 关闭。冲刺结束后直接进入普攻前摇，跳过 `Attack Buffer`。起步阶段的攻击仍优先转为突刺。窗口与缓存有效期均按游戏时间计算，顿帧期间暂停计时。

专项检查：`--headless --path . --script res://tests/dash_attack_buffer_test.gd`。

### 双向预输入与连段 offset

`InputBuffer` 是全局 Autoload，按角色维护有序队列，最多保存一条冲刺及其后的一条攻击，重复按键不刷新有效期。挥砍末尾同一个 **Preinput Window** 内输入冲刺，在收招结束后按保存的方向执行。冲刺资源不足时，指令超时后连同其依赖攻击丢弃。

缓存冲刺携带 `combo_offset`。例如在第一段末尾先按冲刺再按攻击，会执行「第一段完整挥砍与收招 → 普通冲刺 → 第二段」。第二段以相同方式接回第一段。冲刺期间暂停续段计时，起步即时输入仍按原有突刺转换规则结算。

专项检查：`--headless --path . --script res://tests/cross_input_buffer_test.gd`。

挥砍结束时停止伤害判定，刀光独立淡出。最后一拍的已缓存动作在收招结束后执行。

衔接帧专项检查：`--headless --path . --script res://tests/dash_chain_frame_test.gd`。

### 飞刀前置生成与双刀判定

生成轴心移到角色躯干前方 `max(12, 地形碰撞半径 + 2)` 世界单位，左右镜像；偏移随 `Knife Scale` 增大，确保背部贴墙时生成的地形碰撞圆不会嵌入身后的墙。保留原有地形检测尺寸、飞行距离与返回玩家躯干的规则；撞前方墙时先原地旋转停留，再回收。

两个独立胶囊分别按 `project_vector(spin_angle + i × PI)` 更新位置、朝向和长度，覆盖两把实际刀刃；共用一份受击目标记录，每 15 个 AI 采样清空一次，同一轮两箱同时扫中不会重复伤害。回收时同时关闭两箱。

专项检查：`--headless --path . --script res://tests/knife_dual_hitbox_test.gd`（双向背贴墙、多尺寸、第二刀单独命中、重叠去重与回收关闭）。

### 导出参数清理

`AttackData` 删除不再生效的 `hitstop_duration`、`shake_intensity`，以及尚无读取方的 `rage_gain`。命中顿帧仍由 `BasicAttack.hitstop_duration` / `DashThrust.hitstop_duration` 分别调整，命中震屏仍由 `BasicAttack.hit_shake_intensity` / `hit_shake_duration` 调整。未来实现命中怒气时再接入相应数据；`docs/doc.md` 中的原始接口草案与历史会话记录不代表当前全部已实现参数。

其余导出变量仍用于运行逻辑或动画轨道；旧 X 斩参数此前已不再导出。当前场景、资源没有上述三个已删除字段的序列化残留。

### 前两段普攻统一尺寸

`BasicAttack → Slash → Slash Scale` 为第一、二段共用的基础尺寸，最终乘以 `Attack Range Scale`。刀光、扰动、路径粒子和伤害胶囊使用同一个倍率。每刀记录生成时的尺寸，旧拖尾淡出不受下一刀调参影响。冲刺突刺单独调参。

专项检查：`--headless --path . --script res://tests/basic_attack_size_test.gd`，包含左右朝向、两段攻击、网格与判定等比例缩放，以及真实物理查询验证扩大的攻击范围。

### 空中上下普攻与方向预输入

空中按住上／下移动键（W／S）再攻击，分别触发向上／向下普攻。同时按住水平移动键时优先水平普攻。普通地面攻击保持水平。竖向攻击重复第一段，切回水平攻击也从第一段开始。第二拍结束后可预输入攻击，待收招结束再执行。

上下刀光与水平第一段保持相同的局部起手角度和各采样半径，竖向轨迹逐步减少旋转，让收刀角度与起手角度关于攻击轴对称。当前起手约为局部 **-117°**，收刀约 **+117°**，总计比水平少扫约 **42°**。刀光网格、扰动、粒子与伤害判定使用同一修正轨迹，围绕同一个躯干中心旋转。四方向共用 `BasicAttack → Slash → Slash Scale`，不存在竖向额外尺寸倍率。

所有攻击缓冲都保存按键时的方向，包括出刀前缓冲、连段预输入、冲刺后攻击及顿帧输入。冲刺期间预输入攻击时，优先采用当时的移动方向；没有移动方向时继承本次冲刺方向。比如向下冲刺时按住右再按攻击，冲刺结束后向右出刀；不按移动键则向下出刀。之后松键、转向或顿帧解冻均不覆盖已接受的方向。起步转换窗口内仍优先触发沿冲刺方向的突刺，末尾预输入才在冲刺后释放普攻。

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

当前八方向输入规则替代前文历史检查中“不产生斜向”的旧要求。支持上下左右及四个斜向，斜向归一化保证冲刺速度和时间消耗不变；空格与横向键也能组合斜上冲刺。未调整冲刺槽、最短启动时间、持续冲刺、命中中断或攻击窗口。专项检查 `tests/eight_way_dash_test.gd` 覆盖八向输入、总速度、斜向突刺、松键后的方向缓存与无输入朝向。


### 玩家防御取消，敌人防御保留

玩家移除 L 键持续防御、防御弧线和方向格挡逻辑，保留 I 键现有弹反窗口、冷却与成功反馈，不增加第二套重复弹反。原本只能被玩家防御的白色剑波改为可弹反；原本不可防御、不可弹反的攻击保持原规则。废弃的 `AttackData.is_blockable` 已删除。

盾牌怪仍使用正面方向防御，背面与硬直破绽保持，不改成敌方弹反。玩家普攻或双飞刀被防住时，立即取消攻击、关闭伤害判定并清理连段／预输入；双飞刀同时关闭两箱并解除投掷锁。冲刺攻击被防住时停止突刺伤害与刀光，移动冲刺不因此强制取消。

专项检查：`tests/enemy_guard_interrupt_test.gd`；相关回归：`tests/ruins_test.gd`、`tests/multi_parry_test.gd`。
