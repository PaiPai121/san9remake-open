shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform highp sampler2D previous_pass : hint_screen_texture, repeat_disable, filter_nearest;
uniform bool additive;
uniform int additive_amount = 128;
uniform bool round_to_rgb8 = false;

void fragment() {
	vec4 sprite = texture(TEXTURE, UV);
	int alpha = int(round(sprite.a * 255.0));
	if (alpha == 0) {
		discard;
	}
	ivec3 source = min(ivec3(sprite.rgb * 32.0), ivec3(31));
	// Web displays an RGB8 map. Desktop keeps the RGB10 framebuffer's high bits.
	highp vec3 previous = textureLod(previous_pass, SCREEN_UV, 0.0).rgb;
	ivec3 background = round_to_rgb8 ? (ivec3(round(previous * 255.0)) >> 3)
		: min(ivec3(previous * 32.0), ivec3(31));
	ivec3 result = source;
	if (additive) {
		result = min(background + ((source * additive_amount) >> 8), ivec3(31));
	} else if (alpha < 128) {
		result = (source * alpha + background * (127 - alpha)) >> 7;
	}
	COLOR = vec4(vec3(result << 3) / 255.0, 1.0);
}
