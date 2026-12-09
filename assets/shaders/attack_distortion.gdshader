shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D warp_shape : repeat_enable, filter_linear;
uniform vec2 effect_center = vec2(0.0);
uniform float strength_px = 7.0;
uniform float trail_opacity = 1.0;
uniform float effect_time = 0.0;
uniform bool thrust_mode = false;
varying vec2 screen_flow;

void vertex() {
	vec2 local_flow = thrust_mode ? vec2(0.0, 1.0) : normalize(VERTEX - effect_center + vec2(0.001));
	screen_flow = normalize((CANVAS_MATRIX * MODEL_MATRIX * vec4(local_flow, 0.0, 0.0)).xy);
}

void fragment() {
	float pattern = texture(warp_shape, UV + vec2(effect_time * 0.28, 0.0)).r;
	float across = pow(max(sin(UV.y * 3.14159265), 0.0), 0.55);
	float age = thrust_mode ? sin(UV.x * 3.14159265) : (0.4 + 0.6 * UV.x);
	float mask = across * age * (0.5 + 0.5 * pattern) * trail_opacity;
	vec2 tangent = vec2(-screen_flow.y, screen_flow.x);
	vec2 offset = (screen_flow * (0.45 + pattern) + tangent * (pattern - 0.5) * 0.65);
	// 在现有检查器参数下增强折射，保留导出范围，以及强度为零时完全关闭的行为。
	offset *= SCREEN_PIXEL_SIZE * strength_px * 2.8 * mask;
	vec3 refracted = texture(screen_texture, clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999))).rgb;
	COLOR = vec4(refracted, mask * 0.95 * step(0.001, strength_px));
}
