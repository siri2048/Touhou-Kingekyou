extends Area2D

const FPS := 8.0
var _elapsed := 0.0


func _ready() -> void:
	set_active(false)


func set_active(active: bool) -> void:
	_elapsed = 0.0
	$Flag.frame = 1 if active else 0
	set_process(active)


func _process(delta: float) -> void:
	_elapsed += delta
	$Flag.frame = 1 + int(_elapsed * FPS) % 4
