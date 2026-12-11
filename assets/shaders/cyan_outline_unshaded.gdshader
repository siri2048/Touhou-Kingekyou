shader_type canvas_item;
// 不受环境光（CanvasModulate）影响的青色像素外轮廓着色器。
render_mode unshaded, blend_mix;

uniform vec4 outline_color : source_color = vec4(0.18, 0.96, 1.0, 1.0);
uniform float outline_width : hint_range(0.0, 3.0, 1.0) = 1.0;
uniform float alpha_threshold : hint_range(0.01, 0.99, 0.01) = 0.5;
uniform bool use_8_way = true;

varying vec2 v_uv;

void vertex() {
	if (outline_width > 0.0) {
		vec2 expand_dir = sign(UV - vec2(0.5));
		VERTEX += expand_dir * outline_width;
		v_uv = vec2(0.5) + (UV - vec2(0.5)) * (vec2(1.0) + 2.0 * outline_width * TEXTURE_PIXEL_SIZE);
	} else {
		v_uv = UV;
	}
}

float in_bounds(vec2 uv) {
	return step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
}

void fragment() {
	float self_alpha = texture(TEXTURE, clamp(v_uv, vec2(0.0), vec2(1.0))).a * in_bounds(v_uv);
	if (self_alpha >= alpha_threshold) {
		COLOR = vec4(0.0);
	} else if (outline_width > 0.0) {
		vec2 step_uv = TEXTURE_PIXEL_SIZE * outline_width;
		float neighbor = 0.0;
		vec2 uv_r = v_uv + vec2(step_uv.x, 0.0);
		vec2 uv_l = v_uv + vec2(-step_uv.x, 0.0);
		vec2 uv_d = v_uv + vec2(0.0, step_uv.y);
		vec2 uv_u = v_uv + vec2(0.0, -step_uv.y);
		neighbor = max(neighbor, texture(TEXTURE, clamp(uv_r, vec2(0.0), vec2(1.0))).a * in_bounds(uv_r));
		neighbor = max(neighbor, texture(TEXTURE, clamp(uv_l, vec2(0.0), vec2(1.0))).a * in_bounds(uv_l));
		neighbor = max(neighbor, texture(TEXTURE, clamp(uv_d, vec2(0.0), vec2(1.0))).a * in_bounds(uv_d));
		neighbor = max(neighbor, texture(TEXTURE, clamp(uv_u, vec2(0.0), vec2(1.0))).a * in_bounds(uv_u));
		if (use_8_way) {
			vec2 uv_dr = v_uv + vec2(step_uv.x, step_uv.y);
			vec2 uv_dl = v_uv + vec2(-step_uv.x, step_uv.y);
			vec2 uv_ur = v_uv + vec2(step_uv.x, -step_uv.y);
			vec2 uv_ul = v_uv + vec2(-step_uv.x, -step_uv.y);
			neighbor = max(neighbor, texture(TEXTURE, clamp(uv_dr, vec2(0.0), vec2(1.0))).a * in_bounds(uv_dr));
			neighbor = max(neighbor, texture(TEXTURE, clamp(uv_dl, vec2(0.0), vec2(1.0))).a * in_bounds(uv_dl));
			neighbor = max(neighbor, texture(TEXTURE, clamp(uv_ur, vec2(0.0), vec2(1.0))).a * in_bounds(uv_ur));
			neighbor = max(neighbor, texture(TEXTURE, clamp(uv_ul, vec2(0.0), vec2(1.0))).a * in_bounds(uv_ul));
		}
		if (neighbor >= alpha_threshold) {
			COLOR = vec4(outline_color.rgb, outline_color.a * COLOR.a);
		} else {
			COLOR = vec4(0.0);
		}
	} else {
		COLOR = vec4(0.0);
	}
}
