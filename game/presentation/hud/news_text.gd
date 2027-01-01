extends RefCounted
## Prepare the inline text in an execution-phase news entry. The two name
## colours in the message pool are remapped by the original news consumer.


static func glyphs(raw: PackedByteArray) -> Array[Dictionary]:
	raw = _normalize(raw)
	var output: Array[Dictionary] = []
	var x := 16
	var y := 0
	var cursor := 0
	var style := 7
	var flags := 0
	while cursor < raw.size() and raw[cursor] != 0:
		var byte := int(raw[cursor])
		if byte == 27:
			if cursor + 2 >= raw.size() or raw[cursor + 1] != 91:
				return []
			cursor += 2
			var digits := ""
			while cursor < raw.size() and raw[cursor] >= 48 and raw[cursor] <= 57:
				digits += char(raw[cursor])
				cursor += 1
			if cursor >= raw.size() or int(raw[cursor]) not in [98, 109, 115, 117]:
				return []
			var op := int(raw[cursor])
			var number := digits.to_int() if not digits.is_empty() else -1
			if op in [98, 115]:
				if number < 0:
					flags &= ~(0x4000 if op == 98 else 0x2000)
					flags &= ~0x20
				else:
					flags = ((number & 31) << 8) | (0x4000 if op == 98 else 0x2000) | 0x20
				flags = (flags | 0x40) if style != 7 else (flags & ~0x40)
			else:
				style = number if op == 109 and number >= 0 and number < 32 else 7
				flags = (0x40 if style != 7 else 0) | 0x20
		elif byte == 9:
			x += 1
		elif byte == 10:
			x = 0
			y += 12
		elif byte != 13:
			var length := 2 if byte >= 0xa1 and byte <= 0xfa else 1
			if cursor + length > raw.size() or (length == 2 and byte == 0xfa and raw[cursor + 1] >= 0xb0 and raw[cursor + 1] <= 0xfc):
				return []
			if byte != 32:
				output.append({"bytes": raw.slice(cursor, cursor + length), "position": Vector2i(x, y), "style": style, "flags": flags})
			x += 12 if length == 2 else 6
			cursor += length - 1
		cursor += 1
	return output


static func _normalize(raw: PackedByteArray) -> PackedByteArray:
	var output := PackedByteArray()
	var cursor := 0
	while cursor < raw.size() and raw[cursor] != 0 and output.size() <= 118:
		if raw[cursor] != 27:
			output.append(raw[cursor])
			cursor += 1
			continue
		if cursor + 2 >= raw.size():
			return PackedByteArray()
		output.append_array(raw.slice(cursor, cursor + 2))
		cursor += 2
		var number := 0
		var numbered := false
		while cursor < raw.size() and int(raw[cursor]) not in [98, 109, 115, 117]:
			number = (number * 10 + int(raw[cursor]) - 48) & 255
			numbered = true
			cursor += 1
		if cursor >= raw.size():
			return PackedByteArray()
		if numbered:
			number = 28 if number == 1 else (27 if number == 4 else number)
			if number % 100 >= 10:
				output.append((number % 100) / 10 + 48)
			output.append(number % 10 + 48)
		var op := int(raw[cursor])
		if op in [98, 115]:
			output.append_array(PackedByteArray([109, 27, 91]))
			if numbered:
				output.append(48)
		output.append(op)
		cursor += 1
	output.append(0)
	return output
