extends SceneTree

const PixelVfxFilterScript := preload("res://ui/pixel_vfx_filter.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error("PIXEL FILTER FAIL: " + label)


func _send_key(code: Key, pressed: bool, is_echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = is_echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _poly_bounds(poly: PackedVector2Array) -> Rect2:
	var min_pt := poly[0]
	var max_pt := poly[0]
	for pt in poly:
		min_pt = min_pt.min(pt)
		max_pt = max_pt.max(pt)
	return Rect2(min_pt, max_pt - min_pt)


func _visible_world_rect(viewport: Viewport) -> Rect2:
	var rect := viewport.get_visible_rect()
	var inv := viewport.get_canvas_transform().affine_inverse()
	var corners := [
		inv * rect.position,
		inv * Vector2(rect.end.x, rect.position.y),
		inv * rect.end,
		inv * Vector2(rect.position.x, rect.end.y),
	]
	var min_pt: Vector2 = corners[0]
	var max_pt: Vector2 = corners[0]
	for corner in corners:
		min_pt = min_pt.min(corner)
		max_pt = max_pt.max(corner)
	return Rect2(min_pt, max_pt - min_pt)


func _run() -> void:
	var world := preload("res://ui/main.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	await process_frame
	await process_frame

	var filter := world.get_node_or_null("PixelVfxFilter") as Node2D
	check(filter != null and filter.get_script() == PixelVfxFilterScript, "main.tscn mounts PixelVfxFilter node")
	check(filter.process_mode == Node.PROCESS_MODE_ALWAYS,
		"PixelVfxFilter stays active during Juice.hitstop pause")

	var copy := filter.get_node_or_null("BackBufferCopy") as BackBufferCopy
	var surface := filter.get_node_or_null("FilterSurface") as Polygon2D
	check(copy != null and copy.z_index == 99 and not copy.z_as_relative
		and copy.copy_mode == BackBufferCopy.COPY_MODE_VIEWPORT,
		"BackBufferCopy captures full viewport at absolute z_index 99")
	check(surface != null and surface.z_index == 100 and not surface.z_as_relative
		and surface.material is ShaderMaterial,
		"FilterSurface draws at absolute z_index 100 with ShaderMaterial")

	var mat := surface.material as ShaderMaterial
	check(mat.shader != null and mat.shader.resource_path == "res://assets/shaders/pixel_vfx_filter.gdshader",
		"FilterSurface uses pixel_vfx_filter.gdshader")
	check(surface.polygon.size() == 4, "FilterSurface polygon has 4 corners")

	var visible_rect := _visible_world_rect(world.get_viewport())
	var surface_rect := _poly_bounds(surface.polygon)
	check(surface_rect.encloses(visible_rect),
		"FilterSurface polygon encloses initial camera world rect")

	var camera := world.get_node("Camera2D") as Camera2D
	camera.position = Vector2(380.0, -190.0)
	camera.offset = Vector2(6.5, -3.25)
	camera.force_update_scroll()
	paused = true
	await process_frame
	visible_rect = _visible_world_rect(world.get_viewport())
	surface_rect = _poly_bounds(surface.polygon)
	check(surface_rect.encloses(visible_rect),
		"FilterSurface polygon tracks shifted & shaken camera even while paused")
	paused = false

	filter.vfx_pixel_size = 4.0
	filter.scene_pixel_size = 2.0
	filter.color_levels = 8
	filter.dither_strength = 0.5
	filter.target_mode = 1
	check(is_equal_approx(float(mat.get_shader_parameter("vfx_pixel_size")), 4.0)
		and is_equal_approx(float(mat.get_shader_parameter("scene_pixel_size")), 2.0)
		and int(mat.get_shader_parameter("color_levels")) == 8
		and is_equal_approx(float(mat.get_shader_parameter("dither_strength")), 0.5)
		and int(mat.get_shader_parameter("target_mode")) == 1,
		"exported properties immediately synchronize to ShaderMaterial uniforms")

	check(filter.anti_aliasing
		and is_equal_approx(float(mat.get_shader_parameter("aa_strength")), 0.6)
		and is_equal_approx(float(mat.get_shader_parameter("pixel_edge_aa")), 0.5),
		"default anti-aliasing parameters sync to ShaderMaterial uniforms")

	filter.aa_strength = 0.85
	filter.pixel_edge_aa = 0.3
	check(is_equal_approx(float(mat.get_shader_parameter("aa_strength")), 0.85)
		and is_equal_approx(float(mat.get_shader_parameter("pixel_edge_aa")), 0.3),
		"aa_strength and pixel_edge_aa updates sync immediately")

	filter.anti_aliasing = false
	check(is_zero_approx(float(mat.get_shader_parameter("aa_strength")))
		and is_zero_approx(float(mat.get_shader_parameter("pixel_edge_aa"))),
		"disabling anti_aliasing zeroes aa_strength and pixel_edge_aa uniforms")

	filter.anti_aliasing = true
	check(is_equal_approx(float(mat.get_shader_parameter("aa_strength")), 0.85)
		and is_equal_approx(float(mat.get_shader_parameter("pixel_edge_aa")), 0.3),
		"re-enabling anti_aliasing restores configured AA uniforms")

	filter.enabled = false
	check(copy.copy_mode == BackBufferCopy.COPY_MODE_DISABLED and not copy.visible and not surface.visible,
		"disabling filter turns off BackBufferCopy and hides FilterSurface")

	filter.enabled = true
	check(copy.copy_mode == BackBufferCopy.COPY_MODE_VIEWPORT and copy.visible and surface.visible,
		"re-enabling filter restores BackBufferCopy and FilterSurface")

	check(InputMap.has_action(&"toggle_pixel_filter"),
		"InputMap defines toggle_pixel_filter action")
	check(int(KEY_KP_0) == 4194438,
		"KEY_KP_0 matches project.godot physical_keycode 4194438 (got %d)" % int(KEY_KP_0))

	_send_key(KEY_0, true)
	await process_frame
	check(not filter.enabled and copy.copy_mode == BackBufferCopy.COPY_MODE_DISABLED and not surface.visible,
		"pressing KEY_0 toggles PixelVfxFilter off")
	_send_key(KEY_0, true, true)
	await process_frame
	check(not filter.enabled, "echo KEY_0 does not toggle PixelVfxFilter")
	_send_key(KEY_0, false)

	_send_key(KEY_0, true)
	await process_frame
	_send_key(KEY_0, false)
	check(filter.enabled and copy.copy_mode == BackBufferCopy.COPY_MODE_VIEWPORT and surface.visible,
		"pressing KEY_0 again toggles PixelVfxFilter back on")

	_send_key(KEY_KP_0, true)
	await process_frame
	_send_key(KEY_KP_0, false)
	check(not filter.enabled, "KEY_KP_0 also toggles PixelVfxFilter")
	filter.enabled = true

	var result_panel := world.get_node("DuelHUD/Result") as Control
	var result_title := world.get_node("DuelHUD/Result/Center/Card/Copy/Title") as Label
	check(world.get_script().get_property_default_value(&"hide_victory_ui") == false,
		"the world script enables victory UI by default")

	world.hide_victory_ui = true
	while world.enemies_remaining > 0:
		world._on_opponent_died()
	await process_frame
	check(world._opponent_defeated and not result_panel.visible,
		"hide_victory_ui suppresses victory UI after all enemies die")

	world.hide_victory_ui = false
	world._queue_result()
	await process_frame
	check(result_panel.visible and result_title.text == "敌人已击败",
		"victory UI appears when hide_victory_ui is false")

	print("PIXEL VFX FILTER TESTS: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
