extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error(label)


func _run() -> void:
	change_scene_to_file("res://ui/main.tscn")
	await scene_changed
	var player := current_scene.get_node("Player") as CharacterBody2D
	var enemy := current_scene.get_node("MeleeEnemy") as EnemyBase
	player.set_physics_process(false)
	player.hurtbox.is_invincible = true
	for _frame in range(4):
		await physics_frame
	player.position = Vector2(180, -170)
	var jumped := false
	var flew := false
	var cleared_obstacle := false
	for _frame in range(180):
		await physics_frame
		jumped = jumped or enemy.velocity.y <= -enemy.jump_speed + 5.0
		flew = flew or enemy.flight_time_left < enemy.flight_duration
		cleared_obstacle = cleared_obstacle or enemy.position.x > 112.0
	check(jumped, "enemy jumps from the ground to pursue a higher player")
	check(flew, "enemy spends flight time while pursuing a higher player")
	check(cleared_obstacle, "enemy clears the existing central obstacle")
	check(enemy.flight_time_left >= 0.0, "enemy flight time clamps to zero")
	player.position = Vector2(180, 0)
	var attacked := false
	for _frame in range(300):
		await physics_frame
		attacked = attacked or enemy.weapon.active
	check(attacked, "enemy returns to attacking when player is reachable")
	print("ENEMY MOBILITY: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
