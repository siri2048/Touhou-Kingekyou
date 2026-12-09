shader_type canvas_item;
render_mode unshaded, blend_add;

// 短小的垂直气流线。UV.x 沿线宽展开，UV.y 沿线长展开，两端收尖，避免呈现矩形。
// 颜色由统一参数提供，每条线的淡出由顶点颜色的透明度控制。
uniform vec4 tint : source_color = vec4(0.5, 0.78, 1.0, 1.0);
uniform float energy : hint_range(0.0, 8.0) = 1.0;

void fragment() {
	vec4 vertex = COLOR;
	float across = pow(max(0.0, 1.0 - abs(UV.x * 2.0 - 1.0)), 1.6);
	float along = pow(max(0.0, 1.0 - abs(UV.y * 2.0 - 1.0)), 1.1);
	COLOR = vec4(tint.rgb * energy, across * along * vertex.a);
}
