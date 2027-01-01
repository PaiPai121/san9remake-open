shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform highp sampler2D picture : hint_screen_texture, repeat_disable, filter_nearest;
uniform int weight = 0;
uniform bool round_to_rgb8 = false;

void fragment() {
	// Web readback rounds to RGB8 before the backdrop takes its high five bits.
	// Desktop RGB10 readback preserves the original five-bit boundaries.
	highp vec3 sample_color = textureLod(picture, SCREEN_UV, 0.0).rgb;
	ivec3 background = round_to_rgb8 ? (ivec3(round(sample_color * 255.0)) >> 3)
		: min(ivec3(sample_color * 32.0), ivec3(31));
	ivec3 shaded = (background * (255 - weight) + ivec3(weight)) >> 8;
	COLOR = vec4(vec3(weight == 255 ? ivec3(8) : shaded << 3) / 255.0, 1.0);
}
