class_name OriginalImage
extends RefCounted
## Reads the untouched PNG at the same resource path in both project and pack.


static func load_png(path: String) -> Image:
	var image := Image.new()
	var error := image.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
	if error != OK:
		push_error("Cannot decode original art %s: %s" % [path, error_string(error)])
	return image


static func load_keyed_texture(path: String) -> Texture2D:
	var image := load_png(path)
	if image.is_empty():
		return null
	if image.get_format() == Image.FORMAT_RGBA8:
		image = keyed_region(image, Rect2i(Vector2i.ZERO, image.get_size()))
	return ImageTexture.create_from_image(image)


## Pack neighbouring map sprites into one texture without changing their draw order.
static func load_keyed_atlas(paths: Dictionary[int, String]) -> Dictionary[int, AtlasTexture]:
	var images: Dictionary[int, Image] = {}
	var size := Vector2i.ZERO
	for id: int in paths:
		var image := load_png(paths[id])
		images[id] = image
		size.x = maxi(size.x, image.get_width())
		size.y += image.get_height()
	var sheet := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var frames: Dictionary[int, AtlasTexture] = {}
	var offset := Vector2i.ZERO
	for id: int in images:
		var image := images[id]
		sheet.blit_rect_mask(image, image, Rect2i(Vector2i.ZERO, image.get_size()), offset)
		var frame := AtlasTexture.new()
		frame.region = Rect2(offset, image.get_size())
		frames[id] = frame
		offset.y += image.get_height()
	var atlas := ImageTexture.create_from_image(sheet)
	for frame: AtlasTexture in frames.values():
		frame.atlas = atlas
	return frames


static func keyed_region(image: Image, region: Rect2i) -> Image:
	# Clear the transparent palette key before filtering. Copy partial alpha
	# verbatim so ship waterlines retain the original blend weights.
	var clean := Image.create_empty(region.size.x, region.size.y, false, Image.FORMAT_RGBA8)
	clean.blit_rect_mask(image, image, region, Vector2i.ZERO)
	return clean


static func present_rgb8(texture: ImageTexture, size: Vector2i, rgb: PackedByteArray) -> ImageTexture:
	var image := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGB8, rgb)
	# The headless renderer stores the initial image but ignores texture updates.
	if texture == null or DisplayServer.get_name() == "headless":
		return ImageTexture.create_from_image(image)
	texture.update(image)
	return texture


static func restore_rgb555(surface: San9SoftwareSurface, words: PackedByteArray) -> void:
	var size := Vector2i(surface.width, surface.height)
	assert(words.size() == size.x * size.y * 2)
	# Black is opaque in a complete RGB555 frame. Keep the frozen snapshot
	# separate from the mutable actor canvas.
	if not surface.has_native_pixels():
		surface._words = words.duplicate()
		return
	surface.fill_word(0)
	surface.blit_rgb555_key_zero(words, size.x * 2, size, Vector2i.ZERO)


static func indexed_to_rgba(pixels: PackedByteArray, stride: int, rect: Rect2i, colors: PackedByteArray,
		palette_alpha: bool, additive := false) -> Image:
	var key := colors.decode_u32(0)
	var palette := PackedInt32Array()
	palette.resize(mini(256, colors.size() / 4))
	for index in palette.size():
		var quad := colors.decode_u32(index * 4)
		# Black adds nothing in RGB555. Transparent entries must stay black
		# so filtering cannot pick up the original key colour.
		if quad == key or (additive and (quad & 0xf8f8f8) == 0):
			continue
		var alpha := mini(quad >> 24, 128) * 255 / 128 if palette_alpha else 255
		if alpha:
			palette[index] = (quad & 0xf8f8f8) | (alpha << 24)
	return expand_indices(pixels, stride, rect, palette)


## Keeps raw source RGB for the original palette shader. Normalize the 0–128
## alpha weights reversibly, so these textures can also retain their hit masks.
static func palette_alpha_image(pixels: PackedByteArray, stride: int, rect: Rect2i, colors: PackedByteArray) -> Image:
	# Convert each palette entry once, including duplicate keys and zero-weight colours.
	var palette := PackedInt32Array()
	palette.resize(mini(256, colors.size() / 4))
	var key := colors.decode_u32(0)
	for index in palette.size():
		var quad := colors.decode_u32(index * 4)
		if quad != key and quad >> 24 != 0:
			var alpha := (quad >> 24) * 255 / 128
			palette[index] = (quad & 0xffffff) | (alpha << 24)
	return expand_indices(pixels, stride, rect, palette)


static func expand_indices(pixels: PackedByteArray, stride: int, rect: Rect2i, palette: PackedInt32Array) -> Image:
	var rgba := PackedByteArray()
	rgba.resize(rect.get_area() * 4)
	var offset := 0
	for y in range(rect.position.y, rect.end.y):
		var row := y * stride + rect.position.x
		for x in rect.size.x:
			rgba.encode_u32(offset, palette[pixels[row + x]])
			offset += 4
	return Image.create_from_data(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8, rgba)
