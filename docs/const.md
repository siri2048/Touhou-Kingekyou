# 工程配置、协作约定与统一映射表

> 注：本文件已按当前仓库（`project.godot` 与实际代码）同步更新。早期 5 天 Game Jam 初始草案中的部分约定（如 Compatibility 渲染器、怒气大招、固定 HP=5/30）已被现行设计替代。

---

## 1. 工程配置与 Git 协作底线

* **Godot 版本与渲染器：** 当前使用 **Godot 4.7（4.7.2）**，渲染器为 **`Forward Plus`**（Windows 默认 `d3d12`），项目已开启 **`rendering/viewport/hdr_2d = true`** 与 `WorldEnvironment` HDR Bloom（采用 `glow_bloom = 0` + 阈值触发策略，配合逐节点 `common/bloom_control.gd` 防止角色过曝）。
* **窗口与纹理过滤：** 视口高度 `640`、`window/stretch/mode = "canvas_items"`，全局默认纹理过滤为 `default_texture_filter = 3`（Nearest + Mipmap）。
* **全局单例（Autoload）：**
  * `Juice`（`res://autoload/juice.gd`）：全局顿帧、单轴/双轴震屏、冻结期输入采样与补发。
  * `InputBuffer`（`res://autoload/input_buffer.tscn`）：按角色维护的攻击/冲刺预输入队列。
* **`project.godot` 与场景隔离：** 修改物理层、输入映射、Autoload 或窗口设置前先与团队同步；尽量避免随意打开并保存他人负责的 `.tscn`，防止无关的节点序列化重排冲突。
* **资源命名全小写下划线（`snake_case`）：** 禁止中文、空格和大写混用（如 `sakuya_run_atlas.png`），预览图（`*_preview.gif` / `*_4x.png`）不要提交进 `assets/`。

---

## 2. 物理碰撞层（Collision Layers，严禁修改编号）

对应 `project.godot -> [layer_names]`：

| 层级编号 | 名称 | 用途说明 |
| --- | --- | --- |
| **Layer 1** | `World` | 地形墙体、地板、平台 |
| **Layer 2** | `PlayerBody` | 主角物理碰撞体 |
| **Layer 3** | `EnemyBody` | 敌人物理碰撞体 |
| **Layer 4** | `PlayerAttack` | 主角 `Hitbox`（普攻、飞刀等） |
| **Layer 5** | `EnemyAttack` | 敌人 `Hitbox`（近战武器、接触伤、剑波等） |
| **Layer 6** | `PlayerHurtbox` | 主角 `Hurtbox`（受击与弹反判定） |
| **Layer 7** | `EnemyHurtbox` | 敌人 `Hurtbox` |
| **Layer 8** | `Traps` | 陷阱与机关区域（预留） |

---

## 3. 统一按键映射表（Input Map，对齐 `project.godot`）

| Action 名称 | 当前键盘键位 | 对应功能 |
| --- | --- | --- |
| `move_left` / `move_right` | `A` / `D` 或 `←` / `→` | 左右移动、贴墙滑行、菜单切换 |
| `move_up` / `move_down` | `W` / `S` 或 `↑` / `↓` | 空中上挑/下劈瞄准、八方向冲刺瞄准 |
| `jump` | `Space` 或 `↑` | 地面跳跃（可变跳高）、协同瞄准向上冲刺 |
| `dash` | `X` 或 `Shift` 或 `K` | 八方向冲刺（长按持续消耗冲刺槽） |
| `attack` | `J` | 两段普攻、空中上挑/下劈、菜单确认 |
| `parry` | `I` | 弹反架势（成功触发顿帧、时能与强化反击） |
| `suspend_knives` | `E` | 时能技：离剑之见（悬停 3 飞刀锁定突刺） |
| `time_step` | `Q` | 时能技：停时瞬步（消耗冲刺槽短距瞬移） |
| `private_square` | `F` | 时能技：个人空间（展开半径 168px 时缓领域） |
| `restart` | `R` | 重开当前战斗场景 |
| `toggle_pixel_filter` | `0` 或小键盘 `0` | 开关像素化后处理滤镜 |
| *(调试内置)* | `F3` / `Esc` | 开关毛玉与旧都小怪刷怪调试面板（`ui/kedama_debug.tscn`） |

---

## 4. 战斗仲裁与现行基准数值

* **战斗仲裁顺序（`common/hitbox.gd` + `common/hurtbox.gd`）：** `弹反（Parry）` > `拼刀（Clash）` > `敌人方向防盾（accepts_hit）` > `伤害结算`。
* **现行基准数值：**
  * **生命机制：** 玩家与主要战斗敌人当前采用**生命格（`life_count` / `lives_left`）**计数，测试场景可在 `World` 检查器调整 `player_lives` / `enemy_lives`；受击后玩家获得 `0.2s` 短暂无敌保护。
  * **弹反：** 窗口 `0.18s`，冷却 `0.6s`；弹反成功重置冷却、`+15` 时能、激活 `1.6x` 强化反击。
  * **冲刺槽：** 上限 `0.8s`，起手最低 `0.3s`，自然恢复 `0.24 s/s`，命中恢复 `+0.12s`。
  * **时能池：** 上限 `100`（开局满 `100`），弹反 `+15`、击杀 `+10`；离剑之见耗 `20`、个人空间耗 `60`、停时瞬步耗 `0.3s` 冲刺槽。

---

## 5. 角色美术与空间基准

* **地图图格：** 统一使用 **`32 × 32 px`** 地牢瓦片，台阶自动跨步上限为 **`16 px`**（半格）。
* **咲夜角色规格（3D→2D 管线）：** 单帧画布 `96 × 96 px`、角色站姿身高 `64 px`、底部留白 `3 px`、`Sprite.position = (0, -45)`；物理碰撞箱与受击框均为 `16 × 56 px`（脚底对齐节点原点 `y = 0`）。
* **默认朝向约定：** 主角咲夜的原始图集统一**面朝左侧**（`flip_h == false` 朝左，`flip_h == true` 朝右，并由 `_snap_sprite_to_pixel_grid()` 自动补偿非对称裁剪偏移）。
* **描边与法线：** 不在贴图中烘焙黑边，统一由 `player/pixel_outline.gdshader` 实时像素描边，保留 `CanvasTexture.normal_texture` 供 Forward+ 2D 点光源受光。
