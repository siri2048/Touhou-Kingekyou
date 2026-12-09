shader_type canvas_item;
// MEAC 的 TerraBlade.TrailBlendState 使用非预乘透明度混合，而非加法混合。
render_mode unshaded, blend_mix;

uniform sampler2D blade_shape : repeat_enable, filter_linear;
uniform sampler2D color_palette : repeat_disable, filter_linear;
uniform float energy = 3.2;
uniform float hit_flash = 0.0;
uniform float trail_opacity = 1.0;
uniform float trail_weight_scale = 1.21;
varying float trail_weight;

void vertex() {
	// 原版 TerraBlade.TrailAlpha(factor) 返回 1.1 × factor，DrawTrail 再乘以 1.1。
	// 按顶点计算，使插值结果与 VertexInfo2 中的 Texcoord.z 一致。
	trail_weight = UV.x * (1.0 - UV.y) * trail_weight_scale;
}

vec3 srgb_to_linear(vec3 color) {
	return mix(color / 12.92, pow((color + vec3(0.055)) / 1.055, vec3(2.4)),
		step(vec3(0.04045), color));
}

void fragment() {
	// 复现 Effects/KnifeLight.fx 中的 Trail 通道，包括原始透明度计算，不额外添加侵蚀。
	vec4 shape = texture(blade_shape, UV);
	vec4 trail = shape * texture(color_palette, vec2(shape.r * trail_weight, 0.5)) * trail_weight;
	// FNA 原始颜色运算在纹理的伽马空间中完成；公式计算完毕后，再转换到 Godot 线性高动态范围二维视口的颜色空间。
	vec3 rgb = srgb_to_linear(trail.rgb);
	// 命中时保留调色盘颜色，白色接触闪光交给 AttackImpact。
	// 整条刀光泛白曾使左侧命中假人的效果看起来像镜像错误。
	COLOR = vec4(rgb * energy * (1.0 + hit_flash * 0.25), trail.a * trail_opacity);
}
