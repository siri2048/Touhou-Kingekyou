# 工程配置、协作约定与统一映射表

本页的工程设置以根目录的 `project.godot` 为准。战斗默认值可在脚本导出属性中定义，也可由关卡或角色场景覆盖。

---

## 1. 工程配置与 Git 协作底线

* **Godot 版本与渲染器**。工程的 `config/features` 标记为 **Godot 4.8 / Forward Plus**。macOS 上的 4.7.2 可无头导入并跑通选关流程，画面可在对应版本的编辑器里检查。Windows 配置使用 `d3d12`。项目启用 `rendering/viewport/hdr_2d`，关卡通过 `WorldEnvironment` 和 `common/bloom_control.gd` 调整泛光。
* **窗口与纹理过滤：** 视口高度 `640`、`window/stretch/mode = "canvas_items"`，全局默认纹理过滤为 `default_texture_filter = 3`（Nearest + Mipmap）。
* **全局单例（Autoload）：**
  * `Juice`（`res://autoload/juice.gd`）：全局顿帧、单轴/双轴震屏、冻结期输入采样与补发。
  * `InputBuffer`（`res://autoload/input_buffer.tscn`）：按角色维护的攻击/冲刺预输入队列。
  * `Bgm`（`res://autoload/bgm.gd`）用独立的 `BGM` 总线播放背景音乐。音量默认 70%，保存在 `user://music.cfg`，三个存档槽共用。
* **`project.godot` 与场景隔离：** 修改物理层、输入映射、Autoload 或窗口设置前先与团队同步；尽量避免随意打开并保存他人负责的 `.tscn`，防止无关的节点序列化重排冲突。
* **资源命名**。新资源优先用小写下划线，例如 `sakuya_run_atlas.png`。引用现有的 `level/`、`begin story/` 等路径时，沿用仓库里的大小写与空格。预览图（`*_preview.gif` / `*_4x.png`）放在 `assets/` 之外。

### 界面字体

**全局换字体**：在 Godot 的「项目 → 项目设置 → 常规 → GUI → 主题 → Custom Font」选择字体文件，重新运行游戏即可。如果找不到该选项，请打开「高级设置」并搜索 `custom_font`。

唯一配置项是 [project.godot](../project.godot) 的 `gui/theme/custom_font`，当前使用 [Unifont 16.0.04](../assets/ui/fonts/unifont-16.0.04.ttf)。标题、开场、选关、战斗 HUD、结算和调试界面都继承这套字体。要恢复原字体，选择 [Noto Sans SC Regular](../assets/ui/fonts/noto_sans_sc_regular.otf)。

首次打开项目时先等待资源导入完成。如果编辑器启动时提示无法载入全局字体，导入完成后重启编辑器即可应用。

新增界面沿用项目默认字体，场景仍可设置字号、颜色和间距。需要在脚本里绘制文字时，使用对应 `Control` 的 `get_theme_default_font()` 获取字体。选关地图用这个方式取得普通字体，并用 `FontVariation` 加粗。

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
| `move_left` / `move_right` | `A` / `D` 或 `←` / `→` | 左右移动、贴墙滑行 |
| `move_up` / `move_down` | `W` / `S` 或 `↑` / `↓` | 上挑、空中下劈和八方向冲刺瞄准 |
| `jump` | `Space` 或 `↑` | 地面跳跃（可变跳高）、协同瞄准向上冲刺 |
| `dash` | `X` 或 `Shift` 或 `K` | 八方向冲刺（长按持续消耗冲刺槽） |
| `attack` | `J` | 两段普攻、上挑、空中下劈 |
| `parry` | `I` | 弹反架势（成功触发顿帧、时能与强化反击） |
| `suspend_knives` | `E` | 时能技：离剑之见（悬停 3 飞刀锁定突刺） |
| `time_step` | `Q` | 时能技：停时瞬步（消耗冲刺槽瞬移（默认 224px）） |
| `private_square` | `F` | 时能技：个人空间（全场时间停止，玩家可行动且无敌） |
| `restart` | `R` | 在胜负结算画面重开当前场景 |
| `toggle_pixel_filter` | `0` 或小键盘 `0` | 开关像素化后处理滤镜 |
| 调试脚本内置 | `F3` | 在启用刷怪调试的场景中打开或关闭刷怪调试面板 |
| `ui_cancel` | `Esc` | 关卡内打开设置，再按关闭。刷怪面板打开时先关闭面板。地图中返回标题画面 |

标题、开场剧情和选关分别处理自己的菜单按键，常用操作见 [README](../README.md)。

---

## 4. 战斗仲裁与现行基准数值

* **战斗仲裁顺序（`common/hitbox.gd` + `common/hurtbox.gd`）：** `弹反（Parry）` > `拼刀（Clash）` > `敌人方向防盾（accepts_hit）` > `伤害结算`。
* **现行基准数值：**
  * **生命机制：** 玩家与主要战斗敌人当前采用**生命格（`life_count` / `lives_left`）**计数，测试场景可在 `World` 检查器调整 `player_lives` / `enemy_lives`；受击后玩家获得 `0.2s` 短暂无敌保护。
  * **弹反：** 窗口 `0.18s`，冷却 `0.6s`；弹反成功重置冷却、`+15` 时能、激活 `1.6x` 强化反击。
  * **冲刺槽：** 上限 `0.8s`，起手最低 `0.3s`，地面自然恢复 `0.24 s/s`，滞空自然恢复 `0.04 s/s`，命中恢复 `+0.12s`。
  * **时能池：** 上限 `100`（开局满 `100`），弹反 `+15`、击杀 `+10`；离剑之见耗 `20`、个人空间耗 `60`、停时瞬步耗 `0.3s` 冲刺槽。

---

## 5. 角色美术与空间基准

* **地图图格：** 统一使用 **`32 × 32 px`** 地牢瓦片，台阶自动跨步上限为 **`16 px`**（半格）。
* **咲夜的新皮肤**使用原生 `64 × 128 px` 帧，待机身高 90 px，按 1∶1 显示。`Sprite.position = (0, -46)`，普通帧锚点为 `(32, 110)`，向右的攻击原帧锚点为 `(20, 110)`。经典皮肤沿用原来的裁剪帧，精灵位置为 (0, -45)。两套皮肤的物理碰撞箱与受击框均为 `16 × 56 px`，脚底对齐节点原点。
* **默认朝向约定：** 主角咲夜的原始图集统一**面朝左侧**（`flip_h == false` 朝左，`flip_h == true` 朝右，并由 `_snap_sprite_to_pixel_grid()` 自动补偿非对称裁剪偏移）。
* **角色描边**使用 `player/pixel_outline.gdshader` 实时描边。当前像素图集使用原画颜色，法线测试场景另有独立的法线贴图样例。
