shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D previous_pass : hint_screen_texture, repeat_disable, filter_nearest;
uniform int amount = 255;
uniform bool additive = false;
uniform bool fade_coverage = false;

void vertex() {
	// Break nearest-neighbour ties consistently when a scaled sprite crosses the viewport edge.
	UV += TEXTURE_PIXEL_SIZE / 4096.0;
}

void fragment() {
	vec4 sprite = texture(TEXTURE, UV);
	if (sprite.a == 0.0) {
		discard;
	}
	if (!additive && amount >= 255) {
		COLOR = vec4(sprite.rgb, 1.0);
	} else {
		// Quantize directly from the texture sample to preserve bin edges.
		ivec3 source = min(ivec3(sprite.rgb * 32.0), ivec3(31));
		vec3 previous = textureLod(previous_pass, SCREEN_UV, 0.0).rgb;
		ivec3 background = min(ivec3(previous * 32.0), ivec3(31));
		ivec3 blended;
		if (additive) {
			// Strips with baked intensity use 256. Other strips apply the
			// original weight to the five-bit source lanes before adding.
			ivec3 contribution = (source * amount) >> 8;
			if (all(equal(contribution, ivec3(0)))) {
				discard;
			}
			blended = min(contribution + background, ivec3(31));
		} else {
			// Original uniform alpha uses weights summing to 255 over 256.
			// Retirement strips carry the same translucent waterline as the close-up.
			int weight = fade_coverage ? amount * int(round(sprite.a * 255.0)) / 255 : amount;
			blended = (source * weight + background * (255 - weight)) >> 8;
		}
		COLOR = vec4(vec3(blended << 3) / 255.0, 1.0);
	}
}
