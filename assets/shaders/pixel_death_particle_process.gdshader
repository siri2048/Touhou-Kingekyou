shader_type particles;

uniform sampler2D pixel_positions : filter_nearest;
uniform sampler2D pixel_colors : filter_nearest;
uniform int pixel_count = 1;
uniform float pixel_scale = 1.25;
uniform float gravity_y = 540.0;
uniform float speed_min = 45.0;
uniform float speed_max = 155.0;
uniform float upward_boost = 95.0;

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

void start() {
	uint seed = RANDOM_SEED + INDEX * 747796405u + NUMBER * 2891336453u;
	int idx = int(INDEX) % max(pixel_count, 1);
	vec2 local_pos = texelFetch(pixel_positions, ivec2(idx, 0), 0).xy;
	vec4 col = texelFetch(pixel_colors, ivec2(idx, 0), 0);
	vec2 spawn_pos = (EMISSION_TRANSFORM * vec4(local_pos, 0.0, 1.0)).xy;

	vec2 outward = length(local_pos) > 0.001 ? normalize(local_pos) : vec2(0.0, -1.0);
	float angle = mix(0.0, 6.2831853, rand_from_seed(seed));
	vec2 rand_dir = vec2(cos(angle), sin(angle));
	vec2 burst_dir = normalize(mix(outward, rand_dir, 0.45));
	float spd = mix(speed_min, speed_max, rand_from_seed(seed));
	vec2 vel = burst_dir * spd + vec2(0.0, -upward_boost * mix(0.5, 1.2, rand_from_seed(seed)));
	VELOCITY = vec3(vel, 0.0);

	TRANSFORM = mat4(1.0);
	TRANSFORM[0] = vec4(pixel_scale, 0.0, 0.0, 0.0);
	TRANSFORM[1] = vec4(0.0, pixel_scale, 0.0, 0.0);
	TRANSFORM[2] = vec4(0.0, 0.0, 1.0, 0.0);
	TRANSFORM[3] = vec4(spawn_pos, 0.0, 1.0);

	COLOR = col;
	CUSTOM = vec4(col.a, 0.0, pixel_scale, 0.0);
}

void process() {
	CUSTOM.y += DELTA / max(LIFETIME, 0.0001);
	VELOCITY.y += gravity_y * DELTA;
	float fade = pow(clamp(1.0 - CUSTOM.y, 0.0, 1.0), 1.8);
	COLOR.a = CUSTOM.x * fade;
	if (CUSTOM.y >= 1.0) {
		ACTIVE = false;
	}
}
