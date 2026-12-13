extends Node

# Swords run at priority -1. Collect their final states once per physics tick.
var _flash_left := 0.0


func _physics_process(delta: float) -> void:
	var charging: Array[Node] = []
	var flashing: Array[Node] = []
	var ready_to_flash := true
	var slowest_rate := 1.0
	for sword in get_tree().get_nodes_in_group(&"ancient_swords"):
		if sword.is_queued_for_deletion() or not sword.is_physics_processing() or not sword.can_process():
			continue
		if sword.state == sword.State.DEAD:
			continue
		match sword.phase:
			sword.Phase.FLASH:
				flashing.append(sword)
				slowest_rate = minf(slowest_rate, sword._time_rate())
			sword.Phase.CHARGE:
				charging.append(sword)
				if sword._charge_elapsed < sword.charge_duration:
					ready_to_flash = false
			sword.Phase.ALIGN, sword.Phase.DASH, sword.Phase.PARRY_RECOIL:
				ready_to_flash = false

	# Once warned, only the swords that flashed participate in this thrust.
	if not flashing.is_empty():
		_flash_left -= delta * slowest_rate
		if _flash_left <= 0.0:
			for sword in flashing:
				sword._begin_dash()
			get_node("/root/Sfx").play(&"ancient_sword_thrust")
		return

	if charging.is_empty() or not ready_to_flash:
		return
	_flash_left = 0.0
	for sword in charging:
		_flash_left = maxf(_flash_left, sword._flash_delay())
		sword._enter_flash()
	get_node("/root/Sfx").play(&"combat_warning")
