shader_type canvas_item;
// 通用攻击预警柔化闪光：光学洛伦兹-高斯衰减光晕 + 细长柔边十字星芒 + 柔化扩散环，过渡平滑无硬边。
render_mode unshaded, blend_add;

uniform vec2 quad_size = vec2(400.0, 300.0);
uniform vec4 flash_color : source_color = vec4(1.0, 0.76, 0.18, 1.0);
uniform vec4 core_color : source_color = vec4(2.3, 1.85, 0.65, 1.0);
uniform float envelope = 1.0;
uniform float progress = 0.2;
uniform float aura_radius = 78.0;
uniform float core_radius = 18.0;
uniform float flare_length = 260.0;
uniform float flare_thickness = 5.5;
uniform float ring_start_radius = 14.0;
uniform float ring_end_radius = 76.0;
uniform float ring_softness = 12.0;
uniform float intensity = 1.25;

void fragment() {
	vec2 centered_uv = UV - vec2(0.5);
	vec2 p = centered_uv * quad_size;
	float r = length(p);

	// 宽范围边界平滑窗：提前在 0.55..1.0 之间缓缓归零，彻底消除矩形外框边界感。
	vec2 edge = abs(centered_uv) * 2.0;
	float radial_edge = length(edge);
	float window = (1.0 - smoothstep(0.55, 1.0, edge.x))
		* (1.0 - smoothstep(0.55, 1.0, edge.y))
		* (1.0 - smoothstep(0.75, 1.05, radial_edge));

	// 1. 光学宽柔光晕：使用 1/(1+(r/R)^1.9) 叠加高斯衰减，中心到边缘呈连续柔和的亮度梯度，无大块过曝色块。
	float soft_r = max(aura_radius * 0.34 * (0.72 + 0.28 * envelope), 4.0);
	float tail_fade = exp(-pow(r / max(aura_radius * 1.45, 1.0), 2.0));
	float outer_aura = (1.0 / (1.0 + pow(r / soft_r, 1.9))) * tail_fade * 0.62 * envelope;

	// 2. 柔边中心亮核：紧凑且丝滑融入外晕。
	float c_r = max(core_radius * 0.62 * (0.48 + 0.52 * envelope), 2.0);
	float core = exp(-pow(r / c_r, 1.75) * 1.65) * 0.95 * envelope;

	// 3. 柔化横向主光束：细亮核心 + 宽柔光晕，两端自然尖细消融。
	float h_half = max(flare_length * 0.5 * (0.30 + 0.70 * envelope), 1.0);
	float h_along = 1.0 / (1.0 + pow(abs(p.x) / (h_half * 0.34), 2.1));
	h_along *= exp(-pow(abs(p.x) / (h_half * 0.92), 2.2));
	float h_core_w = max(flare_thickness * 0.42 * (0.5 + 0.5 * envelope), 0.7);
	float h_halo_w = max(flare_thickness * 2.6 * (0.55 + 0.45 * envelope), 2.0);
	float h_beam_core = h_along * exp(-pow(abs(p.y) / h_core_w, 1.75)) * 0.92 * envelope;
	float h_beam_halo = h_along * exp(-pow(abs(p.y) / h_halo_w, 1.45)) * 0.44 * envelope;

	// 4. 纤细柔和纵向副星芒：拉出干净的光学十字星芒轮廓，避免菱形色块感。
	float v_half = max(flare_length * 0.28 * (0.30 + 0.70 * envelope), 1.0);
	float v_along = 1.0 / (1.0 + pow(abs(p.y) / (v_half * 0.34), 2.1));
	v_along *= exp(-pow(abs(p.y) / (v_half * 0.92), 2.2));
	float v_core_w = max(flare_thickness * 0.34 * (0.5 + 0.5 * envelope), 0.6);
	float v_halo_w = max(flare_thickness * 1.9 * (0.55 + 0.45 * envelope), 1.6);
	float v_beam_core = v_along * exp(-pow(abs(p.x) / v_core_w, 1.75)) * 0.62 * envelope;
	float v_beam_halo = v_along * exp(-pow(abs(p.x) / v_halo_w, 1.45)) * 0.28 * envelope;

	// 5. 柔化扩散光环：迅速外扩并平滑羽化淡出，提升余光可读性。
	float ring_t = 1.0 - pow(1.0 - clamp(progress, 0.0, 1.0), 2.2);
	float ring_r = mix(ring_start_radius, ring_end_radius, ring_t);
	float ring_env = smoothstep(0.0, 0.14, progress) * pow(1.0 - clamp(progress, 0.0, 1.0), 1.45);
	float ring_band = exp(-pow((r - ring_r) / max(ring_softness, 2.0), 2.0)) * 0.42 * ring_env;

	float warm_energy = outer_aura + h_beam_halo + v_beam_halo + ring_band;
	float hot_energy = core + h_beam_core + v_beam_core;

	// 根据 flash_color 自适应外缘深色调（金色渐变琥珀、红色渐变深红），避免生硬色块。
	vec3 deep_tint = flash_color.rgb * vec3(1.0, 0.72, 0.55);
	vec3 outer_tint = mix(deep_tint, flash_color.rgb, clamp(warm_energy * 1.6, 0.0, 1.0));
	vec3 col = (outer_tint * warm_energy + core_color.rgb * hot_energy) * intensity * window;
	// 柔和压缩高光溢出，防止大片像素被硬截断成纯色块。
	col = col / (vec3(1.0) + col * 0.28);
	COLOR = vec4(col, 1.0);
}
