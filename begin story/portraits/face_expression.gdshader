shader_type canvas_item;

uniform sampler2D expression_texture : source_color, filter_linear, repeat_disable;
// 全身图的下巴锚点；表情图对应的锚点和每像素缩放。
uniform vec2 body_chin;
uniform vec4 head_transform;

varying vec4 portrait_tint;

void vertex() {
	portrait_tint = COLOR;
}

void fragment() {
	vec4 portrait = texture(TEXTURE, UV);
	vec2 delta = UV / TEXTURE_PIXEL_SIZE - body_chin;
	// 整个头部只采样同一张表情图，过渡带落在下巴以下的衣领和头发上。
	if (delta.y < 16.0) {
		vec2 pixel = head_transform.xy + delta * head_transform.zw;
		vec2 uv = pixel / vec2(textureSize(expression_texture, 0));
		if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0)))) {
			vec4 head = texture(expression_texture, uv);
			portrait = mix(head, portrait, smoothstep(3.0, 16.0, delta.y));
		}
	}
	COLOR = portrait * portrait_tint;
}
