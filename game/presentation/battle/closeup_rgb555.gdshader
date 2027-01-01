shader_type canvas_item;
render_mode unshaded;

uniform sampler2D cutin_indices : filter_nearest, repeat_disable;
uniform sampler2D cutin_palette : filter_nearest, repeat_disable;
uniform int cutin_weight = 0;
uniform bool expanded_rgb = false;

vec4 decode_battlefield(highp ivec2 source, vec2 packed_bytes) {
	// RG8 holds the low and high bytes of the software battlefield.
	highp ivec2 bytes = ivec2(round(packed_bytes * 255.0));
	highp int word = bytes.r | (bytes.g << 8);
	// Blend in five-bit lanes so each sum fits even a 16-bit fragment int.
	ivec3 rgb = ivec3(word >> 10, word >> 5, word & 31) & ivec3(31);
	if (cutin_weight > 0) {
		int index = int(round(texelFetch(cutin_indices, source, 0).r * 255.0));
		vec4 ink = texelFetch(cutin_palette, ivec2(index, 0), 0);
		// GrpX compares the full palette entry, including its fourth byte.
		if (any(notEqual(ink, texelFetch(cutin_palette, ivec2(0), 0)))) {
			ivec3 src = ivec3(round(ink.rgb * 255.0)) >> 3;
			rgb = cutin_weight == 255 ? src :
				((src * cutin_weight + rgb * (255 - cutin_weight)) >> 8);
		}
	}
	return vec4(vec3(rgb << 3) / 255.0, 1.0);
}

void fragment() {
	// Select the same source pixel on every platform, even at exact half steps.
	highp ivec2 viewport = ivec2(round(1.0 / SCREEN_PIXEL_SIZE));
	highp ivec2 pixel = ivec2(UV * vec2(viewport));
	highp ivec2 source = ((pixel * 2 + 1) * textureSize(TEXTURE, 0)) / (viewport * 2);
	vec4 frame = texelFetch(TEXTURE, source, 0);
	COLOR = expanded_rgb ? frame : decode_battlefield(source, frame.rg);
}
