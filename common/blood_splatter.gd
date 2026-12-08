extends GPUParticles2D


func _ready() -> void:
	# Also clean up on headless renderers, where GPU finished may never fire.
	get_tree().create_timer(lifetime + 0.2).timeout.connect(queue_free)
