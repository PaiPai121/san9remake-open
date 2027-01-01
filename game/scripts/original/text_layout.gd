class_name San9TextLayout
extends RefCounted
## Native5BB330 command positions,5BAA30 styles,5BACC0 clipped glyph passes.
## Metrics are explicit native inputs; no default widget or inferred wrapping.
const Surface = preload("res://scripts/original/software_surface.gd")
const DEFAULT_RULES := "res://assets/original/fonts/text-rules.json"
var metadata: Dictionary = {}

func load_rules(path: String = DEFAULT_RULES) -> Error:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("format_version", 0)) != 1:
		return ERR_FILE_UNRECOGNIZED
	metadata = parsed
	return OK

func layout_bytes(raw: PackedByteArray, font_enum: int, margins: Vector2i,
		line_gap: int, default_style: int, initial_flags: int) -> Dictionary:
	assert(font_enum >= 0 and font_enum < 3)
	var height: int = metadata["font_sizes"]["values"][font_enum]
	var x: int = margins.x
	var y: int = margins.y
	var maximum_x: int = 0
	var style: int = default_style
	var flags: int = initial_flags & 0xffff
	var cursor: int = 0
	var commands: Array[Dictionary] = []
	var error: String = ""
	var terminated: bool = false
	while cursor < raw.size():
		var first: int = raw[cursor]
		if first == 0:
			terminated = true
			break
		match first:
			9:
				x += 1
			10:
				y += height + line_gap
				maximum_x = maxi(maximum_x, x)
				x = margins.x
			13:
				pass
			27:
				var escape := _style_escape(raw, cursor, default_style, style)
				if not escape["bounded"]:
					error = "Truncated native inline style"
					break
				cursor = int(escape["terminal_offset"])
				var value: int = escape["value"]
				style = value & 0xffff
				if value != 0xffffffff:
					flags = (flags & (value >> 16)) if escape["and_flags"] else (value >> 16)
				flags = (flags & 0xffbf) if style == default_style else (flags | 0x40)
				flags = (flags & 0xffdf) if escape["and_flags"] else (flags | 0x20)
			32:
				x += height / 2
			_:
				var code: int = first
				var command_flags: int = (flags & 0xfff0) | (style & 31)
				var kind: String = "glyph"
				var length: int = 1
				var icon_index: int = -1
				if first >= 0xa1 and first <= 0xfa:
					if cursor + 1 >= raw.size():
						error = "Truncated native double-byte glyph"
						break
					code = (first << 8) | int(raw[cursor + 1])
					length = 2
					if code >= 0xfab0 and code <= 0xfafc:
						kind = "special-icon"
						icon_index = code - 0xfab0
						command_flags = 0x8000
				commands.append({"kind": kind, "source_code": code, "source_byte_offset": cursor,
					"byte_length": length, "position": Vector2i(_i16(x), _i16(y)),
					"flags": command_flags, "font_enum": font_enum, "height": height, "icon_index": icon_index})
				x += height if length == 2 else height / 2
				cursor += length - 1
		cursor += 1
		if not error.is_empty():
			break
	if not terminated and error.is_empty():
		error = "Native layout requires a NUL-terminated source"
	return {"commands": commands, "size": Vector2i(_i16(margins.x + maxi(maximum_x, x)), _i16(margins.y + height + y)),
		"raw": raw, "source_cursor": cursor, "terminated": terminated, "error": error,
		"metrics": {"font_enum": font_enum, "margins": margins, "line_gap": line_gap,
			"default_style": default_style, "initial_flags": initial_flags}, "native_entry": "San9PK.exe5BB330"}

func icon_ref(font_enum: int, code: int, bitmaps) -> Dictionary:
	# Native427A30 reads font_enum*48+selector; some77-code ranges overlap rows.
	var index: int = code - 0xfab0
	assert(font_enum >= 0 and font_enum < 3 and index >= 0 and index < 77)
	var table_index: int = font_enum * int(metadata["icon_resources"]["font_stride"]) + index
	var graphic_id: int = metadata["icon_resources"]["values"][table_index]
	if graphic_id == 0xffffffff:
		return {"resolved": false, "error": "Native icon table entry isFFFFFFFF", "code": code, "table_index": table_index}
	var binding: Dictionary = bitmaps.resource_ref(graphic_id)
	if binding.is_empty():
		return {"resolved": false, "error": "Native icon resource mapping has not been recovered", "graphic_id": graphic_id}
	binding["resolved"] = true
	binding["icon_code"] = code
	binding["table_index"] = table_index
	binding["table_source"] = metadata["icon_resources"]
	return binding

func draw(surface, layout: Dictionary, fonts, bitmaps, origin: Vector2i, clip: Rect2i, use_mmx: bool) -> Error:
	if not String(layout["error"]).is_empty():
		return ERR_INVALID_DATA
	var mode: int = Surface.Mode.PALETTE_ALPHA_MMX if use_mmx else Surface.Mode.PALETTE_ALPHA_SCALAR
	for command: Dictionary in layout["commands"]:
		var position: Vector2i = origin + command["position"]
		var flags: int = command["flags"]
		if command["kind"] == "special-icon":
			var binding := icon_ref(command["font_enum"], command["source_code"], bitmaps)
			if not binding["resolved"]:
				return ERR_UNAVAILABLE
			var image: Dictionary = bitmaps.read_indexed_image(binding["member"], binding["image_index"])
			var quads: PackedByteArray = bitmaps.palette_quads(binding["member"], binding["palette_index"]).duplicate()
			# Native5BC210 then427A30 swaps R/B twice, masks RGB248, setsA0.
			for i in range(256):
				for lane in range(3):
					quads[i * 4 + lane] &= 248
				quads[i * 4 + 3] = 0
			_blit_clipped(surface, image["pixels"], image["stride"], Vector2i(image["width"], image["height"]), quads, position, clip, Surface.Mode.HIGH_COLOR)
			continue
		var glyph: Dictionary = fonts.glyph_square(command["source_code"], command["height"], (flags & 0x80) != 0)
		if glyph.is_empty():
			return ERR_UNAVAILABLE
		var indices: PackedByteArray = glyph["indices"]
		var size := Vector2i(glyph["width"], glyph["height"])
		if (flags & 0x2000) != 0:
			_blit_clipped(surface, indices, size.x, size, fonts.style_quads((flags >> 8) & 31), position + Vector2i.ONE, clip, mode)
		elif (flags & 0x4000) != 0:
			var extra_quads: PackedByteArray = fonts.outline_quads((flags >> 8) & 31)
			for pair: Array in metadata["outline_neighbors"]["values"]:
				_blit_clipped(surface, indices, size.x, size, extra_quads, position + Vector2i(pair[0], pair[1]), clip, mode)
		_blit_clipped(surface, indices, size.x, size, fonts.style_quads(flags & 31), position, clip, mode)
	return OK

static func _blit_clipped(surface, indices: PackedByteArray, stride: int, size: Vector2i,
		quads: PackedByteArray, position: Vector2i, clip: Rect2i, mode: int) -> void:
	# Native5BACC0 computes IntersectRect for each individual glyph/effect pass.
	var area := Rect2i(position, size).intersection(clip)
	if not area.has_area():
		return
	var delta := area.position - position
	var pixels := PackedByteArray()
	for y in range(area.size.y):
		var at: int = (delta.y + y) * stride + delta.x
		pixels.append_array(indices.slice(at, at + area.size.x))
	surface.blit_indexed(pixels, area.size.x, area.size, quads, area.position, mode, 0)

static func _style_escape(raw: PackedByteArray, start: int, default_style: int, current_style: int) -> Dictionary:
	# Exact bounded5BAA30 parse; terminal_offset points at the final opcode,
	# and5BB330 advances once more after applying its result.
	var cursor: int = start + 1
	var result: Dictionary = {"bounded": true, "value": 0xffffffff, "and_flags": false, "terminal_offset": cursor}
	if cursor >= raw.size():
		result["bounded"] = false
		return result
	var bracket: int = raw[cursor]
	cursor += 1
	result["terminal_offset"] = cursor
	if bracket != 91:
		return result
	var digits: int = 0
	var number: int = 0
	while cursor < raw.size():
		var byte: int = raw[cursor]
		result["terminal_offset"] = cursor
		if byte == 0 or byte == 10:
			result["bounded"] = byte != 0
			return result
		if byte in [109, 98, 115, 117]:
			if digits == 0:
				if byte == 98 or byte == 115:
					result["value"] = ((0xbfff if byte == 98 else 0xdfff) << 16) | current_style
					result["and_flags"] = true
				else:
					result["value"] = default_style
			elif _i32(number) >= 32 or byte == 117:
				result["value"] = default_style
			elif byte == 109:
				result["value"] = number
			else:
				result["value"] = (((number & 31) | (0x40 if byte == 98 else 0x20)) << 24) | current_style
			return result
		if byte < 48 or byte > 57:
			return result
		number = (number * 10 + byte - 48) & 0xffffffff
		digits += 1
		cursor += 1
		result["terminal_offset"] = cursor
		if digits == 10:
			return result
	result["bounded"] = false
	return result

static func _i16(value: int) -> int:
	var bits: int = value & 0xffff
	return bits - 0x10000 if bits >= 0x8000 else bits

static func _i32(value: int) -> int:
	var bits: int = value & 0xffffffff
	return bits - 0x100000000 if bits >= 0x80000000 else bits
