shader_type canvas_item;
// 复刻 MEAC Effects/Trail.fx 与 DashingLightEff1 的尖端聚光拖尾通道。
render_mode unshaded, blend_add;

uniform sampler2D trail_shape : repeat_enable, filter_linear;
uniform sampler2D color_palette : repeat_disable, filter_linear;
uniform float effect_time = 0.0;
uniform float trail_opacity = 1.0;
uniform float energy = 2.8;

void fragment() {
	vec4 shape = texture(trail_shape, vec2(UV.x * 2.0 - effect_time * 4.5, UV.y));
	float edge = sin(clamp(UV.y, 0.0, 1.0) * PI);
	float core = pow(edge, 3.0);
	float tail = pow(clamp(UV.x, 0.0, 1.0), 1.15);
	float intensity = clamp((shape.r * 0.72 + core * 0.55) * tail * edge * 1.45, 0.0, 1.0);
	vec4 col = texture(color_palette, vec2(intensity, 0.5));
	COLOR = vec4(col.rgb * energy * intensity * trail_opacity, col.a * intensity * trail_opacity);
}
