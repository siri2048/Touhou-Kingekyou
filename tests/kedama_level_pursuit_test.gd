extends SceneTree

const KEDAMA := preload("res://enemies/kedama.tscn")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	change_scene_to_file("res://level/Level1/main.tscn")
	await scene_changed
	var player := current_scene.get_node("Player") as CharacterBody2D
	player.set_physics_process(false)
	player.hurtbox.is_invincible = true
	for enemy in current_scene.get_node(^"Enemies").get_children():
		enemy.process_mode = Node.PROCESS_MODE_DISABLED

	# 两点同在下层房间，绕行必须穿过房间内的斜坡和平台。
	var passage := current_scene.get_node(^"LowerPassageArrival") as Marker2D
	var exit_door := current_scene.get_node(^"ExitDoor") as Node2D
	var upper := passage.global_position
	var bottom := exit_door.global_position
	var terrain := PhysicsRayQueryParameters2D.create(upper + Vector2(0, -10), bottom + Vector2(0, -10), 1)
	for _frame in range(5):
		await physics_frame
	check(upper.distance_to(bottom) > 2000.0 and not player.get_world_2d().direct_space_state.intersect_ray(terrain).is_empty(),
		"the lower-room route exceeds 2000 pixels and crosses obstructing terrain")

	for kind in [Kedama.Kind.RED, Kedama.Kind.ROLLING]:
		player.position = upper
		var pursuer := KEDAMA.instantiate() as Kedama
		pursuer.kind = kind
		pursuer.position = upper - Vector2(72, 0)
		current_scene.add_child(pursuer)
		for _frame in range(10):
			await physics_frame
		check(pursuer._red_alerted or pursuer._roll_started, "variant %d begins tracking near the lower-room entrance" % kind)

		for destination in [bottom, upper]:
			player.position = destination
			for _frame in range(90 * Engine.physics_ticks_per_second):
				await physics_frame
				if pursuer.position.distance_to(destination) < 24.0:
					break
			check(pursuer.position.distance_to(destination) < 24.0,
				"variant %d reaches %s through the dungeon (ended at %s)" % [kind, destination, pursuer.position])
		pursuer.queue_free()
		await process_frame

	print("DUNGEON KEDAMA PURSUIT: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
