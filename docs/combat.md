# 两段普攻与战斗反馈

## 当前表现与输入

- J 对应 `attack`；每次按下触发一条攻击指令。两段按 1→2→1 循环，第一段从上往下，第二段从下往上。
- 无攻击前摇，不渲染泰拉之刃剑身；直接从参考轨迹的第一个有效挥砍姿势开始，只显示刀光和粒子。
- 保留五个时序节拍：前两拍内重复按键忽略，第二拍结束后可缓存一次攻击，第五拍开始接下一段。完整一刀默认 0.175 秒（每拍 0.035 秒）。
- 完整动作结束后，默认仍有 0.1 秒续段窗口。超时从第一段重新开始；没有独立的收尾冷却。
- 每次挥砍都是新建的世界节点 `player/slash_effect.tscn`。挥砍时跟随玩家，进入下一段或结束攻击时解除跟随，留在释放位置继续淡出。它不依赖角色或下一刀的存活。
- 淡出同时降低透明度，并继续用静止剑尖替换最旧历史记录，使拖尾沿路径自然缩短。默认淡出参数为 0.2 秒；节点最多再存活 0.45 秒，让扫掠粒子显示完后自动回收。
- 每刀默认沿实际扫过的区域分布 112 个绿色发光 GPU 粒子，既覆盖角度变化，也覆盖刀光内外之间的区域。粒子使用世界坐标，不随玩家移动。

## 命中反馈与白色拖尾修复

命中时保留红色血液喷溅、默认 192 个蓝青色发光火花／光屑和命中点十字闪光，同时加入 **0.035 秒顿帧**与 **1.2 像素、0.1 秒震屏**。

先前“左向攻击拖尾大片变白”的原因是命中时把整片刀光颜色混成白色；假人位于左侧，向左命中时尤其明显。现在刀光命中仅小幅提高原色亮度，仍保持绿／黄色阶；白色闪光限制在独立的命中点效果内，不再把整条拖尾染白。图形回归直接在左右镜像、最大命中提亮下比较绿色覆盖，并检查白色像素数量。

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
| Attack Data | 资源 | 伤害、空中刷新等通用战斗参数 |
| Slash / Slash Scale | 1.2 | 刀光整体尺寸 |
| Slash Glow Energy | 3.2 | 刀光 HDR 发光强度 |
| Trail Fade Duration | 0.2 | 释放后的透明度淡出时间 |
| Sweep Particle Count | 112 | 每刀扫掠区域的粒子总量，可设为 0 |
| Hit Feedback / Impact Particle Count | 192 | 命中爆发粒子数量 |
| Impact Glow Energy | 5 | 命中粒子亮度 |
| Hitstop Duration | 0.035 | 命中顿帧时长，设为 0 可关闭 |
| Hit Shake Intensity | 1.2 | 细微震屏的像素幅度，设为 0 可关闭 |
| Hit Shake Duration | 0.1 | 震屏持续时间 |

项目已开启 HDR 2D，`main.tscn → WorldEnvironment → Environment → Glow` 控制 Bloom 后处理。命中点白光和刀光使用各自的材质，调整其中一个不影响另一个的色彩。

## 参考轨迹与 Godot 适配

运动和拖尾参考用户提供的 `C:/Users/21145/Desktop/GameJamRefResources/MEAC` 中普通模式 TerraBlade 第一挥：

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
& 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --headless --path . --script res://tests/combat_test.gd
```

覆盖独立 C# float32 轨迹对照、立即攻击、无剑身、输入、连段、不同 delta 下的命中、独立拖尾与回收、路径粒子预算、真实命中顿帧、暂停期间的预输入和相机恢复。参考记录可用 `.\tests\generate_meac_reference.ps1` 重新生成，不加载模组 DLL。

真实图形检查：

```powershell
& 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --path . --script res://tests/combat_vfx_preview.gd
```

`.godot/vfx_previews/slash_progression.png` 展示从挥出到停手淡出的过程；`color_left.png`、`color_right.png` 是最大命中提亮的左右镜像对照；其余截图展示实际命中、路径粒子、角色移动后留在原地的拖尾和最终回收。
