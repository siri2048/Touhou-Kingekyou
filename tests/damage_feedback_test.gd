extends SceneTree

const PLAYER := preload("res://player/player.tscn")
const MELEE := preload("res://enemies/enemy_melee.tscn")
const RUIN_FIGHTER := preload("res://enemies/ruin_fighter.tscn")
const KEDAMA := preload("res://enemies/kedama.tscn")
const HAZARD := preload("res://enemies/ruin_hazard.tscn")

var arena: Node2D
var player: CharacterBody2D
var camera: Camera2D
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"run")


func run() -> void:
	arena = Node2D.new()
	root.add_child(arena)
	current_scene = arena
	camera = Camera2D.new()
	arena.add_child(camera)
	camera.make_current()
	root.get_node("Juice").hitstop_enabled = false
	player = PLAYER.instantiate()
	arena.add_child(player)
	player.set_physics_process(false)
	player.lives_left = 3
	await check_player()
	await check_enemies()
	print("DAMAGE FEEDBACK: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func check_player() -> void:
	var other := PLAYER.instantiate() as CharacterBody2D
	other.position = Vector2(400, 0)
	arena.add_child(other)
	other.set_physics_process(false)
	var sprite := player.get_node("Sprite") as Sprite2D
	var material := sprite.material as ShaderMaterial
	var hurtbox := player.hurtbox as Hurtbox
	var data := AttackData.new()
	var original_position := player.position
	var original_hurtbox := hurtbox.global_position
	var original_texture := sprite.texture
	check(is_equal_approx(player.damage_hitstop_duration, 0.07), "damage hitstop defaults to 0.07s")
	var juice := root.get_node("Juice")
	player.damage_vignette_inner_radius = 0.5
	player.damage_vignette_outer_radius = 1.25
	check(hurtbox.receive_hit(data, other, original_hurtbox, Vector2.LEFT), "the player takes a real hit")
	var flash: Color = material.get_shader_parameter(&"flash_color")
	check(amount(sprite) == 1.0 and flash.r > flash.g * 2.0, "the player flashes warm red")
	check((material.get_shader_parameter(&"hit_recoil") as Vector2).x < 0.0,
		"the hit offsets the drawn pose in the incoming direction")
	check(juice.shake_axis() == Vector2.LEFT, "damage kicks the camera in the incoming direction")
	check(juice.damage_vignette_strength() > 0.0 and juice._vignette_rect.visible,
		"taking damage enables the red edge vignette flash")
	check(is_equal_approx(float(juice._vignette_material.get_shader_parameter(&"inner_radius")), 0.5)
		and is_equal_approx(float(juice._vignette_material.get_shader_parameter(&"outer_radius")), 1.25),
		"custom red vignette inner and outer radii are forwarded to the shader")
	check(player.position == original_position and hurtbox.global_position == original_hurtbox,
		"visual recoil does not move the character or hitbox")
	check(sprite.texture == original_texture and flash_is_clear(other.get_node("Sprite")),
		"the normal sprite material remains attached and only the hit player flashes")
	await create_timer(0.20).timeout
	check(flash_is_clear(sprite), "player flash and visual recoil settle to zero")
	await create_timer(0.15).timeout
	check(is_zero_approx(juice.damage_vignette_strength()) and not juice._vignette_rect.visible,
		"damage vignette fades back to zero and hides itself")
	check(not hurtbox.receive_hit(data, other, original_hurtbox) and flash_is_clear(sprite)
		and is_zero_approx(juice.damage_vignette_strength()),
		"invulnerability rejects damage and its reaction")
	hurtbox.is_invincible = false
	player._damage_protection_left = 0.0
	hurtbox.is_parrying = true
	check(not hurtbox.receive_hit(data, other, original_hurtbox) and flash_is_clear(sprite)
		and is_zero_approx(juice.damage_vignette_strength()),
		"parries use their own feedback instead of a damage flash")
	hurtbox.is_parrying = false
	juice.hitstop_enabled = true
	player.lives_left = 2
	check(hurtbox.receive_hit(data, other, original_hurtbox, Vector2.LEFT),
		"damage hitstop check hit succeeds")
	check(juice.is_hitstopping() and is_equal_approx(juice.hitstop_remaining, player.damage_hitstop_duration),
		"taking damage triggers configured 0.07s hitstop")
	juice.reset_feedback()
	juice.hitstop_enabled = false
	player._damage_protection_left = 0.0
	hurtbox.is_invincible = false
	player.lives_left = 1
	hurtbox.receive_hit(data, other, original_hurtbox, Vector2.RIGHT)
	check(player.is_dead and amount(sprite) == 1.0, "the fatal hit also flashes the player")
	await create_timer(0.20).timeout
	check(flash_is_clear(sprite) and sprite.self_modulate != Color.WHITE,
		"the last hit fades even after player processing stops")
	juice.reset_feedback()
	other.queue_free()


func check_enemies() -> void:
	var enemy: EnemyBase = MELEE.instantiate()
	enemy.life_count = 2
	enemy.position.x = 80.0
	arena.add_child(enemy)
	enemy.set_physics_process(false)
	var sprite := enemy.hit_flash_sprite
	var data := AttackData.new()
	enemy.hurtbox.receive_hit(data, player, enemy.hurtbox.global_position, Vector2.RIGHT)
	var material := sprite.material as ShaderMaterial
	var flash: Color = material.get_shader_parameter(&"flash_color")
	check(enemy.lives_left == 1 and amount(sprite) == 1.0 and flash.b > 1.0,
		"a surviving enemy flashes white on damage")
	check((material.get_shader_parameter(&"hit_recoil") as Vector2).x > 0.0, "enemy pose recoils away from the hit")
	await create_timer(0.16).timeout
	check(flash_is_clear(sprite), "the enemy settles back to its normal pose")
	enemy.hurtbox.is_invincible = false
	var enemy_position := sprite.global_position
	enemy.hurtbox.receive_hit(data, player, enemy.hurtbox.global_position, Vector2.RIGHT)
	var pose := get_first_node_in_group(&"enemy_defeat_poses") as Sprite2D
	check(enemy.is_queued_for_deletion() and enemy.state == EnemyBase.State.DEAD and not enemy.weapon.active,
		"the lethal reaction leaves the original death and hitbox cleanup intact")
	check(pose != null and pose.global_position == enemy_position and amount(pose) == 1.0,
		"a lethal hit leaves a visible copy of the enemy's last frame")
	await process_frame
	await process_frame
	check(not is_instance_valid(enemy) and is_instance_valid(pose), "the visual can outlive the defeated enemy")
	var shield: EnemyBase = RUIN_FIGHTER.instantiate()
	shield.kind = 1
	shield.position.x = 120.0
	arena.add_child(shield)
	shield.set_physics_process(false)
	shield._facing = -1.0
	check(not shield.hurtbox.receive_hit(data, player, shield.hurtbox.global_position, Vector2.RIGHT)
		and flash_is_clear(shield.hit_flash_sprite), "a guarded attack does not trigger a damage reaction")
	for scene in [KEDAMA, HAZARD]:
		var creature: EnemyBase = scene.instantiate()
		creature.position.x = 160.0
		arena.add_child(creature)
		creature.set_physics_process(false)
		var count := get_node_count_in_group(&"enemy_defeat_poses")
		creature.hurtbox.receive_hit(data, player, creature.hurtbox.global_position, Vector2.RIGHT)
		check(creature.state == EnemyBase.State.DEAD and get_node_count_in_group(&"enemy_defeat_poses") == count + 1,
			"one-hit enemies leave the same defeat reaction")
	await create_timer(0.28).timeout
	check(get_node_count_in_group(&"enemy_defeat_poses") == 0, "defeat visuals clean themselves up")


func amount(sprite: Sprite2D) -> float:
	var value: Variant = (sprite.material as ShaderMaterial).get_shader_parameter(&"flash_amount")
	return float(value) if value != null else 0.0


func flash_is_clear(sprite: Sprite2D) -> bool:
	var recoil: Variant = (sprite.material as ShaderMaterial).get_shader_parameter(&"hit_recoil")
	return is_zero_approx(amount(sprite)) and (recoil == null or recoil.is_zero_approx())


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)
