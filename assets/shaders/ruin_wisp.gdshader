shader_type canvas_item;

uniform bool tint_as_flame = true;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(2.3, 2.3, 2.3, 1.0);
uniform vec2 hit_recoil = vec2(0.0);
varying vec4 sprite_tint;

void vertex() {
	VERTEX += hit_recoil;
	sprite_tint = COLOR;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	float brightness = max(texel.r, max(texel.g, texel.b));
	vec3 rgb = tint_as_flame ? vec3(0.32, 1.02, 1.24) * brightness : texel.rgb + vec3(0.16, 0.12, 0.19);
	COLOR = vec4(mix(rgb * sprite_tint.rgb, flash_color.rgb, flash_amount), texel.a * sprite_tint.a);
}
