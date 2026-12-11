class_name SpritePixelDeathVfx
extends Node2D

const PROCESS_SHADER := preload("res://assets/shaders/pixel_death_particle_process.gdshader")
const LIFETIME := 0.42

var pixel_count: int = 0
var _age: float = 0.0


static func spawn_from_sprite(sprite: Sprite2D, parent: Node) -> Node2D:
	if not is_instance_valid(sprite) or sprite.texture == null or parent == null:
		return null
	var image := sprite.texture.get_image()
	if image == null:
		return null
	if image.is_compressed():
		image.decompress()
	var hframes := maxi(1, sprite.hframes)
	var vframes := maxi(1, sprite.vframes)
	var frame_w := maxi(1, image.get_width() / hframes)
	var frame_h := maxi(1, image.get_height() / vframes)
	var col_idx := sprite.frame % hframes
	var row_idx := sprite.frame / hframes
	var origin_x := col_idx * frame_w
	var origin_y := row_idx * frame_h

	var positions: Array[Vector2] = []
	var colors: Array[Color] = []
	for py in range(frame_h):
		for px in range(frame_w):
			var c := image.get_pixel(origin_x + px, origin_y + py)
			if c.a < 0.5:
				continue
			var local_px := Vector2(
				(float(px) + 0.5) - float(frame_w) * 0.5 + sprite.offset.x,
				(float(py) + 0.5) - float(frame_h) * 0.5 + sprite.offset.y
			)
			if sprite.flip_h:
				local_px.x = -local_px.x
			if sprite.flip_v:
				local_px.y = -local_px.y
			var scaled_px := Vector2(local_px.x * sprite.scale.x, local_px.y * sprite.scale.y)
			if not is_zero_approx(sprite.global_rotation):
				scaled_px = scaled_px.rotated(sprite.global_rotation)
			positions.append(scaled_px)
			colors.append(c)

	if positions.is_empty():
		return null

	var count := positions.size()
	var pos_img := Image.create(count, 1, false, Image.FORMAT_RGF)
	var col_img := Image.create(count, 1, false, Image.FORMAT_RGBA8)
	for i in range(count):
		var p := positions[i]
		pos_img.set_pixel(i, 0, Color(p.x, p.y, 0.0, 1.0))
		col_img.set_pixel(i, 0, colors[i])
	var pos_tex := ImageTexture.create_from_image(pos_img)
	var col_tex := ImageTexture.create_from_image(col_img)

	var dot_img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	dot_img.set_pixel(0, 0, Color.WHITE)
	var dot_tex := ImageTexture.create_from_image(dot_img)

	var vfx := new()
	vfx.name = "SpritePixelDeathVfx"
	vfx.pixel_count = count
	vfx.global_position = sprite.global_position
	vfx.z_index = 4

	var particles := GPUParticles2D.new()
	particles.name = "PixelDeathParticles"
	particles.amount = count
	particles.lifetime = LIFETIME
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.local_coords = false
	particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	particles.texture = dot_tex
	particles.visibility_rect = Rect2(-260.0, -260.0, 520.0, 520.0)

	var canvas_mat := CanvasItemMaterial.new()
	canvas_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	particles.material = canvas_mat

	var proc_mat := ShaderMaterial.new()
	proc_mat.shader = PROCESS_SHADER
	proc_mat.set_shader_parameter("pixel_positions", pos_tex)
	proc_mat.set_shader_parameter("pixel_colors", col_tex)
	proc_mat.set_shader_parameter("pixel_count", count)
	proc_mat.set_shader_parameter("pixel_scale", maxf(absf(sprite.scale.x), absf(sprite.scale.y)))
	particles.process_material = proc_mat

	vfx.add_child(particles)
	parent.add_child(vfx)
	particles.restart()
	return vfx


func _ready() -> void:
	add_to_group(&"pixel_death_effects")


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME + 0.12:
		queue_free()
