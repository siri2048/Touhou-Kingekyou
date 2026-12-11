shader_type canvas_item;
render_mode unshaded;

uniform vec2 center_uv = vec2(0.5);
uniform float opening : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 from_center = (SCREEN_UV - center_uv) / SCREEN_PIXEL_SIZE;
	vec2 farthest_corner = max(center_uv, vec2(1.0) - center_uv) / SCREEN_PIXEL_SIZE;
	float radius = mix(-2.0, length(farthest_corner) + 2.0, opening);
	float opacity = smoothstep(radius - 1.0, radius + 1.0, length(from_center));
	COLOR = vec4(0.0, 0.0, 0.0, opacity);
}
