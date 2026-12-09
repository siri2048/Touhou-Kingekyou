shader_type canvas_item;
render_mode unshaded, blend_add;

uniform sampler2D color_palette : source_color, repeat_disable, filter_linear;
uniform float energy = 2.8;
uniform float width_scale : hint_range(0.1, 1.0) = 1.0;

void vertex() {
	// 只收窄横轴，不改变沿运动方向的粒子长度。
	VERTEX.x *= width_scale;
}

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float shape = pow(max(0.0, 1.0 - dot(point, point)), 1.4);
	vec4 palette = texture(color_palette, vec2(0.45 + shape * 0.5, 0.5));
	COLOR = vec4(COLOR.rgb * palette.rgb * energy, COLOR.a * palette.a * shape);
}
