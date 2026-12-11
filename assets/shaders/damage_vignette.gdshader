shader_type canvas_item;
render_mode unshaded;

uniform vec3 tint : source_color = vec3(0.95, 0.08, 0.08);
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float inner_radius : hint_range(0.0, 1.0) = 0.62;
uniform float outer_radius : hint_range(0.2, 1.8) = 1.15;

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float dist = length(centered);
	float edge = smoothstep(inner_radius, outer_radius, dist);
	COLOR = vec4(tint, edge * strength);
}
