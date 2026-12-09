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
	actor.position = Vector2.ZERO
	actor.get_node("Sprite").flip_h = true
	world.get_node("DummyEnemy/Hurtbox").is_invincible = true
	var attack := actor.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	var sheet := Image.create(1280, 320, false, Image.FORMAT_RGBA8)
	for side in range(2):
		actor.get_node("Sprite").flip_h = side == 0
		attack._start_attack(3)
		attack.visuals[2].set_physics_process(false)
		attack.cross_visual.set_physics_process(false)
		var elapsed := 0.0
		for column in range(2):
			var target := 0.06 if column == 0 else 0.108
			attack.advance_combat(target - elapsed)
			elapsed = target
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			frame.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(frame, Rect2i(160, 150, 320, 320), Vector2i(column * 640 + side * 320, 0))
		attack.advance_combat(attack.attack_duration())
		attack.visuals[2].advance_tail(0.5)
		attack.cross_visual.advance_tail(0.5)
	sheet.save_png("res://.godot/cross_finisher_preview.png")
	print("CROSS PREVIEW: rendered two independent projected downward cuts, both facings")
	world.queue_free()
	await process_frame
	quit()
