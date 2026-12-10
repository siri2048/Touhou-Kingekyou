extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("MAIN LIGHTING FAIL: " + msg)


func _run() -> void:
	var main_scene := load("res://ui/main.tscn") as PackedScene
	check(main_scene != null, "ui/main.tscn loads cleanly")
	var duel_scene := load("res://tests/duel_room.tscn") as PackedScene
	check(duel_scene != null, "tests/duel_room.tscn loads cleanly")
	var practice_scene := load("res://tests/practice_room.tscn") as PackedScene
	check(practice_scene != null, "tests/practice_room.tscn loads cleanly")

	var world := main_scene.instantiate() as Node2D
	root.add_child(world)
	current_scene = world

	var bg := world.get_node_or_null("BackgroundWall") as TileMapLayer
	var solid := world.get_node_or_null("SolidBlocks") as TileMapLayer
	var ambient := world.get_node_or_null("AmbientModulate") as CanvasModulate
	var props := world.get_node_or_null("Props") as Node2D
	var torches := world.get_node_or_null("FixedTorches") as Node2D
	var cam := world.get_node_or_null("Camera2D") as Camera2D

	check(bg != null and bg.visible and bg.get_used_cells().size() == 4712,
		"BackgroundWall is visible and covers 4712 cells")
	check(solid != null and solid.light_mask == 2,
		"SolidBlocks has light_mask=2 for non-self-occluding shadows")
	check(ambient != null, "AmbientModulate exists in main.tscn")
	check(props != null and props.get_child_count() == 20, "Props has 20 environment Sprite2D nodes")
	check(torches != null and torches.get_child_count() == 16, "FixedTorches has 16 torch instances")

	# 禁用抖动并拍一张上层主场景预览图。
	for t in torches.get_children():
		t.flicker_enabled = false
	cam.set_process(false)
	cam.position = Vector2(0, -40)
	cam.zoom = Vector2(1.5, 1.5)
	cam.force_update_scroll()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/vfx_previews/main_lighting_upper.png")

	cam.position = Vector2(0, 3130)
	cam.force_update_scroll()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/vfx_previews/main_lighting_bottom.png")

	print("MAIN LIGHTING PREVIEW: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
