shader_type canvas_item;

uniform sampler2D expression_texture : source_color, filter_linear, repeat_disable;
uniform vec4 face_regions[3];
uniform vec2 expression_centers[3];
uniform float expression_scale;

varying vec4 portrait_tint;

void vertex() {
	portrait_tint = COLOR;
}

void fragment() {
	vec4 body = texture(TEXTURE, UV);
	vec2 body_pixel = UV / TEXTURE_PIXEL_SIZE;
	vec2 expression_size = vec2(textureSize(expression_texture, 0));
	for (int i = 0; i < 3; i++) {
		vec2 relative_pixel = body_pixel - face_regions[i].xy;
		float distance_to_center = length(relative_pixel / face_regions[i].zw);
		if (distance_to_center < 1.0) {
			vec2 expression_pixel = expression_centers[i] + relative_pixel * expression_scale;
			vec4 expression = texture(expression_texture, expression_pixel / expression_size);
			float feather = 1.0 - smoothstep(0.70, 1.0, distance_to_center);
			body.rgb = mix(body.rgb, expression.rgb, expression.a * feather);
		}
	}
	COLOR = body * portrait_tint;
}
