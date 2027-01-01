extends RefCounted
## Shared RGB555 backdrop and display for weapon and duel scenes.

const Art = preload("res://presentation/battle/weapon_closeup_art.gd")


class WebScreen extends ShaderMaterial:
	var _record := -1
	var _palette := -1

	func clear_cutin() -> void:
		if _record < 0:
			return
		set_shader_parameter("cutin_weight", 0)
		set_shader_parameter("cutin_indices", null)
		set_shader_parameter("cutin_palette", null)
		_record = -1
		_palette = -1

	func show_cutin(bitmaps: San9BitmapData, record: int, palette: int, weight: int) -> void:
		if _record != record:
			var source := bitmaps.read_indexed_image("G_DynEff.s9", record)
			var indices := Image.create_from_data(source["width"], source["height"], false, Image.FORMAT_R8, source["pixels"])
			set_shader_parameter("cutin_indices", ImageTexture.create_from_image(indices))
			_record = record
		if _palette != palette:
			var quads := bitmaps.palette_quads("P_DynEff.s9", palette)
			var colors := Image.create_from_data(quads.size() / 4, 1, false, Image.FORMAT_RGBA8, quads)
			set_shader_parameter("cutin_palette", ImageTexture.create_from_image(colors))
			_palette = palette
		set_shader_parameter("cutin_weight", weight)


static func ensure_font(font: San9FontData) -> Error:
	if not font.metadata.is_empty():
		return OK
	var error := font.load_bundle()
	if error != OK:
		# The reader sets metadata before it verifies the original font hash.
		font.metadata.clear()
	return error


static func prefetch_effect(audio: San9AudioData, id: int) -> void:
	var web := JavaScriptBridge.get_interface("san9Backdrop")
	if web == null:
		return
	var key := str(audio.effect_source(id)["native_filename"]).replace("\\", "/").to_lower()
	var wave: Dictionary = audio.metadata["members"][key]
	web.prefetchWave(int(wave["bundle_offset"]), int(wave["bytes"]))


static func prefetch_cutin(bitmaps: San9BitmapData, frames: Array) -> void:
	var records: Array[int] = []
	for frame: Dictionary in frames:
		records.append(int(frame["record"]))
	prefetch(bitmaps, "G_DynEff.s9", "P_DynEff.s9", records)


static func prefetch(bitmaps: San9BitmapData, graphics: String, palettes: String, records: Array) -> void:
	var web := JavaScriptBridge.get_interface("san9Backdrop")
	if web == null:
		return
	var bank: Dictionary = bitmaps.metadata["members"][palettes]
	# Flag banks store palettes before the images in the same file.
	var length := int(bank["images"][0][0]) if graphics == palettes else int(bank["length"])
	web.prefetchArt(int(bank["offset"]), length)
	for record: int in records:
		var info := bitmaps.image_info(graphics, record)
		web.prefetchArt(info["bundle_offset"], 16 + info["stride"] * info["height"])


static func configure_screen(screen: Control) -> WebScreen:
	var material := WebScreen.new()
	material.shader = preload("res://presentation/battle/closeup_rgb555.gdshader")
	screen.material = material
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not OS.has_feature("web"):
		# Native frames already include the cut-in and are expanded to RGB8.
		material.set_shader_parameter("expanded_rgb", true)
		return null
	return material


static func upload_rgb555(texture: ImageTexture, surface: San9SoftwareSurface) -> ImageTexture:
	var image := Image.create_from_data(surface.width, surface.height, false, Image.FORMAT_RG8, surface.words)
	if texture == null:
		return ImageTexture.create_from_image(image)
	texture.update(image)
	return texture


static func _web_pixels(web: JavaScriptObject, pixels: PackedByteArray) -> JavaScriptObject:
	# The Web runtime mounts this stream in memory, outside persistent user data.
	var stream := FileAccess.open("/san9-pixels", FileAccess.WRITE)
	if stream != null:
		var written := stream.store_buffer(pixels)
		stream.close()
		if written:
			return web.takePixels()
	return web.indices(Marshalls.raw_to_base64(pixels))


static func draw(surface: San9SoftwareSurface, backdrop: Image, tint: int, weight: int, layers: Array[Dictionary] = []) -> JavaScriptObject:
	var web := JavaScriptBridge.get_interface("san9Backdrop") if OS.has_feature("web") and backdrop != null else null
	if web != null:
		# Cross the browser bridge once per strip, then read back the finished canvas.
		var rgb := _map_rgb(backdrop, Vector2i(surface.width, surface.height))
		var ramps := _shaded_channel(tint >> 10, weight, 10) + _shaded_channel(tint >> 5, weight, 5) + _shaded_channel(tint, weight, 0)
		var canvas: JavaScriptObject = web.create(surface.width, _web_pixels(web, rgb), Marshalls.raw_to_base64(ramps.to_byte_array()))
		for layer in layers:
			var sprite: Dictionary = layer["sprite"]
			var position: Vector2i = layer["position"]
			var size: Vector2i = sprite["size"]
			var colors := Art._palette_colors(sprite["palette"], San9SoftwareSurface.Mode.DIB_PALETTE_ALPHA, 0)
			canvas.draw(position.x, position.y, size.x, size.y, sprite["stride"],
				_web_pixels(web, sprite["pixels"]), Marshalls.raw_to_base64(colors.to_byte_array()))
		OriginalImage.restore_rgb555(surface, JavaScriptBridge.js_buffer_to_packed_byte_array(canvas.words))
		return canvas
	_draw_map(surface, backdrop, tint, weight)
	for layer in layers:
		Art.draw_stage(surface, layer["sprite"], layer["position"])
	return null


static func _map_rgb(backdrop: Image, size: Vector2i) -> PackedByteArray:
	if backdrop.get_size() != size:
		backdrop.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
	backdrop.convert(Image.FORMAT_RGB8)
	return backdrop.get_data()


static func _draw_map(surface: San9SoftwareSurface, backdrop: Image, tint: int, weight: int) -> void:
	var red := _shaded_channel(tint >> 10, weight, 10)
	var green := _shaded_channel(tint >> 5, weight, 5)
	var blue := _shaded_channel(tint, weight, 0)
	if backdrop == null:
		surface.fill_word(red[0] | green[0] | blue[0])
		return
	var size := Vector2i(surface.width, surface.height)
	var rgb := _map_rgb(backdrop, size)
	var words := PackedByteArray()
	if surface.has_native_pixels():
		var kernel := ClassDB.instantiate("San9PixelSurface") as RefCounted
		words = kernel.map_rgb555(rgb, (red + green + blue).to_byte_array())
	else:
		words.resize(size.x * size.y * 2)
		var output := 0
		for i in range(0, rgb.size(), 3):
			words.encode_u16(output, red[rgb[i] >> 3] | green[rgb[i + 1] >> 3] | blue[rgb[i + 2] >> 3])
			output += 2
	OriginalImage.restore_rgb555(surface, words)


static func _shaded_channel(tint: int, weight: int, shift: int) -> PackedInt32Array:
	var channel := PackedInt32Array()
	for value in 32:
		var result := (value * (255 - weight) + (tint & 31) * weight) >> 8
		channel.append(result << shift)
	return channel
