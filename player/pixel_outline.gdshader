shader_type canvas_item;

uniform bool outline_enabled = true;
uniform vec4 outline_color : source_color = vec4(0.06, 0.055, 0.09, 1.0);
uniform float outline_width : hint_range(0.0, 3.0, 1.0) = 1.0;
uniform bool use_8_way = false;
uniform float alpha_threshold : hint_range(0.01, 0.99, 0.01) = 0.5;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.5, 0.32, 0.22, 1.0);
uniform vec2 hit_recoil = vec2(0.0);

varying vec4 v_modulate;

void vertex() {
	VERTEX += hit_recoil;
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a >= alpha_threshold) {
		COLOR = tex * v_modulate;
		COLOR.rgb = mix(COLOR.rgb, flash_color.rgb, flash_amount);
	} else if (outline_enabled && outline_width > 0.0) {
		vec2 step_uv = TEXTURE_PIXEL_SIZE * outline_width;
		float neighbor = 0.0;
		neighbor = max(neighbor, texture(TEXTURE, UV + vec2(step_uv.x, 0.0)).a);
		neighbor = max(neighbor, texture(TEXTURE, UV + vec2(-step_uv.x, 0.0)).a);
		neighbor = max(neighbor, texture(TEXTURE, UV + vec2(0.0, step_uv.y)).a);
		neighbor = max(neighbor, texture(TEXTURE, UV + vec2(0.0, -step_uv.y)).a);
		if (use_8_way) {
			neighbor = max(neighbor, texture(TEXTURE, UV + vec2(step_uv.x, step_uv.y)).a);
			neighbor = max(neighbor, texture(TEXTURE, UV + vec2(-step_uv.x, step_uv.y)).a);
			neighbor = max(neighbor, texture(TEXTURE, UV + vec2(step_uv.x, -step_uv.y)).a);
			neighbor = max(neighbor, texture(TEXTURE, UV + vec2(-step_uv.x, -step_uv.y)).a);
		}
		if (neighbor >= alpha_threshold) {
			COLOR = vec4(outline_color.rgb * v_modulate.rgb, outline_color.a * v_modulate.a);
		} else {
			COLOR = vec4(0.0);
		}
	} else {
		COLOR = vec4(0.0);
	}
}
