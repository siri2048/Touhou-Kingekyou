extends SceneTree

const BERRY := preload("res://common/strawberry_pickup.tscn")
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
	check(hud._berry_icon.texture.region == Rect2(0, 0, 10, 13), "HUD uses first frame")
	var lives: int = player.life_count
	player.animated_sprite.flip_h = true
	player.get_node("BasicAttack")._start_attack(1, Vector2.RIGHT)
	for i in 18:
		await physics_frame
	check(not is_instance_valid(berry) and hud._flying_berries == 1, "slash launches one strawberry")
	check(player.life_count == lives and hud._berry_count.text == "× 0", "no life bonus or early count")
	var progress: Dictionary = player.capture_progress()
	for i in 60:
		await physics_frame
	check(hud._berry_count.text == "× 1", "HUD counts on arrival")
	var replacement := BERRY.instantiate()
	current_scene.add_child(replacement)
	player.restore_progress(progress)
	await process_frame
	await process_frame
	check(not is_instance_valid(replacement), "restoring removes collected strawberry")
	print("Strawberry failures: ", failures)
	quit(int(failures > 0))
