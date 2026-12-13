extends SceneTree

const CODE: Array[Key] = [
	KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFT, KEY_RIGHT, KEY_B, KEY_A,
]

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _send_key(keycode: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false

	var world := preload("res://ui/main.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	await physics_frame
	await process_frame

	var player := world.get_node("Player") as CharacterBody2D
	var label := world.get_node("ScreenLayout/Columns/RightHUD/Stats/InvincibleStatus") as Label

	check(not player.invincible_mode, "invincible mode is off by default")
	check(label != null and label.text == "无敌模式已开启" and not label.visible,
		"right HUD has hidden invincible status label initially")

	_send_key(KEY_8)
	await process_frame
	check(player.invincible_mode, "key 8 enables invincible mode")
	check(label.visible, "right HUD shows 无敌模式已开启 when enabled")

	var lives_before: int = player.lives_left
	player.hurtbox.receive_hit(AttackData.new(), world, player.hurtbox.global_position)
	check(player.lives_left == lives_before and not player.is_dead,
		"hits do not reduce player lives during invincible mode")

	player.parry_cooldown_left = 0.0
	player._start_parry()
	player.hurtbox.receive_hit(AttackData.new(), world, player.hurtbox.global_position)
	check(player.get_node("BasicAttack")._parry_followup_left > 0.0 and player.lives_left == lives_before,
		"parrying still succeeds during invincible mode")

	_send_key(KEY_KP_8)
	await process_frame
	check(not player.invincible_mode, "numpad 8 disables invincible mode")
	check(not label.visible, "right HUD hides invincible label when disabled")

	_send_key(KEY_UP)
	var repeat := InputEventKey.new()
	repeat.keycode = KEY_UP
	repeat.pressed = true
	repeat.echo = true
	Input.parse_input_event(repeat)
	Input.flush_buffered_events()
	for key in CODE.slice(2):
		_send_key(key)
	check(not player.invincible_mode, "auto-repeat cannot supply the second up press")

	for key in CODE.slice(0, 8):
		_send_key(key)
	_send_key(KEY_J)
	_send_key(KEY_B)
	_send_key(KEY_A)
	check(not player.invincible_mode, "an extra key breaks the sequence")

	_send_key(KEY_UP)
	for key in CODE.slice(0, 9):
		_send_key(key)
	check(not player.invincible_mode, "the code waits for the final A")
	_send_key(KEY_A)
	await process_frame
	check(player.invincible_mode and label.visible, "the complete code enables the same mode and HUD after a retry")
	for key in CODE:
		_send_key(key)
	await process_frame
	check(not player.invincible_mode and not label.visible, "repeating the code toggles invincibility off")

	player._damage_protection_left = 0.0
	player.hurtbox.is_invincible = false
	player.hurtbox.is_parrying = false
	player.hurtbox.receive_hit(AttackData.new(), world, player.hurtbox.global_position)
	check(player.lives_left == lives_before - 1,
		"hits reduce player lives again after invincible mode is disabled")

	print("INVINCIBLE MODE: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
