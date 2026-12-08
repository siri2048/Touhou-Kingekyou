shader_type canvas_item;
render_mode unshaded, blend_add;

// One short perpendicular streak. UV.x runs across the stroke, UV.y along it, so
// both ends taper and the bar reads as a line of air rather than a rectangle.
// Colour comes from the uniform; per-bar fade rides in the vertex colour's alpha.
uniform vec4 tint : source_color = vec4(0.5, 0.78, 1.0, 1.0);
uniform float energy : hint_range(0.0, 8.0) = 1.0;

void fragment() {
	vec4 vertex = COLOR;
	float across = pow(max(0.0, 1.0 - abs(UV.x * 2.0 - 1.0)), 1.6);
	float along = pow(max(0.0, 1.0 - abs(UV.y * 2.0 - 1.0)), 1.1);
	COLOR = vec4(tint.rgb * energy, across * along * vertex.a);
}
