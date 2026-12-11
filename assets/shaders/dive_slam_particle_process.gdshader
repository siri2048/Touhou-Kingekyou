shader_type particles;

uniform vec3 direction = vec3(0.0, -1.0, 0.0);
uniform float spread_deg = 28.0;
uniform vec2 box_extents = vec2(8.0, 1.0);
uniform float velocity_min = 180.0;
uniform float velocity_max = 360.0;
uniform float gravity_y = 480.0;
uniform float damping_min = 25.0;
uniform float damping_max = 60.0;
uniform float scale_min = 0.45;
uniform float scale_max = 1.0;
uniform float angular_velocity_min = 0.0;
uniform float angular_velocity_max = 0.0;
uniform bool align_y = false;
uniform bool use_stone_ramp = false;

float rand_from_seed(inout uint seed) {
	int k;
	int s = int(seed);
	if (s == 0) {
		s = 305420679;
	}
	k = s / 127773;
	s = 16807 * (s - k * 127773) - 2836 * k;
	if (s < 0) {
		s += 2147483647;
	}
	seed = uint(s);
	return float(seed % uint(65536)) / 65535.0;
}

void set_transform_2d(inout mat4 xform, float angle, float s) {
	float c = cos(angle);
	float sn = sin(angle);
	xform[0] = vec4(c * s, sn * s, 0.0, 0.0);
	xform[1] = vec4(-sn * s, c * s, 0.0, 0.0);
	xform[2] = vec4(0.0, 0.0, 1.0, 0.0);
}

void start() {
	uint seed = RANDOM_SEED + INDEX * 747796405u + NUMBER * 2891336453u;
	vec2 offset = vec2(
		mix(-box_extents.x, box_extents.x, rand_from_seed(seed)),
		mix(-box_extents.y, box_extents.y, rand_from_seed(seed))
	);
	vec2 spawn_pos = (EMISSION_TRANSFORM * vec4(offset, 0.0, 1.0)).xy;

	vec2 dir_norm = length(direction.xy) > 0.0001 ? normalize(direction.xy) : vec2(0.0, -1.0);
	float spread_rad = radians(spread_deg);
	float angle_offset = mix(-spread_rad, spread_rad, rand_from_seed(seed));
	float ca = cos(angle_offset);
	float sa = sin(angle_offset);
	vec2 rotated_dir = vec2(dir_norm.x * ca - dir_norm.y * sa, dir_norm.x * sa + dir_norm.y * ca);
	float speed = mix(velocity_min, velocity_max, rand_from_seed(seed));
	VELOCITY = vec3(rotated_dir * speed, 0.0);

	float init_rot = align_y ? (atan(VELOCITY.y, VELOCITY.x) - 1.5707963) : mix(0.0, 6.2831853, rand_from_seed(seed));
	float base_scale = mix(scale_min, scale_max, rand_from_seed(seed));
	float ang_vel = radians(mix(angular_velocity_min, angular_velocity_max, rand_from_seed(seed)));
	CUSTOM = vec4(init_rot, 0.0, base_scale, ang_vel);

	TRANSFORM = mat4(1.0);
	set_transform_2d(TRANSFORM, init_rot, base_scale);
	TRANSFORM[3] = vec4(spawn_pos, 0.0, 1.0);

	COLOR = use_stone_ramp ? vec4(0.68, 0.65, 0.60, 1.0) : vec4(1.0);
	if (VELOCITY.y > 0.0) {
		ACTIVE = false;
	}
}

void process() {
	CUSTOM.y += DELTA / max(LIFETIME, 0.0001);
	float damp = 0.5 * (damping_min + damping_max);
	float spd = length(VELOCITY.xy);
	if (spd > 0.0001) {
		VELOCITY.xy = normalize(VELOCITY.xy) * max(0.0, spd - damp * DELTA);
	}
	VELOCITY.y += gravity_y * DELTA;

	if (VELOCITY.y > 0.0 || CUSTOM.y >= 1.0) {
		ACTIVE = false;
	}

	float t = clamp(CUSTOM.y, 0.0, 1.0);
	float curve_scale = 1.0 - t;
	if (use_stone_ramp) {
		curve_scale = t < 0.7 ? mix(1.0, 0.85, t / 0.7) : mix(0.85, 0.0, (t - 0.7) / 0.3);
	}
	float s = CUSTOM.z * curve_scale;
	if (align_y && length(VELOCITY.xy) > 0.0001) {
		CUSTOM.x = atan(VELOCITY.y, VELOCITY.x) - 1.5707963;
	} else {
		CUSTOM.x += CUSTOM.w * DELTA;
	}
	set_transform_2d(TRANSFORM, CUSTOM.x, s);

	if (use_stone_ramp) {
		if (t < 0.5) {
			COLOR = mix(vec4(0.68, 0.65, 0.60, 1.0), vec4(0.50, 0.48, 0.45, 1.0), t / 0.5);
		} else {
			COLOR = mix(vec4(0.50, 0.48, 0.45, 1.0), vec4(0.38, 0.36, 0.34, 0.0), (t - 0.5) / 0.5);
		}
	}
}
