shader_type canvas_item;
render_mode unshaded;

uniform bool use_dark_cyan = true;
uniform vec3 dark_cyan_outer : source_color = vec3(0.05, 0.34, 0.44);
uniform vec3 dark_cyan_mid : source_color = vec3(0.11, 0.58, 0.72);
uniform vec3 dark_cyan_core : source_color = vec3(0.22, 1.05, 1.25);
uniform float bloom_boost : hint_range(1.0, 10.0) = 4.8;
uniform bool outline_enabled = false;
uniform vec4 outline_color : source_color = vec4(1.45, 0.16, 0.16, 1.0);
uniform float outline_width : hint_range(0.0, 3.0, 1.0) = 1.0;
uniform float alpha_threshold : hint_range(0.01, 0.99, 0.01) = 0.5;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(2.3, 2.3, 2.3, 1.0);
uniform vec2 hit_recoil = vec2(0.0);
varying vec4 sprite_tint;

void vertex() {
	VERTEX += hit_recoil;
	sprite_tint = COLOR;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	if (texel.a >= alpha_threshold) {
		float lum = dot(texel.rgb, vec3(0.30, 0.59, 0.11));
		float core_mask = smoothstep(0.52, 0.92, lum);
		vec3 rgb;
		if (use_dark_cyan) {
			vec3 base_cyan = mix(dark_cyan_outer * (0.65 + 0.55 * lum), dark_cyan_mid, smoothstep(0.20, 0.62, lum));
			rgb = mix(base_cyan, dark_cyan_core * bloom_boost, core_mask);
		} else {
			rgb = texel.rgb * mix(1.25, bloom_boost * 1.35, core_mask);
		}
		COLOR = vec4(mix(rgb * sprite_tint.rgb, flash_color.rgb, flash_amount), texel.a * sprite_tint.a);
	} else if (outline_enabled && outline_width > 0.0) {
		vec2 step_uv = TEXTURE_PIXEL_SIZE * outline_width;
		float neighbor = 0.0;
		neighbor = max(neighbor, texture(TEXTURE, UV + vec2(step_uv.x, 0.0)).a);
		neighbor = max(neighbor, texture(TEXTURE, UV + vec2(-step_uv.x, 0.0)).a);
		neighbor = max(neighbor, texture(TEXTURE, UV + vec2(0.0, step_uv.y)).a);
		neighbor = max(neighbor, texture(TEXTURE, UV + vec2(0.0, -step_uv.y)).a);
		if (neighbor >= alpha_threshold) {
			COLOR = vec4(mix(outline_color.rgb * sprite_tint.rgb, flash_color.rgb, flash_amount), outline_color.a * sprite_tint.a);
		} else {
			COLOR = vec4(0.0);
		}
	} else {
		COLOR = vec4(0.0);
	}
}
