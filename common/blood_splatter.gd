extends GPUParticles2D


func _ready() -> void:
	# 无界面渲染模式可能不触发图形处理器粒子的结束信号，因此也按时清理。
	get_tree().create_timer(lifetime + 0.2).timeout.connect(queue_free)
