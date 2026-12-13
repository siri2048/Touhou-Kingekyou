shader_type canvas_item;

uniform vec2 head_top;
varying vec4 portrait_tint;

void vertex() {
	portrait_tint = COLOR;
}

// 图集背景是渐变色，取同一行的空白处作为透明色参考。
vec4 cutout(vec4 pixel, vec3 background) {
	vec3 delta = abs(pixel.rgb - background);
	pixel.a *= smoothstep(0.004, 0.012, max(delta.r, max(delta.g, delta.b)));
	return pixel;
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	// 下巴下方沿衣领向两侧袖口过渡，整张脸和双手只取自同一表情。
	float cuff = p.x < 548.0 ? 500.0 : 535.0;
	float seam = mix(572.0, cuff, smoothstep(64.0, 140.0, abs(p.x - 548.0)));
	float body_weight = smoothstep(seam - 8.0, seam + 8.0, p.y);
	vec4 pixel = vec4(0.0);
	if (body_weight > 0.0) {
		vec3 bg = texture(TEXTURE, vec2(p.x < 520.0 ? 118.0 : 937.0, p.y) * TEXTURE_PIXEL_SIZE).rgb;
		pixel = cutout(texture(TEXTURE, UV), bg);
	}
	if (body_weight < 1.0 && abs(p.x - 526.0) < 215.0) {
		vec2 head = head_top + (p - vec2(526.0, 243.0)) * vec2(1.01, 0.975);
		vec3 bg = texture(TEXTURE, vec2(head_top.x + (p.x < 526.0 ? -220.0 : 220.0), head.y) * TEXTURE_PIXEL_SIZE).rgb;
		vec4 pose = texture(TEXTURE, head * TEXTURE_PIXEL_SIZE);
		// 深色眼线和发丝在轮廓内部保持不透明。
		if (abs(p.x - 520.0) > 125.0 || p.y < 340.0) {
			pose = cutout(pose, bg);
		}
		pixel = mix(pose, pixel, body_weight);
	}
	COLOR = pixel * portrait_tint;
}
