shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float distortion_px : hint_range(0.0, 20.0) = 7.5;
uniform float wobble_speed : hint_range(0.0, 8.0) = 2.2;
uniform float wobble_amount : hint_range(0.0, 0.2) = 0.035;
uniform vec4 rim_color : source_color = vec4(0.35, 0.92, 1.18, 0.85);
uniform vec4 inner_tint : source_color = vec4(0.10, 0.48, 0.68, 0.18);
uniform vec4 highlight_color : source_color = vec4(0.95, 1.32, 1.45, 0.72);

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float base_r = length(p);
	float angle = atan(p.y, p.x);
	float wobble = sin(angle * 3.0 + TIME * wobble_speed) * 0.5
		+ cos(angle * 2.0 - TIME * wobble_speed * 1.3) * 0.5;
	float r = base_r + wobble * wobble_amount * smoothstep(0.2, 0.9, base_r);
	float edge_mask = 1.0 - smoothstep(0.94, 1.0, r);
	if (edge_mask <= 0.001) {
		discard;
	}

	vec2 dir = base_r > 0.0001 ? p / base_r : vec2(0.0);
	float lens = sin(clamp(r, 0.0, 1.0) * 1.5707963);
	vec2 ripple = vec2(sin(p.y * 4.5 + TIME * 2.5), cos(p.x * 4.5 - TIME * 2.1)) * 0.28;
	vec2 offset = (dir * lens + ripple * (0.4 + 0.6 * r)) * SCREEN_PIXEL_SIZE * distortion_px
		* (1.0 - smoothstep(0.90, 1.0, r) * 0.5);
	vec3 refracted = textureLod(screen_texture, clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999)), 0.0).rgb;

	float fresnel = pow(clamp(r, 0.0, 1.0), 2.6);
	float outer_ring = smoothstep(0.84, 0.93, r) * (1.0 - smoothstep(0.95, 1.0, r));
	float iridescence = 0.5 + 0.5 * sin(angle * 2.0 + TIME * 1.4 + r * 4.0);
	vec3 bubble_rim_rgb = mix(rim_color.rgb, vec3(0.55, 1.10, 1.28), iridescence * 0.35);

	// 左上角高光月牙
	float hl_main = 1.0 - smoothstep(0.0, 0.34, length(p - vec2(-0.36, -0.38)));
	float hl_cut = 1.0 - smoothstep(0.0, 0.30, length(p - vec2(-0.24, -0.26)));
	float specular = clamp(hl_main - hl_cut * 0.9, 0.0, 1.0);

	vec3 final_rgb = mix(refracted, inner_tint.rgb, inner_tint.a * (0.45 + 0.55 * fresnel));
	final_rgb = mix(final_rgb, bubble_rim_rgb, clamp(fresnel * 0.55 + outer_ring * rim_color.a, 0.0, 1.0));
	final_rgb += highlight_color.rgb * specular * highlight_color.a;

	COLOR = vec4(final_rgb, edge_mask);
}
