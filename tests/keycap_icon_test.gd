extends SceneTree

const KeycapIconScript := preload("res://ui/keycap_icon.gd")
const KeyHintRowScript := preload("res://ui/key_hint_row.gd")

var checks := 0
var failures := 0


func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		print("FAIL: ", label)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var host := Control.new()
	host.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(host)

	# 1. 验证常用贴图与 EMPTY1 合成键加载及尺寸
	var direct_keys := ["J", "I", "E", "Q", "F", "R", "W", "A", "S", "D", "9",
		"ARROWUP", "ARROWDOWN", "ARROWLEFT", "ARROWRIGHT"]
	for k in direct_keys:
		var icon := KeycapIconScript.make(k)
		host.add_child(icon)
		check(icon._tex != null and not icon._is_empty_fallback
			and icon._frame_width == 19 and icon._frame_height == 21,
			"direct keycap %s loads 19x21 3-frame texture" % k)
		icon.queue_free()

	for k in ["ESC", "ESCAPE"]:
		var icon := KeycapIconScript.make(k)
		host.add_child(icon)
		check(icon._tex != null and not icon._is_empty_fallback
			and icon._frame_width == 41 and icon._frame_height == 16 and icon._src_width == 41,
			"direct keycap %s loads 41x16 3-frame ESC.png" % k)
		icon.queue_free()

	for pair in [["F3", 27], ["F5", 27], ["[", 19], ["]", 19]]:
		var k: String = pair[0]
		var expected_w: int = pair[1]
		var icon := KeycapIconScript.make(k)
		host.add_child(icon)
		check(icon._tex != null and icon._is_empty_fallback
			and icon._src_width == expected_w and not icon._display_label.is_empty(),
			"fallback keycap %s uses EMPTY1 with width %d and label '%s'" % [k, expected_w, icon._display_label])
		icon.queue_free()

	# 2. 验证真实按键触发三帧动画：0 -> 1 (MIN_PRESS_HOLD) -> 2 (RELEASE_FRAME_TIME) -> 0
	var anim_icon := KeycapIconScript.make("J")
	host.add_child(anim_icon)
	check(anim_icon.get_current_frame() == 0, "initial frame is 0 (idle)")
	anim_icon.trigger_press()
	check(anim_icon.get_current_frame() == 1, "trigger_press immediately enters frame 1 (pressed)")
	anim_icon._process(0.05)
	check(anim_icon.get_current_frame() == 1, "remains on frame 1 during MIN_PRESS_HOLD")
	anim_icon._process(0.06)
	check(anim_icon.get_current_frame() == 2, "transitions to frame 2 (release) after hold ends")
	anim_icon._process(0.04)
	check(anim_icon.get_current_frame() == 2, "remains on frame 2 during RELEASE_FRAME_TIME")
	anim_icon._process(0.05)
	check(anim_icon.get_current_frame() == 0, "returns to frame 0 after release frame ends")

	# 3. 验证暂停状态下 PROCESS_MODE_ALWAYS 仍正常推进动画
	paused = true
	anim_icon.trigger_press()
	check(anim_icon.process_mode == Node.PROCESS_MODE_ALWAYS and anim_icon.get_current_frame() == 1,
		"keycap uses PROCESS_MODE_ALWAYS and enters frame 1 while paused")
	anim_icon._process(0.12)
	check(anim_icon.get_current_frame() == 2, "keycap advances to frame 2 while paused")
	anim_icon._process(0.10)
	check(anim_icon.get_current_frame() == 0, "keycap returns to frame 0 while paused")
	paused = false

	# 4. 验证空闲演示循环：0 -> 1 -> 2 -> 0
	var demo_icon := KeycapIconScript.make("R", 1.0, 0.5)
	host.add_child(demo_icon)
	await process_frame
	check(demo_icon.get_current_frame() == 0, "demo icon starts at frame 0")
	demo_icon._process(0.55)
	check(demo_icon.get_current_frame() == 1, "demo icon enters frame 1 after idle_demo_interval")
	demo_icon._process(0.15)
	check(demo_icon.get_current_frame() == 2, "demo icon enters frame 2 after DEMO_PRESS_TIME")
	demo_icon._process(0.10)
	check(demo_icon.get_current_frame() == 0, "demo icon returns to frame 0 after DEMO_RELEASE_TIME")

	# 5. 验证 KeyHintRow .text 读写兼容
	var row := KeyHintRowScript.new()
	host.add_child(row)
	check(row.text == "按 R 键重新开始" and row._key_icon.visible,
		"KeyHintRow defaults to restart hint with visible R keycap")
	row.text = "按 R 键读取最近存档"
	check(row.text == "按 R 键读取最近存档" and row._suffix_label.text == "键读取最近存档",
		"KeyHintRow preserves exact .text string and updates suffix label")

	print("KEYCAP ICON: %d checks, %d failures" % [checks, failures])
	host.queue_free()
	quit(0 if failures == 0 else 1)
