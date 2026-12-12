# 光照、阴影与法线系统

本文档总结项目当前已落地的 2D 光照系统结构、模块接口约定与排查经验，并提供为场景物体接入**法线贴图**与**阴影**（含 2D 光线遮挡阴影与角色/怪物平滑投影）的标准步骤。

> 角色 3D 转 2D 像素序列帧与角色法线图集导出流程另见 [3D 转 2D 动画与法线贴图](3d-to-2d-pixel-pipeline.md)。

---

## 一、系统总览与渲染基准

- **引擎与渲染器**：[project.godot](../project.godot) 为 **Godot 4.8 / Forward Plus**（Windows 驱动 `d3d12`），启用 `rendering/viewport/hdr_2d = true`。
- **像素过滤**：像素图集、地形瓦片、道具和法线 `CanvasTexture` 统一使用 `texture_filter = 1`（Nearest）。

### 分层架构

1. **环境与后处理基座**
   - `WorldEnvironment`：负责 HDR Glow/Bloom。标准战斗场景配置为 `background_mode = 3`、`glow_enabled = true`、`glow_normalized = true`、`glow_intensity = 0.9`、`glow_strength = 1.15`、`glow_blend_mode = 0`、`glow_hdr_threshold = 1.2`；[tests/normal-map-test.tscn](../tests/normal-map-test.tscn) 使用较柔和的 `glow_intensity = 0.7`、`glow_strength = 1.1`。
   - `AmbientModulate`（`CanvasModulate`）：统一底色 `Color(0.32, 0.35, 0.44, 1.0)`，压暗环境以凸显火把与攻击光照对比。
2. **光源系统**
   - 固定火把：[level/shared/normal_map_torch.tscn](../level/shared/normal_map_torch.tscn) 与 [level/shared/normal_map_torch.gd](../level/shared/normal_map_torch.gd)。
   - 战斗与特效点光源工厂：[common/attack_light.gd](../common/attack_light.gd)（`AttackLight`）。
   - 敌方自发光实体：如 [enemies/ruin_hazard.gd](../enemies/ruin_hazard.gd) 中的鬼火/泡泡（`_flame_light`）及 [enemies/kisume_wisp_bullet.gd](../enemies/kisume_wisp_bullet.gd)。
3. **表面法线与地形遮挡**
   - 通过 `CanvasTexture` 将漫反射贴图与 OpenGL 2D 法线贴图绑定。
   - 在 `TileSet` 中启用 `occlusion_layer_0`（`light_mask = 1`），由实心瓦片向背景投射 2D 光线遮挡阴影。
4. **角色/怪物动态投影**
   - 通用组件 [common/actor_shadow.gd](../common/actor_shadow.gd)（`ActorShadow`）+ 场景自动管理器 [common/scene_shadow_manager.gd](../common/scene_shadow_manager.gd)（挂于 `ActorShadows` 节点）。
   - 整合多光源距离与能量向量生成 C¹ 连续墙面剪影，并通过物理射线绘制脚底接地椭圆影。
   - 测试场景另有单目标版本 [tests/player_shadow.gd](../tests/player_shadow.gd)。
5. **逐节点泛光控制**
   - [common/bloom_control.gd](../common/bloom_control.gd)（`BloomControl`）+ [assets/shaders/bloom_control.gdshader](../assets/shaders/bloom_control.gdshader)，在不改动原节点树路径、动画轨道或原有材质的前提下独立开关/调节节点 Bloom。

### 各场景当前接入状态

| 场景 | 环境与光源 | 法线贴图与遮挡 | `ActorShadows` 动态投影 | 说明 |
| --- | --- | --- | --- | --- |
| [tests/normal-map-test.tscn](../tests/normal-map-test.tscn) | `WorldEnvironment` + `AmbientModulate` + 固定/鼠标火把 | `dungeon_tileset.tres` + `Props`（含 `BloomControl`） | 使用单目标 [tests/player_shadow.gd](../tests/player_shadow.gd) | 完整调试与对比场景，带快捷键 HUD |
| [ui/main.tscn](../ui/main.tscn) | `WorldEnvironment` + `AmbientModulate` + 16 支 `FixedTorches` | `BackgroundWall`（4712 格）+ `SolidBlocks`（`light_mask = 2`）+ 20 个 `Props` | 已接入（玩家 + 除鬼火外全部怪物） | 战斗调试与预览基准场景 |
| [level/Level1/main.tscn](../level/Level1/main.tscn) | `WorldEnvironment` + `AmbientModulate` + `FixedTorches` | `BackgroundWall` + `SolidBlocks`（`light_mask = 2`）+ 独立 `dungeon_tileset.tres` | 未挂载 | 正式关卡敌人位于 `Enemies` 子容器下 |
| [level/Level2/main.tscn](../level/Level2/main.tscn) | `WorldEnvironment` + `AmbientModulate` + `FixedTorches` | `BackgroundWall` + `SolidBlocks`（`light_mask = 2`）+ 独立 `dungeon_tileset.tres` | 未挂载 | 同上 |
| [level/Level3/main.tscn](../level/Level3/main.tscn) | `WorldEnvironment` + `AmbientModulate` + `FixedTorches` | `BackgroundWall` + `SolidBlocks`（`light_mask = 2`）+ 独立 `dungeon_tileset.tres` | 未挂载 | 同上 |

---

## 二、核心模块与接口约定

### 2.1 光照掩码（`light_mask` / `cull_mask`）与 `z_index` 分层

#### 防自遮挡掩码约定

`TileSet` 的 `occlusion_layer_0/light_mask = 1`，火把 `PointLight2D` 的 `range_item_cull_mask = 3`（照亮 bit 1 + bit 2），而 `shadow_item_cull_mask` 保持默认 `1`（阴影只落在 bit 1 上）。通过将实心块放到 bit 2，可避免实心墙体表面被自己的遮挡多边形挡黑：

| 节点 / 资源 | `light_mask` / `cull_mask` | 效果说明 |
| --- | --- | --- |
| `TileSet` `occlusion_layer_0` | `light_mask = 1` | 仅阻挡 bit 1 上的阴影投射 |
| 火把 `FlameLight`（`PointLight2D`） | `range_item_cull_mask = 3`，`shadow_enabled = true` | 照亮 bit 1 + bit 2；向 bit 1 投射 2D 阴影 |
| `AttackLight`（`PointLight2D`） | `range_item_cull_mask = 3`，`shadow_enabled = false` | 照亮 bit 1 + bit 2；不产生硬阴影 |
| `BackgroundWall`、`Props`、角色/敌人 | `light_mask = 1`（默认） | 正常受光，并接收地形投射的 2D 阴影 |
| `SolidBlocks`（实心瓦片层） | `light_mask = 2` | 正常接收法线照明，**免疫 bit 1 自遮挡阴影** |
| `TorchSprite`（火把精灵） | `light_mask = 3` | 接收全部光源照明 |

#### 标准 `z_index` 渲染顺序

| 层级 | 节点 | `z_index` | 备注 |
| --- | --- | --- | --- |
| 背景墙 | `BackgroundWall` | `-90` | `collision_enabled = false` |
| 墙面投影 | `ActorShadow/WallProjectedShadows` | `-85` | `z_as_relative = false`，`LIGHT_MODE_UNSHADED` |
| 背景装饰道具 | `Props` | `-82` | 静态 `Sprite2D` + `CanvasTexture` |
| 实心地形 | `SolidBlocks` | `-80` | `light_mask = 2` |
| 脚底接地影 | `ActorShadow` 本体 | `-75` | `z_as_relative = false`，`_draw()` 双层椭圆 |
| 固定火把 | `FixedTorches` | `-40` | 位于角色与实心墙前景之间 |
| 角色、敌人、特效 | `Player` / 怪物 / VFX | `>= 0` | 正常参与深度与光照 |

### 2.2 法线贴图约定与离线生成工具

- **坐标系**：Godot 4 2D 使用 OpenGL 标准——`+X` 向右（`R > 128`）、`+Y` 向上（`G > 128`）、`+Z` 朝向镜头（`B > 128`）；平法线为 `(128, 128, 255)`。
- **生成注意事项**：
  - 使用 `scipy.ndimage.correlate` 计算 Scharr 梯度（不要用 `convolve`，否则卷积核旋转 180° 会反转 XY 极性）。
  - 透明轮廓外扩 `1px` 有效法线（`encode_normal_map`），避免线性/mipmap 采样出现黑边接缝。
  - 可无缝拼接的砖墙与内转角图块使用 `place_padded_region`（边缘填充 `pad = 8`）计算法线，防止图集空白边界产生虚假斜面暗边。
  - 避免把黑描边烘焙进漫反射与法线贴图，统一交给运行时 Shader（如 [player/pixel_outline.gdshader](../player/pixel_outline.gdshader)）。

#### 现有生成脚本与产物

| 脚本 / 命令 | 输入 | 输出 | 对应用途 |
| --- | --- | --- | --- |
| `python tools/generate_dungeon_normal_map.py --atlas dungeon_32px` | `assets/dungeon_32px.png` | `assets/dungeon_32px_normal.png` | [assets/dungeon_tileset.tres](../assets/dungeon_tileset.tres) `sources/2` 与场景 `Props` |
| `python tools/generate_dungeon_normal_map.py --atlas dungeon-tileset` | `assets/dungeon-tileset.png`（调用 [tools/hd_pixel_upscale.py](../tools/hd_pixel_upscale.py)） | `assets/dungeon-tileset-32px.png`（1×1 高清）+ `assets/dungeon-tileset-32px-normal.png` | [assets/dungeon_tileset.tres](../assets/dungeon_tileset.tres) `sources/0` |
| `python tools/generate_torch_normal_map.py` | `assets/torch.png` | `assets/torch_normal.png` | [level/shared/normal_map_torch.tscn](../level/shared/normal_map_torch.tscn) |
| [tools/render_pixel_spritesheet.ps1](../tools/render_pixel_spritesheet.ps1) | Blender 3D 模型与动作 FBX | `*_atlas.png` + `*_atlas_normal.png` + `*_atlas.json` | 角色序列帧，详见 [3d-to-2d-pixel-pipeline.md](3d-to-2d-pixel-pipeline.md) |

### 2.3 火把组件（`level/shared/normal_map_torch.tscn` / `.gd`）

节点结构：
- `NormalMapTorch`（`Node2D`，挂载 [level/shared/normal_map_torch.gd](../level/shared/normal_map_torch.gd)）
  - `TorchSprite`（`AnimatedSprite2D`）：8 帧 `burn` 动画，通过 `AtlasTexture` 引用绑定了 `torch.png` + `torch_normal.png` 的 `CanvasTexture`（`texture_filter = 1`），`modulate = Color(1.35, 1.25, 1.15, 1)`，`light_mask = 3`。
  - `FlameLight`（`PointLight2D`）：`256×256` 径向 `GradientTexture2D`，`range_item_cull_mask = 3`，`shadow_enabled = true`，`shadow_color = Color(0, 0, 0, 0.85)`，`shadow_filter = 1`，`shadow_filter_smooth = 1.5`。

导出属性默认值：

| 属性 | 默认值 | 说明 |
| --- | --- | --- |
| `light_color` | `Color(1.0, 0.78, 0.28, 1.0)` | 暖黄火炬色 |
| `base_energy` | `5.2` | 基准能量（范围 `0.0 ~ 12.0`） |
| `light_height` | `56.0` | 光源 Z 高度（范围 `1.0 ~ 200.0`） |
| `light_scale` | `2.3` | 渐变贴图缩放（范围 `0.2 ~ 6.0`） |
| `shadows_enabled` | `true` | 是否投射 2D 遮挡阴影 |
| `flicker_enabled` | `true` | 是否开启多频叠加摇曳 |
| `flicker_energy_amplitude` | `0.24` | 能量摇曳幅度 |
| `flicker_position_amplitude` | `1.1` | 焰心位置微晃幅度（px） |
| `flicker_speed` | `9.0` | 摇曳速率 |
| `flame_core_offset` | `Vector2(-0.5, -2.0)` | 焰心相对节点中心偏移（自动按世界坐标生成随机相位） |

公共方法：`apply_light_settings(energy: float, height: float, scale_value: float) -> void`。

### 2.4 动态战斗/特效点光源（`common/attack_light.gd`）

工厂方法签名：

```gdscript
static func create(
	parent: Node2D,
	light_color: Color,
	energy: float,
	light_scale: float,
	light_height: float = 32.0,
	local_pos: Vector2 = Vector2.ZERO
) -> PointLight2D
```

接口约定：
- 全工程复用静态缓存的 `256×256` 径向 `GradientTexture2D`，避免出刀时重复分配贴图。
- 创建的节点固定命名为 `AttackPointLight`，`range_item_cull_mask = 3`，`shadow_enabled = false`。
- 光源随 `parent` 释放而销毁，调用方负责根据动画进度衰减 `energy`。
- 在编辑器类缓存尚未刷新的无头 `--script` 测试中，建议通过 `const AttackLightHelper := preload("res://common/attack_light.gd")` 调用。

当前已接入位置：
- 玩家攻击与技能：[player/slash_visual.gd](../player/slash_visual.gd)、[player/flying_knives.gd](../player/flying_knives.gd)、[player/suspended_knife.gd](../player/suspended_knife.gd)、[player/dash_jet.gd](../player/dash_jet.gd)、[player/dive_slam_vfx.gd](../player/dive_slam_vfx.gd)。
- 通用战斗与拾取：[common/attack_impact.gd](../common/attack_impact.gd)、[common/parry_success.gd](../common/parry_success.gd)、[common/time_field_clock.gd](../common/time_field_clock.gd)、[common/heart_pickup.gd](../common/heart_pickup.gd)。
- 敌方特效与实体：[enemies/shield_block_vfx.gd](../enemies/shield_block_vfx.gd)、[enemies/ruin_hazard.gd](../enemies/ruin_hazard.gd)（鬼火与泡泡）、[enemies/kisume_wisp_bullet.gd](../enemies/kisume_wisp_bullet.gd)。

### 2.5 动态角色/怪物影子（`ActorShadow` 与 `SceneShadowManager`）

#### `common/actor_shadow.gd`（`class_name ActorShadow`）

| 导出属性 | 默认值 | 说明 |
| --- | --- | --- |
| `shadow_enabled` | `true` | 影子总开关 |
| `ground_shadow_alpha` | `0.72` | 脚底接地椭圆影基础透明度 |
| `wall_shadow_alpha` | `0.78` | 墙面投影剪影基础透明度 |
| `max_light_distance` | `340.0` | 光源影响截断距离（px） |
| `max_wall_offset` | `22.0` | 墙面剪影最大偏移（px） |
| `projection_height_floor` | `40.0` | 光源投影最小虚拟高度，防止贴近时骤翻 |
| `max_ground_ray_distance` | `200.0` | 脚底地面射线最大探测距离（px） |
| `smoothing_speed` | `20.0` | 指数平滑速率（`0` 为关闭平滑） |
| `ground_radius_x` | `14.0` | 接地椭圆 X 半径（绑定时按碰撞箱自动推导） |

公共方法：
- `bind_actor(target_actor: CharacterBody2D, alpha_scale: float = 1.0) -> void`
- `update_with_lights(lights: Array[PointLight2D], delta: float = 0.0) -> void`

行为约定：
- **精灵解析**：优先查找子节点 `Sprite`，其次 `Sprite2D`；自动解包 `CanvasTexture.diffuse_texture`，并每帧同步 `region_enabled`、`region_rect`、`hframes`、`vframes`、`frame`、`flip_h`、`flip_v`、`offset`、`centered`、`global_rotation`、`global_scale`。
- **尺寸推导**：按顺序查找 `PhysicsBox`、`CollisionShape2D`、`Body`，读取 `position.y` 作为躯干高度，并根据 `RectangleShape2D` / `CircleShape2D` 推导 `ground_radius_x`（钳制在 `10.0 ~ 22.0`）。
- **隐藏与死亡消隐**：当目标或精灵不可见，或 `"state" in _actor and int(_actor.get("state")) == 2` 时，自动隐藏阴影并重置滤波状态。
- **地面射线**：从 `_actor.global_position + Vector2(0, -4)` 向 `+Y` 检测 **Layer 1 (`World`)**，并排除自身 RID。
- **多光源连续积分**：按 `smoothstep` 距离衰减乘以 `clamp(energy / 5.2, 0.0, 1.25)` 加权平均三维软投影向量 `delta / sqrt(dist^2 + h^2)`，再经 `1.0 - exp(-smoothing_speed * delta)` 平滑滤波，确保光源从角色一侧移到另一侧时影向连续过渡不跳变。

#### `common/scene_shadow_manager.gd`（挂于 `ActorShadows`）

| 导出属性 / 方法 | 默认值 / 签名 | 说明 |
| --- | --- | --- |
| `shadow_enabled` | `true` | 批量影子开关 |
| `light_roots` | `[NodePath("../FixedTorches")]` | 递归采集 `PointLight2D` 的根节点列表 |
| `include_wisp_lights` | `true` | 额外采集父节点下鬼火（`RuinHazard.Kind.WISP`）的 `_flame_light` |
| `refresh_shadows` | `(delta: float = 0.0) -> void` | 补注册新节点、清理已释放节点并刷新所有影子 |
| `has_shadow_for` | `(actor: Node) -> bool` | 查询目标是否已挂载有效影子 |

自动纳管与排除规则：
- 监听父节点 `child_entered_tree`，仅纳管父节点的**直接子节点**。
- 目标需为 `CharacterBody2D`，且属于 `player` 分组或继承 `EnemyBase`。
- 自动排除鬼火（`RuinHazard.Kind.WISP`）；对泡泡（`RuinHazard.Kind.BUBBLE`）自动设置 `alpha_scale = 0.4`。

### 2.6 逐节点泛光控制（`common/bloom_control.gd`）

| 导出属性 | 默认值 | 说明 |
| --- | --- | --- |
| `bloom_enabled` | `true` | `false` 时强制输出 `bloom_strength = 0.0` |
| `bloom_strength` | `1.0` | 范围 `0.0 ~ 2.0`；`1.0` 保持原效果且零额外渲染开销 |
| `target` | `null` | 留空控制父节点，也可指定其他 `CanvasItem` |

机制与约定：
- 当偏离默认状态（`not bloom_enabled` 或 `bloom_strength != 1.0`）时，动态在父级插入携带 [assets/shaders/bloom_control.gdshader](../assets/shaders/bloom_control.gdshader) 的 `CanvasGroup`，仅通过 `RenderingServer.canvas_item_set_parent` 重定向渲染层级，保留原节点路径、动画轨道、碰撞与原有 `ShaderMaterial`。
- 自动同步当前视口 `WorldEnvironment.environment.glow_hdr_threshold`（无环境节点时回退为 `1.2`）。
- 现行策略：玩家精灵、敌人精灵与血条关闭泛光（避免火把附近过曝）；陶罐、琪斯美尖刺等设 `bloom_strength = 0.1 ~ 0.2`；火把、鬼火、攻击特效保持默认泛光。

---

## 三、如何给某个场景物体添加法线贴图

### 1. 静态装饰 / 道具（`Sprite2D`）

1. **准备同尺寸法线贴图**：遵循 OpenGL `+Y up` 标准，可复用 [tools/generate_dungeon_normal_map.py](../tools/generate_dungeon_normal_map.py) 中的 `height_to_normal`、`encode_normal_map` 等函数生成。确保透明边缘外扩 `1px`，不要烘焙黑描边。
2. **创建 `CanvasTexture` 并绑定到 `Sprite2D`**：在资源面板新建 `.tres` 或在 `.tscn` 内添加 SubResource，填入漫反射与法线贴图，过滤设为 Nearest（`texture_filter = 1`）。参考 [ui/main.tscn](../ui/main.tscn) 中 `Props` 的最小配置：

   ```ini
   [sub_resource type="CanvasTexture" id="CanvasTexture_prop"]
   diffuse_texture = ExtResource("prop_diffuse")
   normal_texture = ExtResource("prop_normal")
   texture_filter = 1

   [node name="MyProp" type="Sprite2D" parent="Props"]
   texture_filter = 1
   z_index = -82
   texture = SubResource("CanvasTexture_prop")
   region_enabled = true
   region_rect = Rect2(422, 423, 21, 34)
   ```

3. **检查掩码与泛光**：背景道具保持默认 `light_mask = 1`。若靠近火把时表面高光泛光过强，在该 `Sprite2D` 下添加 `BloomControl` 子节点（脚本 `res://common/bloom_control.gd`），设置 `bloom_strength = 0.2` 或 `bloom_enabled = false`。

### 2. 序列帧动画物体（`AnimatedSprite2D` / `AnimationPlayer`）

- **`AnimatedSprite2D`**：先创建绑定整张图集与对应法线图集的 `CanvasTexture`，再在 `SpriteFrames` 中让每一帧的 `AtlasTexture.atlas` 指向该 `CanvasTexture`（参考 [level/shared/normal_map_torch.tscn](../level/shared/normal_map_torch.tscn)）。
- **`AnimationPlayer` + 自定义描边 Shader**：动画轨道切换 `CanvasTexture`（可由 [tools/pixel_animation_importer.gd](../tools/pixel_animation_importer.gd) 自动生成 `*_canvas.tres`）。自定义 `canvas_item` Shader（如 [player/pixel_outline.gdshader](../player/pixel_outline.gdshader)）**不要**加 `render_mode unshaded`，Godot 会在 `fragment()` 之后自动使用 `CanvasTexture.normal_texture` 进行光照计算。

### 3. 地形瓦片（`TileMapLayer` / `TileSet`）

- 将 `TileSetAtlasSource.texture` 替换为 `CanvasTexture`（`texture_filter = 1`）。
- 涉及无缝拼接的砖墙或内转角瓦片，生成法线时必须使用 `place_padded_region` 对图块外沿做边缘填充，避免接缝处出现暗条或亮边。

---

## 四、如何给某个场景物体添加阴影

先根据物体类型选择对应机制：

| 阴影类型 | 实现方式 | 适用物体 |
| --- | --- | --- |
| **A. 阻挡光线投出 2D 硬阴影** | `LightOccluder2D` 或 `TileSet` `occlusion_layer_0` | 墙体、地板、平台、石柱、厚重箱子等静态遮挡物 |
| **B. 柔和墙面剪影 + 脚底接地影** | `ActorShadow` + `SceneShadowManager` | 玩家、怪物、移动 NPC 等动态角色 |

### A. 添加 2D 光线遮挡阴影（阻挡火把光线）

#### 独立静态物体（如箱子、门柱）

1. 在物体节点下新建子节点 `LightOccluder2D`。
2. 在检查器中新建 `OccluderPolygon2D`，沿物体实心轮廓绘制闭合多边形，保持 `occluder_light_mask = 1`。
3. **防自遮挡**：若不希望物体正面被自己的遮挡多边形压黑，将物体自身的 `light_mask` 改为 `2`（火把与 `AttackLight` 的 `range_item_cull_mask` 为 `3`，仍会正常照亮该物体）。

#### `TileMapLayer` 地形瓦片

1. 在 `TileSet` 中添加遮挡层并设 `occlusion_layer_0/light_mask = 1`。
2. 在 TileSet 编辑器的 `Occlusion Layer 0` 中为实心瓦片绘制遮挡多边形。
3. 将实心 `TileMapLayer`（如 `SolidBlocks`）设为 `light_mask = 2`，背景 `TileMapLayer`（如 `BackgroundWall`）保持 `light_mask = 1`。

### B. 添加动态角色/怪物投影（`ActorShadow`）

#### 方式 1：接入场景自动管理器 `ActorShadows`（推荐）

1. 若目标场景尚无 `ActorShadows`，在场景根节点下新增 `Node2D` 命名为 `ActorShadows`，挂载脚本 [common/scene_shadow_manager.gd](../common/scene_shadow_manager.gd)，将 `light_roots` 指向场景的火把容器（默认 `[NodePath("../FixedTorches")]`）。
2. 确保角色/怪物满足自动纳管约定：
   - 是 `ActorShadows` 父节点的直接子节点；
   - 节点类型为 `CharacterBody2D`，且在 `player` 组中或继承 `EnemyBase`；
   - 内部包含 `Sprite`（或 `Sprite2D`）以及 `PhysicsBox` / `CollisionShape2D` / `Body` 之一。
3. 如某类怪物为自发光体不需要影子（类似鬼火），在 [common/scene_shadow_manager.gd](../common/scene_shadow_manager.gd) 的 `_should_cast_shadow()` 中排除；如需半透明影子（类似泡泡），在 `_try_register()` 中传入对应 `alpha_scale`。

> [!NOTE]
> `SceneShadowManager` 当前仅扫描 `get_parent().get_children()`（直接子节点）。若要在把敌人统一放在 `Enemies` 子容器下的正式关卡（`level/Level1~3/main.tscn`）中启用 `ActorShadows`，需先扩展 [common/scene_shadow_manager.gd](../common/scene_shadow_manager.gd) 以遍历指定敌人容器或 `enemies` 分组。

#### 方式 2：手动挂载单个 `ActorShadow`（自定义 `CharacterBody2D`）

```gdscript
const ActorShadowScript := preload("res://common/actor_shadow.gd")

var _shadow: ActorShadowScript
var _lights: Array[PointLight2D] = []

func _ready() -> void:
	_shadow = ActorShadowScript.new()
	get_parent().add_child.call_deferred(_shadow)
	_shadow.bind_actor.call_deferred(self, 1.0)
	# 按场景实际节点路径收集 PointLight2D 到 _lights

func _process(delta: float) -> void:
	if is_instance_valid(_shadow):
		_shadow.update_with_lights(_lights, delta)
```

> [!TIP]
> `ActorShadow.bind_actor()` 当前仅接受 `CharacterBody2D` 并在地面射线中通过 `_actor.get_rid()` 排除自身。非 `CharacterBody2D` 的静态前景物体如需投影，优先使用 **A 类 `LightOccluder2D`**；若确需柔和墙面剪影，则需先放宽 `bind_actor()` 参数为 `Node2D`，并仅在 `target is CollisionObject2D` 时加入 `query.exclude`。

---

## 五、调试场景与验证命令

### 调试场景：[tests/normal-map-test.tscn](../tests/normal-map-test.tscn)

| 按键 / 操作 | 功能 |
| --- | --- |
| `N` | 开关法线贴图（退出场景时自动恢复共享 `CanvasTexture` 引用） |
| `B` | 开关 `WorldEnvironment` Bloom |
| `K` | 开关火把 2D 遮挡阴影 |
| `G` | 开关人物平滑投影（`PlayerShadow`） |
| `Q` / `E` | 降低 / 升高火把光源高度（`8 ~ 120 px`） |
| `T` | 显示 / 隐藏固定火把 |
| `L` | 开关火把摇曳 |
| `F` / 鼠标左键 | 切换鼠标火把跟随 / 固定 |
| `P` | 开关玩家控制（关闭时可用 `WASD` / 方向键平移镜头） |
| `C` | 开关镜头跟随玩家 |
| `R` | 重置视角与光源参数 |
| `H` | 隐藏 / 显示调试面板 |
| 右键拖动 / 滚轮 | 移动镜头 / 缩放（`0.75 ~ 4.0`） |

### 自动化验证命令

在仓库根目录运行（可执行文件可用 `godot` 或本机 Godot 4.8 绝对路径）：

```sh
# 校验 ui/main.tscn 光照节点、Props、火把与全怪物影子覆盖（含鬼火排除）
godot --headless --path . --script res://tests/main_lighting_preview.gd

# 校验 BloomControl 独立渲染组、强度缩放与阈值同步
godot --headless --path . --script res://tests/bloom_control_test.gd

# 校验测试场景 PlayerShadow 多光源连续平滑投影
godot --headless --path . --script res://tests/player_shadow_preview.gd
```

改动法线贴图、遮挡多边形、`ActorShadow` 参数或 Bloom 配置后，还应在图形模式下打开 [tests/normal-map-test.tscn](../tests/normal-map-test.tscn) 或受影响的场景目视确认光照与阴影观感。
