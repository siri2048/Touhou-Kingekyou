extends CanvasLayer

const Icon := preload("res://ui/skill_icon.gd")
const NAMES := ["离剑之见", "停时瞬步", "个人空间"]
const KEYS := ["E", "Q", "F"]
var content: CenterContainer
var fade: Tween
var closing := false


func present(skill: int, arts: Node, origin: Vector2) -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	var flying := Icon.new()
	flying.skill = skill
	flying.size = Vector2(36, 36)
	flying.pivot_offset = flying.size * 0.5
	flying.position = origin - flying.pivot_offset
	add_child(flying)
	var center := get_viewport().get_visible_rect().get_center()
	var flight := create_tween().set_ignore_time_scale(true)
	flight.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	flight.tween_method(func(t: float) -> void:
		var arc := Vector2.UP * 48.0 * sin(PI * t)
		flying.position = origin.lerp(center, t) + arc - flying.pivot_offset
		flying.scale = Vector2.ONE * lerpf(1.0, 1.5, t)
	, 0.0, 1.0, 0.95)
	await flight.finished
	arts.unlocked_skills |= 1 << skill
	arts.actor.remember_collected_items()
	content = CenterContainer.new()
	add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blur := ColorRect.new()
	blur.set_as_top_level(false)
	blur.custom_minimum_size = get_viewport().get_visible_rect().size
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	COLOR = vec4(textureLod(screen, SCREEN_UV, 2.5).rgb * 0.48, COLOR.a);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	blur.material = mat
	content.add_child(blur)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(430, 268)
	card.add_theme_stylebox_override("panel", preload("res://ui/dark_ages/frame_large.tres"))
	content.add_child(card)
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 9)
	card.add_child(stack)
	var tint: Color = Icon.COLORS[skill]
	_line(stack, "获得新技能", 16, Color("f0c57d"))
	var icon := Icon.new()
	icon.skill = skill
	icon.custom_minimum_size = Vector2(40, 40)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(icon)
	_line(stack, NAMES[skill], 26, Color.WHITE)
	var costs := ["%d 时能" % arts.knife_cost, "%.1f 秒冲刺槽" % arts.step_dash_cost, "%d 时能" % arts.field_cost]
	_line(stack, "施放    ·    消耗 %s" % costs[skill], 16, tint, KEYS[skill])
	var tips := [
		"展开三把飞刀，自动瞄准最近的敌人。\n没有目标时，飞刀向面朝方向射出。",
		"沿方向键指定的方向瞬移，遇到障碍时停下。\n可以在空中向斜上方瞬移。",
		"全场时间停止 %.1f 秒。\n仅玩家可以行动，且不会受到伤害。" % arts.field_duration
	]
	_line(stack, tips[skill], 16, Color("dedfed"))
	_line(stack, "继续", 15, Color("f0c57d"), "J")
	content.modulate.a = 0.0
	fade = create_tween().set_ignore_time_scale(true)
	fade.tween_property(content, "modulate:a", 1.0, 0.22)
	var dismiss_icon := create_tween().set_ignore_time_scale(true)
	dismiss_icon.tween_property(flying, "modulate:a", 0.0, 0.16)
	dismiss_icon.tween_callback(flying.queue_free)


func _line(stack: VBoxContainer, value: String, pixels: int, color: Color, key: String = "") -> void:
	var parent: Container = stack
	if not key.is_empty():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 6)
		stack.add_child(row)
		var cap := KeycapIcon.new()
		cap.key_name = key
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(cap)
		parent = row
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)


func _input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if fade == null or closing or not event.is_action_pressed(&"attack"):
		return
	closing = true
	fade.kill()
	fade = create_tween().set_ignore_time_scale(true)
	fade.tween_property(content, "modulate:a", 0.0, 0.16)
	await fade.finished
	get_tree().paused = false
	queue_free()
