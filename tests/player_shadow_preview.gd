extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("PLAYER SHADOW FAIL: " + msg)


func _run() -> void:
	var packed := load("res://tests/normal-map-test.tscn") as PackedScene
	check(packed != null, "normal-map-test.tscn loads cleanly")
	if packed == null:
		quit(1)
		return

	var world := packed.instantiate() as Node2D
	root.add_child(world)
	current_scene = world

	var player := world.get_node_or_null("Player") as CharacterBody2D
	var shadow := world.get_node_or_null("PlayerShadow") as Node2D
	var fixed_torches := world.get_node_or_null("FixedTorches") as Node2D
	var cursor_torch := world.get_node_or_null("CursorTorch") as Node2D
	var camera := world.get_node_or_null("Camera2D") as Camera2D
	var overlay := world.get_node_or_null("Overlay") as CanvasLayer

	check(player != null and shadow != null, "Player and PlayerShadow exist in normal-map-test.tscn")
	world.set_flicker_enabled(false)
	world.cursor_torch_follows_mouse = false
	if overlay != null:
		overlay.visible = false

	fixed_torches.visible = false
	cursor_torch.visible = true
	player.position = Vector2(0, 10)
	player.set_physics_process(false)
	camera.position = Vector2(0, -24)
	camera.zoom = Vector2(2.0, 2.0)
	camera.force_update_scroll()

	var s0 := shadow.get_node("WallProjectedShadows/ShadowSprite0") as Sprite2D

	# 1. 火把在左侧 -> 墙面影子投向右侧
	cursor_torch.position = Vector2(-56, -24)
	shadow.update_shadow(0.0)
	await _settle()
	check(s0.visible and s0.global_position.x > player.global_position.x + 4.0,
		"Left torch casts wall silhouette shadow to the right (shadow_x=%.1f > player_x=%.1f)" % [s0.global_position.x, player.global_position.x])
	check(bool(shadow.get("_has_ground")), "Ground contact ray detects floor beneath player")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/vfx_previews/player_shadow_left_light.png")

	# 2. 火把在正中 -> 影子平滑收归中心（无 16px 跳变）
	cursor_torch.position = Vector2(0, -24)
	shadow.update_shadow(0.0)
	await _settle()
	check(s0.visible and absf(s0.global_position.x - player.global_position.x) < 1.0,
		"Centered torch places shadow smoothly near player center (shadow_x=%.2f)" % s0.global_position.x)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/vfx_previews/player_shadow_center_light.png")

	# 3. 火把在右侧 -> 墙面影子投向左侧
	cursor_torch.position = Vector2(56, -24)
	shadow.update_shadow(0.0)
	await _settle()
	check(s0.visible and s0.global_position.x < player.global_position.x - 4.0,
		"Right torch casts wall silhouette shadow to the left (shadow_x=%.1f < player_x=%.1f)" % [s0.global_position.x, player.global_position.x])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/vfx_previews/player_shadow_right_light.png")

	# 4. 单灯从 x=-80 到 x=+80 以 4px 步进扫描（关闭时间阻尼直接测空间连续性）
	var max_single_jump := _measure_sweep_max_jump(shadow, cursor_torch, s0, -80.0, 80.0, 4.0, -24.0)
	print("Single-light sweep [-80..80 @ 4px] max step jump: %.3f px" % max_single_jump)
	check(max_single_jump < 2.5,
		"Single-light crossing sweep is spatially continuous (max_jump=%.3f px < 2.5)" % max_single_jump)

	# 5. 开启固定多火把并移动测试火把，确认多光源交接无槽位跳变
	fixed_torches.visible = true
	var max_multi_jump := _measure_sweep_max_jump(shadow, cursor_torch, s0, -160.0, 160.0, 4.0, -40.0)
	print("Multi-light sweep [-160..160 @ 4px] max step jump: %.3f px" % max_multi_jump)
	check(max_multi_jump < 2.5,
		"Multi-light sweep has no slot-swapping jump (max_jump=%.3f px < 2.5)" % max_multi_jump)

	# 6. 关闭人物影子开关
	world.set_player_shadow_enabled(false)
	await _settle()
	check(not s0.visible and not bool(shadow.get("_has_ground")),
		"set_player_shadow_enabled(false) hides wall and ground shadows")
	world.set_player_shadow_enabled(true)

	print("PLAYER SHADOW PREVIEW: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _measure_sweep_max_jump(
	shadow: Node2D,
	cursor_torch: Node2D,
	s0: Sprite2D,
	x_start: float,
	x_end: float,
	step: float,
	y_pos: float
) -> float:
	var max_jump := 0.0
	var has_prev := false
	var prev_pos := Vector2.ZERO
	var x := x_start
	while x <= x_end + 0.001:
		cursor_torch.position = Vector2(x, y_pos)
		shadow.update_shadow(0.0)
		var cur_pos := s0.global_position
		if has_prev:
			max_jump = maxf(max_jump, cur_pos.distance_to(prev_pos))
		prev_pos = cur_pos
		has_prev = true
		x += step
	return max_jump


func _settle() -> void:
	await physics_frame
	await process_frame
	await process_frame
