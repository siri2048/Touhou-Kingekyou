shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform float bloom_strength = 0.0;
uniform float bloom_threshold = 1.2;

void fragment() {
	// 使用 CanvasGroup 的标准合成流程，取得节点在光照计算后的最终颜色。
	vec4 source = textureLod(screen_texture, SCREEN_UV, 0.0);
	if (source.a > 0.0001) {
		source.rgb /= source.a;
	}
	// 保留普通颜色与色相，单独调整能触发泛光的高光余量。
	float peak = max(source.r, max(source.g, source.b));
	float controlled_peak;
	if (bloom_strength <= 0.0) {
		controlled_peak = min(peak, 1.0);
	} else if (peak > bloom_threshold) {
		// 围绕阈值缩放，低强度仍有微弱受光泛光，而非直接掉到阈值以下。
		controlled_peak = bloom_threshold + (peak - bloom_threshold) * bloom_strength;
	} else {
		controlled_peak = mix(min(peak, 1.0), peak, min(bloom_strength, 1.0));
	}
	if (peak > 0.0001) {
		source.rgb *= controlled_peak / peak;
	}
	COLOR *= source;
}
