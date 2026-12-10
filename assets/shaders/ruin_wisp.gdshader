shader_type canvas_item;

uniform bool tint_as_flame = true;
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	float brightness = max(texel.r, max(texel.g, texel.b));
	vec3 rgb = tint_as_flame ? vec3(0.32, 1.02, 1.24) * brightness : texel.rgb + vec3(0.16, 0.12, 0.19);
	COLOR = vec4(rgb, texel.a) * sprite_tint;
}
