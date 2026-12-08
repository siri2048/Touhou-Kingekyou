shader_type canvas_item;
render_mode unshaded, blend_add;

// One thin air-wave ring. The quad is rotated so +X points along the dash, and
// the ellipse is squeezed on that axis so the ring reads as a disc seen from the
// side - a puff shoved out the back, not a flat circle.
uniform vec4 tint : source_color = vec4(0.62, 0.85, 1.0, 1.0);
uniform float energy : hint_range(0.0, 8.0) = 1.8;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float thickness : hint_range(0.02, 0.4) = 0.085;
uniform float aspect : hint_range(0.1, 1.0) = 0.5;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	// Keep the ring inside the quad: at 1.0 it would sit exactly on the UV edge
	// and its own thickness would be clipped, which reads as a broken arc.
	float d = length(vec2(p.x / aspect, p.y)) / 0.82;
	float ring = 1.0 - smoothstep(0.0, thickness, abs(d - 1.0));
	// Hollow centre: a wave front, not a filled disc.
	ring *= smoothstep(1.0 - thickness * 3.0, 1.0 - thickness * 0.4, d);
	COLOR = vec4(tint.rgb * energy, ring * opacity * tint.a);
}
