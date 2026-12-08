class_name AttackImpact
extends Node2D

@export_range(32, 512, 16) var particle_count: int = 192
@export_range(1.0, 10.0, 0.1) var glow_energy: float = 5.0
var direction := Vector2.RIGHT
var _elapsed: float = 0.0

@onready var sparks: GPUParticles2D = $Sparks
@onready var motes: GPUParticles2D = $Motes
@onready var flash: Sprite2D = $Flash


func _ready() -> void:
	sparks.amount = maxi(1, roundi(particle_count * 0.7))
	motes.amount = maxi(1, particle_count - sparks.amount)
	for emitter in [sparks, motes]:
		var particles := emitter as GPUParticles2D
		var process_material := particles.process_material.duplicate() as ParticleProcessMaterial
		process_material.direction = Vector3(direction.x, direction.y, 0.0)
		particles.process_material = process_material
		particles.material = particles.material.duplicate()
		(particles.material as ShaderMaterial).set_shader_parameter("energy", glow_energy)
		particles.restart()
	flash.material = flash.material.duplicate()
	(flash.material as ShaderMaterial).set_shader_parameter("energy", glow_energy + 1.0)
	flash.rotation = direction.angle() + 0.3
	# Explicit lifetime also releases GPU effects on the headless renderer.
	get_tree().create_timer(0.75).timeout.connect(queue_free)


func _process(delta: float) -> void:
	_elapsed += delta
	flash.visible = _elapsed < 0.11
	(flash.material as ShaderMaterial).set_shader_parameter("phase", minf(1.0, _elapsed / 0.11))
