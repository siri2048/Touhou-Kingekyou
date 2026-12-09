shader_type canvas_item;
render_mode unshaded, blend_mix;

// 对屏幕缓冲中的高亮战斗特效进行世界像素网格对齐的像素化、Bayer 抖动量化与两级像素风抗锯齿：
// 1. 轮廓与超采样抗锯齿（aa_strength）：对每个世界像素块做 3x3 超采样并按覆盖率平滑轮廓（不波及非 HDR 瓦片/角色）。
// 2. 像素边缘锐利双线性抗锯齿（pixel_edge_aa）：仅在非整数缩放/震屏的像素块接缝处做 1 物理像素平滑。
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform int target_mode : hint_range(0, 1) = 0;
uniform float scene_pixel_size : hint_range(1.0, 8.0) = 1.0;
uniform float vfx_pixel_size : hint_range(1.0, 8.0) = 2.0;
uniform vec2 grid_offset = vec2(0.0);
uniform int color_levels : hint_range(0, 16) = 6;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.35;
uniform float vfx_hdr_threshold : hint_range(0.5, 2.0) = 1.02;
uniform float hdr_quantize_ceiling : hint_range(1.5, 8.0) = 3.5;
uniform float edge_coverage_cutoff : hint_range(0.0, 0.9) = 0.25;
uniform float aa_strength : hint_range(0.0, 1.0) = 0.6;
uniform float pixel_edge_aa : hint_range(0.0, 1.0) = 0.5;

varying vec2 v_world_pos;

const mat4 BAYER_4X4 = mat4(
	vec4(0.0, 12.0, 3.0, 15.0),
	vec4(8.0, 4.0, 11.0, 7.0),
	vec4(2.0, 14.0, 1.0, 13.0),
	vec4(10.0, 6.0, 9.0, 5.0)
) / 16.0;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float bayer4x4(vec2 cell) {
	ivec2 p = ivec2(mod(floor(cell), 4.0));
	return BAYER_4X4[p.x][p.y];
}

vec2 world_to_screen_uv(
	vec2 target_world,
	vec2 cur_world,
	vec2 cur_uv,
	vec2 dw_dx,
	vec2 dw_dy,
	vec2 duv_dx,
	vec2 duv_dy,
	float det
) {
	if (abs(det) < 1e-8) {
		return cur_uv;
	}
	vec2 delta = target_world - cur_world;
	float ds = (delta.x * dw_dy.y - delta.y * dw_dy.x) / det;
	float dt = (dw_dx.x * delta.y - dw_dx.y * delta.x) / det;
	return clamp(cur_uv + ds * duv_dx + dt * duv_dy, vec2(0.0005), vec2(0.9995));
}

vec3 quantize_hdr_color(vec3 linear_col, vec2 cell) {
	if (color_levels <= 0) {
		return linear_col;
	}
	float levels = float(color_levels);
	float dither = (bayer4x4(cell) - 0.5) * dither_strength;
	vec3 base = min(max(linear_col, vec3(0.0)), vec3(hdr_quantize_ceiling));
	vec3 overflow = max(linear_col - vec3(hdr_quantize_ceiling), vec3(0.0));
	vec3 perceptual = pow(base / hdr_quantize_ceiling, vec3(1.0 / 2.2));
	vec3 stepped = clamp(floor(perceptual * levels + 0.5 + dither) / levels, vec3(0.0), vec3(1.0));
	return pow(stepped, vec3(2.2)) * hdr_quantize_ceiling + overflow;
}

vec3 eval_vfx_cell(
	vec2 cell,
	vec3 scene_col,
	vec2 scene_cell,
	float v_step,
	vec2 cur_world,
	vec2 cur_uv,
	vec2 dw_dx,
	vec2 dw_dy,
	vec2 duv_dx,
	vec2 duv_dy,
	float det
) {
	vec2 cell_origin = cell * v_step + grid_offset;
	float taps[3] = float[3](1.0 / 6.0, 0.5, 5.0 / 6.0);

	if (target_mode == 1) {
		vec2 center_world = cell_origin + vec2(0.5) * v_step;
		vec2 center_uv = world_to_screen_uv(center_world, cur_world, cur_uv, dw_dx, dw_dy, duv_dx, duv_dy, det);
		vec3 center_col = texture(screen_texture, center_uv).rgb;
		if (aa_strength <= 0.001) {
			return quantize_hdr_color(center_col, cell);
		}
		vec3 box_sum = vec3(0.0);
		for (int iy = 0; iy < 3; iy++) {
			for (int ix = 0; ix < 3; ix++) {
				vec2 sample_world = cell_origin + vec2(taps[ix], taps[iy]) * v_step;
				vec2 sample_uv = world_to_screen_uv(sample_world, cur_world, cur_uv, dw_dx, dw_dy, duv_dx, duv_dy, det);
				box_sum += texture(screen_texture, sample_uv).rgb;
			}
		}
		vec3 filtered = mix(center_col, box_sum / 9.0, aa_strength);
		return quantize_hdr_color(filtered, cell);
	}

	vec3 vfx_sum = vec3(0.0);
	float vfx_weight = 0.0;
	float hdr_upper = vfx_hdr_threshold + mix(0.001, 0.45, aa_strength);
	for (int iy = 0; iy < 3; iy++) {
		for (int ix = 0; ix < 3; ix++) {
			vec2 sample_world = cell_origin + vec2(taps[ix], taps[iy]) * v_step;
			vec2 sample_uv = world_to_screen_uv(sample_world, cur_world, cur_uv, dw_dx, dw_dy, duv_dx, duv_dy, det);
			vec3 c = texture(screen_texture, sample_uv).rgb;
			float peak = max(c.r, max(c.g, c.b));
			float w = (aa_strength <= 0.001)
				? step(vfx_hdr_threshold, peak)
				: smoothstep(vfx_hdr_threshold, hdr_upper, peak);
			vfx_sum += c * w;
			vfx_weight += w;
		}
	}

	float coverage = vfx_weight / 9.0;
	if (aa_strength <= 0.001) {
		float dithered_cutoff = edge_coverage_cutoff + (bayer4x4(cell) - 0.5) * dither_strength * 0.5;
		if (vfx_weight > 0.0 && (coverage >= 0.75 || coverage > dithered_cutoff)) {
			return quantize_hdr_color(vfx_sum / vfx_weight, cell);
		} else if (max(scene_col.r, max(scene_col.g, scene_col.b)) > vfx_hdr_threshold) {
			return quantize_hdr_color(scene_col, scene_cell);
		}
		return scene_col;
	}

	if (vfx_weight <= 0.0001) {
		if (max(scene_col.r, max(scene_col.g, scene_col.b)) > vfx_hdr_threshold) {
			return quantize_hdr_color(scene_col, scene_cell);
		}
		return scene_col;
	}

	vec3 q_vfx = quantize_hdr_color(vfx_sum / vfx_weight, cell);
	float low_cov = edge_coverage_cutoff * (1.0 - aa_strength * 0.75);
	float high_cov = mix(low_cov + 0.02, 0.92, aa_strength);
	float aa_alpha = smoothstep(low_cov, high_cov, coverage);
	if (color_levels > 0) {
		float aa_steps = max(float(color_levels), 4.0);
		aa_alpha = mix(aa_alpha, floor(aa_alpha * aa_steps + 0.5) / aa_steps, 0.5);
	}
	return mix(scene_col, q_vfx, aa_alpha);
}

void fragment() {
	vec2 dw_dx = dFdx(v_world_pos);
	vec2 dw_dy = dFdy(v_world_pos);
	vec2 duv_dx = dFdx(SCREEN_UV);
	vec2 duv_dy = dFdy(SCREEN_UV);
	float det = dw_dx.x * dw_dy.y - dw_dx.y * dw_dy.x;

	float s_step = max(scene_pixel_size, 1.0);
	float v_step = s_step * max(1.0, round(vfx_pixel_size / s_step));

	vec2 vfx_coord = (v_world_pos - grid_offset) / v_step;
	vec2 fw = max(fwidth(vfx_coord), vec2(1e-4));

	vec2 scene_cell = floor((v_world_pos - grid_offset) / s_step);
	vec2 scene_center = (scene_cell + vec2(0.5)) * s_step + grid_offset;
	vec2 scene_uv = world_to_screen_uv(scene_center, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
	vec3 scene_col = texture(screen_texture, scene_uv).rgb;

	vec3 final_col;
	if (pixel_edge_aa <= 0.001) {
		final_col = eval_vfx_cell(floor(vfx_coord), scene_col, scene_cell, v_step, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
	} else {
		vec2 u = vfx_coord - vec2(0.5);
		vec2 base_cell = floor(u);
		vec2 f = fract(u);
		vec2 t = clamp((f - vec2(0.5)) / max(fw * pixel_edge_aa, vec2(1e-4)) + vec2(0.5), vec2(0.0), vec2(1.0));

		bool blend_x = t.x > 0.001 && t.x < 0.999;
		bool blend_y = t.y > 0.001 && t.y < 0.999;

		if (!blend_x && !blend_y) {
			vec2 cell = base_cell + vec2(step(0.5, t.x), step(0.5, t.y));
			final_col = eval_vfx_cell(cell, scene_col, scene_cell, v_step, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
		} else if (blend_x && !blend_y) {
			float cy = step(0.5, t.y);
			vec3 c0 = eval_vfx_cell(base_cell + vec2(0.0, cy), scene_col, scene_cell, v_step, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
			vec3 c1 = eval_vfx_cell(base_cell + vec2(1.0, cy), scene_col, scene_cell, v_step, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
			final_col = mix(c0, c1, t.x);
		} else if (!blend_x && blend_y) {
			float cx = step(0.5, t.x);
			vec3 c0 = eval_vfx_cell(base_cell + vec2(cx, 0.0), scene_col, scene_cell, v_step, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
			vec3 c1 = eval_vfx_cell(base_cell + vec2(cx, 1.0), scene_col, scene_cell, v_step, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
			final_col = mix(c0, c1, t.y);
		} else {
			vec3 c00 = eval_vfx_cell(base_cell, scene_col, scene_cell, v_step, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
			vec3 c10 = eval_vfx_cell(base_cell + vec2(1.0, 0.0), scene_col, scene_cell, v_step, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
			vec3 c01 = eval_vfx_cell(base_cell + vec2(0.0, 1.0), scene_col, scene_cell, v_step, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
			vec3 c11 = eval_vfx_cell(base_cell + vec2(1.0, 1.0), scene_col, scene_cell, v_step, v_world_pos, SCREEN_UV, dw_dx, dw_dy, duv_dx, duv_dy, det);
			final_col = mix(mix(c00, c10, t.x), mix(c01, c11, t.x), t.y);
		}
	}

	COLOR = vec4(final_col, 1.0);
}
