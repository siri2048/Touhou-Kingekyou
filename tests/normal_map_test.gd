extends Node2D

## 法线贴图测试场景控制器：复用 main.tscn 地形，提供火把光源与法线开关/高度调试。

const NormalMapTorchScript := preload("res://level/shared/normal_map_torch.gd")
const KEYCAP_SCRIPT := preload("res://ui/keycap_icon.gd")
const DEFAULT_CAMERA_POS := Vector2(0.0, -40.0)
const DEFAULT_CAMERA_ZOOM := Vector2(1.5, 1.5)
const DEFAULT_LIGHT_HEIGHT := 56.0
const DEFAULT_LIGHT_ENERGY := 5.2
const DEFAULT_LIGHT_SCALE := 2.3

@export var ambient_color: Color = Color(0.32, 0.35, 0.44, 1.0)
@export var normal_map_enabled: bool = true
@export var bloom_enabled: bool = true
@export var shadows_enabled: bool = true
@export var player_shadow_enabled: bool = true
@export var cursor_torch_follows_mouse: bool = true
@export var fixed_torches_visible: bool = true
@export var flicker_enabled: bool = true
@export var player_control_enabled: bool = true
@export var camera_follows_player: bool = false
@export_range(8.0, 120.0, 1.0) var light_height: float = DEFAULT_LIGHT_HEIGHT
@export_range(0.1, 12.0, 0.05) var light_energy: float = DEFAULT_LIGHT_ENERGY
@export_range(0.4, 5.0, 0.05) var light_scale: float = DEFAULT_LIGHT_SCALE
@export_range(60.0, 800.0, 10.0) var camera_pan_speed: float = 320.0

@onready var _ambient_modulate: CanvasModulate = $AmbientModulate
@onready var _world_environment: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
@onready var _camera: Camera2D = $Camera2D
@onready var _solid_blocks: TileMapLayer = $SolidBlocks
@onready var _fixed_torches: Node2D = $FixedTorches
@onready var _cursor_torch: Node2D = $CursorTorch
@onready var _player: CharacterBody2D = get_node_or_null("Player") as CharacterBody2D
@onready var _player_shadow: Node2D = get_node_or_null("PlayerShadow") as Node2D
@onready var _hud_panel: Control = $Overlay/Panel
@onready var _info_label: Label = $Overlay/Panel/InfoLabel

var _canvas_texture: CanvasTexture
var _cached_normal_texture: Texture2D
var _player_canvas_textures: Array[CanvasTexture] = []
var _cached_player_normals: Array[Texture2D] = []
var _props_canvas_texture: CanvasTexture
var _cached_props_normal_texture: Texture2D
var _torch_canvas_texture: CanvasTexture
var _cached_torch_normal_texture: Texture2D
var _is_dragging_camera: bool = false


var _hud_rows: VBoxContainer
var _hud_status_labels: Dictionary = {}


func _ready() -> void:
	_build_keycap_hud()
	_cache_canvas_texture()
	_sync_all()


func _exit_tree() -> void:
	# 退出测试场景时恢复法线贴图引用，避免污染共享资源。
	if _canvas_texture != null and _cached_normal_texture != null:
		_canvas_texture.normal_texture = _cached_normal_texture
	for i in range(_player_canvas_textures.size()):
		if _player_canvas_textures[i] != null and _cached_player_normals[i] != null:
			_player_canvas_textures[i].normal_texture = _cached_player_normals[i]
	if _props_canvas_texture != null and _cached_props_normal_texture != null:
		_props_canvas_texture.normal_texture = _cached_props_normal_texture
	if _torch_canvas_texture != null and _cached_torch_normal_texture != null:
		_torch_canvas_texture.normal_texture = _cached_torch_normal_texture


func _process(delta: float) -> void:
	if camera_follows_player and _player != null:
		_camera.position = Vector2(_player.global_position.x, _player.global_position.y - 40.0)
		_clamp_camera()
		return
	if player_control_enabled:
		return
	var pan := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		pan.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		pan.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		pan.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		pan.y += 1.0
	if pan != Vector2.ZERO:
		_camera.position += pan.normalized() * (camera_pan_speed / _camera.zoom.x) * delta
		_clamp_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _is_dragging_camera:
			_camera.position -= motion.relative / _camera.zoom
			_clamp_camera()
		if cursor_torch_follows_mouse:
			_cursor_torch.global_position = get_global_mouse_position()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			cursor_torch_follows_mouse = not cursor_torch_follows_mouse
			if cursor_torch_follows_mouse:
				_cursor_torch.global_position = get_global_mouse_position()
			_update_hud()
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_dragging_camera = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_set_zoom(_camera.zoom.x * 1.12)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_set_zoom(_camera.zoom.x / 1.12)
	elif event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_N:
				set_normal_map_enabled(not normal_map_enabled)
			KEY_B:
				set_bloom_enabled(not bloom_enabled)
			KEY_K:
				set_shadows_enabled(not shadows_enabled)
			KEY_G:
				set_player_shadow_enabled(not player_shadow_enabled)
			KEY_Q:
				light_height = maxf(8.0, light_height - 6.0)
				_sync_torches()
				_update_hud()
			KEY_E:
				light_height = minf(120.0, light_height + 6.0)
				_sync_torches()
				_update_hud()
			KEY_T:
				fixed_torches_visible = not fixed_torches_visible
				_fixed_torches.visible = fixed_torches_visible
				_update_hud()
			KEY_L:
				set_flicker_enabled(not flicker_enabled)
			KEY_F:
				cursor_torch_follows_mouse = not cursor_torch_follows_mouse
				if cursor_torch_follows_mouse:
					_cursor_torch.global_position = get_global_mouse_position()
				_update_hud()
			KEY_P:
				player_control_enabled = not player_control_enabled
				if _player != null:
					_player.set_physics_process(player_control_enabled)
					_player.set_process_input(player_control_enabled)
				_update_hud()
			KEY_C:
				camera_follows_player = not camera_follows_player
				_update_hud()
			KEY_H:
				_hud_panel.visible = not _hud_panel.visible
			KEY_R:
				_reset_view_and_lights()


func set_normal_map_enabled(enabled: bool) -> void:
	normal_map_enabled = enabled
	if _canvas_texture != null:
		_canvas_texture.normal_texture = _cached_normal_texture if enabled else null
	for i in range(_player_canvas_textures.size()):
		if _player_canvas_textures[i] != null:
			_player_canvas_textures[i].normal_texture = _cached_player_normals[i] if enabled else null
	if _props_canvas_texture != null:
		_props_canvas_texture.normal_texture = _cached_props_normal_texture if enabled else null
	if _torch_canvas_texture != null:
		_torch_canvas_texture.normal_texture = _cached_torch_normal_texture if enabled else null
	_update_hud()


func set_shadows_enabled(enabled: bool) -> void:
	shadows_enabled = enabled
	_sync_torches()
	_update_hud()


func set_player_shadow_enabled(enabled: bool) -> void:
	player_shadow_enabled = enabled
	if _player_shadow != null:
		_player_shadow.shadow_enabled = enabled
		_player_shadow.update_shadow()
	_update_hud()


func set_bloom_enabled(enabled: bool) -> void:
	bloom_enabled = enabled
	if _world_environment != null and _world_environment.environment != null:
		_world_environment.environment.glow_enabled = enabled
	_update_hud()


func set_flicker_enabled(enabled: bool) -> void:
	flicker_enabled = enabled
	_sync_torches()
	_update_hud()


func _cache_canvas_texture() -> void:
	if _solid_blocks == null or _solid_blocks.tile_set == null:
		return
	var source := _solid_blocks.tile_set.get_source(2) as TileSetAtlasSource
	if source == null:
		return
	var tex := source.texture as CanvasTexture
	if tex != null:
		_canvas_texture = tex
		_cached_normal_texture = tex.normal_texture
	if _player != null:
		_player_canvas_textures.clear()
		_cached_player_normals.clear()
		var sprite := _player.get_node_or_null("Sprite") as Sprite2D
		if sprite != null and sprite.texture is CanvasTexture:
			_register_player_canvas(sprite.texture as CanvasTexture)
		var anim_player := _player.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if anim_player != null:
			for anim_name in anim_player.get_animation_list():
				var anim := anim_player.get_animation(anim_name)
				if anim == null:
					continue
				for t_idx in range(anim.get_track_count()):
					for k_idx in range(anim.track_get_key_count(t_idx)):
						var val: Variant = anim.track_get_key_value(t_idx, k_idx)
						if val is CanvasTexture:
							_register_player_canvas(val as CanvasTexture)


func _register_player_canvas(tex: CanvasTexture) -> void:
	if tex == null or _player_canvas_textures.has(tex):
		return
	_player_canvas_textures.append(tex)
	_cached_player_normals.append(tex.normal_texture)


func _sync_all() -> void:
	_cache_extra_canvas_textures()
	_ambient_modulate.color = ambient_color
	_fixed_torches.visible = fixed_torches_visible
	if _player != null:
		_player.set_physics_process(player_control_enabled)
		_player.set_process_input(player_control_enabled)
	set_normal_map_enabled(normal_map_enabled)
	set_bloom_enabled(bloom_enabled)
	set_player_shadow_enabled(player_shadow_enabled)
	_sync_torches()
	_update_hud()


func _sync_torches() -> void:
	for torch in _all_torches():
		torch.flicker_enabled = flicker_enabled
		torch.shadows_enabled = shadows_enabled
		torch.apply_light_settings(light_energy, light_height, light_scale)


func _cache_extra_canvas_textures() -> void:
	var props_sample := get_node_or_null("Props/LargeCrate") as Sprite2D
	if props_sample != null and props_sample.texture is CanvasTexture:
		_props_canvas_texture = props_sample.texture as CanvasTexture
		_cached_props_normal_texture = _props_canvas_texture.normal_texture
	if _cursor_torch != null:
		var torch_sprite := _cursor_torch.get_node_or_null("TorchSprite") as AnimatedSprite2D
		if torch_sprite != null and torch_sprite.sprite_frames != null:
			var frame_tex := torch_sprite.sprite_frames.get_frame_texture("burn", 0) as AtlasTexture
			if frame_tex != null and frame_tex.atlas is CanvasTexture:
				_torch_canvas_texture = frame_tex.atlas as CanvasTexture
				_cached_torch_normal_texture = _torch_canvas_texture.normal_texture


func _all_torches() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for child in _fixed_torches.get_children():
		if is_instance_of(child, NormalMapTorchScript):
			result.append(child as Node2D)
	if _cursor_torch != null:
		result.append(_cursor_torch)
	return result


func _set_zoom(target: float) -> void:
	var z := clampf(target, 0.75, 4.0)
	_camera.zoom = Vector2(z, z)


func _clamp_camera() -> void:
	_camera.position.x = clampf(_camera.position.x, -320.0, 320.0)
	_camera.position.y = clampf(_camera.position.y, -320.0, 640.0)


func _reset_view_and_lights() -> void:
	_camera.position = DEFAULT_CAMERA_POS
	_camera.zoom = DEFAULT_CAMERA_ZOOM
	light_height = DEFAULT_LIGHT_HEIGHT
	light_energy = DEFAULT_LIGHT_ENERGY
	light_scale = DEFAULT_LIGHT_SCALE
	shadows_enabled = true
	set_bloom_enabled(true)
	set_player_shadow_enabled(true)
	_sync_torches()
	_update_hud()


func _build_keycap_hud() -> void:
	if _hud_panel == null or _info_label == null:
		return
	_info_label.hide()
	_hud_rows = VBoxContainer.new()
	_hud_rows.add_theme_constant_override(&"separation", 4)
	_hud_panel.add_child(_hud_rows)
	var mk_lbl := func(t: String) -> Label:
		var l := Label.new()
		l.text = t
		l.add_theme_color_override(&"font_color", Color(0.92, 0.94, 0.98, 1))
		l.add_theme_font_size_override(&"font_size", 13)
		return l
	var mk_row := func() -> HBoxContainer:
		var r := HBoxContainer.new()
		r.add_theme_constant_override(&"separation", 4)
		_hud_rows.add_child(r)
		return r
	var mk_item := func(r: HBoxContainer, keys: Array, prefix: String, id: String = "") -> void:
		if not prefix.is_empty():
			r.add_child(mk_lbl.call(prefix))
		for k in keys:
			r.add_child(KEYCAP_SCRIPT.make(k, 0.85))
		if not id.is_empty():
			var val: Label = mk_lbl.call("")
			r.add_child(val)
			_hud_status_labels[id] = val
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(6, 0)
		r.add_child(gap)
	_hud_rows.add_child(mk_lbl.call("法线贴图测试 (dungeon_32px + Sakuya + torch)"))
	var r1: HBoxContainer = mk_row.call()
	mk_item.call(r1, ["N"], "法线", "normal")
	mk_item.call(r1, ["Q", "E"], "光源高度", "height")
	mk_item.call(r1, ["P"], "角色控制", "player")
	mk_item.call(r1, ["C"], "镜头跟随", "cam")
	var r2: HBoxContainer = mk_row.call()
	mk_item.call(r2, ["T"], "固定火把", "torch")
	mk_item.call(r2, ["L"], "摇曳", "flicker")
	mk_item.call(r2, ["B"], "Bloom", "bloom")
	mk_item.call(r2, ["K"], "阴影", "shadow")
	mk_item.call(r2, ["G"], "人物影子", "pshadow")
	mk_item.call(r2, ["F"], "鼠标火把", "cursor")
	var r3: HBoxContainer = mk_row.call()
	r3.add_child(mk_lbl.call("右键拖动: 移动镜头  滚轮: 缩放"))
	var gap3 := Control.new()
	gap3.custom_minimum_size = Vector2(8, 0)
	r3.add_child(gap3)
	mk_item.call(r3, ["R"], "重置")
	mk_item.call(r3, ["H"], "隐藏面板")


func _update_hud() -> void:
	if _info_label != null:
		_info_label.text = (
			"法线贴图测试 (dungeon_32px + Sakuya + torch)\n"
			+ "法线 [N]: %s | 光源高度 [Q/E]: %.0f px | 角色控制 [P]: %s | 镜头跟随 [C]: %s\n" % [
				"开启" if normal_map_enabled else "关闭",
				light_height,
				"开 (A/D/Space)" if player_control_enabled else "关 (WASD移动镜头)",
				"开" if camera_follows_player else "关",
			]
			+ "固定火把 [T]: %s | 摇曳 [L]: %s | Bloom [B]: %s | 阴影 [K]: %s | 人物影子 [G]: %s | 鼠标火把 [左键/F]: %s\n" % [
				"显示" if fixed_torches_visible else "隐藏",
				"开" if flicker_enabled else "关",
				"开" if bloom_enabled else "关",
				"开" if shadows_enabled else "关",
				"开" if player_shadow_enabled else "关",
				"跟随" if cursor_torch_follows_mouse else "固定",
			]
			+ "右键拖动: 移动镜头 | 滚轮: 缩放 | R: 重置 | H: 隐藏面板"
		)
	if _hud_status_labels.is_empty():
		return
	(_hud_status_labels["normal"] as Label).text = "开" if normal_map_enabled else "关"
	(_hud_status_labels["height"] as Label).text = "%.0fpx" % light_height
	(_hud_status_labels["player"] as Label).text = "开" if player_control_enabled else "关"
	(_hud_status_labels["cam"] as Label).text = "开" if camera_follows_player else "关"
	(_hud_status_labels["torch"] as Label).text = "显" if fixed_torches_visible else "隐"
	(_hud_status_labels["flicker"] as Label).text = "开" if flicker_enabled else "关"
	(_hud_status_labels["bloom"] as Label).text = "开" if bloom_enabled else "关"
	(_hud_status_labels["shadow"] as Label).text = "开" if shadows_enabled else "关"
	(_hud_status_labels["pshadow"] as Label).text = "开" if player_shadow_enabled else "关"
	(_hud_status_labels["cursor"] as Label).text = "跟随" if cursor_torch_follows_mouse else "固定"
