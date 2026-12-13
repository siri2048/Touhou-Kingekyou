# 无敌帧系统

本文档记录 Touhou Kingekyou 的**多来源无敌帧（Invincibility Frames）系统**设计、来源标识规范、玩家冲刺闪避无敌帧细则、接口用法以及所有相关更新记录。

## 设计目标

1. **有认定来源**：每一段无敌帧都必须绑定一个明确的来源标识（`StringName`），便于区分「闪避无敌」「受击保护」「死亡状态」等不同成因，并为后续触发闪避特效、判定日志或专属交互预留依据。
2. **多来源同时生效**：同一角色可以同时持有多个无敌来源（例如受击保护期间立刻冲刺，同时持有 `damage_protection` 与 `dash_dodge`）。单个来源自然过期或被主动撤销时，**不会**清除其他仍在生效中的来源；只有当全部来源均结束后，整体无敌状态才解除。
3. **限时与持久并存**：同时支持倒计时自动结束的限时来源（如 `0.3s` 闪避无敌、`0.5s` 受击保护）和需显式撤销的持久来源（时长为 `INF`，如 `death`）。
4. **兼容现有判定链路**：[common/hurtbox.gd](../common/hurtbox.gd) 仍保留 `is_invincible` 属性，[common/hitbox.gd](../common/hitbox.gd) 与既有敌人/测试脚本无需大面积改写即可无缝协作。

## 核心模块

| 文件 | 职责 |
| --- | --- |
| [common/invincibility.gd](../common/invincibility.gd) | `Invincibility` 类，定义标准来源标识常量、刷新策略（`EXTEND` / `REPLACE`）以及多来源状态表与倒计时推进逻辑。 |
| [common/hurtbox.gd](../common/hurtbox.gd) | 在受击区上集成 `invincibility` 实例，暴露多来源授予/撤销/查询方法、状态变化信号与向后兼容的 `is_invincible` 属性。 |
| [player/player.gd](../player/player.gd) | 玩家接入多来源无敌系统：冲刺开头授予 `dash_dodge`（默认 `0.3s`），受击存活授予 `damage_protection`（默认 `0.5s`，生效期间驱动人物透明度闪烁），死亡授予 `death`（持久），每物理帧通过 `hurtbox.tick_invincibility(delta)` 统一推进倒计时。 |
| [ui/duel_hud.tscn](../ui/duel_hud.tscn)、[ui/duel_hud.gd](../ui/duel_hud.gd)、[ui/world.gd](../ui/world.gd) | 提供屏幕上方居中的无敌帧调试显示器（`InvincibilityMonitor`），按数字键 `7`（含小键盘 `7`）切换显隐。 |

## 无敌来源标识表

### 受击区拦截型无敌（由 `Hurtbox.invincibility` 管理）

以下来源会令 `hurtbox.is_invincible == true`，直接在 `Hitbox` 与 `Hurtbox.receive_hit()` 阶段拦截命中（不扣血、不触发受击反馈、不打断冲刺）：

| 常量 | 标识（`StringName`） | 类型 | 默认时长 | 触发条件与清除规则 |
| --- | --- | --- | --- | --- |
| `Invincibility.SOURCE_DASH_DODGE` | `&"dash_dodge"` | 限时 | `0.3s`（可调） | 玩家在 `_try_start_dash()` 启动冲刺时授予（`REPLACE` 刷新）；按物理帧倒计时自然过期，短冲提前结束时仍保留剩余闪避无敌时间。 |
| `Invincibility.SOURCE_DAMAGE_PROTECTION` | `&"damage_protection"` | 限时 | `0.5s`（可调） | 玩家受击且仍有剩余生命时授予（`REPLACE` 刷新），防止同一轮重叠攻击连续消耗多条生命；生效期间角色精灵按间隔闪烁透明度，按物理帧倒计时自然过期后自动恢复不透明。 |
| `Invincibility.SOURCE_DEATH` | `&"death"` | 持久（`INF`） | 持久 | 玩家生命归零死亡时先清空其他来源再授予，防止死后重复受击。 |
| `Invincibility.SOURCE_MANUAL` | `&"manual"` | 持久（`INF`） | 持久 | 外部脚本或测试通过旧接口 `hurtbox.is_invincible = true` 直接开启时的默认归类来源。 |

### 对照项：调试免伤模式（不进入 `Hurtbox.invincibility`）

| 机制 | 位置 | 行为差异说明 |
| --- | --- | --- |
| `invincible_mode` | [player/player.gd](../player/player.gd)、[ui/world.gd](../ui/world.gd) | 仅在 `_on_damaged()` 中拦截扣血，**不设置** `hurtbox.is_invincible`，从而确保开启调试无敌模式练习时**弹反仍然可以正常成功触发**。 |

在关卡中按 `8`（含小键盘）或依次按 `↑ ↑ ↓ ↓ ← → ← → B A`，均可切换无敌模式。两种方式可以交替使用。长按产生的自动重复不计入序列。

## 玩家冲刺闪避无敌帧

- **导出参数**：`player/player.gd` 的 `Dash` 分组下提供 `dash_dodge_invincibility_duration`（默认值 `0.3`，范围 `0.0 ~ 1.0`，步进 `0.01`，设为 `0.0` 可关闭）。
- **认定来源**：`Invincibility.SOURCE_DASH_DODGE`（`&"dash_dodge"`）。
- **与冲刺时长及打断的交互**：
  - 玩家启动冲刺瞬间立即获得 `0.3s` 的 `dash_dodge` 闪避无敌帧。
  - 在冲刺开头 `0.3s` 内，常规敌方攻击会被闪避无敌帧拦截：不扣血、不触发受击顿帧/红边、不打断冲刺。
  - 冲刺期间有任一无敌帧时忽略敌人身体碰撞及踩踏弹跳，仍与地形碰撞；全部无敌帧结束后，若仍在冲刺则恢复敌人身体阻挡。普通移动仍使用原有地形碰撞。
  - 长按冲刺可持续超过 `0.3s`（受 `dash_capacity` 限制，默认 `0.8s`）；超过 `0.3s` 后 `dash_dodge` 自动过期，若此时仍在冲刺中受击，则会正常扣血并立刻打断冲刺。
  - 短按冲刺的基础位移时长为 `0.14s`；冲刺正常结束时不会提前撤销 `dash_dodge`，剩余的闪避无敌帧会继续走完 `0.3s`。
  - 玩家死亡时会清空全部来源并切换为 `death` 持久无敌。

- **玩家受击保护与闪烁表现**：
  - `player/player.gd` 的 `Damage Feedback` 分组下提供导出参数：
    - `damage_protection_duration`（默认 `0.5s`）：受击且存活时授予的 `damage_protection` 无敌帧时长，设为 `0` 可关闭。
    - `damage_protection_blink_interval`（默认 `0.05s`）：受击保护无敌帧生效期间人物明暗切换间隔，设为 `0` 可关闭闪烁。
    - `damage_protection_blink_min_alpha`（默认 `0.25`）：闪烁暗相时角色精灵的 `modulate.a` 不透明度。
  - 仅在 `damage_protection` 来源生效且未死亡期间闪烁，不与冲刺闪避无敌（`dash_dodge`）、受击红闪 Shader（`DamageReaction`）或死亡灰化（`self_modulate`）冲突；无敌结束或死亡时自动恢复 `modulate.a = 1.0`。

## 穿透闪避无敌帧的攻击（金光攻击）

部分敌人的高威胁**金光攻击**会标记 `AttackData.ignores_dodge_invincibility = true`，无法被玩家的冲刺闪避无敌帧（`Invincibility.SOURCE_DASH_DODGE`）免疫。

- **判定机制**：
  - `AttackData.ignores_dodge_invincibility`（默认 `false`）：在 `common/attack_data.gd` 中声明。
  - `Invincibility.is_active_excluding(excluded_sources)`：判断当前是否存在除指定排除列表外的生效中无敌来源。
  - `Hurtbox.is_invincible_to(data)`：当 `data.ignores_dodge_invincibility == true` 时，仅忽略 `dash_dodge`，仍受 `damage_protection`、`death`、`manual` 等其他无敌来源保护；`Hitbox` 与 `Hurtbox.receive_hit()` 统一走此入口判定。
- **弹反交互**：
  - 仅持有 `dash_dodge` 闪避无敌帧时，若玩家同时开启弹反窗口（`is_parrying`），依然可以正常弹反金光攻击（`parry_overlapping_attacks()` 同样按排除 `dash_dodge` 判断）；未开启弹反时则会正常命中扣血。
- **当前已接入的金光攻击清单**：
  - **怨灵附体的古剑**（`enemies/ruin_sword.gd`）：金光蓄力后的突刺（`_begin_dash()`）。弹反两次后的反击飞剑不标记此属性。
  - **琪斯美 Boss**（`enemies/kisume_boss.gd`）：折线冲刺（`ZIGZAG_DASH` / `_begin_zigzag_dash_move()`）与三连俯冲（`SWOOP_DASH` / `_begin_swoop_dash()`）。红光下砸、地面滚桶与反弹滚桶仍可被闪避无敌帧免疫。

## 接口参考

### `Hurtbox` 方法

```gdscript
# 授予或刷新指定来源的无敌状态
# refresh_mode 可选 Invincibility.RefreshMode.EXTEND（默认，取更长时长）或 REPLACE（直接覆盖）
hurtbox.grant_invincibility(source: StringName, duration: float = INF, refresh_mode: int = Invincibility.RefreshMode.EXTEND)

# 仅撤销指定来源，不影响其他同时生效的来源
hurtbox.revoke_invincibility(source: StringName) -> bool

# 清空所有无敌来源
hurtbox.clear_invincibility()

# 由宿主在 _physics_process(delta) 中调用，推进所有限时来源的倒计时
hurtbox.tick_invincibility(delta: float)

# 查询接口
hurtbox.is_invincible                                  # 是否存在任意生效中的无敌来源
hurtbox.is_invincible_to(data: AttackData) -> bool     # 针对具体攻击是否无敌（金光攻击会忽略 dash_dodge）
hurtbox.has_invincibility(source: StringName) -> bool  # 指定来源是否生效
hurtbox.get_invincibility_remaining(source: StringName) -> float  # 剩余时长（未生效为 0.0，持久为 INF）
hurtbox.get_active_invincibility_sources() -> Array[StringName]   # 当前全部生效来源列表
```

### `Hurtbox` 信号

- `invincibility_source_added(source: StringName, duration: float)`：新增一个此前未生效的无敌来源时触发。
- `invincibility_source_removed(source: StringName)`：某个来源自然过期、被撤销或被清空时触发。
- `invincibility_changed(active: bool, sources: Array[StringName])`：来源集合发生变化（新增、过期、撤销、清空）时触发，附带当前整体是否无敌与剩余生效来源列表。

### 旧接口兼容性约定

- 读取 `hurtbox.is_invincible` 等价于 `hurtbox.invincibility.is_active()`。
- 写入 `hurtbox.is_invincible = true` 等价于授予持久来源 `Invincibility.SOURCE_MANUAL`。
- 写入 `hurtbox.is_invincible = false` 会调用 `clear_invincibility()` 清空所有来源（以兼容既有测试与敌人脚本的强制清无敌写法）。**新功能代码请始终使用 `grant_invincibility` 与 `revoke_invincibility` 管理独立来源，避免误清其他来源。**
- 玩家脚本的 `_damage_protection_left` 保留为兼容属性，读写会直接映射到 `Invincibility.SOURCE_DAMAGE_PROTECTION`，不会干扰 `dash_dodge` 等其他来源。

### 新增无敌来源示例

如需新增一种来源（例如「时能技释放无敌」）：

1. 在 `common/invincibility.gd` 中添加新的 `StringName` 常量（如 `const SOURCE_TIME_ART: StringName = &"time_art"`）。
2. 在技能起手处调用 `hurtbox.grant_invincibility(Invincibility.SOURCE_TIME_ART, duration)`；若为状态型无敌，在状态结束时调用 `hurtbox.revoke_invincibility(Invincibility.SOURCE_TIME_ART)`。
3. 确保宿主的 `_physics_process(delta)` 调用了 `hurtbox.tick_invincibility(delta)`。
4. 在本文档的「无敌来源标识表」与「更新日志」中补充记录。

## 无敌帧显示器（调试 HUD）

- **快捷键**：按数字键 **`7`**（支持主键盘 `KEY_7` 与小键盘 `KEY_KP_7`）开关，默认关闭。所有使用 `ui/world.gd` 与 `ui/duel_hud.tscn` 的正式关卡与测试场景均生效。
- **显示位置**：屏幕上方居中（`DuelHUD/InvincibilityMonitor`）。
- **显示内容**：
  - 无生效来源时显示：`无敌帧：无`。
  - 存在生效来源时逐项展示**中文名(来源标识) 剩余时长**（持久来源显示 `持久`），多个来源同时生效时以 `|` 分隔，例如：
    - `无敌帧：闪避(dash_dodge) 0.24s`
    - `无敌帧：受击保护(damage_protection) 0.16s  |  闪避(dash_dodge) 0.28s`
  - 若开启了调试无敌模式，会一并列出 `无敌模式(invincible_mode) 持久`。
  - 自定义来源未配置中文名时自动回退为来源标识本身（通过 `Invincibility.source_display_name(source)` 扩展）。

## 回归测试

- [tests/invincibility_system_test.gd](../tests/invincibility_system_test.gd)：覆盖多来源并行生效与独立过期、`EXTEND`/`REPLACE` 刷新语义、信号触发、冲刺开头 `0.3s` `dash_dodge` 无敌帧拦截与超时失效、以及 `hurtbox.is_invincible` / `_damage_protection_left` 兼容行为。
- [tests/dash_interrupt_test.gd](../tests/dash_interrupt_test.gd)：验证冲刺开头 `0.3s` 闪避无敌帧内受击不掉血且不打断冲刺，以及超过 `0.3s` 后受击仍按原规则扣血并立即打断冲刺。

## 更新日志

### 2026-12-12
- 新增多来源无敌帧注册表 [common/invincibility.gd](../common/invincibility.gd)，支持多个带来源标识的无敌帧同时生效、独立倒计时与独立撤销。
- 在 [common/hurtbox.gd](../common/hurtbox.gd) 集成多来源无敌管理、查询方法与信号，同时保持 `is_invincible` 向后兼容。
- 在 [player/player.gd](../player/player.gd) 中：
  - 新增冲刺开头 `0.3s` 闪避无敌帧（导出参数 `dash_dodge_invincibility_duration`，来源标识 `dash_dodge`）。
  - 将受击保护（`0.2s`，来源标识 `damage_protection`）与死亡无敌（持久，来源标识 `death`）统一接入多来源无敌帧系统。
  - 在 `_physics_process(delta)` 中统一调用 `hurtbox.tick_invincibility(delta)` 推进限时来源。
- 创建本文档并补充 [tests/invincibility_system_test.gd](../tests/invincibility_system_test.gd) 与 [tests/dash_interrupt_test.gd](../tests/dash_interrupt_test.gd) 回归用例。
- 新增屏幕上方无敌帧显示器（`DuelHUD/InvincibilityMonitor`），支持按数字键 `7`（含小键盘 `7`）切换显隐，实时展示所有当前生效的无敌帧来源及剩余时长，并在 `Invincibility.source_display_name()` 中集中维护中文展示名。
- 将玩家受击保护无敌帧（`damage_protection`）默认时长调整为 `0.5s`（导出为 `damage_protection_duration`），并新增受击保护生效期间的人物透明度闪烁效果（`damage_protection_blink_interval = 0.05s`、`damage_protection_blink_min_alpha = 0.25`）。
- 新增 `AttackData.ignores_dodge_invincibility`、`Invincibility.is_active_excluding()` 与 `Hurtbox.is_invincible_to(data)`，让怪物的金光攻击（古剑突刺、琪斯美 Boss 折线冲刺与三连俯冲）无法被玩家的闪避无敌帧（`dash_dodge`）免疫，同时保留受击保护/死亡/手动无敌的保护以及闪避期间的弹反判定。
