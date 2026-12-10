# 3D 转 2D 像素序列帧与法线贴图全流程调参指南

本文档面向本项目（`Touhou-Kingekyou` / Godot 4.7 Forward+）的完整角色制作管线，涵盖：

1. **Blender 3D 模型准备与动作导出**（漫反射图集 + OpenGL 2D 法线贴图 + 紧凑裁剪 JSON + GIF 预览）
2. **Godot 一键批处理导入**（`CanvasTexture` + `AnimationLibrary`）
3. **接入玩家节点、像素描边 Shader 与碰撞箱**（进入测试场景及主场景实际游玩）
4. **自动化回归测试与常见问题排错**

---

## 一、环境与核心文件位置

| 用途 | 路径 / 位置 |
| --- | --- |
| **Blender 可执行文件** | `C:\Program Files\Blender Foundation\Blender 4.5\blender.exe`（4.5 LTS） |
| **Godot 可执行文件** | `C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`（4.7.2） |
| **绑定好的角色 `.blend`** | `C:\Users\Cyrilly\Desktop\模型\Sakuya_Fix.blend` |
| **动作 FBX 目录** | `C:\Users\Cyrilly\Desktop\模型\动作\`（如 `Fast Run.fbx`、`Idle.fbx` 等 Mixamo FBX） |
| **PMX 转 `.blend` + 绑刀脚本** | [tools/import_pmx_to_blend.py](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tools/import_pmx_to_blend.py) |
| **Blender 导出序列帧脚本** | [tools/render_pixel_spritesheet.py](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tools/render_pixel_spritesheet.py) |
| **PowerShell 一键导出包装** | [tools/render_pixel_spritesheet.ps1](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tools/render_pixel_spritesheet.ps1) |
| **Godot 导入器核心类** | [tools/pixel_animation_importer.gd](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tools/pixel_animation_importer.gd) |
| **Godot 命令行一键导入** | [tools/import_pixel_animation.ps1](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tools/import_pixel_animation.ps1) |
| **Godot 编辑器一键导入脚本** | [tools/import_pixel_animation_editor.gd](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tools/import_pixel_animation_editor.gd) |
| **角色导出资源目录** | `assets/characters/sakuya/`（仅放运行所需 `*_atlas.png`、`*_atlas_normal.png`、`*_atlas.json`、`*_canvas.tres`、`sakuya_animations.tres`） |
| **像素描边 Shader** | [player/pixel_outline.gdshader](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/player/pixel_outline.gdshader) |
| **玩家场景与控制脚本** | [player/player.tscn](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/player/player.tscn)、[player/player.gd](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/player/player.gd) |
| **法线光照测试场景** | [tests/normal-map-test.tscn](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tests/normal-map-test.tscn)、[tests/normal_map_test.gd](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tests/normal_map_test.gd) |

> [!IMPORTANT]
> 请勿把 `*_preview.gif` 或 `*_4x.png` 预览图放进仓库的 `assets/` 目录中，以免 Godot 把它们作为运行时纹理重新导入或污染打包资源；预览文件统一输出到桌面模型目录（如 `C:\Users\Cyrilly\Desktop\模型\`）。

---

## 二、阶段一：从 Blender 导出序列帧与法线贴图

日常调参只需要调用 PowerShell 包装脚本 [tools/render_pixel_spritesheet.ps1](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tools/render_pixel_spritesheet.ps1)（底层会调用 `--factory-startup` 的无头 Blender 执行 [render_pixel_spritesheet.py](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tools/render_pixel_spritesheet.py)）。

### 1. 参数速查表

| PowerShell 参数 | 对应 Python 参数 | 当前推荐值（64px 规格） | 作用与调参说明 |
| --- | --- | --- | --- |
| `-BlendFile` | 位置参数 | `Sakuya_Fix.blend` | 目标 `.blend` 模型文件 |
| `-FbxMotion` | `--fbx` | 如 `Fast Run.fbx` | Mixamo 30fps 骨骼动作文件；留空则使用 `.blend` 自带关键帧 |
| `-Output` | `--output` | `...\sakuya_<anim>_atlas.png` | 漫反射贴图路径（配合 `-Trim` 输出紧凑图集） |
| `-NormalOutput` | `--normal-output` | `...\sakuya_<anim>_atlas_normal.png` | OpenGL 2D 法线贴图（`+X 右, +Y 上, +Z 朝镜头`） |
| `-JsonOutput` | `--json-output` | `...\sakuya_<anim>_atlas.json` | 每帧裁剪矩形 `rect`、偏移 `offset` 与 `sprite_position` |
| `-Size` | `--size` | `96` | 单帧渲染画布正方形边长（像素），需足够容纳挥臂/摆腿不裁切 |
| `-CharHeight` | `--char-height` | `64` | 角色站姿在单帧内的目标像素高度 |
| `-BottomMargin` | `--bottom-margin` | `3` | 脚底距离单帧画布底边的留白像素（建议 `2~6`） |
| `-Yaw` | `--yaw` | `40`（配合 `-FlipX`） | 摄像机水平环绕角度，详见下文角度表 |
| `-FlipX` | `--flip-x` | **加此开关** | 水平翻转漫反射图与法线图并反转法线 R（X）通道，使 `Yaw=40` 镜像为朝左面向并保留完整双腿间隙 |
| `-YawSweep` | `--yaw-sweep` | 如 `"35,40,45,55"` | 仅渲染第 1 帧的多角度横拼试看图，快速选角专用 |
| `-TargetFrames` | `--target-frames` | `14`（跑） / `167`（Idle） | 按子帧（subframe）等间隔重采样整个动作循环为 N 帧 |
| `-FrameList` | `--frame-list` | 如 `"21.0,21.6,22.5,23.4,24.0,23.4,22.5,21.6"` | 指定浮点采样帧序列，适合从整段跳跃动作中切出上升/下落循环 |
| `-MaxHipZ` | `--max-hip-z` | `0.06`（跳跃动作） | 限制 3D 骨盆最大抬升高度（米），防止空中动作在贴图内飘出物理碰撞箱 |
| `-BlendToFbx` | `--blend-to-fbx` | 如 `running.fbx` | 生成从 `-FbxMotion` 到 `-BlendToFbx` 的 3D 骨骼四元数球面插值过渡帧 |
| `-BlendFromFrame` | `--blend-from-frame` | `1.0` | 过渡起点动作的 FBX 帧号 |
| `-BlendToFrame` | `--blend-to-frame` | `1.0` | 过渡终点动作的 FBX 帧号 |
| `-BlendFrames` | `--blend-frames` | `4` | 3D 骨骼混合生成的过渡帧数（常用 `4` 帧 = `0.2s`） |
| `-ArmAbductionDeg` | `--arm-abduction-deg` | `24`（待机） | 左右大臂向外展角度（度），避免待机手臂与飞刀穿进蓬松女仆裙摆 |
| `-BlendFromArmAbductionDeg` / `-BlendToArmAbductionDeg` | `--blend-from-arm-abduction-deg` / `--blend-to-arm-abduction-deg` | `24` / `0` | 过渡起止两端的各自手臂外展角度，确保 `idle <-> run` 平滑衔接 |
| `-TorsoPitchDeg` / `-Blend*TorsoPitchDeg` | `--torso-pitch-deg` | `7`（待机） | 上身前倾补偿角度（度），修正待机向后仰的站姿重心 |
| `-HideKnives` | `--hide-knives` | 开关（常态动作加，攻击不加） | 渲染期隐藏手中 `飞刀*` 网格，不改原 `.blend` 文件 |
| `-AnimName` | `--anim-name` | `run` / `idle` / `jump_rise` 等 | 写入 JSON 的动画名称，直接对应 `AnimationPlayer` 动画名 |
| `-AnimFps` | `--anim-fps` | `20` | 写入 JSON 的播放帧率；所有动作保持统一节拍 |
| `-NoLoop` | `--no-loop` | 开关（循环动作不加） | 标记一次性动作（如攻击、受击、死亡）为不循环 |
| `-Trim` | `--trim` | 加此开关 | 裁剪透明留白并紧凑排布为图集 |
| `-TrimMargin` | `--trim-margin` | **`2`** | 紧凑裁剪时在每帧四周保留的透明像素边距，给 Shader 描边留空间 |
| `-Padding` | `--padding` | **`1`** | 图集中相邻两帧之间的像素间距，防采样渗色 |
| `-AtlasMaxWidth` | `--atlas-max-width` | `512`（短动作） / `1024`（长动作） | 紧凑图集单行最大宽度，超出自动换行 |
| `-Outline` | `--outline` | **`0`** | 烘焙外描边像素数；使用 Godot Shader 描边时必须设为 `0` |
| `-NoInnerOutline` | `--no-inner-outline` | **加此开关** | 关闭烘焙深度内描边，避免破坏法线明暗过渡 |
| `-UnlockHair` | `--unlock-hair` | 默认不加 | 加此开关会保留头发/丝带物理约束（通常像素风建议锁定） |
| `-NoInPlace` | `--no-in-place` | 默认不加 | 保留 FBX 水平位移（常规移动/待机需原地锁定，不应加） |
| `-KeepRimLight` | `--keep-rim-light` | 默认不加 | 保留 3D 边缘光与 Solidify 实体描边（像素风默认剥离） |
| `-GifFps` | — | `19`（与 `AnimFps` 相近） | >0 时用 Pillow 额外生成无压缩感近邻放大预览 GIF（自动清理临时 `_4x.png`） |
| `-GifOutput` | — | `C:\Users\...\preview.gif` | 指定 GIF 保存到仓库外；**批量导出前务必指定** |

---

### 2. 尺寸、脚底对齐与三档体格配方

正交相机会以**首帧站姿包围盒**固定整套动作的缩放比与脚底基线（脚本内部在渲染循环前锁定 `ortho_scale` 与 `cam_z`），导出 JSON 中的 `sprite_position` 按下式自动计算：

$$\text{Sprite.position.y} = -\left(\left\lfloor \frac{\text{Size}}{2} \right\rfloor - \text{BottomMargin}\right)$$

含义：**玩家节点原点 `(0, 0)` 即脚底地面接触点**。所有动画只要保持相同的 `-Size` 与 `-BottomMargin`，无论人物在动作中怎么屈膝、起跳、下蹲，`Sprite.position` 永远一致，每帧各自微调的居中偏移会自动写入动画的 `:offset` 轨道。

| 体格档位 | `Size` | `CharHeight` | `BottomMargin` | `Sprite.position` | 推荐 `PhysicsBox / Hurtbox` | 适用场景 |
| --- | --- | --- | --- | --- | --- | --- |
| **64px 标准（当前使用）** | `96` | `64` | `3` | `(0, -45)` | `16 × 56`（中心 `(0, -28)`） | 匹配当前 `32px` 地牢图块（高约 2 格），兼容所有旧关卡缝隙与 `-28` 战斗特效 |
| **96px 中型** | `144` | `96` | `4` | `(0, -68)` | `24 × 86`（中心 `(0, -43)`） | 需要更大像素细节且关卡通道足够宽 |
| **128px 特写** | `192` | `128` | `6` | `(0, -90)` | `34 × 118`（中心 `(0, -59)`） | 大体型人物测试（需同步加宽关卡通道并调整战斗特效中心高度） |

> [!TIP]
> 保持 `Sprite.scale = Vector2(1, 1)`，即可确保角色的 1 个美术像素严格等于地牢瓦片的 1 个世界像素（1:1 像素对齐）。

---

### 3. 摄像机角度 `--yaw` 调参表

在本项目约定中，**精灵原始贴图必须面向左侧**（即 `Sprite.flip_h == false` 为朝左，`flip_h == true` 时在 [player.gd](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/player/player.gd) 中水平镜像向右）。对应角度如下：

| `--yaw` 角度 | 观察方向（模型原始朝 `-Y` 站立） | 视觉特点与适用动画 |
| --- | --- | --- |
| **`40°` + `-FlipX`（当前全局统一视角）** | **斜侧 3/4 透视（双腿正对展开、镜像朝左）** | 针对 `Female Locomotion Pack` 待机/跑跳站位向量，**双腿从大腿到鞋跟保留清晰像素间隙不并排重合**，且露出 3/4 面部与完整裙摆体积；所有 9 个动作统一此视角，状态切换零跳角 |
| `90°` | 纯正面 | 适合试看正面细节；跑动时缺乏水平方向感 |
| `115° ~ 125°` | 3/4 偏正面（朝左） | 在 `Female Locomotion Pack` 的右脚靠前站姿下容易发生双腿像素遮挡 |
| `130° ~ 140°` | 3/4 侧视（朝左） | 跑动体积饱满，但在 `idle.fbx` 下两腿距离极近 |
| `180°` | 纯左侧面 | 双臂双腿容易前后重叠成单剪影 |

快速试角技巧（不改工程资产，1 秒出单帧对比图到桌面）：

```powershell
& "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" --background --factory-startup --python-exit-code 1 "C:\Users\Cyrilly\Desktop\模型\Sakuya_Fix.blend" --python "c:\Users\Cyrilly\Documents\Touhou-Kingekyou\tools\render_pixel_spritesheet.py" -- --fbx "C:\Users\Cyrilly\Desktop\模型\动作\Female Locomotion Pack\idle.fbx" --output "C:\Users\Cyrilly\Desktop\模型\yaw_test.png" --size 96 --char-height 64 --bottom-margin 3 --yaw-sweep "35,40,45,55" --flip-x --outline 0 --no-inner-outline --preview-scale 4
```

---

### 4. 动作帧率与 `--target-frames` 统一公式

Mixamo 导出的 `.fbx` 默认为 **30 fps**。为了保证待机、跑动、跳跃以及各过渡片段切帧节奏完全一致，本项目当前以 `Female Locomotion Pack` 的 `running.fbx` 作为统一节拍基准：

- `running.fbx` 原始帧范围 `(1, 22)`，跨度 `span = 21` FBX 帧（在 30 fps 下周期为 `0.70 s`）。
- 设定目标采样帧数为 `TargetFrames = 14` 时：
  $$\text{AnimFps} = \frac{14}{21 / 30} = 20.0\text{ fps} \quad (\text{每导出 } 1\text{ 帧跨越 } 1.5\text{ 个 FBX 帧})$$

要让**任意新 Mixamo 30fps 动作**保持完全相同的 `20.0 fps` 帧时间：

1. 先查询新 FBX 的真实跨度（`span = frame_end - frame_start`）：
   ```powershell
   & "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" --background --python-expr "import bpy; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=r'C:\Users\Cyrilly\Desktop\模型\动作\Female Locomotion Pack\idle.fbx'); a=bpy.data.actions[0]; print('range:', tuple(a.frame_range), 'span:', a.frame_range[1]-a.frame_range[0])"
   ```
2. 按公式计算 `-TargetFrames`：
   $$\text{TargetFrames} = \operatorname{round}\!\left(\frac{\text{span}}{1.5}\right)$$
   - 例：`running.fbx` 跨度 `21` → `21 / 1.5 = 14` 帧（`run`）
   - 例：`idle.fbx` 跨度 `250` → `round(250 / 1.5) = 167` 帧（`idle`）
3. **长跳跃分段切片 + 3D 骨骼平滑过渡**：
   - 将 `jump.fbx` 拆为 5 段复用同一 `Yaw 40 + FlipX` 与 `-MaxHipZ 0.06`：
     `jump_start`（起跳过渡 4 帧）→ `jump_rise`（上升 ping-pong 独立循环 8 帧）→ `jump_apex`（过顶过渡 4 帧）→ `jump_fall`（下落 ping-pong 独立循环 8 帧）→ `jump_land`（落地缓冲过渡 5 帧）。
   - 用 `-BlendToFbx`（配合 `-BlendToFrameEnd` / `-BlendAlphas` 时间推进混合）生成 `idle_to_run`（`idle@1 -> running@2.5..5.5`，先抬左膝向前迈步、右腿伸直发力离地，再落入 `run@7.19`）与 `run_to_idle`（`running@11 -> idle@1`）各 4 帧骨骼插值过渡。

---

### 5. 为什么必须关闭烘焙描边并保留 `TrimMargin 2`

- **关闭烘焙描边**：`-Outline 0 -NoInnerOutline`。如果把黑边直接画在漫反射和法线图上，黑边区域像素会参与高光法线计算，灯光移动时人物周围会出现僵硬灰边，且缩放后线条粗细不一。改为在 Godot 里用 [pixel_outline.gdshader](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/player/pixel_outline.gdshader) 基于 Alpha 实时描边，既能保持锐利像素描边，又不破坏内部法线明暗。
- **保留透明留白**：`-Trim -TrimMargin 2 -Padding 1`。`Trim` 把每帧四周多余空像素切掉，但必须保留 `2px` 透明边在 `region_rect` 内，否则 Shader 向外扩张 1px 描边时会被 `region_rect` 裁平（甚至与 `Padding 1` 不足时采样到邻帧残影）。

---

### 6. 直接可用的导出命令模板

**批量导出整套 `Female Locomotion Pack`（64px、`Yaw 40 + FlipX`、`20.0 fps`，含待机/跑动/起跑/急停/起跳/上升循环/过顶/下落循环/落地）：**

```powershell
$ps1   = "c:\Users\Cyrilly\Documents\Touhou-Kingekyou\tools\render_pixel_spritesheet.ps1"
$blend = "C:\Users\Cyrilly\Desktop\模型\Sakuya_Fix.blend"
$pack  = "C:\Users\Cyrilly\Desktop\模型\动作\Female Locomotion Pack"
$out   = "c:\Users\Cyrilly\Documents\Touhou-Kingekyou\assets\characters\sakuya"
$desk  = "C:\Users\Cyrilly\Desktop\模型"

# 1) 待机（167 帧循环，含 24° 手臂外展 + 8° 前倾回正 + 隐藏飞刀）、跑动（16 帧标准步态循环）与走路（24 帧标准步态循环）
& $ps1 -BlendFile $blend -FbxMotion "$pack\idle.fbx" -ArmAbductionDeg 24 -TorsoPitchDeg 8 -HideKnives -Output "$out\sakuya_idle_atlas.png" -NormalOutput "$out\sakuya_idle_atlas_normal.png" -JsonOutput "$out\sakuya_idle_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 1024 -TargetFrames 167 -AnimName idle -AnimFps 20 -GifFps 20 -GifOutput "$desk\sakuya_flp_idle_167f_preview.gif"
& $ps1 -BlendFile $blend -FbxMotion "$pack\running.fbx" -FrameList "7.19,8.50,9.81,11.13,12.44,13.75,15.06,16.38,17.69,19.00,20.31,21.63,1.94,3.25,4.56,5.88" -HideKnives -Output "$out\sakuya_run_atlas.png" -NormalOutput "$out\sakuya_run_atlas_normal.png" -JsonOutput "$out\sakuya_run_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName run -AnimFps 22.86 -GifFps 22 -GifOutput "$desk\sakuya_flp_run_16f_preview.gif"
& $ps1 -BlendFile $blend -FbxMotion "$pack\walking.fbx" -FrameList "9.00,10.21,11.42,12.63,13.83,15.04,16.25,17.46,18.67,19.88,21.08,22.29,23.50,24.71,25.92,27.13,28.33,29.54,1.75,2.96,4.17,5.38,6.58,7.79" -HideKnives -Output "$out\sakuya_walk_atlas.png" -NormalOutput "$out\sakuya_walk_atlas_normal.png" -JsonOutput "$out\sakuya_walk_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName walk -AnimFps 24 -GifFps 24 -GifOutput "$desk\sakuya_flp_walk_24f_preview.gif"

# 2) 起跑 / 停跑 3D 骨骼混合过渡（各 4 帧，不循环，同步衔接待机姿态与隐藏飞刀；idle_to_run 使用时间推进混合先抬左膝向前迈步、后脚发力离地，最后落入 run@7.19）
& $ps1 -BlendFile $blend -FbxMotion "$pack\idle.fbx" -BlendToFbx "$pack\running.fbx" -BlendFromFrame 1 -BlendToFrame 2.5 -BlendToFrameEnd 5.5 -BlendFrames 4 -BlendAlphas "0.45,0.70,0.90,1.00" -BlendFromArmAbductionDeg 24 -BlendToArmAbductionDeg 0 -BlendFromTorsoPitchDeg 8 -BlendToTorsoPitchDeg 0 -HideKnives -Output "$out\sakuya_idle_to_run_atlas.png" -NormalOutput "$out\sakuya_idle_to_run_atlas_normal.png" -JsonOutput "$out\sakuya_idle_to_run_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName idle_to_run -AnimFps 20 -NoLoop
& $ps1 -BlendFile $blend -FbxMotion "$pack\running.fbx" -BlendToFbx "$pack\idle.fbx" -BlendFromFrame 11 -BlendToFrame 1 -BlendFrames 4 -BlendFromArmAbductionDeg 0 -BlendToArmAbductionDeg 24 -BlendFromTorsoPitchDeg 0 -BlendToTorsoPitchDeg 8 -HideKnives -Output "$out\sakuya_run_to_idle_atlas.png" -NormalOutput "$out\sakuya_run_to_idle_atlas_normal.png" -JsonOutput "$out\sakuya_run_to_idle_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName run_to_idle -AnimFps 20 -NoLoop

# 3) 跳跃五段拆分（起跳过渡 / 上升独立循环 / 过顶过渡 / 下落独立循环 / 落地缓冲）
& $ps1 -BlendFile $blend -FbxMotion "$pack\jump.fbx" -FrameList "16.0,17.5,19.0,20.5" -MaxHipZ "0.06" -Output "$out\sakuya_jump_start_atlas.png" -NormalOutput "$out\sakuya_jump_start_atlas_normal.png" -JsonOutput "$out\sakuya_jump_start_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName jump_start -AnimFps 20 -NoLoop
& $ps1 -BlendFile $blend -FbxMotion "$pack\jump.fbx" -FrameList "21.0,21.6,22.5,23.4,24.0,23.4,22.5,21.6" -MaxHipZ "0.06" -Output "$out\sakuya_jump_rise_atlas.png" -NormalOutput "$out\sakuya_jump_rise_atlas_normal.png" -JsonOutput "$out\sakuya_jump_rise_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName jump_rise -AnimFps 20 -GifFps 20 -GifOutput "$desk\sakuya_flp_jump_rise_preview.gif"
& $ps1 -BlendFile $blend -FbxMotion "$pack\jump.fbx" -FrameList "24.5,25.8,27.1,28.4" -MaxHipZ "0.06" -Output "$out\sakuya_jump_apex_atlas.png" -NormalOutput "$out\sakuya_jump_apex_atlas_normal.png" -JsonOutput "$out\sakuya_jump_apex_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName jump_apex -AnimFps 20 -NoLoop
& $ps1 -BlendFile $blend -FbxMotion "$pack\jump.fbx" -FrameList "29.0,29.6,30.5,31.4,32.0,31.4,30.5,29.6" -MaxHipZ "0.06" -Output "$out\sakuya_jump_fall_atlas.png" -NormalOutput "$out\sakuya_jump_fall_atlas_normal.png" -JsonOutput "$out\sakuya_jump_fall_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName jump_fall -AnimFps 20 -GifFps 20 -GifOutput "$desk\sakuya_flp_jump_fall_preview.gif"
& $ps1 -BlendFile $blend -FbxMotion "$pack\jump.fbx" -FrameList "33.0,36.0,39.0,42.0,45.0" -MaxHipZ "0.06" -Output "$out\sakuya_jump_land_atlas.png" -NormalOutput "$out\sakuya_jump_land_atlas_normal.png" -JsonOutput "$out\sakuya_jump_land_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName jump_land -AnimFps 20 -NoLoop
```

**三段普攻导出示例（无过渡，直出直收）：**

```powershell
$motionDir = "C:\Users\Cyrilly\Desktop\模型\动作"
# 第一段：左刺拳/前挥拳（4 帧 @ 22.86 fps = 0.175s，匹配 BasicAttack 挥砍时长）
& $ps1 -BlendFile $blend -FbxMotion "$motionDir\Elbow Uppercut Combo.fbx" -FrameList "11.0,13.5,16.0,18.5" -Output "$out\sakuya_attack_1_atlas.png" -NormalOutput "$out\sakuya_attack_1_atlas_normal.png" -JsonOutput "$out\sakuya_attack_1_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName attack_1 -AnimFps 22.86 -NoLoop -GifFps 20 -GifOutput "$desk\sakuya_flp_attack_1_preview.gif"
# 第二段：右勾拳/反手挥拳（4 帧 @ 22.86 fps）
& $ps1 -BlendFile $blend -FbxMotion "$motionDir\Elbow Uppercut Combo.fbx" -FrameList "25.0,28.0,31.0,34.5" -Output "$out\sakuya_attack_2_atlas.png" -NormalOutput "$out\sakuya_attack_2_atlas_normal.png" -JsonOutput "$out\sakuya_attack_2_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName attack_2 -AnimFps 22.86 -NoLoop -GifFps 20 -GifOutput "$desk\sakuya_flp_attack_2_preview.gif"
# 第三段：甩手掷出飞刀（6 帧 @ 20.0 fps）
& $ps1 -BlendFile $blend -FbxMotion "$motionDir\Stable Sword Outward Slash.fbx" -FrameList "21.0,24.5,27.5,30.0,32.5,35.0" -Output "$out\sakuya_attack_3_atlas.png" -NormalOutput "$out\sakuya_attack_3_atlas_normal.png" -JsonOutput "$out\sakuya_attack_3_atlas.json" -Size 96 -CharHeight 64 -BottomMargin 3 -Yaw 40 -FlipX -Outline 0 -NoInnerOutline -Trim -TrimMargin 2 -Padding 1 -AtlasMaxWidth 512 -AnimName attack_3 -AnimFps 20 -NoLoop -GifFps 20 -GifOutput "$desk\sakuya_flp_attack_3_preview.gif"
```

---

## 三、阶段二：一键导入 Godot

每次导出或覆盖了 `assets/characters/sakuya/` 下的图集和 `*_atlas.json` 后，只需运行一次一键导入。导入器会自动完成两件事：

1. 先让 Godot 扫描并生成最新的 `.png.import`。
2. 读取目录内所有 `*_atlas.json`：
   - 为每个动作生成 `sakuya_<name>_canvas.tres`（`CanvasTexture` 绑定 `diffuse_texture` + `normal_texture`，`TEXTURE_FILTER_NEAREST`）。
   - 把所有动作写入同一个 [assets/characters/sakuya/sakuya_animations.tres](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/assets/characters/sakuya/sakuya_animations.tres)（`AnimationLibrary`），每个动画包含 4 条 `UPDATE_DISCRETE` + `INTERPOLATION_NEAREST` 轨道：`:texture`、`:region_enabled`、`:region_rect`、`:offset`。

### 方式 A：PowerShell 一键导入（推荐，无需开编辑器）

```powershell
# 批量扫描 res://assets/characters/sakuya 下全部 *_atlas.json 并合成 sakuya_animations.tres
powershell -ExecutionPolicy Bypass -File "c:\Users\Cyrilly\Documents\Touhou-Kingekyou\tools\import_pixel_animation.ps1"

# 若已确认 .import 已最新或只需重生成 .tres，可加 -SkipImport 跳过资产预扫描：
powershell -ExecutionPolicy Bypass -File "c:\Users\Cyrilly\Documents\Touhou-Kingekyou\tools\import_pixel_animation.ps1" -SkipImport

# 如仅想重新导入单个动作 JSON：
powershell -ExecutionPolicy Bypass -File "c:\Users\Cyrilly\Documents\Touhou-Kingekyou\tools\import_pixel_animation.ps1" -Json "res://assets/characters/sakuya/sakuya_run_atlas.json"
```

### 方式 B：Godot 编辑器内一键运行

1. 若编辑器已打开，先等右下角资源扫描完成；
2. 在 Script 面板打开 [tools/import_pixel_animation_editor.gd](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/tools/import_pixel_animation_editor.gd)；
3. 菜单栏点击 `File -> Run`（或按快捷键 **`Ctrl + Shift + X`**），即可在 Output 面板看到各动作已导入。

---

## 四、阶段三：接入 Player、描边 Shader 与可玩状态

### 1. 修改 `player/player.tscn`（仅改变规格或换首帧时）

如果你调整了 `-Size` / `-BottomMargin`（例如从 128px 改回 64px），或重导了默认待机动作第 0 帧的 `trim` 大小，需要在 [player/player.tscn](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/player/player.tscn) 同步以下几项：

1. **`Sprite` 节点位置与初始帧**：
   - 打开 `sakuya_idle_atlas.json`，查看 `"sprite_position"`、第 0 帧的 `"rect"` 与 `"offset"`；
   - 填入 `Sprite` 节点：
     - `position = Vector2(sprite_position[0], sprite_position[1])`（当前 64px 为 `Vector2(0, -45)`）
     - `region_rect = Rect2(rect[0], rect[1], rect[2], rect[3])`
     - `offset = Vector2(offset[0], offset[1])`
   - 若只更新了动作帧图但没改 `Size/BottomMargin` 与首帧，运行时 `AnimationPlayer` 在 `_ready()` 会自动把贴图和 `region_rect`/`offset` 切过去，编辑器静态预览时手动对一下第 0 帧即可。
2. **碰撞箱 `PhysicsBox` 与受击框 `Hurtbox`**：
   - `RectangleShape2D_g4v7s` 的 `size` 设为 `Vector2(16, 56)`（64px 人物用“小身躯”碰撞箱，能顺畅穿过 32px / 64px 地牢缝隙）；
   - `PhysicsBox.position` 与 `Hurtbox.position` 都满足 **`y = -size.y / 2`**，使脚底稳稳踩在玩家节点原点 `y = 0` 上（当前为 `Vector2(0, -28)`）。
   - 若改动了 `Hurtbox.position.y`，同步检查 [player/player.gd](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/player/player.gd) 中 `_draw()` 的弹反环半径（当前 `35.0`）。

### 2. 调节像素描边（`player/pixel_outline.gdshader`）

在 [player/player.tscn](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/player/player.tscn) 中选中 `Sprite -> Material -> Shader Parameters`（或直接改 [player/pixel_outline.gdshader](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/player/pixel_outline.gdshader) 默认值）：

| Shader 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `outline_enabled` | `true` | 运行时总开关 |
| `outline_color` | `Color(0.06, 0.055, 0.09, 1.0)` | 深蓝黑描边，与暗地牢融合自然 |
| `outline_width` | `1.0` | 线宽（整数 `1.0~2.0` 最佳；超过 `2.0` 需提高 Blender 的 `-TrimMargin`） |
| `use_8_way` | `false` | `false` 为 4 邻域细轮廓（推荐 64px），`true` 为 8 邻域连带斜角更粗轮廓 |
| `alpha_threshold` | `0.5` | 透明判定阈值 |

> [!NOTE]
> `pixel_outline.gdshader` **有意不写 `NORMAL_MAP`**，这样 Godot 4.7 Forward+ 会继续直接读取 `CanvasTexture.normal_texture` 给实体像素做点光源法线受光。请勿在该 shader 里覆写 `NORMAL` / `NORMAL_MAP`。

### 3. 在 `player/player.gd` 中的完整动画与过渡状态机

目前 [player/player.gd](file:///c:/Users/Cyrilly/Documents/Touhou-Kingekyou/player/player.gd) 已实现完整 13 动画状态机（包含 `idle` / `walk` / `run` / `jump_rise` / `jump_fall` 5 个循环态、5 个移动/跳跃过渡态以及攻击态 `attack_1`、`attack_2`、保留供历史飞刀测试用的 `attack_3`），通过 `BasicAttack.attack_started`、`attack_windup_started`、`attack_finished` 与 `animation_finished` 无缝接续：

- 地面移动：`idle` ⇄ `idle_to_run`（过渡）⇄ `walk` / `run`（按水平速度阈值与速率缩放自动切换防滑步）⇄ `run_to_idle`（过渡）⇄ `idle`
- 空中跳跃：`jump_start`（起跳过渡）→ `jump_rise`（上升独立循环）→ `jump_apex`（过顶过渡）→ `jump_fall`（下落独立循环）→ `jump_land`（落地缓冲过渡）→ `idle` / `run`（落地时若仍在按方向键，`0.10s` 后自动衔接 `run`）
- 普攻姿态：由 `BasicAttack.attack_started(step)` 直接触发 `attack_1` / `attack_2`（当前普通连段为两段循环，`attack_3` 保留给旧旋转飞刀测试）；前摇定格起手帧、后摇定格收招帧，挥砍按 `attack_duration()` 自动缩放播放速度，前摇或格挡打断时立即切回常态。
- 在地面按 `Space` 起跳，提前松开会缩短跳跃。水平走下平台时会先播 `jump_apex`，再进 `jump_fall`。

如日后新增 `dash`、`attack` 等自定义动作，可在 `_update_animation()` 最前面或空中分支前插入优先级判断并调用 `_play_anim(&"attack", true)`。

同时，`_snap_sprite_to_pixel_grid()` 已内建 `mirror_dx = -2.0 * animated_sprite.offset.x if animated_sprite.flip_h else 0.0`：当玩家按右转身（`flip_h = true`）时，会自动抵消紧凑裁剪帧非对称 `offset.x` 引起的横向位移，确保转身时脚底仍在同一条竖直线上，不会左右瞬移。

### 4. 在实际游戏中跑起来（测试场景 & 主场景）

- **法线 + 动作交互测试场景**：在 Godot 中直接运行 `res://tests/normal-map-test.tscn`（`F6`）：
  - **`A / D` + `Space` + 冲刺/攻击/弹反**：直接操控咲夜在带法线砖墙与火把光的地牢里跑跳、贴墙、战斗（`P` 键可切换为自由相机模式）。
  - **鼠标移动 / 左键 / `F`**：移动或固定随光标火把，实时查看角色朝左/朝右翻转时的法线受光面。
  - **`N` 键**：实时一键开关地牢瓦片和玩家角色的全部法线贴图做 A/B 对比（退出时自动恢复）。
  - **`Q / E` 键**：实时调节火把光源高度 `height`。
  - **`C` 键**：切换镜头跟随玩家；滚轮缩放细节看描边和像素网格。
- **正式关卡场景**：在 Godot 中运行 `res://ui/main.tscn`（`F5`），由于主场景直接复用 `player/player.tscn`，无需任何额外配置即可直接以新贴图游玩，且兼容自动上台阶与数字键 `0` 像素化开关。

---

## 五、阶段四：自动化验证与常见问题排错

### 1. 一键回归测试命令（改动模型、贴图或玩家节点后建议全跑一遍）

```powershell
$godot = "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
$proj  = "c:\Users\Cyrilly\Documents\Touhou-Kingekyou"

# 1) 玩家贴图、描边 Shader、帧数与正/反法线极性（+ 输出对比截图到 .godot/vfx_previews/）
& $godot --headless --path $proj --script res://tests/player_normal_run_test.gd

# 2) 地牢场景法线照明与极性预览
& $godot --headless --path $proj --script res://tests/normal_map_preview.gd

# 3) <=16px 自动上台阶与视觉平滑回归
& $godot --headless --path $proj --script res://tests/step_up_test.gd

# 4) 地形阻挡与弹反判定回归
& $godot --headless --path $proj --script res://tests/terrain_and_parry_test.gd
```

*(注：若在自动化代理/无终端环境中调用 `godot`，建议改用 `Start-Process ... -Wait -PassThru -NoNewWindow` 并传入 `--log-file` 读取日志；人工在本机 PowerShell 中可直接执行上面命令查看退出码 `0` 与输出。)*

### 2. 常见问题排错

| 现象 | 原因 | 解决方法 |
| --- | --- | --- |
| **角色脚底浮空或踩进地板里** | `Sprite.position.y` 没按 `- (Size/2 - BottomMargin)` 对齐，或 `PhysicsBox.position.y != -size.y/2` | 查看 `*_atlas.json` 的 `sprite_position`，直接同步到 `player.tscn` 的 `Sprite.position`，并核对 `PhysicsBox` 底边为 `y = 0` |
| **像素描边边缘发平/缺一块，或出现隔壁帧的杂点** | 导图时未设置足够的 `-TrimMargin` / `-Padding` | 重新导出时保证 **`-Trim -TrimMargin 2 -Padding 1`**（若 Shader `outline_width=2`，则 `TrimMargin` 至少设 `3`） |
| **人物在 `normal-map-test.tscn` 中突然全黑或没法线立体感** | 1) 手动运行过测试中止导致 `.tres` 没恢复；2) 导入后未刷新资源；3) 误开启了 `--outline 1` | 重新执行一次 `tools/import_pixel_animation.ps1`，确认 `sakuya_*_canvas.tres` 内同时有 `diffuse_texture` 与 `normal_texture` |
| **人物按 `D` 向右转身时水平跳动好几个像素** | 1) 导图时角色不是面向左侧；2) 去掉了 `_snap_sprite_to_pixel_grid()` 中的 `mirror_dx` | 确认 Blender `-Yaw` 在 **`90° ~ 180°`**（左朝向半圆），并保留 `player.gd` 的 `mirror_dx` |
| **光照左右方向反了** | 用外部工具另存了法线图导致 R/G 通道与 OpenGL 规则相反 | 始终使用 `render_pixel_spritesheet.py --normal-output` 直接生成法线图，可用 `player_normal_run_test.gd` 自动验证极性 |
| **新绑定模型出现裙子穿模或头发乱甩** | `import_pmx_to_blend.py` 或锁骨规则未生效 | 不加 `--unlock-hair`；新 `.pmx` 角色通过 `tools/import_pmx_to_blend.py` 预处理并保存 `.blend` 后再导图 |
