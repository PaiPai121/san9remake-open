shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_nearest;

void vertex() {
	// Follow the same texel as the moving unit at fractional scales.
	UV += TEXTURE_PIXEL_SIZE / 4096.0;
}

void fragment() {
	vec4 ink = texture(TEXTURE, UV);
	ivec3 contribution = ivec3(round(ink.rgb * 255.0)) >> 4;
	if (ink.a == 0.0 || all(equal(contribution, ivec3(0)))) {
		discard;
	}
	ivec3 ground = min(ivec3(textureLod(backdrop, SCREEN_UV, 0.0).rgb * 32.0), ivec3(31));
	ivec3 blended = min(ground + contribution, ivec3(31));
	COLOR = vec4(vec3(blended << 3) / 255.0, 1.0);
}
