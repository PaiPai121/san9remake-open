shader_type canvas_item;
// The RGB555 result is opaque. Keep blending enabled so following map
// sprites still apply their alpha on the Compatibility renderer.
render_mode unshaded, blend_mix;

uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_nearest;

void vertex() {
	// Break nearest-neighbour ties consistently when a scaled sprite crosses the viewport edge.
	UV += TEXTURE_PIXEL_SIZE / 4096.0;
}

void fragment() {
	ivec4 ink = ivec4(round(texture(TEXTURE, UV) * 255.0));
	if (ink.a == 0) {
		discard;
	}
	vec3 sample_color = textureLod(backdrop, SCREEN_UV, 0.0).rgb;
	// Quantize the RGB10 backdrop directly. Rounding to bytes can change its five-bit bin.
	ivec3 background = min(ivec3(sample_color * 32.0), ivec3(31)) << 3;
	// The original palette gives the source weight in units of 1/128.
	int alpha = (ink.a + 1) >> 1;
	ivec3 color = (ink.rgb * alpha + background * (128 - alpha)) / 128;
	COLOR = vec4(vec3(min(color, ivec3(255)) & ivec3(248)) / 255.0, 1.0);
}
