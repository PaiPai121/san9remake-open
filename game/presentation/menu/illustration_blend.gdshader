shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform highp sampler2D backdrop : hint_screen_texture, repeat_disable, filter_nearest;

void fragment() {
	ivec4 ink = ivec4(round(texture(TEXTURE, UV) * 255.0));
	if (ink.a == 0) {
		discard;
	}
	highp vec3 previous = textureLod(backdrop, SCREEN_UV, 0.0).rgb;
	ivec3 background = min(ivec3(previous * 32.0), ivec3(31)) << 3;
	int weight = (ink.a + 1) >> 1;
	ivec3 result = ((ink.rgb * weight + background * (128 - weight)) >> 7) & ivec3(248);
	COLOR = vec4(vec3(result) / 255.0, 1.0);
}
