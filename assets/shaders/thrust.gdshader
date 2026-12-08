shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D thrust_shape : repeat_enable, filter_linear;
uniform sampler2D color_palette : repeat_disable, filter_linear;
uniform float energy = 3.2;
uniform float trail_opacity = 1.0;
uniform float effect_time = 0.0;
uniform float hit_flash = 0.0;

vec3 srgb_to_linear(vec3 color) {
	return mix(color / 12.92, pow((color + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), color));
}

void fragment() {
	float fibers = texture(thrust_shape, vec2(UV.x * 1.8 - effect_time * 1.8, UV.y)).r;
	float radial = pow(max(0.0, 1.0 - abs(UV.y * 2.0 - 1.0)), 1.15);
	float tip = smoothstep(0.0, 0.12, UV.x) * (1.0 - smoothstep(0.9, 1.0, UV.x));
	float intensity = clamp(radial * tip * (0.82 + fibers * 0.4), 0.0, 1.21);
	vec4 palette = texture(color_palette, vec2(intensity, 0.5));
	COLOR = vec4(srgb_to_linear(palette.rgb * intensity) * energy * (1.0 + hit_flash * 0.25),
		palette.a * radial * tip * trail_opacity);
}
