class_name BackgroundMusic
extends Node

const TITLE := preload("res://assets/bgm/title.ogg")
const STORY := preload("res://assets/bgm/story.ogg")
const MAP := preload("res://assets/bgm/map.ogg")
const STAGES := [
	preload("res://assets/bgm/shaft.ogg"),
	preload("res://assets/bgm/wind.ogg"),
	preload("res://assets/bgm/hell.ogg"),
]
const KISUME := preload("res://assets/bgm/kisume.ogg")
const CLEAR := preload("res://assets/bgm/clear.ogg")
const FALL := preload("res://assets/bgm/fall.ogg")
const BUS := &"BGM"
const CONFIG := "user://music.cfg"

var volume_percent := 70
var _current := AudioStreamPlayer.new()
var _previous := AudioStreamPlayer.new()
var _next: AudioStream
var _fade: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	for player: AudioStreamPlayer in [_current, _previous]:
		player.bus = BUS
		add_child(player)
		player.finished.connect(_on_finished.bind(player))
	var config := ConfigFile.new()
	if config.load(CONFIG) == OK:
		var saved: Variant = config.get_value("music", "volume_percent", volume_percent)
		if saved is int:
			volume_percent = clampi(saved, 0, 100)
	set_volume_percent(volume_percent)


func set_volume_percent(value: int) -> void:
	volume_percent = clampi(value, 0, 100)
	var bus := AudioServer.get_bus_index(BUS)
	AudioServer.set_bus_mute(bus, volume_percent == 0)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxi(volume_percent, 1) / 100.0))


func save_volume() -> Error:
	var config := ConfigFile.new()
	config.set_value("music", "volume_percent", volume_percent)
	return config.save(CONFIG)


func play(track: AudioStream, follow_up: AudioStream = null) -> void:
	if _current.stream == track and _next == follow_up:
		return
	if _fade != null:
		_fade.kill()
	# 快速跳过剧情或切换关卡时只保留最近两个声部。
	var spare := _previous
	_previous = _current
	_current = spare
	_current.stop()
	_current.stream = track
	_next = follow_up
	_current.volume_linear = 0.0
	_current.play()
	_fade = create_tween().set_ignore_time_scale(true).set_parallel()
	_fade.tween_property(_current, ^"volume_linear", 1.0, 0.12)
	if _previous.playing:
		_fade.tween_property(_previous, ^"volume_linear", 0.0, 0.28)
		_fade.chain().tween_callback(_previous.stop)


func _on_finished(player: AudioStreamPlayer) -> void:
	if player == _current and _next != null:
		play(_next)
