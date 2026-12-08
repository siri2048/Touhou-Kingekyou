shader_type canvas_item;
// MEAC TerraBlade.TrailBlendState uses NonPremultiplied, not additive blending.
render_mode unshaded, blend_mix;

uniform sampler2D blade_shape : repeat_enable, filter_linear;
uniform sampler2D color_palette : repeat_disable, filter_linear;
uniform float energy = 3.2;
uniform float hit_flash = 0.0;
uniform float trail_opacity = 1.0;
varying float trail_weight;

void vertex() {
	// TerraBlade.TrailAlpha(factor) = 1.1*factor; DrawTrail multiplies by 1.1.
	// Compute per VERTEX so interpolation matches Texcoord.z in VertexInfo2.
	trail_weight = UV.x * (1.0 - UV.y) * 1.21;
}

vec3 srgb_to_linear(vec3 color) {
	return mix(color / 12.92, pow((color + vec3(0.055)) / 1.055, vec3(2.4)),
		step(vec3(0.04045), color));
}

void fragment() {
	// Effects/KnifeLight.fx, pass Trail, including its alpha (no added erosion).
	vec4 shape = texture(blade_shape, UV);
	vec4 trail = shape * texture(color_palette, vec2(shape.r * trail_weight, 0.5)) * trail_weight;
	// FNA's original color arithmetic is in the texture's gamma space. Convert
	// AFTER the formula when outputting into Godot's linear HDR 2D viewport.
	vec3 rgb = srgb_to_linear(trail.rgb);
	// Preserve the palette on hit. White contact flashes belong to AttackImpact;
	// whitening the whole strip made left-side dummy hits look like a mirror bug.
	COLOR = vec4(rgb * energy * (1.0 + hit_flash * 0.25), trail.a * trail_opacity);
}
