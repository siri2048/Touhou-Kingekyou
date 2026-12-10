extends SceneTree

var checks := 0
var failures := 0

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false
	var actor := world.get_node("Player") as CharacterBody2D
	actor.position = Vector2(0, -2000)
	actor.set_physics_process(false)
	var attack := actor.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	attack.attack_windup = 0.0
	attack.attack_recovery = 0.0
	attack.vertical_attack_interval = 0.1
	var starts: Array[Vector2] = []
	attack.attack_started.connect(func(_step: int): starts.append(attack.attack_direction))
	attack._start_attack(1, Vector2.UP)
	attack.advance_combat(attack.chain_time())
	attack.request_attack(Vector2.DOWN)
	check(starts.size() == 1, "最后一拍刷键不能提前重开竖向攻击")
	attack.advance_combat(attack.frame_duration)
	check(not attack.is_attacking and attack._vertical_pending, "动作完整结束后保留一次预输入")
	attack.advance_combat(0.099)
	for i in range(100):
		attack.request_attack(Vector2.UP)
	check(starts.size() == 1, "间隔内刷键不能提前出刀")
	attack.advance_combat(0.001)
	check(starts.size() == 2 and attack.attack_direction == Vector2.DOWN, "满零点一秒自动按缓存方向出刀")
	attack.advance_combat(attack.attack_duration())
	attack.request_attack(Vector2.UP)
	var remaining := attack._vertical_recovery_left
	attack.cancel_attack()
	check(attack._vertical_recovery_left == remaining, "取消缓存不能重置剩余间隔")
	attack.advance_combat(0.2)
	check(starts.size() == 2, "取消后不会自动冒出缓存攻击")
	# 不同帧率和长步长均按游戏时间结算，快速刷键不会提高攻击次数。
	for rate in [30, 60, 144]:
		attack.cancel_attack()
		attack._vertical_recovery_left = 0.0
		starts.clear()
		attack._start_attack(1, Vector2.UP)
		for i in range(rate):
			attack.request_attack(Vector2.UP)
			attack.advance_combat(1.0 / rate)
		check(starts.size() == 4, "一秒连续刷键在%d帧率下均为四次攻击" % rate)
		check(not attack.knives_in_flight, "竖向连发不会递进到飞刀")
	attack.cancel_attack()
	attack._vertical_recovery_left = 0.0
	attack.vertical_attack_interval = 0.2
	starts.clear()
	attack._start_attack(1, Vector2.UP)
	attack.advance_combat(attack.frame_duration * 2)
	attack.request_attack(Vector2.DOWN)
	attack.advance_combat(attack.attack_duration() - attack.frame_duration * 2 + 0.199)
	check(starts.size() == 1, "调为零点二秒后按新间隔等待")
	attack.advance_combat(0.001)
	check(starts.size() == 2, "较长步长仍准确执行间隔边界")
	attack.cancel_attack()
	attack._vertical_recovery_left = 0.0
	attack.vertical_attack_interval = 0.0
	starts.clear()
	attack._start_attack(1, Vector2.UP)
	attack.advance_combat(attack.frame_duration * 2)
	attack.request_attack(Vector2.UP)
	attack.advance_combat(attack.frame_duration * 3)
	check(starts.size() == 2, "设为零后可在本刀结束时直接接下一刀")
	# 水平连段与收刀后的冲刺不受竖向间隔限制。
	attack.cancel_attack()
	attack._vertical_recovery_left = 0.1
	attack._start_attack(1, Vector2.RIGHT)
	check(attack.is_attacking and attack.attack_direction == Vector2.RIGHT, "水平攻击可在竖向间隔中释放")
	attack.advance_combat(attack.frame_duration * 2)
	attack.request_attack(Vector2.RIGHT)
	attack.advance_combat(attack.frame_duration * 3)
	check(attack.current_step == 2, "水平连段在本刀结束时接第二段")
	attack.cancel_attack()
	attack._vertical_recovery_left = 0.0
	attack.vertical_attack_interval = 0.1
	attack._start_attack(1, Vector2.UP)
	attack.advance_combat(attack.chain_time())
	actor.dash_time_left = actor.dash_capacity
	actor.dash_buffer_timer = 0.001
	actor._try_start_dash()
	check(not actor.is_dashing and attack.is_attacking, "竖向攻击最后一拍也不能打断")
	attack.advance_combat(attack.frame_duration)
	actor._try_start_dash()
	check(actor.is_dashing, "竖向额外间隔不拦截收刀后的冲刺")
	print("竖向攻击间隔检查：%d 项，%d 项失败" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
