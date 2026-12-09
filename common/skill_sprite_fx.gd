extends RefCounted


static func make(frames: SpriteFrames, pivot: Vector2) -> AnimatedSprite2D:
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.offset = frames.get_frame_texture(&"default", 0).get_size() * 0.5 - pivot
	return sprite


static func play_at(parent: Node, frames: SpriteFrames, point: Vector2, pivot: Vector2,
		size: float, speed: float) -> AnimatedSprite2D:
	var sprite := make(frames, pivot)
	sprite.top_level = true
	sprite.z_index = 6
	sprite.scale = Vector2.ONE * size
	parent.add_child(sprite)
	sprite.global_position = point
	sprite.animation_finished.connect(sprite.queue_free)
	sprite.play(&"default", speed)
	return sprite
