shader_type canvas_item;
render_mode unshaded, blend_mix;

void vertex() {
	// Break nearest-neighbour ties consistently when a scaled sprite crosses the viewport edge.
	UV += TEXTURE_PIXEL_SIZE / 4096.0;
}

void fragment() {
	// Never write transparent texels, including any residual palette key,
	// even when the framebuffer blend state changes between sprite batches.
	if (COLOR.a == 0.0) {
		discard;
	}
}
