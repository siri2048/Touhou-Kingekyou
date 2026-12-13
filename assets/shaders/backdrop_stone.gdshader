shader_type canvas_item;
render_mode unshaded;

// Lift the dark atlas texels without picking up combat lights or changing the window gradients.
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 stone = texture(TEXTURE, UV);
	COLOR = vec4(pow(stone.rgb, vec3(0.68)), stone.a) * tint;
}
