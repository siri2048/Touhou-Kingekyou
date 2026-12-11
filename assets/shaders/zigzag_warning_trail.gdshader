shader_type canvas_item;
// 折线冲刺预警 Trail：细窄流动光带，沿路径前进方向持续流动。
render_mode unshaded, blend_add;

uniform sampler2D trail_shape : repeat_enable, filter_linear;
uniform sampler2D color_palette : repeat_disable, filter_linear;
uniform float effect_time = 0.0;
uniform float flow_speed = 4.0;
uniform float trail_opacity = 1.0;
uniform float energy = 2.2;

void fragment() {
	float edge = sin(clamp(UV.y, 0.0, 1.0) * PI);
	float core = pow(edge, 3.2);
	float body = pow(edge, 1.4);

	// 沿路径前进方向（UV.x 递增方向）向前流动的双层纤维与能量波纹。
	float stream_a = texture(trail_shape, vec2(UV.x - effect_time * flow_speed, UV.y)).r;
	float stream_b = texture(trail_shape, vec2(UV.x * 0.55 - effect_time * (flow_speed * 0.65), 0.5)).r;
	float wave = 0.5 + 0.5 * sin(UV.x * 6.2831853 - effect_time * flow_speed * 6.2831853);

	float flow = 0.42 + stream_a * 0.48 + stream_b * 0.28 + wave * 0.24;
	float intensity = clamp((core * 0.72 + body * 0.40) * flow, 0.0, 1.0);
	vec4 col = texture(color_palette, vec2(intensity, 0.5));
	float alpha = clamp(core * 0.88 + body * 0.44, 0.0, 1.0) * intensity * trail_opacity;
	COLOR = vec4(col.rgb * energy * intensity * trail_opacity, col.a * alpha);
}
