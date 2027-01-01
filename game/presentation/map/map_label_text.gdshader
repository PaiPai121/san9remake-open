shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D previous_pass : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D shade_palette : repeat_disable, filter_nearest;

void vertex() {
	// Resolve texel boundaries like the unit and the keyed plate underneath.
	UV += TEXTURE_PIXEL_SIZE / 4096.0;
}

void fragment() {
	ivec2 extent = textureSize(TEXTURE, 0);
	ivec2 pixel = ivec2(UV * vec2(extent));
	uvec4 bytes = uvec4(round(texelFetch(TEXTURE, pixel, 0) * 255.0));
	uvec2 tail = uvec2(round(texelFetch(TEXTURE, pixel + ivec2(0, extent.y / 2), 0).rg * 255.0));
	uint low = bytes.r | (bytes.g << 8u) | (bytes.b << 16u) | (bytes.a << 24u);
	uint high = tail.r | (tail.g << 8u);
	if ((low | high) == 0u) {
		discard;
	}

	vec3 background = textureLod(previous_pass, SCREEN_UV, 0.0).rgb;
	ivec3 value = min(ivec3(background * 32.0), ivec3(31)) << 3;
	// Each original font pass reads and writes RGB555. Later outlines may
	// cross an earlier glyph's foreground, so the operations stay ordered.
	for (int shift = 40; shift >= 0; shift -= 5) {
		uint operation = shift >= 32 ? high >> uint(shift - 32) : low >> uint(shift);
		if (shift == 30) {
			operation |= high << 2u;
		}
		int shade = int(operation & 15u);
		if (shade != 0) {
			int row = int((operation >> 4u) & 1u);
			ivec4 ink = ivec4(round(texelFetch(shade_palette, ivec2(shade, row), 0) * 255.0));
			value = (((ink.rgb * ink.a + value * (128 - ink.a)) / 128) >> 3) << 3;
		}
	}
	COLOR = vec4(vec3(value) / 255.0, 1.0);
}
