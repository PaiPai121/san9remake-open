class_name San9BitmapData
extends RefCounted
## Original indexed art, read by record from a single source-byte bundle.
## pack_original_art.py preserves each member byte-for-byte; no PNG/atlas copy.
## Evidence: docs/art-format-evidence.md and original-rendering-evidence.md.
## No implicit palette pairing, key, alpha, frame division or animation timing.

const DEFAULT_INDEX := "res://assets/original/art/index.json"
var cache_budget_bytes: int = 16 * 1024 * 1024
var metadata: Dictionary = {}
var last_error: String = ""
var _file: FileAccess
var _cache: Dictionary = {}
var _cache_order: Array[String] = []
var _cached_bytes: int = 0


func load_bundle(index_path: String = DEFAULT_INDEX) -> Error:
	clear_cache()
	metadata.clear()
	_file = null
	last_error = ""
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(index_path))
	if not parsed is Dictionary or int(parsed.get("format_version", 0)) != 1:
		return _fail("Expected original art index version1", ERR_FILE_UNRECOGNIZED)
	var bundle: String = index_path.get_base_dir().path_join(str(parsed["bundle"]))
	var source := FileAccess.open(bundle, FileAccess.READ)
	if source == null:
		return _fail("Cannot open original art bundle", FileAccess.get_open_error())
	if source.get_length() != int(parsed["bundle_bytes"]):
		return _fail("Original art bundle length differs", ERR_FILE_CORRUPT)
	for entry: Dictionary in parsed["members"].values():
		var start := int(entry["offset"])
		var length := int(entry["length"])
		if start < 0 or length <= 0 or start + length > source.get_length():
			return _fail("Original art member crosses bundle boundary", ERR_FILE_CORRUPT)
	metadata = parsed
	_file = source
	return OK


func member_names() -> Array:
	return metadata["members"].keys()


func image_count(member_name: String) -> int:
	return metadata["members"][member_name]["images"].size()


func palette_count(member_name: String) -> int:
	return metadata["members"][member_name]["palettes"].size()


func image_info(member_name: String, index: int) -> Dictionary:
	var member: Dictionary = metadata["members"][member_name]
	var row: Array = member["images"][index]
	return {"member": member_name, "image_index": index,
		"source_member": member["source_member"], "source_sha256": member["source_sha256"],
		"source_record_offset": int(row[0]), "stride": int(row[1]),
		"width": int(row[2]), "height": int(row[3]), "record_sha256": str(row[4]),
		"bundle_offset": int(member["offset"]) + int(row[0]),
		"source_pixels_offset": int(row[0]) + 16,
		"conversion": "Original8-bit indices, including stored row padding; rows preserved",
		"runtime_semantics": member["runtime_semantics"].duplicate()}


func read_indexed_image(member_name: String, index: int) -> Dictionary:
	var info := image_info(member_name, index)
	var key := member_name + ":image:" + str(index)
	var pixels := _cached(key)
	if pixels.is_empty():
		var length: int = 16 + int(info["stride"]) * int(info["height"])
		var raw := _read_range(member_name, int(info["source_record_offset"]), length)
		if raw.size() != length or _sha256(raw) != str(info["record_sha256"]):
			_fail("Original image record bytes differ: " + key, ERR_FILE_CORRUPT)
			return {}
		# Header contract is record_length,stride,width,height, all little-endian.
		if raw.decode_u32(0) != length or raw.decode_u32(4) != int(info["stride"]) or raw.decode_u32(8) != int(info["width"]) or raw.decode_u32(12) != int(info["height"]):
			_fail("Original image record header differs: " + key, ERR_FILE_CORRUPT)
			return {}
		pixels = raw.slice(16)
		_remember(key, pixels)
	info["pixels"] = pixels
	return info


func palette_info(member_name: String, index: int) -> Dictionary:
	var member: Dictionary = metadata["members"][member_name]
	var row: Array = member["palettes"][index]
	return {"member": member_name, "palette_index": index,
		"source_member": member["source_member"], "source_sha256": member["source_sha256"],
		"source_offset": int(row[0]), "source_quads_offset": int(row[0]) + 40,
		"block_sha256": str(row[1]), "quad_layout": "source R,G,B,A; interpret with original draw mode"}


func palette_quads(member_name: String, index: int) -> PackedByteArray:
	var key := member_name + ":palette:" + str(index)
	var quads := _cached(key)
	if not quads.is_empty():
		return quads
	var info := palette_info(member_name, index)
	var raw := _read_range(member_name, int(info["source_offset"]), 1064)
	if raw.size() != 1064 or _sha256(raw) != str(info["block_sha256"]):
		_fail("Original palette bytes differ: " + key, ERR_FILE_CORRUPT)
		return PackedByteArray()
	if raw.decode_u32(0) != 40 or raw.decode_u16(12) != 1 or raw.decode_u16(14) != 8:
		_fail("Original palette header differs: " + key, ERR_FILE_CORRUPT)
		return PackedByteArray()
	quads = raw.slice(40)
	_remember(key, quads)
	return quads


func resource_ref(graphic_id: int) -> Dictionary:
	# Only the native descriptor mappings explicitly recovered in the index.
	# Other libraries, including seasonal Land, require caller-supplied provenance.
	# Native5BDBF0/5BDD50 use low16 bits for a negative encoded request.
	# Preserve that request; this data layer does not infer its frame crop.
	var source_id: int = (graphic_id & 0xffff) if (graphic_id & 0x80000000) != 0 else graphic_id
	var key := str(source_id)
	if not metadata["bindings"].has(key):
		return {}
	var row: Array = metadata["bindings"][key]
	return {"graphic_id": source_id, "requested_graphic_id": graphic_id, "member": str(row[0]), "image_index": int(row[1]),
		"palette_id": int(row[2]), "palette_index": int(row[3]), "descriptor_u32": int(row[4]),
		"descriptor_va": str(row[5]), "descriptor_file_offset": int(row[6])}


func read_original_member(member_name: String) -> PackedByteArray:
	# Explicit whole-member access for the three retained original BMPs or audit.
	# Regular indexed-image access never reads a full large member into memory.
	var member: Dictionary = metadata["members"][member_name]
	var raw := _read_range(member_name, 0, int(member["length"]))
	if _sha256(raw) != str(member["source_sha256"]):
		_fail("Original member bytes differ: " + member_name, ERR_FILE_CORRUPT)
		return PackedByteArray()
	return raw


func cache_bytes() -> int:
	return _cached_bytes


func clear_cache() -> void:
	_cache.clear()
	_cache_order.clear()
	_cached_bytes = 0


func _read_range(member_name: String, offset: int, length: int) -> PackedByteArray:
	var member: Dictionary = metadata["members"][member_name]
	assert(offset >= 0 and length >= 0 and offset + length <= int(member["length"]))
	_file.seek(int(member["offset"]) + offset)
	return _file.get_buffer(length)


func _cached(key: String) -> PackedByteArray:
	if not _cache.has(key):
		return PackedByteArray()
	_cache_order.erase(key)
	_cache_order.append(key)
	return _cache[key]


func _remember(key: String, bytes: PackedByteArray) -> void:
	if bytes.size() > cache_budget_bytes:
		return
	while _cached_bytes + bytes.size() > cache_budget_bytes and not _cache_order.is_empty():
		var oldest: String = _cache_order.pop_front()
		_cached_bytes -= _cache[oldest].size()
		_cache.erase(oldest)
	_cache[key] = bytes
	_cache_order.append(key)
	_cached_bytes += bytes.size()


static func _sha256(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()


func _fail(message: String, error: Error) -> Error:
	last_error = message
	return error
