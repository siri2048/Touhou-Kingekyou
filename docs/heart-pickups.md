# 红心道具放置与使用说明

项目提供两种可直接在 Godot 编辑器中拖拽摆放的红心预制场景，共用竖向细长亮红光粒子特效（`HeartPickup.spawn_heal_particles()`），并分别使用 `heart_pickup`（`assets/sfx/heart_pickup.wav`）与 `max_health_pickup`（`assets/sfx/max_health_pickup.wav`）拾取音效。

## 1. 道具一览

| 道具 | 预制场景 | 脚本 | 贴图（横向 6 帧） | 触发方式 | 物理行为 | 效果 |
| --- | --- | --- | --- | --- | --- | --- |
| **回复小红心** | [common/heart_pickup.tscn](../common/heart_pickup.tscn) | [common/heart_pickup.gd](../common/heart_pickup.gd) | `assets/heart_object.png` (`48×7`) | 玩家**身体触碰**（满血不吸收） | 默认受重力并落地弹跳；可关闭 `affected_by_gravity` 改为空中漂浮 | 回复 `heal_amount` 点生命（默认 `1`） |
| **最大生命值红心** | [common/max_health_pickup.tscn](../common/max_health_pickup.tscn) | [common/max_health_pickup.gd](../common/max_health_pickup.gd) | `assets/max_health_object.png` (`84×13`) | 玩家**普攻命中**（触碰不触发，飞刀/敌方攻击静默忽略） | 始终不受重力，在摆放高度上下缓慢漂浮 | 增加 `max_life_bonus` 点最大生命值（默认 `1`），默认同时回满当前生命，并在拾取位置弹出 UI 红心槽，沿先慢后快再慢的贝塞尔曲线飞入右侧 `HeartBar` |

## 2. 在关卡中放置红心（推荐方式）

1. 打开目标关卡场景（例如 `level/Level1/main.tscn`、`level/Level2/main.tscn`、`level/Level3/main.tscn`）。
2. 建议在场景根节点下创建一个名为 `Pickups` 的 `Node2D` 用于统一收纳道具（非必需）。
3. 从文件系统面板将以下预制场景直接拖入 `Pickups` 节点（或使用「实例化子场景」`Ctrl+Shift+A`）：
   - 摆回复小红心：`res://common/heart_pickup.tscn`
   - 摆最大生命值红心：`res://common/max_health_pickup.tscn`
4. 在 2D 视口中直接拖动到目标位置即可，两份预制场景都带有贴图预览，无需运行即可对齐平台与高度。
5. 在右侧 **Inspector** 按需调整参数：

### 回复小红心（`HeartPickup`）常用参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `heal_amount` | `1` | 拾取后回复的生命值 |
| `affected_by_gravity` | `true` | `true` 为落地弹跳（如 Boss 弹出）；摆放悬空红心时设为 `false` |
| `float_amplitude` / `float_speed` | `4.0` / `2.6` | 悬空模式下的上下漂浮幅度与速度 |
| `pickup_delay` | `0.12s` | 生成后短暂延迟再允许拾取 |
| `anim_fps` | `10.0` | 6 帧循环动画帧率 |

### 最大生命值红心（`MaxHealthPickup`）常用参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `max_life_bonus` | `1` | 击中后增加的最大生命值上限 |
| `also_heal` | `true` | `true` 同时回满当前生命并飞出满心槽位；`false` 仅加空心槽位 |
| `float_amplitude` / `float_speed` | `5.0` / `2.4` | 上下缓慢漂浮的幅度与速度 |
| `anim_fps` | `8.0` | 6 帧循环动画帧率 |

> **说明**：`MaxHealthPickup` 使用 `Hurtbox`（`collision_layer = 64`，`collision_mask = 8`）只响应玩家的 `BasicAttack` 普攻挥砍；`ignores_hit` 回调会静默忽略飞刀与其他攻击，不会触发格挡火花或误耗。

## 3. 代码动态生成示例

```gdscript
const HEART_SCENE := preload("res://common/heart_pickup.tscn")
const MAX_HEALTH_SCENE := preload("res://common/max_health_pickup.tscn")

# 生成一颗落地弹跳的回复小红心
var heart := HEART_SCENE.instantiate() as CharacterBody2D
heart.position = spawn_pos
heart.velocity = Vector2(130.0, -300.0)
parent_node.add_child(heart)

# 生成一颗悬空、需普攻触发的最大生命值红心
var max_heart := MAX_HEALTH_SCENE.instantiate() as Node2D
max_heart.position = spawn_pos
# max_heart.also_heal = false  # 如需仅加空心槽位
parent_node.add_child(max_heart)
```

## 4. 验证命令

```sh
godot --headless --path . --script res://tests/heart_bar_test.gd
godot --headless --path . --script res://tests/max_health_pickup_test.gd
godot --headless --path . --script res://tests/kisume_boss_test.gd
```
