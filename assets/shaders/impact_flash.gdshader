shader_type canvas_item;
render_mode unshaded, blend_add;
uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform float energy = 6.0;
void vertex() {
	VERTEX *= 0.7 + phase * 0.6;
}
void fragment() {
	vec2 p = (UV * 2.0 - 1.0);
	float disk = exp(-dot(p, p) * 65.0);
	float cross = exp(-abs(p.x) * 95.0) * (1.0 - smoothstep(0.05, 0.95, abs(p.y)));
	cross += exp(-abs(p.y) * 95.0) * (1.0 - smoothstep(0.05, 0.95, abs(p.x)));
	float halo = exp(-dot(p, p) * 10.0) * 0.16;
	float fade = pow(1.0 - phase, 2.0);
	COLOR = vec4(vec3(0.7, 0.9, 1.0) * energy, clamp(disk + cross + halo, 0.0, 1.0) * fade);
}
