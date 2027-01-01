shader_type canvas_item;

uniform highp sampler2D screen_image : hint_screen_texture, repeat_disable, filter_nearest;
uniform bool round_to_rgb8 = false;

void fragment() {
	highp vec3 source = textureLod(screen_image, SCREEN_UV, 0.0).rgb;
	ivec3 five_bit = round_to_rgb8 ? (ivec3(round(source * 255.0)) >> 3)
		: min(ivec3(source * 32.0), ivec3(31));
	ivec3 darkened = (five_bit * 127 + ivec3(128)) >> 8;
	COLOR = vec4(vec3(darkened << 3) / 255.0, 1.0);
}
