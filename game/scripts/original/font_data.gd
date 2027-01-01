class_name San9FontData
extends RefCounted
## Original F_Font4bpp glyph slots and actual P_Font CLUT; no fallback font.
## Raw source codes are authoritative, including CP950-unmapped FA40..FA45.
## Evidence: docs/font-format-evidence.md / original-rendering-evidence.md.
## This data layer does not infer full text layout, control05 or icon rendering.

const DEFAULT_INDEX := "res://assets/original/fonts/index.json"
const FONT_SHA256 := "4199daa91b2bad12c6f2b660f73b9f1e5a7040f75b589c8b06311269d54effad"
const PALETTE_SHA256 := "591d3a9c1b1e2c72c2c69850d8e2ffb6d27c6813290c6b69f54e027b8fe27e64"
var glyph_cache_limit: int = 256
var metadata: Dictionary = {}
var last_error: String = ""
var _file: FileAccess
var _codes: PackedByteArray
var _groups: Dictionary = {}
var _palette: PackedByteArray
var _styles: Array[PackedByteArray] = []
var _glyph_cache: Dictionary = {}
var _glyph_order: Array[String] = []


func load_bundle(index_path: String = DEFAULT_INDEX) -> Error:
	clear_cache()
	metadata.clear()
	_groups.clear()
	_styles.clear()
	_codes.clear()
	_file = null
	last_error = ""
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(index_path))
	if not parsed is Dictionary or int(parsed.get("format_version", 0)) != 1:
		return _fail("Expected original font index version1", ERR_FILE_UNRECOGNIZED)
	var source := FileAccess.open(index_path.get_base_dir().path_join(str(parsed["bundle"])), FileAccess.READ)
	if source == null:
		return _fail("Cannot open original font bundle", FileAccess.get_open_error())
	if source.get_length() != int(parsed["bundle_bytes"]):
		return _fail("Original font bundle length differs", ERR_FILE_CORRUPT)
	metadata = parsed
	_file = source
	# Verify the authoritative bitmap source by streaming11MB, not retaining it.
	if _source_hash("F_Font.s9") != FONT_SHA256 or str(metadata["members"]["F_Font.s9"]["source_sha256"]) != FONT_SHA256:
		return _fail("Original F_Font bytes differ", ERR_FILE_CORRUPT)
	_palette = _read_range("P_Font.s9", 0, 2048)
	if _sha256(_palette) != PALETTE_SHA256:
		return _fail("Original P_Font bytes differ", ERR_FILE_CORRUPT)
	_codes = _read_range("F_Font.s9", 4, 46080)
	if _sha256(_codes) != str(metadata["code_table"]["sha256"]):
		return _fail("Original font code table differs", ERR_FILE_CORRUPT)
	for group: Dictionary in metadata["groups"]:
		_groups[str(int(group["height"])) + ":" + str(group["family"])] = group
	for style in range(32):
		var quads := PackedByteArray()
		quads.resize(64)
		for i in range(16):
			var logical: int = style * 16 + i
			var source_index: int = (logical / 32) * 32 + int(metadata["palette_permutation"]["order"][logical % 32])
			for lane in range(4):
				quads[i * 4 + lane] = _palette[source_index * 4 + lane]
			# Native0x5BB220..237: non-first all-black RGB gets byte2=1.
			if i > 0 and int(quads[i * 4]) + int(quads[i * 4 + 1]) + int(quads[i * 4 + 2]) == 0:
				quads[i * 4 + 2] = 1
		_styles.append(quads)
	return OK


func glyph_info(original_code: int, height: int) -> Dictionary:
	var family := "single-byte" if original_code <= 255 else "double-byte"
	var group_key := str(height) + ":" + family
	if not _groups.has(group_key):
		return {}
	var ordinal := original_code if family == "single-byte" else _double_ordinal(original_code)
	if ordinal < 0 or original_code < 0:
		return {}
	var group: Dictionary = _groups[group_key]
	var start: int = int(group["start"]) + ordinal * int(group["glyph_bytes"])
	return {"original_code": original_code, "ordinal": ordinal, "family": family,
		"width": int(group["width"]), "height": height, "packed_bytes": int(group["glyph_bytes"]),
		"source_member": "San9 Tc/F_Font.s9", "source_sha256": FONT_SHA256,
		"source_offset": start, "pixel_order": "low-nibble-left, high-nibble-right; stored rows",
		"is_special_icon_code": original_code >= 0xfab0 and original_code <= 0xfafc,
		"layout_verified": false}


func read_glyph(original_code: int, height: int) -> Dictionary:
	var key := str(original_code) + ":" + str(height)
	if _glyph_cache.has(key):
		_glyph_order.erase(key)
		_glyph_order.append(key)
		return _glyph_cache[key].duplicate()
	var info := glyph_info(original_code, height)
	if info.is_empty():
		_fail("Original code/size has no verified glyph slot", ERR_INVALID_PARAMETER)
		return {}
	var packed := _read_range("F_Font.s9", int(info["source_offset"]), int(info["packed_bytes"]))
	var indices := PackedByteArray()
	indices.resize(packed.size() * 2)
	for i in range(packed.size()):
		indices[i * 2] = packed[i] & 15
		indices[i * 2 + 1] = packed[i] >> 4
	info["packed_sha256"] = _sha256(packed)
	info["indices"] = indices
	if glyph_cache_limit > 0:
		while _glyph_order.size() >= glyph_cache_limit:
			_glyph_cache.erase(_glyph_order.pop_front())
		_glyph_order.append(key)
		_glyph_cache[key] = info
	return info.duplicate()


func style_quads(style: int) -> PackedByteArray:
	# Native style low5bits selects16 entries, after original32-entry permutation.
	return _styles[style & 31]

func glyph_square(original_code: int, height: int, underline: bool) -> Dictionary:
	# Native5BA730 zero-fills the right half of a single-byte cache cell.
	# Native5BAF10..3C expands a square and, when flagged, sets its last row14.
	var glyph := read_glyph(original_code, height)
	if glyph.is_empty():
		return {}
	var source: PackedByteArray = glyph["indices"]
	var source_width: int = glyph["width"]
	var square := PackedByteArray()
	square.resize(height * height)
	square.fill(0)
	for y in range(height):
		for x in range(source_width):
			square[y * height + x] = source[y * source_width + x]
	if underline:
		for x in range(height):
			square[(height - 1) * height + x] = 14
	glyph["source_width"] = source_width
	glyph["width"] = height
	glyph["indices"] = square
	glyph["underline"] = underline
	return glyph

func outline_quads(style: int) -> PackedByteArray:
	# Native5BB0D2: outline-pass CLUT alpha is the original alpha shifted2.
	var quads := style_quads(style).duplicate()
	for i in range(16):
		quads[i * 4 + 3] >>= 2
	return quads


func style_provenance(style: int) -> Dictionary:
	var offsets: Array[int] = []
	for i in range(16):
		var logical: int = (style & 31) * 16 + i
		offsets.append(((logical / 32) * 32 + int(metadata["palette_permutation"]["order"][logical % 32])) * 4)
	return {"source_member": "San9 Tc/P_Font.s9", "source_sha256": PALETTE_SHA256,
		"style": style & 31, "source_quad_offsets": offsets,
		"permutation_source": metadata["palette_permutation"],
		"copy_rule": "Native5BB1E0; non-first RGB000000 gets byte2=1",
		"draw_rule": "Native5BAB80 -> KOEIGrpX PaletteAlpha(key0); keep MMX/scalar distinction"}


static func tokenize_bytes(raw: PackedByteArray) -> Dictionary:
	# Native5BA7F0 lead-byte range A1..FA and5BAB60 specialFAB0..FAFC.
	# Control bytes are retained, including05; no guessed message cleanup.
	var tokens: Array[Dictionary] = []
	var controls: Array[int] = []
	var offset: int = 0
	var error: String = ""
	while offset < raw.size():
		var first: int = raw[offset]
		var length: int = 1
		var code: int = first
		var kind: String = "glyph"
		if first >= 0xa1 and first <= 0xfa:
			if offset + 1 >= raw.size():
				tokens.append({"kind": "truncated-double-byte", "byte_offset": offset, "byte_length": 1, "original_code": first})
				offset += 1
				error = "Original double-byte lead has no following byte"
				break
			length = 2
			code = (first << 8) | int(raw[offset + 1])
			if code >= 0xfab0 and code <= 0xfafc:
				kind = "special-icon"
		elif first < 32 or first == 127:
			kind = "terminator" if first == 0 else "control-unresolved"
			if first != 0:
				controls.append(offset)
		tokens.append({"kind": kind, "byte_offset": offset, "byte_length": length, "original_code": code})
		offset += length
		if first == 0:
			break
	return {"raw": raw, "tokens": tokens, "consumed_bytes": offset,
		"trailing_bytes": raw.slice(offset), "unresolved_control_offsets": controls, "error": error}


func cached_glyph_count() -> int:
	return _glyph_cache.size()


func clear_cache() -> void:
	_glyph_cache.clear()
	_glyph_order.clear()


func _double_ordinal(code: int) -> int:
	# The source table is actually contiguousA100..FAFF. Binary lookup retains
	# the native original-code contract without introducing a Unicode mapping.
	var low: int = 0
	var high: int = int(metadata["code_table"]["count"]) - 1
	while low <= high:
		var middle: int = (low + high) / 2
		var candidate: int = _codes.decode_u16(middle * 2)
		if candidate == code:
			return middle
		if candidate < code:
			low = middle + 1
		else:
			high = middle - 1
	return -1


func _read_range(member_name: String, offset: int, length: int) -> PackedByteArray:
	var entry: Dictionary = metadata["members"][member_name]
	assert(offset >= 0 and length >= 0 and offset + length <= int(entry["length"]))
	_file.seek(int(entry["offset"]) + offset)
	return _file.get_buffer(length)


func _source_hash(member_name: String) -> String:
	var entry: Dictionary = metadata["members"][member_name]
	_file.seek(int(entry["offset"]))
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	var remaining: int = int(entry["length"])
	while remaining > 0:
		var bytes := _file.get_buffer(mini(65536, remaining))
		if bytes.is_empty():
			return ""
		context.update(bytes)
		remaining -= bytes.size()
	return context.finish().hex_encode()


static func _sha256(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()


func _fail(message: String, error: Error) -> Error:
	last_error = message
	return error
