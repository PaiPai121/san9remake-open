extends RefCounted
## Convert new player text to codes with glyphs in the source font.

const CODES := "res://imported/fonts/user-text-codes.bin"
static var _codes: PackedByteArray


static func encode(text: String, multiline := false) -> PackedByteArray:
	var bytes := PackedByteArray()
	for index in text.length():
		var point := text.unicode_at(index)
		if point in range(32, 127) or (multiline and point == 10):
			bytes.append(point)
		else:
			_ensure_codes()
			var code := _lookup(point, 0, _codes.decode_u32(0))
			if code == 0:
				return PackedByteArray()
			bytes.append(code >> 8)
			bytes.append(code & 255)
	return bytes


static func decode(bytes: PackedByteArray) -> String:
	_ensure_codes()
	var begin := _codes.decode_u32(0)
	var count := (_codes.size() - 4) / 4 - begin
	var output := ""
	var index := 0
	while index < bytes.size():
		var code := int(bytes[index])
		index += 1
		if code == 0:
			break
		if code >= 0xa1 and code <= 0xfa and index < bytes.size():
			code = _lookup((code << 8) | int(bytes[index]), begin, count)
			index += 1
		if code == 0:
			return ""
		output += String.chr(code)
	return output


static func _ensure_codes() -> void:
	if _codes.is_empty():
		_codes = FileAccess.get_file_as_bytes(CODES)


static func _lookup(point: int, begin: int, count: int) -> int:
	var low := 0
	var high := count - 1
	while low <= high:
		var middle := (low + high) / 2
		var offset := 4 + (begin + middle) * 4
		var candidate := _codes.decode_u16(offset)
		if candidate == point:
			return _codes.decode_u16(offset + 2)
		if candidate < point:
			low = middle + 1
		else:
			high = middle - 1
	return 0
