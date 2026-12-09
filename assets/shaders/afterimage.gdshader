shader_type canvas_item;
render_mode unshaded, blend_mix;

// 残影使用角色的纯色剪影：丢弃原始颜色，仅保留透明度遮罩，再填充单一颜色，默认采用蔚蓝风格的蓝色。
uniform vec4 tint : source_color = vec4(0.62, 0.83, 1.0, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
// 剪影向白色提亮的程度；设为 0 时保持纯色。
uniform float core : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float mask = texture(TEXTURE, UV).a;
	vec3 rgb = mix(tint.rgb, vec3(1.0), core);
	COLOR = vec4(rgb, mask * tint.a * opacity);
}
