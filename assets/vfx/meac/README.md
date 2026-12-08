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
