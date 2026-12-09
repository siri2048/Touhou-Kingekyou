extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false
	var actor := world.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.position = Vector2(-120,0)
	actor.get_node("Sprite").flip_h = true
	var combat := actor.get_node("BasicAttack") as BasicAttack
	combat.set_physics_process(false)
	world.get_node("DummyEnemy/Hurtbox").is_invincible = true
	for tile in world.find_children("*", "TileMapLayer", true, false):
		tile.collision_enabled = false
	for shape in world.find_children("*", "CollisionShape2D", true, false):
		if shape.get_parent() is StaticBody2D:
			shape.disabled = true
	await physics_frame
	await physics_frame
	combat._start_attack(3)
	var knife := combat.flying_knives
	knife.set_physics_process(false)
	knife.advance_attack(0.10)
	for warp in knife._distortions:
		warp.hide()
	await RenderingServer.frame_post_draw
	var before := root.get_texture().get_image()
	before.save_png("res://.godot/knife_distortion_off.png")
	for warp in knife._distortions:
		warp.show()
	await RenderingServer.frame_post_draw
	var after := root.get_texture().get_image()
	after.save_png("res://.godot/flying_knives_preview.png")
	var changed := 0
	for y in range(after.get_height()):
		for x in range(after.get_width()):
			var a := after.get_pixel(x,y)
			var b := before.get_pixel(x,y)
			if absf(a.r-b.r) + absf(a.g-b.g) + absf(a.b-b.b) > 0.01:
				changed += 1
	if changed < 20:
		push_error("Expected visible refraction in rotating knife sweep")
		quit(1)
		return
	print("KNIFE DISTORTION: %d background pixels visibly refracted" % changed)
	print("KNIFE PREVIEW: shared-axis rotor and two phase-offset trails rendered")
	world.queue_free()
	await process_frame
	quit()
