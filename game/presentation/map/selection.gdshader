shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_nearest;
uniform ivec3 tint_color;
uniform int tint_weight;
uniform int opacity;

void vertex() {
	// Break nearest-neighbour ties consistently when a scaled sprite crosses the viewport edge.
	UV += TEXTURE_PIXEL_SIZE / 4096.0;
}

void fragment() {
	ivec4 source = ivec4(round(texture(TEXTURE, UV) * 255.0));
	if (source.a == 0) {
		discard;
	}
	vec3 previous = textureLod(backdrop, SCREEN_UV, 0.0).rgb;
	// Waterline shadows retain their coverage when the hull is highlighted.
	if (source.a < 255) {
		COLOR = vec4(mix(previous, vec3(source.rgb) / 255.0, float(source.a) / 255.0), 1.0);
	} else {
		ivec3 ground = min(ivec3(previous * 32.0), ivec3(31));
		// Start with five-bit channels but retain the original eight-bit
		// intermediate tint. Packed opacity is a multiple of 16, so the
		// second sum can also be divided by eight before multiplication.
		ivec3 tinted = ((source.rgb >> 3) * (255 - tint_weight) + (tint_color >> 3) * tint_weight) >> 5;
		ivec3 color = (tinted * (opacity >> 3) + ground * (255 - opacity)) >> 8;
		COLOR = vec4(vec3(color << 3) / 255.0, 1.0);
	}
}
