shader_type canvas_item;
render_mode unshaded, blend_add;

uniform sampler2D color_palette : source_color, repeat_disable, filter_linear;
uniform float energy = 2.2;
varying vec4 instance_tint;

void vertex() {
	instance_tint = COLOR;
}

void fragment() {
	// MEAC 光点贴图为黑底亮度遮罩，转为透明度后以加法混合叠加。
	float mask = texture(TEXTURE, UV).r;
	vec4 palette = texture(color_palette, vec2(0.88, 0.5));
	COLOR = vec4(palette.rgb * energy * instance_tint.rgb,
		mask * palette.a * instance_tint.a);
}
