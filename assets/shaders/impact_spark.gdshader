shader_type canvas_item;
render_mode unshaded, blend_add;
uniform float energy = 5.0;
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float shape = pow(max(0.0, 1.0 - dot(q, q)), 1.4);
	COLOR = vec4(COLOR.rgb * energy, COLOR.a * shape);
}
