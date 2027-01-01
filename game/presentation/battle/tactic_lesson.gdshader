shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform highp sampler2D previous_pass : hint_screen_texture, repeat_disable, filter_nearest;
uniform highp sampler2D palette : repeat_disable, filter_nearest;
uniform int amount = 255;
uniform bool round_to_rgb8 = false;

void fragment() {
	// Map full-screen pixel centers exactly. An odd viewport can put its
	// middle column on the boundary between a keyed and an opaque texel.
	highp ivec2 viewport = ivec2(round(1.0 / SCREEN_PIXEL_SIZE));
	highp ivec2 pixel = ivec2(UV * vec2(viewport));
	highp ivec2 source = ((pixel * 2 + 1) * textureSize(TEXTURE, 0)) / (viewport * 2);
	int index = int(round(texelFetch(TEXTURE, source, 0).r * 255.0));
	if (index == 0) {
		discard;
	}
	ivec3 ink = ivec3(round(texelFetch(palette, ivec2(index, 0), 0).rgb * 255.0)) >> 3;
	if (amount < 255) {
		highp vec3 previous = textureLod(previous_pass, SCREEN_UV, 0.0).rgb;
		// Quantize the same map pixels as the close-up entrance curtain.
		ivec3 background = round_to_rgb8 ? (ivec3(round(previous * 255.0)) >> 3)
			: min(ivec3(previous * 32.0), ivec3(31));
		ink = (ink * amount + background * (255 - amount)) >> 8;
	}
	COLOR = vec4(vec3(ink << 3) / 255.0, 1.0);
}
