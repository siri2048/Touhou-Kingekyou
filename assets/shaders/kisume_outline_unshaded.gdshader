shader_type canvas_item;
// 不受环境光（CanvasModulate）影响的序列帧像素外轮廓着色器。
render_mode unshaded, blend_mix;

uniform vec4 outline_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float outline_width : hint_range(0.0, 3.0, 1.0) = 1.0;
uniform float alpha_threshold : hint_range(0.01, 0.99, 0.01) = 0.5;
uniform bool use_8_way = true;
uniform int hframes = 1;
uniform int frame_index = 0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

bool in_frame(vec2 uv, float u_min, float u_max) {
	return uv.x >= u_min && uv.x <= u_max && uv.y >= 0.0 && uv.y <= 1.0;
}

void fragment() {
	int safe_hframes = max(hframes, 1);
	int safe_index = clamp(frame_index, 0, safe_hframes - 1);
	float frame_w = 1.0 / float(safe_hframes);
	float u_min = float(safe_index) * frame_w;
	float u_max = u_min + frame_w;

	float self_alpha = texture(TEXTURE, UV).a;
	if (self_alpha >= alpha_threshold) {
		COLOR = vec4(0.0);
	} else if (outline_width > 0.0) {
		vec2 step_uv = TEXTURE_PIXEL_SIZE * outline_width;
		float neighbor = 0.0;
		vec2 uv_r = UV + vec2(step_uv.x, 0.0);
		vec2 uv_l = UV + vec2(-step_uv.x, 0.0);
		vec2 uv_d = UV + vec2(0.0, step_uv.y);
		vec2 uv_u = UV + vec2(0.0, -step_uv.y);
		if (in_frame(uv_r, u_min, u_max)) {
			neighbor = max(neighbor, texture(TEXTURE, uv_r).a);
		}
		if (in_frame(uv_l, u_min, u_max)) {
			neighbor = max(neighbor, texture(TEXTURE, uv_l).a);
		}
		if (in_frame(uv_d, u_min, u_max)) {
			neighbor = max(neighbor, texture(TEXTURE, uv_d).a);
		}
		if (in_frame(uv_u, u_min, u_max)) {
			neighbor = max(neighbor, texture(TEXTURE, uv_u).a);
		}
		if (use_8_way) {
			vec2 uv_dr = UV + vec2(step_uv.x, step_uv.y);
			vec2 uv_dl = UV + vec2(-step_uv.x, step_uv.y);
			vec2 uv_ur = UV + vec2(step_uv.x, -step_uv.y);
			vec2 uv_ul = UV + vec2(-step_uv.x, -step_uv.y);
			if (in_frame(uv_dr, u_min, u_max)) {
				neighbor = max(neighbor, texture(TEXTURE, uv_dr).a);
			}
			if (in_frame(uv_dl, u_min, u_max)) {
				neighbor = max(neighbor, texture(TEXTURE, uv_dl).a);
			}
			if (in_frame(uv_ur, u_min, u_max)) {
				neighbor = max(neighbor, texture(TEXTURE, uv_ur).a);
			}
			if (in_frame(uv_ul, u_min, u_max)) {
				neighbor = max(neighbor, texture(TEXTURE, uv_ul).a);
			}
		}
		if (neighbor >= alpha_threshold) {
			COLOR = vec4(outline_color.rgb, outline_color.a * v_modulate.a);
		} else {
			COLOR = vec4(0.0);
		}
	} else {
		COLOR = vec4(0.0);
	}
}
