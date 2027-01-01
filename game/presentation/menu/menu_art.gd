extends RefCounted
## Composes menu pieces from the original indexed palettes and sprites.

var bitmaps := San9BitmapData.new()
var palette_bindings: Dictionary
var _graphics: Dictionary


func graphic(id: int, binding: Array = [], opaque := false, palette_alpha := false) -> Image:
	if binding.is_empty() and palette_bindings.has(str(id)):
		binding = palette_bindings[str(id)]["binding"]
		palette_alpha = true
	var key := Vector2i(id, int(opaque) | (int(palette_alpha) << 1))
	if not _graphics.has(key):
		if binding.is_empty():
			var record := bitmaps.resource_ref(id)
			binding = [record["member"], record["image_index"], record["palette_index"]]
		var data := bitmaps.read_indexed_image(binding[0], int(binding[1]))
		var palette_member: String = binding[3] if binding.size() == 4 else binding[0]
		var palette := bitmaps.palette_quads(palette_member, int(binding[2]))
		# Ordinary menu strips key only index zero. Alpha strips key the full
		# palette entry, and portraits keep all indices including zero.
		var colors := PackedInt32Array()
		colors.resize(256)
		var transparent_quad := palette.decode_u32(0)
		for index in colors.size():
			var quad := palette.decode_u32(index * 4)
			if palette_alpha:
				if quad == transparent_quad:
					continue
			elif not opaque and index == 0:
				continue
			var alpha := mini(quad >> 24, 128) * 255 / 128 if palette_alpha else 255
			colors[index] = (quad & 0xf8f8f8) | (alpha << 24)
		var bounds := Rect2i(0, 0, int(data["width"]), int(data["height"]))
		_graphics[key] = OriginalImage.expand_indices(data["pixels"], int(data["stride"]), bounds, colors)
	return _graphics[key]


func frame(ids: Array, size: Vector2i, palette_alpha := false) -> Image:
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for ordinal in [4, 1, 7, 3, 5, 0, 2, 6, 8]:
		var id := int(ids[ordinal])
		if id < 0:
			continue
		var part := graphic(id, [], false, palette_alpha)
		var at := Vector2i(size.x - part.get_width() if ordinal % 3 == 2 else 0,
			size.y - part.get_height() if ordinal / 3 == 2 else 0)
		var span := Vector2i(size.x if ordinal % 3 == 1 else part.get_width(),
			size.y if ordinal / 3 == 1 else part.get_height())
		tile(image, part, Rect2i(at, span))
	return image


func strip(ids: Array, width: int, frame_index := 0, columns := 1, palette_alpha := false) -> Image:
	var first := graphic(int(ids[0]), [], false, palette_alpha)
	var last := graphic(int(ids[2]), [], false, palette_alpha)
	var cap_left := first.get_width() / columns
	var cap_right := last.get_width() / columns
	var middle := graphic(int(ids[1]), [], false, palette_alpha)
	var step := middle.get_width() / columns
	var image := Image.create_empty(width, first.get_height(), false, Image.FORMAT_RGBA8)
	image.blit_rect(first, Rect2i(frame_index * cap_left, 0, cap_left, image.get_height()), Vector2i.ZERO)
	image.blit_rect(last, Rect2i(frame_index * cap_right, 0, cap_right, image.get_height()), Vector2i(width - cap_right, 0))
	for x in range(cap_left, width - cap_right, step):
		image.blit_rect(middle, Rect2i(frame_index * step, 0, mini(step, width - cap_right - x), image.get_height()), Vector2i(x, 0))
	return image


static func tile(target: Image, piece: Image, rect: Rect2i) -> void:
	var size := piece.get_size()
	for y in range(rect.position.y, rect.end.y, size.y):
		for x in range(rect.position.x, rect.end.x, size.x):
			var at := Vector2i(x, y)
			target.blit_rect(piece, Rect2i(Vector2i.ZERO, size.min(rect.end - at)), at)
