extends SceneTree

const KEDAMA := preload("res://enemies/kedama.tscn")
const UPPER_LEDGE := Vector2(252, 767)
const BOTTOM := Vector2(64, 3198)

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

	for kind in [Kedama.Kind.RED, Kedama.Kind.ROLLING]:
		player.position = UPPER_LEDGE
		var pursuer := KEDAMA.instantiate() as Kedama
		pursuer.kind = kind
		pursuer.position = UPPER_LEDGE - Vector2(52, 0)
		current_scene.add_child(pursuer)
		for _frame in range(10):
			await physics_frame
		check(pursuer._red_alerted or pursuer._roll_started, "variant %d begins tracking on the upper ledge" % kind)

		for destination in [BOTTOM, UPPER_LEDGE]:
			player.position = destination
			for _frame in range(4300):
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
