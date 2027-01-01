class_name PersonSelectorFrame
extends Control
## Composes the original selector frame from the source strips at native size.

const DIR := "res://imported/patrol/"
var bounds := Rect2i()
var _pieces := {}
var _images := {}
var _bar_width := 0
var _list_frame: Texture2D
var _header_frame: Texture2D
var _list_layout := Vector2i.ZERO
var _compact := false
var _row_textures := {}
var _row_caps: Array = []
var _art := {}
var _labels := {}
var _fields := {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_art.clear()
		_labels.clear()
		_fields.clear()


func artwork(path: String) -> ImageTexture:
	if not _art.has(path):
		_art[path] = ImageTexture.create_from_image(OriginalImage.load_png(path))
	return _art[path]


func row_label(font: OriginalFont, raw: PackedByteArray, style := 7) -> ImageTexture:
	# A row's identity can stay the same when its values or availability change.
	var key := [raw, style]
	if not _labels.has(key):
		# Keep at most three screens of text while scrolling a long roster.
		if _labels.size() >= 45:
			_labels.erase(_labels.keys()[0])
		_labels[key] = ImageTexture.create_from_image(_render_row(font, raw, style))
	return _labels[key]


func _render_row(font: OriginalFont, raw: PackedByteArray, style: int) -> Image:
	# Each byte advances 8 px at size 16. A space separates both 1 px outlines,
	# so repeated values can be copied without changing the glyph blend order.
	var image := Image.create_empty(raw.size() * 8 + 2, 18, false, Image.FORMAT_RGBA8)
	var start := 0
	while start < raw.size():
		if raw[start] == 32:
			start += 1
			continue
		var end := raw.find(32, start)
		if end < 0:
			end = raw.size()
		var field := raw.slice(start, end)
		var key := [field, style]
		var pixels: Image = _fields.get(key)
		if pixels == null:
			pixels = font.render(field, 16, style, 0)
			if _fields.size() >= 256:
				_fields.clear()
			_fields[key] = pixels
		image.blit_rect(pixels, Rect2i(Vector2i.ZERO, pixels.get_size()), Vector2i(start * 8, 0))
		start = end + 1
	return image


func configure(rect: Rect2i, content_width: int, minimum_width: int, visible_rows: int, bar_width: int, compact: bool = false) -> void:
	bounds = rect
	_compact = compact
	_bar_width = bar_width
	for id in [314, 315, 316, 320, 321, 322, 337, 338, 339, 340, 341, 342, 343, 344, 345, 346, 364, 365, 366, 367, 368, 369, 370, 371, 382, 383, 384]:
		if _pieces.has(id):
			continue
		var image := OriginalImage.load_png(DIR + "selector_piece_%d.png" % id)
		_images[id] = image
		_pieces[id] = ImageTexture.create_from_image(image)
	var layout := Vector2i(content_width, visible_rows)
	if _list_layout != layout:
		_list_layout = layout
		_list_frame = ImageTexture.create_from_image(_build_list_frame(content_width, visible_rows))
	var header := Vector2i(maxi(content_width, minimum_width), 48 if compact else 80)
	if _header_frame == null or _header_frame.get_size() != Vector2(header):
		_header_frame = ImageTexture.create_from_image(_build_header_frame(header.x, header.y))
	queue_redraw()


func _draw() -> void:
	var p := bounds.position
	var end := bounds.end
	_piece(337, p, bounds.size)
	_piece(343, p + Vector2i(-56, -16))
	_piece(345, Vector2i(end.x - 240, p.y - 16))
	_piece(342, Vector2i(p.x - 56, end.y - 216))
	_piece(344, end - Vector2i(240, 216))
	if bounds.size.x > 304:
		_tile(341, p + Vector2i(64, -8), Vector2i(bounds.size.x - 304, 16), true)
	if bounds.size.x > 448:
		_tile(338, Vector2i(p.x + 208, end.y - 16), Vector2i(bounds.size.x - 440, 24), true)
	_tile(339, p + Vector2i(-16, 216), Vector2i(24, bounds.size.y - 432), false)
	_tile(340, Vector2i(end.x - 8, p.y + 216), Vector2i(16, bounds.size.y - 432), false)
	var bar := Vector2i(end.x - _bar_width + 24, end.y - 64)
	_piece(382, bar)
	_piece(384, bar + Vector2i(_bar_width - _size(384).x, 0))
	_tile(383, bar + Vector2i(_size(382).x, 0), Vector2i(_bar_width - _size(382).x - _size(384).x, 80), true)
	draw_texture(_list_frame, Vector2(p + Vector2i(39, 115 if _compact else 147)))
	draw_texture(_header_frame, Vector2(p + Vector2i(40, 64)))
	_piece(346, p + Vector2i(-56, -16))


func row_texture(width: int, frame: int) -> Texture2D:
	if width <= 92:
		return null
	var key := Vector2i(width, frame)
	if _row_textures.has(key):
		return _row_textures[key]
	if _row_caps.is_empty():
		_row_caps = JSON.parse_string(FileAccess.get_file_as_string(DIR + "selector.json"))["row_caps"]
	var source := OriginalImage.load_png(DIR + "selector_row_%d.png" % frame)
	# The first repeated tile overlaps the left cap by one source pixel.
	var left := int(_row_caps[0]) - 1
	var right := int(_row_caps[1])
	var step := int(_row_caps[2])
	var image := Image.create_empty(width, 16, false, Image.FORMAT_RGBA8)
	image.blit_rect(source, Rect2i(0, 0, left, 16), Vector2i.ZERO)
	for x in range(left, width - right, step):
		image.blit_rect(source, Rect2i(left, 0, mini(step, width - right - x), 16), Vector2i(x, 0))
	image.blit_rect(source, Rect2i(source.get_width() - right, 0, right, 16), Vector2i(width - right, 0))
	_row_textures[key] = ImageTexture.create_from_image(image)
	return _row_textures[key]


func _build_list_frame(content_width: int, rows: int) -> Image:
	var result := Image.create_empty(content_width + 2, rows * 24 + 30, false, Image.FORMAT_RGBA8)
	_copy_strip(result, 314, 315, 316, 0, 28, 0)
	var height := result.get_height() - 25
	_copy_strip(result, 320, 321, 322, 25, height, _size(321).y - height)
	return result


func _copy_strip(target: Image, left: int, middle: int, right: int, y: int, height: int, source_y: int) -> void:
	var right_x := target.get_width() - _size(right).x
	_blit(target, left, Rect2i(0, source_y, _size(left).x, height), Vector2i(0, y))
	_blit(target, right, Rect2i(0, source_y, _size(right).x, height), Vector2i(right_x, y))
	var x := _size(left).x - _size(middle).x
	while x <= right_x + _size(middle).x:
		_blit(target, middle, Rect2i(0, source_y, _size(middle).x, height), Vector2i(x, y))
		x += _size(middle).x


func _build_header_frame(width: int, height: int) -> Image:
	var result := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	_blit(result, 364, Rect2i(0, 0, 10, _size(364).y), Vector2i.ZERO)
	_blit(result, 369, Rect2i(0, 0, 10, _size(369).y), Vector2i(0, height - _size(369).y))
	_blit(result, 367, Rect2i(Vector2i.ZERO, _size(367)), Vector2i(0, 24))
	_blit(result, 368, Rect2i(Vector2i.ZERO, _size(368)), Vector2i(width - 10, 24))
	for pair in [[365, 0], [370, height - _size(370).y]]:
		var x := 10
		var count := (width - 20) / _size(pair[0]).x + 1
		for unused in maxi(count, 0):
			_blit(result, pair[0], Rect2i(Vector2i.ZERO, _size(pair[0])), Vector2i(x, pair[1]))
			x += _size(pair[0]).x
	_blit(result, 366, Rect2i(0, 0, 10, _size(366).y), Vector2i(width - 10, 0))
	_blit(result, 371, Rect2i(0, 0, 10, _size(371).y), Vector2i(width - 10, height - _size(371).y))
	return result


func _blit(target: Image, id: int, source: Rect2i, destination: Vector2i) -> void:
	var clipped := Rect2i(destination, source.size).intersection(Rect2i(Vector2i.ZERO, target.get_size()))
	if clipped.has_area():
		target.blit_rect(_images[id], Rect2i(source.position + clipped.position - destination, clipped.size), clipped.position)


func _piece(id: int, at: Vector2i, extent: Vector2i = Vector2i.ZERO) -> void:
	var size := _size(id) if extent == Vector2i.ZERO else extent
	if size.x > 0 and size.y > 0:
		draw_texture_rect_region(_pieces[id], Rect2(Vector2(at), Vector2(size)), Rect2(Vector2.ZERO, Vector2(size)))


func _tile(id: int, at: Vector2i, extent: Vector2i, horizontal: bool) -> void:
	if extent.x <= 0 or extent.y <= 0:
		return
	var step := _size(id).x if horizontal else _size(id).y
	var length := extent.x if horizontal else extent.y
	var offset := 0
	while offset < length:
		var count := mini(step, length - offset)
		var size := Vector2i(count, extent.y) if horizontal else Vector2i(extent.x, count)
		var position := at + (Vector2i(offset, 0) if horizontal else Vector2i(0, offset))
		_piece(id, position, size)
		offset += count


func _size(id: int) -> Vector2i:
	return _images[id].get_size()
