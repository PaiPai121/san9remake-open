class_name OriginalFont
extends RefCounted
## The original game font, read straight from the original font file, and a
## renderer for original-encoded text (Big5 plus Koei's extra characters).
##
## Glyphs are 4-bit shade indices. A text style maps the 16 shades to colours
## with the original per-colour opacity (0..128). Outlined text first draws the
## glyph at its 8 neighbours with a quarter-opacity style, then the glyph.

const INDEX := "res://assets/original/fonts/index.json"
const RULES := "res://assets/original/fonts/text-rules.json"
const SIZES := [24, 16, 12]  # font sizes by original font number
const MenuArt := preload("res://presentation/menu/menu_art.gd")
static var _icons: Dictionary[Vector2i, Image] = {}
var _icon_resources: Dictionary

var _bytes: PackedByteArray  # F_Font
var _font_offset: int
var _font_length: int
var _codes: PackedByteArray  # sorted double-byte codes
var _groups: Dictionary = {}  # "height:family" -> group
var _styles: Array[PackedColorArray] = []
var _style_quads: Array[PackedByteArray] = []
var _outline_offsets: Array[Vector2i] = []
var _faint_styles: Array[PackedColorArray] = []
var _glyph_images: Dictionary[Vector3i, Image] = {}
var _map_glyphs: Dictionary[Vector2i, PackedInt64Array] = {}


## Close-up captions use indexed shades. Share the map's immutable bundle so
## verifying and drawing those glyphs never needs another pack page.
class CaptionFont extends San9FontData:
	var _bundle: PackedByteArray
	var _start: int
	var _end: int
	var _cursor: int
	var _hash := HashingContext.new()
	var _digest := ""

	func _init(bundle: PackedByteArray, offset: int, length: int) -> void:
		_bundle = bundle
		_start = offset
		_cursor = offset
		_end = offset + length
		_hash.start(HashingContext.HASH_SHA256)

	# Web runs simulation and rendering on one thread. Spread verification
	# across map frames, finishing synchronously if a battle starts early.
	func advance_hash() -> bool:
		if _cursor < _end:
			var stop := mini(_cursor + 262144, _end)
			_hash.update(_bundle.slice(_cursor, stop))
			_cursor = stop
			if _cursor == _end:
				_digest = _hash.finish().hex_encode()
		return _cursor == _end

	func _read_range(member_name: String, offset: int, length: int) -> PackedByteArray:
		var start := int(metadata["members"][member_name]["offset"]) + offset
		return _bundle.slice(start, start + length)

	func _source_hash(member_name: String) -> String:
		var member: Dictionary = metadata["members"][member_name]
		if int(member["offset"]) != _start or int(member["length"]) != _end - _start:
			return ""
		while not advance_hash():
			pass
		return _digest


func caption_font() -> CaptionFont:
	return CaptionFont.new(_bytes, _font_offset, _font_length)


func _init() -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	var bundle := FileAccess.get_file_as_bytes(INDEX.get_base_dir().path_join(str(index["bundle"])))
	var font: Dictionary = index["members"]["F_Font.s9"]
	var palette: Dictionary = index["members"]["P_Font.s9"]
	_font_offset = int(font["offset"])
	_font_length = int(font["length"])
	_bytes = bundle
	var table: Dictionary = index["code_table"]
	_codes = bundle.slice(_font_offset + int(table["offset"]), _font_offset + int(table["offset"]) + int(table["length"]))
	for group: Dictionary in index["groups"]:
		_groups["%d:%s" % [int(group["height"]), group["family"]]] = group
	var order: Array = index["palette_permutation"]["order"]
	var palette_at := int(palette["offset"])
	for style in 32:
		var colors := PackedColorArray()
		var quads := PackedByteArray()
		for shade in 16:
			var logical := style * 16 + shade
			var at := palette_at + ((logical / 32) * 32 + int(order[logical % 32])) * 4
			var alpha := 0.0 if shade == 0 else minf(bundle[at + 3], 128) / 128.0
			colors.append(Color8(bundle[at] & 0xf8, bundle[at + 1] & 0xf8, bundle[at + 2] & 0xf8, int(alpha * 255)))
			var quad := bundle.slice(at, at + 4)
			if shade > 0 and quad[0] == 0 and quad[1] == 0 and quad[2] == 0:
				quad[2] = 1
			quads.append_array(quad)
		_styles.append(colors)
		var faint := colors.duplicate()
		for shade in 16:
			faint[shade].a8 = int(faint[shade].a8 / 4)
		_faint_styles.append(faint)
		_style_quads.append(quads)
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES))
	_icon_resources = rules["icon_resources"]
	for pair: Array in rules["outline_neighbors"]["values"]:
		_outline_offsets.append(Vector2i(int(pair[0]), int(pair[1])))


## Width in pixels of original-encoded text at a font size.
func measure(text: PackedByteArray, size: int) -> int:
	# At all three source sizes a two-byte glyph advances exactly two half cells.
	if size % 2 == 0:
		return text.size() * (size / 2)
	var x := 0
	var i := 0
	while i < text.size():
		if _is_lead(text[i]) and i + 1 < text.size():
			x += size
			i += 2
		else:
			x += size / 2
			i += 1
	return x


## Changing the texture alone can leave a shorter name stretched to the
## previous label's width. Each dialogue places this field in original pixels.
func set_label(node: TextureRect, text: PackedByteArray, size := 16) -> void:
	node.texture = null if text.is_empty() else ImageTexture.create_from_image(render(text, size, 7))
	node.reset_size()


## Renders text into a new image. `outline_style` < 0 draws no outline.
func render(text: PackedByteArray, size: int, style: int, outline_style: int = -1) -> Image:
	var pad := 1 if outline_style >= 0 else 0
	var image := Image.create_empty(maxi(measure(text, size) + 2 * pad, 1), size + 2 * pad, false, Image.FORMAT_RGBA8)
	var glyphs := _glyph_runs(text, size)
	if outline_style >= 0:
		# Cache unblended shades. Mixing into a transparent cell first would round
		# the colours twice, changing adjacent glyphs at overlapping edges.
		for glyph: Array in glyphs:
			if _is_icon(glyph[0]):
				continue
			var stroke := _glyph_image(glyph[0], size, outline_style, true)
			var bounds := Rect2i(Vector2i.ZERO, stroke.get_size())
			var origin := Vector2i(glyph[1] + pad, pad)
			for offset in _outline_offsets:
				image.blend_rect(stroke, bounds, origin + offset)
	for glyph: Array in glyphs:
		var fill := _icon(glyph[0], size) if _is_icon(glyph[0]) else _glyph_image(glyph[0], size, style)
		if fill == null:
			continue
		image.blend_rect(fill, Rect2i(Vector2i.ZERO, fill.get_size()), Vector2i(glyph[1] + pad, pad))
	return image


static func _is_icon(code: int) -> bool:
	return code >= 0xfab0 and code <= 0xfafc


func _icon(code: int, size: int) -> Image:
	# Inline icons use Common's own palette, independent of text style.
	# Only the 24 and 16 px font rows contain square icon bindings.
	if _icons.is_empty():
		var art := MenuArt.new()
		if art.bitmaps.load_bundle() != OK:
			push_error(art.bitmaps.last_error)
			return null
		var stride := int(_icon_resources["font_stride"])
		for font in [0, 1]:
			for slot in stride:
				var id := int(_icon_resources["values"][font * stride + slot])
				if id != 0xffffffff:
					_icons[Vector2i(0xfab0 + slot, SIZES[font])] = art.graphic(id)
	return _icons.get(Vector2i(code, size))


func _glyph_image(code: int, size: int, style: int, faint := false) -> Image:
	var key := Vector3i(code, size, ~style if faint else style)
	if _glyph_images.has(key):
		return _glyph_images[key]
	var width := size if code > 255 else size / 2
	var cell := Image.create_empty(width, size, false, Image.FORMAT_RGBA8)
	var record := _glyph_record(code, size)
	if record.x >= 0:
		var colors := _faint_styles[style] if faint else _styles[style]
		for y in size:
			var row := record.x + y * width / 2
			for x in range(0, width, 2):
				var packed := _bytes[row + x / 2]
				if packed & 15:
					cell.set_pixel(x, y, colors[packed & 15])
				if packed >> 4:
					cell.set_pixel(x + 1, y, colors[packed >> 4])
	# Bound per-font pixel storage to 1.125 MiB even at 24x24.
	if _glyph_images.size() >= 512:
		_glyph_images.clear()
	_glyph_images[key] = cell
	return cell


## The map draws text into the existing RGB555 scene. Preserve the original
## pass order per pixel so the blend can round after each shade application.
func blend_passes(text: PackedByteArray, size: int, outline := true) -> Image:
	var width := measure(text, size) + 2
	var height := size + 2
	var pixel_count := width * height
	var operations := PackedInt64Array()
	operations.resize(pixel_count)
	for glyph: Array in _glyph_runs(text, size):
		var record := _glyph_record(glyph[0], size)
		if record.x < 0:
			continue
		var stride := record.y + 2
		var passes := _glyph_passes(record, size, outline)
		var left: int = glyph[1]
		for y in height:
			var dest := y * width + left
			var src := y * stride
			for x in stride:
				var op := passes[src + x]
				if op == 0:
					continue
				# Adjacent outlines share two columns. Append the new glyph's
				# operations after the previous glyph, including its fill.
				if x < 2 and operations[dest + x] != 0:
					var shift := 5
					while op >> shift:
						shift += 5
					op |= operations[dest + x] << shift
				operations[dest + x] = op
	# Nine five-bit operations fit into six bytes. Keep the first four
	# bytes in the drawn half, with spill bytes directly below each pixel.
	var data := PackedByteArray()
	data.resize(pixel_count * 8)
	for pixel in pixel_count:
		var op := operations[pixel]
		data.encode_u32(pixel * 4, op & 0xffffffff)
		data.encode_u32((pixel_count + pixel) * 4, op >> 32)
	return Image.create_from_data(width, height * 2, false, Image.FORMAT_RGBA8, data)


func _glyph_passes(record: Vector2i, size: int, outline: bool) -> PackedInt64Array:
	# The byte offset identifies both font size and glyph in the original file.
	var key := Vector2i(record.x, int(outline))
	if _map_glyphs.has(key):
		return _map_glyphs[key]
	var stride := record.y + 2
	var passes := PackedInt64Array()
	passes.resize(stride * (size + 2))
	# Read each source nibble once. The same ink mask feeds all eight outline
	# passes, in the original order, then the foreground.
	var ink := PackedInt32Array()
	for y in size:
		var row := (y + 1) * stride + 1
		var source := record.x + y * record.y / 2
		for x in range(0, record.y, 2):
			var packed := _bytes[source + x / 2]
			if packed & 15:
				ink.append(((row + x) << 4) | (packed & 15))
			if packed >> 4:
				ink.append(((row + x + 1) << 4) | (packed >> 4))
	if outline:
		for offset in _outline_offsets:
			var delta := offset.y * stride + offset.x
			for sample: int in ink:
				var pixel := (sample >> 4) + delta
				passes[pixel] = (passes[pixel] << 5) | (sample & 15)
	for sample: int in ink:
		var pixel := sample >> 4
		passes[pixel] = (passes[pixel] << 5) | 16 | (sample & 15)
	if _map_glyphs.size() >= 1024:
		_map_glyphs.clear()
	_map_glyphs[key] = passes
	return passes


func outlined_palette(style: int, outline_style: int) -> Image:
	var quads := _style_quads[outline_style].duplicate()
	for shade in 16:
		quads[shade * 4 + 3] >>= 2
	quads.append_array(_style_quads[style])
	return Image.create_from_data(16, 2, false, Image.FORMAT_RGBA8, quads)


static func _glyph_runs(text: PackedByteArray, size: int) -> Array:
	var glyphs: Array = []  # [code, x]
	var x := 0
	var i := 0
	while i < text.size():
		var code := int(text[i])
		if _is_lead(code) and i + 1 < text.size():
			code = (code << 8) | int(text[i + 1])
			i += 2
		else:
			i += 1
		if code != 32:
			glyphs.append([code, x])
		x += size if code > 255 else size / 2
	return glyphs


func _glyph_record(code: int, size: int) -> Vector2i:
	var family := "single-byte" if code <= 255 else "double-byte"
	var group: Dictionary = _groups.get("%d:%s" % [size, family], {})
	var ordinal := code if code <= 255 else _double_ordinal(code)
	if group.is_empty() or ordinal < 0:
		return Vector2i(-1, 0)
	return Vector2i(_font_offset + int(group["start"]) + ordinal * int(group["glyph_bytes"]), int(group["width"]))


func _double_ordinal(code: int) -> int:
	var low := 0
	var high := _codes.size() / 2 - 1
	while low <= high:
		var middle := (low + high) / 2
		var candidate := _codes.decode_u16(middle * 2)
		if candidate == code:
			return middle
		if candidate < code:
			low = middle + 1
		else:
			high = middle - 1
	return -1


static func _is_lead(byte: int) -> bool:
	return byte >= 0xa1 and byte <= 0xfa
