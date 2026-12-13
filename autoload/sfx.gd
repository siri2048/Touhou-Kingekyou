extends Node

## 全局音效管理器。
## 统一管理音效资源池、随机音高偏移、防叠音节流与暂停期间（如 Juice 顿帧）的播放。

signal sfx_played(id: StringName, pitch_scale: float, volume_db: float)

const COMBAT_SWORD_LIGHT := &"combat_sword_light"
const COMBAT_HIT_ENEMY := &"combat_hit_enemy"
const COMBAT_PARRY := &"combat_parry"
const COMBAT_WARNING := &"combat_warning"
const ANCIENT_SWORD_THRUST := &"ancient_sword_thrust"
const ENEMY_SLASH := &"enemy_slash"
const SHIELD_BLOCK := &"shield_block"
const PLAYER_HURT := &"player_hurt"
const MOVE_DASH := &"move_dash"
const MOVE_JUMP := &"move_jump"
const MOVE_LAND_HEAVY := &"move_land_heavy"
const BARREL_ROLLING := &"barrel_rolling"
const BARREL_HIT_WALL := &"barrel_hit_wall"
const BARREL_BREAK := &"barrel_break"
const GENERATE_FIRE := &"generate_fire"
const FIRE_BURNING := &"fire_burning"
const HEART_PICKUP := &"heart_pickup"
const MAX_HEALTH_PICKUP := &"max_health_pickup"
const SKILL_PICKUP := &"skill_pickup"

const POOL_SIZE := 16

const SFX_CONFIG: Dictionary = {
	COMBAT_SWORD_LIGHT: {
		"streams": [preload("res://assets/sfx/sword_swing_01.wav")],
		"volume_db": -3.0,
		"pitch_min": 0.93,
		"pitch_max": 1.07,
		"min_interval": 0.02,
	},
	COMBAT_HIT_ENEMY: {
		"streams": [preload("res://assets/sfx/sfx_hit_01.wav")],
		"volume_db": 10.0,
		"pitch_min": 0.92,
		"pitch_max": 1.10,
		"min_interval": 0.03,
	},
	COMBAT_PARRY: {
		"streams": [preload("res://assets/sfx/combat_parry_01.wav")],
		"volume_db": 0.0,
		"pitch_min": 0.97,
		"pitch_max": 1.05,
		"min_interval": 0.02,
	},
	COMBAT_WARNING: {
		"streams": [preload("res://assets/sfx/sfx_warning.wav")],
		"volume_db": -13.5,
		"pitch_min": 0.68,
		"pitch_max": 0.86,
		"min_interval": 0.06,
	},
	ANCIENT_SWORD_THRUST: {
		"streams": [preload("res://assets/sfx/ancient_sword_thrust.ogg")],
		"volume_db": -10.0,
		"pitch_min": 0.94,
		"pitch_max": 1.06,
		"min_interval": 0.05,
	},
	ENEMY_SLASH: {
		"streams": [preload("res://assets/sfx/enemy_slash.wav")],
		"volume_db": 0.0,
		"pitch_min": 0.90,
		"pitch_max": 1.10,
		"min_interval": 0.04,
	},
	SHIELD_BLOCK: {
		"streams": [preload("res://assets/sfx/shield_block_01.wav")],
		"volume_db": -8.0,
		"pitch_min": 0.95,
		"pitch_max": 1.05,
		"min_interval": 0.04,
	},
	PLAYER_HURT: {
		"streams": [preload("res://assets/sfx/player_hurt.wav")],
		"volume_db": 0.0,
		"pitch_min": 0.94,
		"pitch_max": 1.06,
		"min_interval": 0.05,
	},
	MOVE_DASH: {
		"streams": [preload("res://assets/sfx/move_dash_01.wav")],
		"volume_db": -2.0,
		"pitch_min": 0.94,
		"pitch_max": 1.06,
		"min_interval": 0.03,
	},
	MOVE_JUMP: {
		"streams": [preload("res://assets/sfx/move_jump_01.mp3")],
		"volume_db": -3.0,
		"pitch_min": 0.95,
		"pitch_max": 1.05,
		"min_interval": 0.02,
	},
	MOVE_LAND_HEAVY: {
		"streams": [preload("res://assets/sfx/move_land_heavy_01.mp3")],
		"volume_db": -1.0,
		"pitch_min": 0.92,
		"pitch_max": 1.02,
		"min_interval": 0.05,
	},
	BARREL_ROLLING: {
		"streams": [preload("res://assets/sfx/barrel_rolling.mp3")],
		"volume_db": -4.0,
		"pitch_min": 0.96,
		"pitch_max": 1.04,
		"min_interval": 0.05,
	},
	BARREL_HIT_WALL: {
		"streams": [preload("res://assets/sfx/barrel_hit_wall.wav")],
		"volume_db": -5.0,
		"pitch_min": 0.93,
		"pitch_max": 1.07,
		"min_interval": 0.04,
	},
	BARREL_BREAK: {
		"streams": [preload("res://assets/sfx/barrel_break.wav")],
		"volume_db": -1.5,
		"pitch_min": 0.95,
		"pitch_max": 1.05,
		"min_interval": 0.05,
	},
	GENERATE_FIRE: {
		"streams": [preload("res://assets/sfx/generate_fire.wav")],
		"volume_db": -24.0,
		"pitch_min": 0.94,
		"pitch_max": 1.12,
		"min_interval": 0.04,
	},
	FIRE_BURNING: {
		"streams": [preload("res://assets/sfx/fire_burning.wav")],
		"volume_db": -18.0,
		"pitch_min": 0.94,
		"pitch_max": 1.06,
		"min_interval": 0.0,
	},
	HEART_PICKUP: {
		"streams": [preload("res://assets/sfx/heart_pickup.wav")],
		"volume_db": -3.0,
		"pitch_min": 0.96,
		"pitch_max": 1.05,
		"min_interval": 0.04,
	},
	MAX_HEALTH_PICKUP: {
		"streams": [preload("res://assets/sfx/skill_pickup.wav")],
		"volume_db": 2.0,
		"pitch_min": 0.98,
		"pitch_max": 1.03,
		"min_interval": 0.05,
	},
	SKILL_PICKUP: {
		"streams": [preload("res://assets/sfx/skill_pickup.wav")],
		"volume_db": 2.0,
		"pitch_min": 0.98,
		"pitch_max": 1.03,
		"min_interval": 0.05,
	},
}

@export var enabled: bool = true
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var master_volume_db: float = 0.0

var _rng := RandomNumberGenerator.new()
var _players: Array[AudioStreamPlayer] = []
var _next_player_index: int = 0
var _last_played_time: Dictionary = {}
var _loop_players: Dictionary = {}
var _looping_streams: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.bus = &"Master"
		add_child(player)
		_players.append(player)


func has_sfx(id: StringName) -> bool:
	if not SFX_CONFIG.has(id):
		return false
	var streams: Array = SFX_CONFIG[id].get("streams", [])
	return not streams.is_empty()


func reset_cooldowns() -> void:
	_last_played_time.clear()


func play(id: StringName, pitch_multiplier: float = 1.0, volume_offset_db: float = 0.0) -> AudioStreamPlayer:
	if not enabled or not SFX_CONFIG.has(id) or _players.is_empty():
		return null
	var entry: Dictionary = SFX_CONFIG[id]
	var streams: Array = entry.get("streams", [])
	if streams.is_empty():
		return null
	var now: float = Time.get_ticks_msec() * 0.001
	var min_interval: float = float(entry.get("min_interval", 0.0))
	if _last_played_time.has(id) and (now - float(_last_played_time[id])) < min_interval:
		return null
	var stream := streams[_rng.randi_range(0, streams.size() - 1)] as AudioStream
	if stream == null:
		return null
	var pitch_min: float = float(entry.get("pitch_min", 1.0))
	var pitch_max: float = float(entry.get("pitch_max", 1.0))
	var base_vol: float = float(entry.get("volume_db", 0.0))
	var pitch_scale := clampf(_rng.randf_range(pitch_min, pitch_max) * pitch_multiplier, 0.25, 4.0)
	var vol := master_volume_db + base_vol + volume_offset_db
	var player := _acquire_player()
	player.stream = stream
	player.pitch_scale = pitch_scale
	player.volume_db = vol
	player.play()
	_last_played_time[id] = now
	sfx_played.emit(id, pitch_scale, vol)
	return player


func _acquire_player() -> AudioStreamPlayer:
	for player in _players:
		if not player.playing:
			return player
	var recycled := _players[_next_player_index]
	_next_player_index = (_next_player_index + 1) % _players.size()
	return recycled


func _make_looping_stream(stream: AudioStream) -> AudioStream:
	if stream == null:
		return null
	if _looping_streams.has(stream):
		return _looping_streams[stream] as AudioStream
	var loop_stream := stream.duplicate() as AudioStream
	if loop_stream is AudioStreamMP3:
		(loop_stream as AudioStreamMP3).loop = true
	elif loop_stream is AudioStreamWAV:
		var wav := loop_stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = maxi(1, int(round(wav.get_length() * float(wav.mix_rate))))
	_looping_streams[stream] = loop_stream
	return loop_stream


func attach_ambient_loop_2d(
	parent: Node2D,
	id: StringName,
	local_pos: Vector2 = Vector2.ZERO,
	volume_offset_db: float = 0.0,
	max_distance: float = 280.0,
	attenuation: float = 1.8
) -> AudioStreamPlayer2D:
	if parent == null or not SFX_CONFIG.has(id):
		return null
	var entry: Dictionary = SFX_CONFIG[id]
	var streams: Array = entry.get("streams", [])
	if streams.is_empty():
		return null
	var stream := _make_looping_stream(streams[0] as AudioStream)
	if stream == null:
		return null
	var pitch_min: float = float(entry.get("pitch_min", 1.0))
	var pitch_max: float = float(entry.get("pitch_max", 1.0))
	var base_vol: float = float(entry.get("volume_db", 0.0))
	var player := AudioStreamPlayer2D.new()
	player.name = "AmbientSfx_%s" % String(id)
	player.position = local_pos
	player.bus = &"Master"
	player.max_distance = max_distance
	player.attenuation = attenuation
	player.stream = stream
	player.pitch_scale = clampf(_rng.randf_range(pitch_min, pitch_max), 0.25, 4.0)
	player.volume_db = master_volume_db + base_vol + volume_offset_db
	parent.add_child(player)
	if enabled:
		var start_pos := _rng.randf_range(0.0, maxf(0.01, stream.get_length() - 0.05))
		player.play(start_pos)
	return player


func play_loop(
	id: StringName,
	loop_key: StringName = &"",
	pitch_multiplier: float = 1.0,
	volume_offset_db: float = 0.0
) -> AudioStreamPlayer:
	var key := id if loop_key == &"" else loop_key
	if not enabled or not SFX_CONFIG.has(id):
		stop_loop(key)
		return null
	var entry: Dictionary = SFX_CONFIG[id]
	var streams: Array = entry.get("streams", [])
	if streams.is_empty():
		stop_loop(key)
		return null
	var base_vol: float = float(entry.get("volume_db", 0.0))
	var pitch_scale := clampf(pitch_multiplier, 0.25, 4.0)
	var vol := master_volume_db + base_vol + volume_offset_db

	if _loop_players.has(key):
		var existing: Dictionary = _loop_players[key]
		var existing_player := existing.get("player") as AudioStreamPlayer
		if is_instance_valid(existing_player) and existing.get("id") == id and existing_player.playing:
			existing_player.pitch_scale = pitch_scale
			existing_player.volume_db = vol
			existing_player.stream_paused = false
			return existing_player

	var stream := streams[0] as AudioStream
	if stream == null:
		return null
	var loop_stream := _make_looping_stream(stream)

	var player: AudioStreamPlayer = null
	if _loop_players.has(key):
		player = (_loop_players[key] as Dictionary).get("player") as AudioStreamPlayer
	if not is_instance_valid(player):
		player = AudioStreamPlayer.new()
		player.name = "SfxLoop_%s" % String(key)
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.bus = &"Master"
		add_child(player)
	player.stream = loop_stream
	player.pitch_scale = pitch_scale
	player.volume_db = vol
	player.stream_paused = false
	player.play()
	_loop_players[key] = {"id": id, "player": player}
	sfx_played.emit(id, pitch_scale, vol)
	return player


func update_loop(
	loop_key: StringName,
	pitch_multiplier: float = 1.0,
	volume_offset_db: float = 0.0,
	paused: bool = false
) -> void:
	if not _loop_players.has(loop_key):
		return
	var existing: Dictionary = _loop_players[loop_key]
	var player := existing.get("player") as AudioStreamPlayer
	if not is_instance_valid(player):
		_loop_players.erase(loop_key)
		return
	player.stream_paused = paused
	if paused:
		return
	var entry_id: StringName = existing.get("id", &"")
	if not SFX_CONFIG.has(entry_id):
		return
	var entry: Dictionary = SFX_CONFIG[entry_id]
	var base_vol: float = float(entry.get("volume_db", 0.0))
	player.pitch_scale = clampf(pitch_multiplier, 0.25, 4.0)
	player.volume_db = master_volume_db + base_vol + volume_offset_db


func stop_loop(loop_key: StringName) -> void:
	if not _loop_players.has(loop_key):
		return
	var existing: Dictionary = _loop_players[loop_key]
	var player := existing.get("player") as AudioStreamPlayer
	if is_instance_valid(player):
		player.stream_paused = false
		player.stop()


func is_loop_playing(loop_key: StringName) -> bool:
	if not _loop_players.has(loop_key):
		return false
	var existing: Dictionary = _loop_players[loop_key]
	var player := existing.get("player") as AudioStreamPlayer
	return is_instance_valid(player) and player.playing and not player.stream_paused
