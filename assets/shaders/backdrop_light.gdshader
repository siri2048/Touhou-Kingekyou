shader_type canvas_item;
render_mode unshaded, blend_add;

varying float intensity;

void vertex() {
	// A slow pulse, offset between rooms. World geometry never moves with the light.
	float phase = dot(MODEL_MATRIX[3].xy, vec2(0.013, 0.017));
	intensity = 1.0 + 0.05 * sin(TIME * 1.2 + phase) + 0.03 * sin(TIME * 2.7 + phase);
}

void fragment() {
	vec2 offset = UV * 2.0 - 1.0;
	float falloff = max(0.0, 1.0 - dot(offset, offset));
	COLOR.a *= falloff * falloff * falloff * intensity;
}
