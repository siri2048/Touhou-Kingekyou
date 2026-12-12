# 音效系统（SFX）

本文档记录项目当前的全局音效管理器 [autoload/sfx.gd](../autoload/sfx.gd)、已接入的音效配置与触发位置、待接入资源以及新增/验证约定。

## 1. 架构与核心机制

项目通过 [project.godot](../project.godot) 中的 Autoload 单例 **`Sfx`**（`*res://autoload/sfx.gd`）统一管理音效播放：

- **顿帧期间可用**：`Sfx` 节点与全部 16 个 `AudioStreamPlayer` 对象池均使用 `PROCESS_MODE_ALWAYS`，确保 `Juice.hitstop()` 暂停场景树期间音效仍能即时播放。
- **对象池复用**：预创建 `POOL_SIZE = 16` 个 `AudioStreamPlayer`（总线 `Master`），优先选取空闲播放器；全部占用时轮询复用最旧实例。
- **音高随机偏移**：每次播放按配置表 `[pitch_min, pitch_max]` 随机抽取，再乘以调用方传入的 `pitch_multiplier`（并钳制在 `[0.25, 4.0]`），避免重复动作听感机械。
- **防叠音节流**：按音效 ID 记录上次播放时间（`Time.get_ticks_msec() * 0.001`），距离上次不足 `min_interval` 秒时跳过，防止同帧多目标命中叠加爆音。
- **多变体扩展**：`SFX_CONFIG` 的 `streams` 为数组，后续只需向数组追加同类型音频即可自动随机抽选。

### 公共接口

| 成员 | 说明 |
| --- | --- |
| `signal sfx_played(id: StringName, pitch_scale: float, volume_db: float)` | 每次实际播放时发出，供调试或自动化测试校验。 |
| `@export var enabled: bool = true` | 全局音效开关。 |
| `@export var master_volume_db: float = 0.0` | 全局音量偏移（`-40.0 ~ 6.0 dB`）。 |
| `play(id: StringName, pitch_multiplier: float = 1.0, volume_offset_db: float = 0.0) -> AudioStreamPlayer` | 播放指定 ID 的音效；未启用、未知 ID 或处于节流冷却时返回 `null`。 |
| `has_sfx(id: StringName) -> bool` | 检查 ID 是否已注册且包含可用音频流。 |
| `reset_cooldowns() -> void` | 清空节流计时表（主要用于自动化测试）。 |

## 2. 当前已接入音效清单

| 音效 ID | 音频资源（`assets/sfx/`） | 音量 (`volume_db`) | 随机音高区间 | 节流 (`min_interval`) | 触发位置与倍率 |
| --- | --- | --- | --- | --- | --- |
| `combat_sword_light` | `sword_swing_01.wav` | `-3.0` | `0.93 ~ 1.07` | `0.02s` | [player/basic_attack.gd](../player/basic_attack.gd)：普攻 1 段 `1.0`、普攻 2 段 `1.06`、空中竖劈 `1.03`、双飞刀派生 `1.14` |
| `combat_hit_enemy` | `sfx_hit_01.wav` | `10.0` | `0.92 ~ 1.10` | `0.03s` | [player/basic_attack.gd](../player/basic_attack.gd) 的 `play_hit_feedback()`（统一覆盖普攻、上下劈、下砸冲击波、双飞刀与离剑之见） |
| `combat_parry` | `combat_parry_01.wav` | `0.0` | `0.97 ~ 1.05` | `0.02s` | [player/player.gd](../player/player.gd) 的 `_on_parried()` |
| `combat_warning` | `sfx_warning.wav` | `-10.5` | `0.78 ~ 0.86` | `0.06s` | [enemies/ruin_sword.gd](../enemies/ruin_sword.gd) 的 `_enter_flash()`（古剑十字闪光预警）；[enemies/kisume_boss.gd](../enemies/kisume_boss.gd) 的 `_spawn_flash_vfx()`（琪斯美主十字闪光预警，不含冲刺途中的小拐角火花） |
| `ancient_sword_thrust` | `ancient_sword_thrust.ogg` | `0.0` | `0.94 ~ 1.06` | `0.05s` | [enemies/ruin_sword.gd](../enemies/ruin_sword.gd) 的 `_begin_dash()`（古剑前刺） |
| `enemy_slash` | `enemy_slash.wav` | `-2.0` | `0.90 ~ 1.10` | `0.04s` | [enemies/ruin_fighter.gd](../enemies/ruin_fighter.gd) 的 `_begin_swing()`（重击/突进倍率 `0.90`，其余 `1.0`）；[enemies/enemy_melee.gd](../enemies/enemy_melee.gd) 的挥击阶段 |
| `player_hurt` | `player_hurt.wav` | `0.0` | `0.94 ~ 1.06` | `0.05s` | [player/player.gd](../player/player.gd) 的 `_on_damaged()`（受击且非死亡/无敌/受击保护期间触发） |
| `move_dash` | `move_dash_01.mp3` | `-2.0` | `0.94 ~ 1.06` | `0.03s` | [player/player.gd](../player/player.gd) 的 `_try_start_dash()` |

> **说明**：`sword_swing_01.wav` 原始素材为 `2.0030s`（含两段挥剑与前半段前摇），现已根据波形裁剪为 **`0.2450s`**（截取原音频 `0.255s ~ 0.500s` 的主挥砍峰值段），并添加 `5ms` 淡入与 `20ms` 淡出消除首尾爆音。

## 3. 已注册但暂未启用 / 待接入资源

以下条目保留在 `SFX_CONFIG` 中但当前逻辑**已取消触发**：

- `move_jump`（`move_jump_01.mp3`）：地面起跳与二段跳音效已按手感需求取消。
- `move_land_heavy`（`move_land_heavy_01.mp3`）：重落地与下冲砸地音效已按手感需求取消。

以下音频文件已存放在 `assets/sfx/`，暂未注册到 `autoload/sfx.gd`：

- `shield_block_01.wav`
- `barrel_break.wav`
- `barrel_hit_wall.wav`
- `barrel_rolling.mp3`

## 4. 新增与调整音效

1. 将音频文件放入 `assets/sfx/`，并使用 Godot 导入生成对应 `.import` 文件（无头导入命令：`godot --headless --path . --editor --import --quit`）。
2. 在 [autoload/sfx.gd](../autoload/sfx.gd) 中添加常量 ID 与 `SFX_CONFIG` 配置项（`streams`、`volume_db`、`pitch_min`、`pitch_max`、`min_interval`）。
3. 在对应脚本通过 `var sfx := get_node_or_null("/root/Sfx")` 安全获取节点并调用 `sfx.play(&"...")`。
4. 若需要区分连段或变体，传入 `pitch_multiplier` 与 `volume_offset_db`，避免重复维护多份音频文件。

## 5. 验证

改动音效配置或触发点后，建议运行：

```sh
godot --headless --path . res://ui/main.tscn --quit-after 5
godot --headless --path . --script res://tests/sfx_test.gd
```

[tests/sfx_test.gd](../tests/sfx_test.gd) 覆盖：
- `Sfx` Autoload 注册完整性与播放器池 `PROCESS_MODE_ALWAYS`；
- `sword_swing_01.wav` 可加载且已截断至 `<= 1.0s`；
- 跳跃、二段跳、下冲砸地及高低速落地不再触发 `move_jump` / `move_land_heavy`；
- 冲刺、普攻 1/2 段、命中假人、弹反成功均正确触发对应音效；
- 同帧高频调用受 `min_interval` 节流；
- 随机音高偏移落在配置区间内且具有随机变化。
