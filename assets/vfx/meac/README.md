# MEAC reference assets

Copied without pixel modification from the user-supplied MEAC extraction at
`C:/Users/21145/Desktop/GameJamRefResources/MEAC` for the TerraBlade swing port.

| Local file | Original resource |
| --- | --- |
| `knife1.png` | `Images/KnifeLight/MeleeProj/Knife1.png` |
| `color_tera.png` | `Projectiles/MeleeProj/Images/Color_Tera.png` |
| `terra_blade.png` | `Projectiles/MeleeProj/Vanilla/ItemTex/I_757.png` |

The source swing is normal-mode `TerraBlade.Attack`, attackType 0. Its trail
uses `Effects/KnifeLight.fx`, pass `Trail`, and the inner/outer history strip
from `MeleeProj.DrawTrail`. See `docs/combat.md` for the source mapping and
FNA-to-Godot timing, matrix, color and topology adaptations.

The current game uses only the trail shape and palette. `terra_blade.png` is
retained as a reference asset and is no longer loaded or rendered at runtime.
The active swing skips source preparation and releases an independent fading
trail after the attack; see docs/combat.md for current behavior.
