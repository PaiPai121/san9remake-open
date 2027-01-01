class_name San9TextData
extends RefCounted
## Original PK positive M_MsgPK / negative M_RtdnPK bytes, no Unicode substitute.
## 565F60 -> 565EB0 -> 565BF0/5653B0/5654A0; dynamic VM branches stay explicit.
const DEFAULT_RULES := "res://assets/original/fonts/text-rules.json"
var metadata: Dictionary = {}
var last_error: String = ""
var _pools: Dictionary = {}

func load_bundle(path: String = DEFAULT_RULES) -> Error:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("format_version", 0)) != 1:
		return ERR_FILE_UNRECOGNIZED
	var opened: Dictionary = {}
	for domain: String in ["pk_msg", "pk_rtdn"]:
		var info: Dictionary = parsed["message_pools"][domain]
		var file := FileAccess.open(path.get_base_dir().path_join(str(info["file"])), FileAccess.READ)
		if file == null:
			return FileAccess.get_open_error()
		if file.get_length() != int(info["bytes"]):
			return ERR_FILE_CORRUPT
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		while file.get_position() < file.get_length():
			hash.update(file.get_buffer(mini(65536, file.get_length() - file.get_position())))
		if hash.finish().hex_encode() != str(info["sha256"]):
			return ERR_FILE_CORRUPT
		file.seek(0)
		var count := file.get_16()
		if count != int(info["count"]):
			return ERR_FILE_CORRUPT
		opened[domain] = {"file": file, "offsets": file.get_buffer(count * 4), "source": info}
	metadata = parsed
	_pools = opened
	return OK

func source_message(message_id: int) -> Dictionary:
	#566ED0 sign→432950/432960.4341C0 binds97C=M_MsgPK,980=M_RtdnPK.
	#565F60 applies low16 index after the sign selector; no ordinary fallback.
	var domain: String = "pk_rtdn" if (message_id & 0x80000000) != 0 else "pk_msg"
	var index: int = message_id & 65535
	var pool: Dictionary = _pools[domain]
	var info: Dictionary = pool["source"]
	var offsets: PackedByteArray = pool["offsets"]
	var file: FileAccess = pool["file"]
	assert(index < int(info["count"]))
	var start := offsets.decode_u32(index * 4)
	var end: int = offsets.decode_u32((index + 1) * 4) if index + 1 < int(info["count"]) else int(file.get_length())
	file.seek(start)
	var raw := file.get_buffer(end - start)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	return {"index": index, "requested_message_id": message_id, "domain": domain,
		"raw": raw, "decoded_source_offset": start, "record_sha256": hash.finish().hex_encode(),
		"source": info, "container": info["source_member"]}

func literal_message(index: int) -> Dictionary:
	var source := source_message(index)
	var result := expand_literal(source["raw"])
	result["source_message"] = source
	return result

static func expand_literal(raw: PackedByteArray) -> Dictionary:
	# Native output buffer is1200 bytes, capacity1198, with a separate counter.
	# The initial return stack isFFFF;050505 pops it and terminates expansion.
	var buffer := PackedByteArray()
	buffer.resize(1200)
	buffer.fill(0)
	var cursor: int = 0
	var count: int = 0
	var iterations: int = 0
	var terminated: bool = false
	var capacity_stop: bool = false
	var error: String = ""
	while cursor < raw.size() and iterations < 9999:
		var first: int = raw[cursor]
		cursor += 1
		if first == 5:
			if cursor + 1 < raw.size() and raw[cursor] == 5 and raw[cursor + 1] == 5:
				cursor += 2
				terminated = true
			else:
				error = "Dynamic or malformed05 message opcode remains unresolved"
			break
		if first == 1 or first == 2 or first == 0x1a or first == 0x1b:
			error = "Dynamic message opcode remains unresolved: " + str(first)
			break
		var copied := PackedByteArray()
		if first >= 32:
			copied.append(first)
			if first >= 0xa1 and first <= 0xfa:
				if cursor >= raw.size():
					error = "Truncated original double-byte literal"
					break
				copied.append(raw[cursor])
				cursor += 1
		elif first == 8 or first == 9 or first == 10:
			copied.append(first)
		# Other low control bytes use565BF0's default branch and write nothing.
		for byte in copied:
			if count < 1198:
				buffer[count] = byte
			else:
				capacity_stop = true
			count += 1
		if capacity_stop:
			break
		iterations += 1
	if not terminated and not capacity_stop and error.is_empty():
		error = "Missing native050505 return/end token"
	if count < 1198:
		buffer[count] = 0
	count += 1
	var zero := buffer.find(0)
	var display := buffer.slice(0, zero + 1)
	return {"raw": raw, "display_bytes": display, "native_output_count": count, "source_cursor": cursor,
		"trailing_bytes": raw.slice(cursor), "terminated": terminated, "capacity_stop": capacity_stop,
		"resolved": error.is_empty() and (terminated or capacity_stop), "error": error,
		"native_entry": "San9PK.exe565EB0", "unicode_conversion": false}
