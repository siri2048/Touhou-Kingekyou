# MEAC reference assets

Copied without pixel modification from the user-supplied MEAC extraction at
`C:/Users/Cyrilly/Documents/My Games/Terraria/tModLoader/ModReader/MEAC` for the
TerraBlade swing port and the dash-thrust beam.

| Local file | Original resource | Used by |
| --- | --- | --- |
| `knife1.png` | `Images/KnifeLight/MeleeProj/Knife1.png` | Basic slash trail shape |
| `color_tera.png` | `Projectiles/MeleeProj/Images/Color_Tera.png` | Reference only; runtime uses `assets/vfx/combat_palette.tres` |
| `terra_blade.png` | `Projectiles/MeleeProj/Vanilla/ItemTex/I_757.png` | Reference asset, never loaded at runtime |
| `thrust_shape.png` | `Images/Trail.png` | Dash-thrust beam fibres |
| `warp_shape.png` | `Images/KnifeLight/MeleeProj/Extra1.png` | Distortion mask pattern |
| `light_point.png` | `Images/LightPoint.png` | 双飞刀刀尖交叉星芒的亮度遮罩 |
| `light_point_soft.png` | `Images/LightPoint2.png` | 双飞刀刀尖的柔光晕 |

The source swing is normal-mode `TerraBlade.Attack`, attackType 0. Its trail
uses `Effects/KnifeLight.fx`, pass `Trail`, and the inner/outer history strip
from `MeleeProj.DrawTrail`. The thrust beam follows `DashingLightEff`'s axial
strip, and the refraction follows the `EoLWarp` screen-warp idea. See
`docs/combat.md` for the source mapping and FNA-to-Godot timing, matrix, colour
and topology adaptations.

The active swing skips source preparation and releases an independent fading
trail after the attack. Both the slash and the thrust share
`assets/vfx/combat_palette.tres`, so retuning that one gradient recolours every
attack effect at once.

新增的两张光点贴图未经像素修改，直接复制自用户提供的
`C:/Users/21145/Desktop/GameJamRefResources/MEAC/Images/`。
刀尖闪光参考 `MEAC.Entities/LightStar.cs` 的两条交叉亮条，以及
`MEAC.Entities/BloomLight.cs` 的柔光叠加和轻微脉动。
`LightStar` 原本引用泰拉瑞亚内置的 `Extra_89`，本项目改用上述可用光点贴图构造交叉亮条；
不依赖泰拉瑞亚程序集。使用统一蓝白调色盘，并以 Godot 高动态范围二维加法混合参与泛光。
