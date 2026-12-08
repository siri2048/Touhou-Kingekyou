shader_type canvas_item;
render_mode unshaded;

uniform vec4 stone_color : source_color = vec4(0.11, 0.145, 0.20, 1.0);
varying vec2 world_pixel;

void vertex() {
	world_pixel = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 tile = world_pixel / vec2(32.0, 16.0);
	tile.x += mod(floor(tile.y), 2.0) * 0.5;
	vec2 grid = fract(tile);
	float seam = 1.0 - step(0.05, grid.x) * step(0.08, grid.y);
	float grain = fract(sin(dot(floor(world_pixel / 4.0), vec2(12.9898, 78.233))) * 43758.5453);
	float edge = 1.0 - smoothstep(0.0, 0.035, UV.y);
	COLOR = vec4(stone_color.rgb * (0.8 + grain * 0.3) * (1.0 - seam * 0.5) + edge * vec3(0.06, 0.08, 0.12), 1.0);
}
