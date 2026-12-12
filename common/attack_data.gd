class_name AttackData
extends Resource

@export var damage: int = 10
@export var knockback: Vector2 = Vector2(180.0, -120.0)
@export var is_parryable: bool = true
@export var is_clashable: bool = true
## 是否无视闪避无敌帧（`Invincibility.SOURCE_DASH_DODGE`）；用于怪物的金光攻击，仍受受击保护、死亡等其他无敌来源拦截。
@export var ignores_dodge_invincibility: bool = false
