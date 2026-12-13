extends Node2D

const Icon := preload("res://ui/skill_icon.gd")
const SkillPopup := preload("res://ui/skill_popup.gd")
@export_enum("离剑之见", "停时瞬步", "个人空间") var skill := 0
var struck := false
var hurtbox: Hurtbox
var age := 0.0
var icon: Icon
@onready var player := get_tree().get_first_node_in_group(&"player")


func _ready() -> void:
	# Keep inherited combat rooms independent of the skill demo.
	if owner != null and owner.scene_file_path in ["res://tests/practice_room.tscn", "res://tests/duel_room.tscn", "res://tests/boss_test.tscn"]:
		queue_free()
		return
	add_to_group(&"skill_pickups")
	z_index = 5
	icon = Icon.new()
	icon.skill = skill
	icon.size = Vector2(36, 36)
	icon.position = -icon.size / 2
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)
	hurtbox = Hurtbox.new()
	hurtbox.owner_actor = self
	hurtbox.collision_layer = 64
	hurtbox.collision_mask = 8
	hurtbox.monitoring = false
	hurtbox.check_exposed_edges = true
	hurtbox.ignores_hit = _ignore_hit
	hurtbox.damaged.connect(_on_hit)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = icon.size
	shape.shape = rect
	hurtbox.add_child(shape)
	add_child(hurtbox)


func _ignore_hit(_data: AttackData, attacker: Node2D, source: Hitbox) -> bool:
	return struck or attacker != player or source == null or not source.is_basic_slash


func _on_hit(_data: AttackData, _attacker: Node2D, _point: Vector2) -> void:
	struck = true
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(&"skill_pickup")


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or player.is_dead or get_tree().paused:
		return
	var arts = player.time_arts
	if arts.has_skill(skill):
		queue_free()
		return
	if not struck:
		age += delta
		hurtbox.position.y = sin(age * 2.6 + skill) * 5.0
		icon.position.y = hurtbox.position.y - icon.size.y * 0.5
		return
	# Start on an unpaused tick so combat hitstop cannot release the popup pause.
	var origin := icon.get_global_transform_with_canvas() * (icon.size * 0.5)
	var popup := SkillPopup.new()
	get_tree().current_scene.add_child(popup)
	popup.present(skill, arts, origin)
	queue_free()
