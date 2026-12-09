shader_type canvas_item;
render_mode unshaded, blend_add;

// 细薄的空气波环。将四边形的正 X 轴对准冲刺方向，并沿该轴压缩椭圆，呈现侧视圆盘般向后喷出的气浪。
uniform vec4 tint : source_color = vec4(0.62, 0.85, 1.0, 1.0);
uniform float energy : hint_range(0.0, 8.0) = 1.8;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float thickness : hint_range(0.02, 0.4) = 0.085;
uniform float aspect : hint_range(0.1, 1.0) = 0.5;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	// 将波环限制在四边形内部；半径为 1.0 时恰好贴住纹理坐标边缘，线宽会被裁切，导致圆弧断裂。
	float d = length(vec2(p.x / aspect, p.y)) / 0.82;
	float ring = 1.0 - smoothstep(0.0, thickness, abs(d - 1.0));
	// 中心留空，只绘制波前轮廓，不填充整个圆盘。
	ring *= smoothstep(1.0 - thickness * 3.0, 1.0 - thickness * 0.4, d);
	COLOR = vec4(tint.rgb * energy, ring * opacity * tint.a);
}
