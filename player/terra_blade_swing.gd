class_name TerraBladeSwing
extends RefCounted

# MEAC TerraBlade.Attack(), normal mode, attackType == 0. The projectile's
# extraUpdates = 1 means TWO AI updates per Terraria 60 Hz game tick.
const AI_RATE := 120.0
const TICK_COUNT := 42
const FIRST_ACTIVE_TICK := 21
const LAST_ACTIVE_TICK := 34
const CHAIN_TICK := 41
const TRAIL_LENGTH := 30

var vectors: Array[Vector2] = []
var centers: Array[Vector2] = []
var histories: Array[PackedVector2Array] = []


func _init(initial_vector: Vector2 = Vector2.ZERO) -> void:
	var main := initial_vector
	var rotation := 0.0
	var history := PackedVector2Array()
	for timer in range(TICK_COUNT):
		# MeleeProj.AI computes the held projectile center BEFORE Attack().
		var center := normalize_source(main) * 6.0
		if timer < 20:
			var target := project_ellipse(110.0, -PI / 2.0 - 0.5, -0.8)
			main = main.lerp(target, 0.08)
			main += center.normalized() * 3.0
			rotation = main.angle()
		elif timer >= FIRST_ACTIVE_TICK and timer <= LAST_ACTIVE_TICK:
			rotation += 0.35
			main = project_ellipse(120.0, rotation, -0.8)
		vectors.append(main)
		centers.append(center)
		if timer < 20:
			history.clear()
		else:
			history.insert(0, main)
			if history.size() > TRAIL_LENGTH:
				history.resize(TRAIL_LENGTH)
		histories.append(history.duplicate())


static func normalize_source(value: Vector2) -> Vector2:
	# Helper.Normalize2's nonzero fallback is intentional in the source.
	return Vector2(0.0, 0.001) if value == Vector2.ZERO else value.normalized()


static func project_ellipse(radius: float, rotation: float, tilt: float) -> Vector2:
	# Helper.Vector2Elipse2: FNA row-vector Z(-rotation), then X(tilt),
	# then a 500-unit perspective projection. This is not a flattened 2D arc.
	var point := Vector3(radius * cos(rotation), radius * sin(rotation) * cos(tilt),
		-radius * sin(rotation) * sin(tilt))
	return Vector2(point.x, point.y) * (500.0 / (500.0 - point.z))
