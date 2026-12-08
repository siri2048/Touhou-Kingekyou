shader_type canvas_item;
render_mode unshaded, blend_mix;

// Dash streak, modelled on MEAC DashingLightEff: a narrow bright leading edge,
// a wide body behind it, and a tail that dissolves through alpha instead of
// ending on a hard edge. UV.x runs tail (0) to leading point (1).
uniform sampler2D thrust_shape : repeat_enable, filter_linear;
uniform sampler2D color_palette : repeat_disable, filter_linear;
uniform float energy = 2.4;
uniform float trail_opacity = 1.0;
uniform float effect_time = 0.0;
uniform float hit_flash = 0.0;
uniform float core_sharpness = 5.0;

vec3 srgb_to_linear(vec3 color) {
	return mix(color / 12.92, pow((color + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), color));
}

void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float core = pow(max(0.0, 1.0 - across), core_sharpness);
	float glow = pow(max(0.0, 1.0 - across), 1.5);

	// Fine fibres along the blade plus a slow sheen sweeping the length.
	float fibers = texture(thrust_shape, vec2(UV.x * 2.4 - effect_time * 2.0, UV.y)).r;
	float sheen = texture(thrust_shape, vec2(UV.x * 1.1 - effect_time * 0.9, 0.5)).r;

	// Both ends dissolve. A short cutoff here is what read as a pasted-on white
	// block at the leading edge, so the point gets a long fade as well.
	float tail = smoothstep(0.0, 0.22, UV.x);
	float point = 1.0 - smoothstep(0.68, 1.0, UV.x);
	float envelope = tail * point;

	// Brightest near the leading edge, still solid through the body, so the band
	// reads as one streak instead of a bright tip with a cloud behind it.
	float brightness = mix(0.62, 1.0, smoothstep(0.15, 0.75, UV.x));
	float weight = (core * 0.66 + glow * 0.42) * envelope * brightness
		* (0.74 + fibers * 0.46 + sheen * 0.26);
	float intensity = clamp(weight, 0.0, 1.05);
	vec4 palette = texture(color_palette, vec2(intensity, 0.5));
	float alpha = clamp(core * 0.8 + glow * 0.5, 0.0, 1.0) * envelope * palette.a;
	COLOR = vec4(srgb_to_linear(palette.rgb * intensity) * energy * (1.0 + hit_flash * 0.3),
		alpha * trail_opacity);
}
