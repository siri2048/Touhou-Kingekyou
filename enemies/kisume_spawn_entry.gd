class_name KisumeSpawnEntry
extends Resource

## 琪斯美召唤随机小怪的带权配置项。

enum MinionKind {
	KEDAMA_WHITE,
	KEDAMA_SPIKED,
	KEDAMA_RED,
	KEDAMA_ROLLING,
	RUIN_SPIDER,
	RUIN_WISP,
	RUIN_BUBBLE,
	RUIN_SKELETON,
	RUIN_SHIELD,
	RUIN_SWORD,
	RUIN_FAIRY,
	CUSTOM_SCENE,
}

@export var kind: MinionKind = MinionKind.KEDAMA_WHITE
@export_range(0.0, 100.0, 0.5) var weight: float = 1.0
@export var custom_scene: PackedScene
