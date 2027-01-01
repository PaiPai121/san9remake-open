shader_type canvas_item;
render_mode unshaded, blend_add;

uniform int strength = 179;
uniform int frame_index = 0;
uniform vec4 view_bounds;
varying flat vec2 cell_center;

void vertex() {
	// Break nearest-neighbour ties consistently when a scaled sprite crosses the viewport edge.
	UV += TEXTURE_PIXEL_SIZE / 4096.0;
	// Use the same pixel-to-UV multiplication as a Sprite2D frame rectangle.
	UV.x += float(frame_index * 64) * TEXTURE_PIXEL_SIZE.x;
	// Tile positions are integral map pixels. Fractional canvas scale can
	// reconstruct a centre just below the right or bottom clipping boundary.
	cell_center = round((MODEL_MATRIX * vec4(32.0, 16.0, 0.0, 1.0)).xy);
}

void fragment() {
	// The original draws the frame only if its flat cell center is in view.
	if (any(lessThan(cell_center, view_bounds.xy)) || any(greaterThanEqual(cell_center, view_bounds.zw))) {
		discard;
	}
	vec4 glint = texture(TEXTURE, UV);
	// The transparent corners contain the original green key, not reflected light.
	if (glint.a == 0.0) {
		discard;
	}
	// The original water blitter adds into RGB555. An already quantized
	// background only changes once a colour contribution reaches eight.
	ivec3 source = ivec3(round(glint.rgb * 255.0)) >> 3;
	ivec3 addition = ((source * strength) >> 8) << 3;
	COLOR = vec4(vec3(addition) / 255.0, glint.a);
}
