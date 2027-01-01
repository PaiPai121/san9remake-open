shader_type canvas_item;
render_mode unshaded;

uniform vec4 view;
varying flat ivec2 sheet_origin;

void vertex() {
	// The strip and its map position use integer pixels. Clip neighbours
	// against the same texel selected below, even on a scaled pixel boundary.
	sheet_origin = ivec2(round(VERTEX - UV / TEXTURE_PIXEL_SIZE));
	// Match the body's nearest-neighbour choice at fractional scale boundaries.
	UV += TEXTURE_PIXEL_SIZE / 4096.0;
}

void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	ivec2 p = ivec2(UV * vec2(size));
	vec2 map_pixel = vec2(sheet_origin + p);
	if (texelFetch(TEXTURE, p, 0).a > 0.0) {
		discard;
	}
	int width = size.x / 8;
	int x = p.x % width;
	bool left = x > 0 && map_pixel.x >= view.x + 1.0;
	bool right = x + 1 < width && map_pixel.x < view.z - 1.0;
	bool up = p.y > 0 && map_pixel.y >= view.y + 1.0;
	bool down = p.y + 1 < size.y && map_pixel.y < view.w - 1.0;
	// The original scan gives the left edge priority over the lower edge.
	bool edge = (left && texelFetch(TEXTURE, p + ivec2(-1, 0), 0).a > 0.0)
		|| (right && texelFetch(TEXTURE, p + ivec2(1, 0), 0).a > 0.0)
		|| (down && texelFetch(TEXTURE, p + ivec2(0, 1), 0).a > 0.0)
		|| (up && texelFetch(TEXTURE, p + ivec2(0, -1), 0).a > 0.0
			&& (!left || texelFetch(TEXTURE, p + ivec2(-1, -1), 0).a > 0.0));
	if (!edge) {
		discard;
	}
	COLOR = vec4(152.0, 240.0, 240.0, 255.0) / 255.0;
}
