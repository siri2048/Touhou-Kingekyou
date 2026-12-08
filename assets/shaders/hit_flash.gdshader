shader_type canvas_item;
render_mode unshaded;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	COLOR = vec4(mix(texel.rgb * COLOR.rgb, vec3(2.3), flash_amount), texel.a * COLOR.a);
}
