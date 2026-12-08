shader_type canvas_item;
render_mode unshaded, blend_mix;

// An afterimage is a flat silhouette, not a copy of the character: the sprite's
// own colours are thrown away and only its alpha mask is kept, then painted in
// one colour. Celeste-blue by default.
uniform vec4 tint : source_color = vec4(0.839, 0.941, 1.0, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
// How far the silhouette is pushed towards white. 0 keeps it a pure flat colour.
uniform float core : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float mask = texture(TEXTURE, UV).a;
	vec3 rgb = mix(tint.rgb, vec3(1.0), core);
	COLOR = vec4(rgb, mask * tint.a * opacity);
}
