shader_type canvas_item;
render_mode unshaded, blend_add;

// Streaks racing backwards along the thrust axis. Each lane gets its own
// random speed, length and brightness, so the lines never form a visible grid.
uniform float effect_time = 0.0;
uniform float opacity = 1.0;
uniform float lane_count = 24.0;
uniform float energy = 2.2;
uniform float envelope_start = 0.14;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	float lane = floor(UV.y * lane_count);
	float seed = hash(lane + 1.0);

	float local_y = fract(UV.y * lane_count) - 0.5;
	float band = 1.0 - smoothstep(0.0, 0.14 + seed * 0.22, abs(local_y));

	// A streak head slides backwards as time advances; the segment behind it
	// fades out, which reads as motion blur rather than a solid bar.
	float speed = 0.5 + seed * 1.7;
	float head = fract(UV.x + effect_time * speed + seed * 3.7);
	float streak_length = 0.05 + seed * 0.17;
	float streak = smoothstep(0.0, streak_length, head)
		* (1.0 - smoothstep(streak_length, streak_length * 2.1, head));

	// Hold the lines off the grip and pull them short of the needle tip.
	float envelope = smoothstep(envelope_start, envelope_start + 0.2, UV.x)
		* (1.0 - smoothstep(0.58, 0.98, UV.x));
	// Fade the outermost lanes so the quad's own edge never shows as a box.
	float border = smoothstep(0.0, 0.10, UV.y) * (1.0 - smoothstep(0.90, 1.0, UV.y));

	float alpha = band * streak * envelope * border * (0.2 + seed * 0.8) * opacity;
	COLOR = vec4(vec3(0.5, 0.8, 1.0) * energy, alpha);
}
