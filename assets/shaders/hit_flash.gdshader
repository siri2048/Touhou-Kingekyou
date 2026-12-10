shader_type canvas_item;
render_mode unshaded;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(2.3, 2.3, 2.3, 1.0);
uniform vec2 hit_recoil = vec2(0.0);

void vertex() {
	VERTEX += hit_recoil;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	COLOR = vec4(mix(texel.rgb * COLOR.rgb, flash_color.rgb, flash_amount), texel.a * COLOR.a);
}
