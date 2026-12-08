class_name AfterimageTrail
extends Node2D

# Drops a frozen copy of the character every `interval` seconds while a dash is
# running. A thrust happens entirely inside a dash, so the same trail covers
# both the regular dash and the dash attack.
#
# Each ghost is a real Sprite2D reading the character's *actual* position and
# current frame at the moment it is spawned - nothing is predicted or
# interpolated, so the trail can never drift away from the character.

@export var enabled: bool = true
## Seconds between ghosts. A dash lasts ~0.14 s, so 0.03 gives about five.
@export_range(0.01, 0.2, 0.005) var interval: float = 0.03
@export_range(0.05, 1.0, 0.01) var lifetime: float = 0.24
## Celeste's dash-trail blue. Only the sprite's alpha mask is kept.
@export var color: Color = Color(0.839, 0.941, 1.0, 1.0)
@export_range(1, 32, 1) var max_alive: int = 10
## A ghost is skipped when the character has not moved this far since the last
## one, so a dash pinned against a wall does not stack a tower in place.
@export_range(0.0, 40.0, 1.0) var min_travel: float = 2.0

var _clock: float = 0.0
var _was_dashing: bool = false
var _last_spawn := Vector2.INF

@onready var actor: CharacterBody2D = get_parent() as CharacterBody2D
@onready var sprite: Sprite2D = actor.get_node("Sprite") as Sprite2D


func _physics_process(delta: float) -> void:
	if not enabled or not actor.is_dashing:
		_was_dashing = false
		_clock = 0.0
		return
	if not _was_dashing:
		# First frame of a new dash: always drop the first ghost, even if the
		# character has not moved yet.
		_was_dashing = true
		_last_spawn = Vector2.INF
		_clock = 0.0
	_clock -= delta
	if _clock > 0.0:
		return
	_clock += interval
	_spawn()


## How many ghosts are alive right now.
func alive_count() -> int:
	return get_tree().get_nodes_in_group("afterimages").size()


func _spawn() -> void:
	if alive_count() >= max_alive:
		return
	# Read the drawn position, not the body's: the sprite is the thing that is
	# snapped to the pixel grid, and the ghost has to land exactly where it was.
	var here := sprite.global_position
	if here.distance_to(_last_spawn) < min_travel:
		return
	_last_spawn = here

	var ghost := Afterimage.new()
	# Copy the frame that is on screen right now, so the ghost matches the pose.
	ghost.texture = sprite.texture
	ghost.hframes = sprite.hframes
	ghost.vframes = sprite.vframes
	ghost.frame = sprite.frame
	ghost.region_enabled = sprite.region_enabled
	ghost.region_rect = sprite.region_rect
	ghost.flip_h = sprite.flip_h
	ghost.flip_v = sprite.flip_v
	ghost.offset = sprite.offset
	ghost.centered = sprite.centered
	ghost.tint = color
	ghost.lifetime = lifetime
	# Behind the character but above the level.
	ghost.z_as_relative = false
	ghost.z_index = actor.z_index - 1
	get_tree().current_scene.add_child(ghost)
	ghost.global_transform = Transform2D(sprite.global_rotation, sprite.global_scale,
		0.0, here)
