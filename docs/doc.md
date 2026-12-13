# Touhou Kingekyou 工程总览

## 游戏启动流程

`project.godot` → [标题画面](../ui/start.tscn) → [开场剧情](<../begin story/begin_story_game.tscn>) → [第一关](../level/main.tscn)。

开场文案在 [scene_text.gd](<../begin story/scene_text.gd>)。第一关出口解锁后，按 **R** 可通过圆形转场直接到达第二关入口的黑门。第二关出口结算可通过 [地图](../ui/level_select.tscn) 上的「继续前进」进入下一关。死亡结算和关卡内设置也可打开地图。标题画面的「设置」可以切换咲夜的新版和经典版皮肤，选择会自动保存。制作人员页面目前为占位。

游戏共有三个[存档点](../level/shared/save_point.tscn)，按地图从上到下依次对应间歇泉竖井的平台、地底风穴入口、地底风穴底部门旁。碰到旗杆会回满生命和时能，然后自动保存，对应节点由灰变蓝。点击蓝色节点，或用方向键选中后按 **J**，可从旗杆脚下以满生命和满时能复活。每个存档槽分别记录已解锁的节点。新游戏首次存档优先使用空槽，三个槽都满时覆盖最早保存的一槽，之后沿用当前槽。

标题页可用「读取存档」通过 **W/S** 或方向键选择三个存档槽并回到对应关卡，原有单槽存档可从第 1 槽读取。死亡后按 **R** 读取当前存档槽的复活点，本局还没存档时会重开当前关卡。拾取草莓、生命上限道具和技能后，收集记录会保留并更新到当前存档槽。复活点分别记录位置、当前生命、时能、冲刺槽、得分和已击败的预摆敌人。各槽还记录本局的 [怪物初见记录](../common/campaign_save.gd)。

| 关卡 | 主场景节点 | 关卡配置 |
| --- | --- | --- |
| 间歇泉竖井 | `Level1` | 剧情结束时进入。守卫和其他预摆敌人接近后出现。 |
| 地底风穴 | `Level2` | 地图向右平移 8192 像素，从第一关出口直接传送进入。 |
| 灼热地狱 | `Level3` | 地图向右平移 24576 像素，使用自己的 TileSet，进入时为空场。 |

[ui/world.gd](../ui/world.gd) 负责三个关卡的刷怪、玩家生命初始化和结算。在关卡内按 **Esc** 打开设置，可继续游戏或回到地图。从设置或结算打开地图后，按 **Esc** 返回标题画面。[ui/main.tscn](../ui/main.tscn) 是战斗调试场景，也是 `tests/practice_room.tscn` 和 `tests/duel_room.tscn` 的底场景。开启 `kedama_enabled` 的场景可按 **F3** 打开刷怪调试面板。

## 按任务查找文件

| 改动内容 | 从哪里开始 |
| --- | --- |
| 地图、摆怪、关卡数值 | [level/main.tscn](../level/main.tscn) 的各关节点与 [level/tilesets/](../level/tilesets/)。各关及战斗调试场景使用的火把在 [level/shared/](../level/shared/)。 |
| 光照、法线、阴影与泛光 | [光照系统架构与接入指南](lighting.md)，含火把（[level/shared/](../level/shared/)）、[AttackLight](../common/attack_light.gd)、[ActorShadow](../common/actor_shadow.gd) 与 [BloomControl](../common/bloom_control.gd)。 |
| 标题、选关、HUD、相机 | [ui/](../ui/)，重点是 `start`、`level_select`、`duel_hud`、`screen_layout` 和 `vertical_follow_camera.gd`。 |
| 界面边框样式 | 除开场对话（`begin story/`）外，所有 UI 框都取自 [dark_ages_ui_32px.png](../assets/ui/dark_ages_ui_32px.png)。九宫格样式在 [ui/dark_ages/](../ui/dark_ages/)（`frame_large` 大面板、`frame_small` 按钮与小框、`frame_selected` 选中态、`widget_theme` 调试面板主题）。冲刺条和 Boss 血条用 [framed_progress_bar.gd](../ui/framed_progress_bar.gd)：边框分左端、中段、右端三段拼接，Boss 血条横跨游戏主体宽度。 |
| 按键提示贴图 | 所有按键提示使用 [keycap_icon.gd](../ui/keycap_icon.gd)（取自 [simple_keys/](../assets/ui/simple_keys/) 横向三帧贴图：0 常态、1 按下、2 回弹；图集缺失的键用 `EMPTY1.png` 三段拉伸并绘字），死亡结算提示行用 [key_hint_row.gd](../ui/key_hint_row.gd)。 |
| 背景音乐 | [曲目表与分轨 MIDI](../tools/music/README.md)、[游戏用 OGG](../assets/bgm/) 和 [Bgm 播放器](../autoload/bgm.gd)。标题「设置」中用 W/S 选择「背景音乐」，A/D 或左右键调节，音量自动保存。 |
| 咲夜移动、攻击、时能技 | [player/](../player/) 的 `player.tscn`、`player.gd`、`basic_attack.gd`、`time_arts.gd`。 |
| 敌人、地面寻路和飞行路径 | [enemies/](../enemies/) 的 `enemy_base.gd`、`enemy_melee`、`kedama`、`ruin_hazard`、`ruin_fighter`、`ruin_sword` 与导航脚本。 |
| 命中判定、顿帧、输入缓存、音效 | [common/](../common/) 的 `attack_data.gd`、`hitbox.gd`、`hurtbox.gd`，以及 [autoload/](../autoload/) 的 `Juice`、`InputBuffer` 和 `Sfx`。 |
| 回复红心与最大生命值红心放置 | [红心道具放置与使用说明](heart-pickups.md)（`common/heart_pickup.tscn` 与 `common/max_health_pickup.tscn`）。 |
| 角色、地图、特效与导入 | [assets/](../assets/) 存放运行资源，[tools/](../tools/) 存放 Blender 导出、Godot 导入和法线生成脚本。 |
| 回归测试与效果预览 | [tests/](../tests/) 存放独立测试脚本、练习房和画面预览。 |

## 验证

在仓库根目录运行。以下命令假定可执行文件名为 `godot`，也可以使用其绝对路径。

```sh
# 首次运行或移动资源后，先导入项目。
godot --headless --path . --editor --import

# 加载默认入口和指定关卡。
godot --headless --path . --quit-after 60
godot --headless --path . res://level/main.tscn --quit-after 60

# 可独立运行的战斗、敌人及 Boss 回归。
godot --headless --path . --script res://tests/combat_test.gd
godot --headless --path . --script res://tests/ruins_test.gd
godot --headless --path . --script res://tests/kisume_boss_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/bgm_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/merged_levels_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/campaign_save_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/save_point_test.gd
```

改动流程时，从标题画面完成剧情进入第一关，再验证地图上的节点解锁、复活和关卡推进。改动光照或像素特效时，用图形模式打开 [法线测试场景](../tests/normal-map-test.tscn) 或受影响的新关卡，并检查日志中的脚本和资源加载错误。

改动字体或中文文案后，用图形模式检查标题、开场和选关，再直接运行 [战斗调试场景](../ui/main.tscn) 查看 HUD 和 **F3** 刷怪面板。在 [主场景](../level/main.tscn) 的第一关确认死亡结算中的「你已倒下」和「按 R 键重新开始」都完整显示。字体配置见 [界面字体](const.md#界面字体)。

## 专项文档

- [工程配置、碰撞层和按键](const.md)
- [玩家动作](player-action.md)、[战斗、技能和调参](combat.md)、[音效系统](audio.md)与[无敌帧系统](invincibility.md)
- [敌人设计](enemies.md)、[Boss 琪斯美全解析](kisume-boss.md)、[红心道具放置与使用说明](heart-pickups.md)与[角色和地图尺寸](size-rule.md)
- [光照、阴影与法线系统](lighting.md)与[3D 转 2D 动画与法线贴图](3d-to-2d-pixel-pipeline.md)
- [Game Jam 原始策划与早期快照](archive/game-jam-plan.md)和 [AI 对话记录](ai/conversation.md)
