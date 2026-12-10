extends VBoxContainer

@onready var _time_label: Label = $Header/TimeLeft
@onready var _bar: ProgressBar = $TimeBar


func _ready() -> void:
	var player := get_tree().get_first_node_in_group(&"player")
	if player == null:
		hide()
		return
	player.dash_time_changed.connect(_update_time)
	_update_time(player.dash_time_left, player.dash_capacity)


func _update_time(remaining: float, capacity: float) -> void:
	visible = capacity > 0.0
	_bar.max_value = maxf(capacity, 0.001)
	_bar.value = remaining
	_time_label.text = "%.1f s" % (ceilf(remaining * 10.0 - 0.0001) / 10.0)
