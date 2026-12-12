shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float u_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float u_radius_scale : hint_range(0.01, 1.6) = 1.0;
uniform float u_edge_softness : hint_range(0.08, 0.5) = 0.26;
uniform float u_desaturate : hint_range(0.0, 1.0) = 0.42;
uniform float u_time = 0.0;
uniform float u_spawn_wave : hint_range(0.0, 1.0) = 0.0;
uniform float u_fade_wave : hint_range(0.0, 1.0) = 0.0;
uniform float u_rim_boost : hint_range(0.0, 2.5) = 1.0;
uniform vec4 u_inner_tint : source_color = vec4(0.10, 0.26, 0.46, 0.30);
uniform vec4 u_rim_color : source_color = vec4(0.48, 0.88, 1.18, 0.80);

void fragment() {
	// 扩展 1.35 倍以留出外围羽化与冲击波缓冲带，避免裁切到矩形边界。
	vec2 p = (UV - 0.5) * 2.0 * 1.35;
	float base_r = length(p);
	float angle = atan(p.y, p.x);

	float r = base_r / max(u_radius_scale, 0.001);
	// 极轻微的旋转雾气扰动，保证边缘自然柔和无硬切线。
	float mist = sin(angle * 5.0 + u_time * 0.65) * 0.014
		+ cos(angle * 3.0 - u_time * 0.42) * 0.010;
	float r_soft = r + mist * smoothstep(0.45, 1.05, r);

	float soft = clamp(u_edge_softness, 0.08, 0.5);
	float inner_mask = 1.0 - smoothstep(1.0 - soft, 1.0 + soft * 0.38, r_soft);

	// 柔和外环光晕（内外双侧高斯衰减）。
	float rim_sigma = soft * 0.62;
	float rim_glow = exp(-pow((r_soft - 0.96) / max(rim_sigma, 0.001), 2.0));

	// 内环微弱 12 扇区径向光雾（随时间极慢旋转）。
	float sector_wave = 0.5 + 0.5 * cos((angle - u_time * 0.08) * 12.0);
	float sector_band = smoothstep(0.18, 0.65, r_soft) * (1.0 - smoothstep(0.76, 1.0, r_soft));
	float sector_glow = pow(sector_wave, 3.0) * sector_band * 0.14;

	// 矩形边缘安全渐隐，确保绝对不出现方形硬边。
	float bounds_fade = 1.0 - smoothstep(1.16, 1.34, base_r);

	vec2 dir = base_r > 0.0001 ? p / base_r : vec2(0.0);

	// 生成冲击波：从 r = 0.12 扩散到 1.18，附带轻微径向折射。
	float spawn_band = 0.0;
	float refract_px = 0.0;
	if (u_spawn_wave > 0.001 && u_spawn_wave < 0.999) {
		float wave_r = mix(0.12, 1.18, u_spawn_wave);
		float wave_fade = sin(u_spawn_wave * 3.14159265) * (1.0 - u_spawn_wave * 0.65);
		spawn_band = exp(-pow((r - wave_r) / 0.11, 2.0)) * wave_fade;
		refract_px = spawn_band * 4.2;
	}

	// 消散波纹：柔和扩散的银青光波随 u_fade_wave 淡出。
	float fade_band = 0.0;
	if (u_fade_wave > 0.001 && u_fade_wave < 0.999) {
		float fw_r = mix(0.72, 1.24, u_fade_wave);
		float fw_fade = (1.0 - u_fade_wave) * smoothstep(0.0, 0.15, u_fade_wave);
		fade_band = exp(-pow((r - fw_r) / 0.16, 2.0)) * fw_fade;
		refract_px += fade_band * 2.5;
	}

	vec2 screen_offset = dir * SCREEN_PIXEL_SIZE * clamp(refract_px, 0.0, 4.5);
	vec2 sample_uv = clamp(SCREEN_UV + screen_offset, vec2(0.001), vec2(0.999));
	vec3 bg = textureLod(screen_texture, sample_uv, 0.0).rgb;

	// 背景去饱和与冷蓝银染色，仅在柔化内圈混合。
	float luma = dot(bg, vec3(0.299, 0.587, 0.114));
	vec3 desat = mix(bg, vec3(luma), u_desaturate);
	float depth_tint = 0.55 + 0.45 * smoothstep(0.15, 0.95, r_soft);
	vec3 cooled = mix(desat, u_inner_tint.rgb, u_inner_tint.a * depth_tint);
	cooled += vec3(0.42, 0.78, 1.05) * sector_glow;

	// 叠加外环柔光与冲击波/消散波。
	float rim_strength = (rim_glow * 0.42 * u_rim_color.a + spawn_band * 0.58 + fade_band * 0.48) * u_rim_boost;
	vec3 rgb = mix(bg, cooled, inner_mask * u_alpha * bounds_fade);
	rgb += u_rim_color.rgb * rim_strength * u_alpha * bounds_fade;

	float effect_alpha = clamp(inner_mask * 0.90 + rim_glow * 0.52 + spawn_band * 0.70 + fade_band * 0.55, 0.0, 1.0);
	float final_alpha = effect_alpha * u_alpha * bounds_fade;
	if (final_alpha <= 0.001) {
		discard;
	}

	COLOR = vec4(rgb, final_alpha);
}
