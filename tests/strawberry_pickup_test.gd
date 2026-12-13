extends SceneTree

const BERRY := preload("res://common/strawberry_pickup.tscn")
const CampaignSave := preload("res://common/campaign_save.gd")
const HEALTH_UPGRADE := ^"FixedTorches/WallTorch33/MaxHealthPickup3"
const FIELD_PICKUP := ^"FixedTorches3/NormalMapTorch16/FieldPickup"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	change_scene_to_file("res://ui/main.tscn")
	await scene_changed
	var player := current_scene.get_node("Player")
	var hud := current_scene.get_node("DuelHUD")
	player.set_physics_process(false)
	player.invincible_mode = true
	var berry := BERRY.instantiate()
	berry.position = player.position + Vector2(42, -28)
	current_scene.add_child(berry)
	var frames := {}
	for i in 60:
		await physics_frame
		frames[berry.get_node("Sprite").frame] = true
	check(frames.size() == 7, "scene strawberry cycles through seven frames")
	check(hud._berries.icon_texture.region == Rect2(0, 0, 10, 13), "HUD uses first frame")
	var lives: int = player.life_count
	player.animated_sprite.flip_h = true
	player.get_node("BasicAttack")._start_attack(1, Vector2.RIGHT)
	for i in 18:
		await physics_frame
	check(not is_instance_valid(berry) and hud._flying_berries == 1, "slash launches one strawberry")
	check(player.life_count == lives and hud._berries.get_child_count() == 0, "no life bonus or early count")
	var progress: Dictionary = player.capture_progress()
	for i in 60:
		await physics_frame
	check(hud._berries.get_child_count() == 1, "HUD counts on arrival")
	var replacement := BERRY.instantiate()
	current_scene.add_child(replacement)
	player.restore_progress(progress)
	await process_frame
	await process_frame
	check(not is_instance_valid(replacement), "restoring removes collected strawberry")
	var row: Control = hud._berries
	check(is_equal_approx(hud._stats.position.x, hud._stats.position.y), "matching top and side margins")
	row.set_count(3)
	check(row.get_child(2).position == Vector2(52, 0), "three spaced strawberries")
	row.set_count(25)
	check(row.is_overlapping and row.get_child(0).z_index > row.get_child(1).z_index,
		"left strawberries overlap right strawberries")
	check(row.get_child(-1).position.y == 0 and row.get_child(-1).get_rect().end.x <= row.size.x + 0.5,
		"last strawberry stays inside row")
	await _check_campaign_collectibles()
	print("Strawberry failures: ", failures)
	quit(int(failures > 0))


func _check_campaign_collectibles() -> void:
	CampaignSave.save_path = "res://.godot/collectibles_test_%d.cfg" % OS.get_process_id()
	CampaignSave.begin_new_game()
	root.get_node(^"Juice").hitstop_enabled = false
	CampaignSave.open_stage(self, 1)
	await scene_changed
	var campaign := current_scene
	var world: Node2D = campaign.active_stage
	var player := world.get_node(^"Player") as CharacterBody2D
	player.set_physics_process(false)
	for path in [^"StrawberryPickup6", ^"MaxHealthPickup"]:
		var pickup := campaign.get_node(path) as Node2D
		_strike_pickup(player, pickup, pickup.get_node(^"Hurtbox"))
	await _frames(3)
	await _kill_player(player)
	_press(KEY_R)
	await scene_changed
	await _frames(3)
	campaign = current_scene
	world = campaign.active_stage
	player = world.get_node(^"Player")
	player.set_physics_process(false)
	check(CampaignSave.active_slot == 0 and CampaignSave.latest_slot() == 0,
		"picking up items before a flag does not create a checkpoint")
	check(player.strawberries.size() == 1 and player.life_count == 6
		and not campaign.has_node(^"StrawberryPickup6") and not campaign.has_node(^"MaxHealthPickup"),
		"retry before the first checkpoint keeps the berry and upgrade consumed")

	player.lives_left = 3
	player.time_arts.energy = 25.0
	player.global_position = world.get_node(^"SavePoints/Point1").global_position + Vector2(0, -8)
	await _frames(5)
	var saved := CampaignSave.read_slot(1)
	check(saved.get("checkpoint") == "Point1" and saved.get("lives") == 6 and saved.get("energy") == 100.0,
		"the flag saves full health and time energy")
	var berry := campaign.get_node(^"StrawberryPickup7") as Node2D
	_strike_pickup(player, berry, berry.get_node(^"Hurtbox"))
	var upgrade := world.get_node(HEALTH_UPGRADE) as Node2D
	_strike_pickup(player, upgrade, upgrade.get_node(^"Hurtbox"))
	var skill := world.get_node(FIELD_PICKUP) as Node2D
	_strike_pickup(player, skill, skill.hurtbox)
	for frame in 150:
		if player.time_arts.has_skill(2):
			break
		await physics_frame
	check(player.time_arts.has_skill(2), "collecting a skill opens its popup and grants the skill")
	_press(KEY_J)
	for frame in 60:
		if not paused:
			break
		await physics_frame

	var updated := CampaignSave.read_slot(1)
	check(updated.get("save_order") == saved.get("save_order")
		and updated.get("position") == saved.get("position") and updated.get("lives") == 6,
		"pickups save independently from the checkpoint")
	await _kill_player(player)
	_press(KEY_J)
	await process_frame
	await process_frame
	var map := campaign.get_node_or_null(^"CheckpointMap/LevelSelect")
	check(map != null, "the death screen opens the checkpoint map")
	if map == null:
		return
	_press(KEY_J)
	await scene_changed
	await _frames(3)
	_check_restored_collectibles()

	CampaignSave.begin_new_game()
	CampaignSave.load_into(self, 1)
	await scene_changed
	await _frames(3)
	_check_restored_collectibles()
	campaign = current_scene
	player = campaign.active_stage.get_node(^"Player")
	player.lives_left = 4
	check(campaign.advance_to_stage(2) == OK, "can continue to the third stage")
	await _frames(3)
	player = campaign.active_stage.get_node(^"Player")
	check(player.strawberries.size() == 2 and player.life_count == 7 and player.lives_left == 4
		and player.time_arts.has_skill(2) and campaign.has_node(^"StrawberryPickup8"),
		"advancing keeps collected rewards and other authored pickups")

	CampaignSave.begin_new_game()
	CampaignSave.open_stage(self, 1)
	await scene_changed
	await _frames(3)
	campaign = current_scene
	player = campaign.active_stage.get_node(^"Player")
	check(player.strawberries.is_empty() and player.life_count == 5 and not player.time_arts.has_skill(2)
		and campaign.has_node(^"StrawberryPickup6") and campaign.has_node(^"MaxHealthPickup"),
		"a new campaign starts with its own collection")
	DirAccess.remove_absolute(CampaignSave.slot_path(1))


func _check_restored_collectibles() -> void:
	var campaign := current_scene
	var world: Node2D = campaign.active_stage
	var player := world.get_node(^"Player") as CharacterBody2D
	check(player.strawberries == PackedStringArray(["StrawberryPickup6", "StrawberryPickup7"])
		and player.life_count == 7 and player.lives_left == 7 and player.time_arts.has_skill(2)
		and player.time_arts.energy == player.time_arts.CAPACITY,
		"restoring the flag keeps permanent rewards and refills health to the upgraded limit")
	check(not campaign.has_node(^"StrawberryPickup6") and not campaign.has_node(^"StrawberryPickup7")
		and not campaign.has_node(^"MaxHealthPickup") and not world.has_node(HEALTH_UPGRADE)
		and not world.has_node(FIELD_PICKUP), "consumed pickups cannot be farmed after a reload")


func _strike_pickup(player: CharacterBody2D, pickup: Node2D, hurtbox: Hurtbox) -> void:
	var hit := Hitbox.new()
	hit.owner_actor = player
	hit.is_basic_slash = true
	player.add_child(hit)
	check(hurtbox.receive_hit(AttackData.new(), player, pickup.global_position, Vector2.RIGHT, hit),
		"a slash hits %s" % pickup.name)
	hit.queue_free()


func _kill_player(player: CharacterBody2D) -> void:
	player.lives_left = 1
	player._on_damaged(AttackData.new(), null, player.global_position)
	await process_frame
	await process_frame


func _press(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.pressed = down
		Input.parse_input_event(key)
		Input.flush_buffered_events()


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame
