extends RefCounted
## Traditional Chinese PK single-officer exchange files.

const Encoding := preload("res://core/data/original_text_encoding.gd")
const Registry := preload("res://core/save/officer_registry.gd")
const VERSION := 0x39221211
const FILE_SIZE := 236
const ABILITIES := ["strength", "intelligence", "politics", "leadership"]
const PERSONAL_FIELDS := ["belief", "disposition", "honor", "ambition", "lifespan"]
const TEXT_FIELDS := {
	"surname": Vector2i(0x35, 5), "given_name": Vector2i(0x3a, 5), "courtesy": Vector2i(0x3f, 5),
	"reading": Vector2i(0x44, 11), "biography": Vector2i(0x4f, 152),
}


static func serialize(record: Dictionary) -> PackedByteArray:
	if not Registry.valid(record):
		return PackedByteArray()
	var bytes := PackedByteArray()
	bytes.resize(FILE_SIZE)
	bytes.encode_u32(0, VERSION)
	var data := bytes.slice(4)
	data.encode_u16(0, maxi(0, record.get("template", -1)))
	data.encode_u16(2, record["portrait"])
	data.encode_u16(4, record["parent"] & 65535)
	data.encode_u16(6, record["affinity_officer"] & 65535)
	for group in 9:
		data.encode_u16(8 + 2 * group, record["proficiency"][group])
		data[0x26 + group] = int((record["proficiency_talents"] & (8 << group)) != 0)
	data[0x1a] = record["birth_year"] - 130
	for ability in ABILITIES.size():
		data[0x1b + ability] = record[ABILITIES[ability]]
	data[0x1f] = int(record["female"])
	for field in PERSONAL_FIELDS.size():
		data[0x20 + field] = record[PERSONAL_FIELDS[field]]
	data[0x25] = 7
	for index in 6:
		data[0x2f + index] = (record["learned"] >> (8 * index)) & 255
	for field: String in TEXT_FIELDS:
		var encoded := Encoding.encode(record[field], field == "biography")
		for i in encoded.size():
			data[TEXT_FIELDS[field].x + i] = encoded[i]
	return bytes.slice(0, 4) + data


static func deserialize(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() != FILE_SIZE or bytes.decode_u32(0) != VERSION:
		return {}
	var data := bytes.slice(4)
	if data[0x25] >= 9 or data.decode_u32(0) == 0:
		return {}
	var record := {
		"portrait": data.decode_u16(2), "template": data.decode_u16(0) if data.decode_u16(0) in [664, 665] else -1,
		"parent": _relation(data.decode_u16(4)), "affinity_officer": _relation(data.decode_u16(6)),
		"birth_year": int(data[0x1a]) + 130, "female": data[0x1f] == 1, "belief": data[0x20],
		"disposition": data[0x21], "honor": data[0x22], "ambition": data[0x23], "lifespan": data[0x24],
		"proficiency": [], "proficiency_talents": 0, "learned": 0,
	}
	for ability in ABILITIES.size():
		record[ABILITIES[ability]] = data[0x1b + ability]
	for group in 9:
		record["proficiency"].append(data.decode_u16(8 + 2 * group))
		if data[0x26 + group] == 1:
			record["proficiency_talents"] |= 8 << group
	for index in 6:
		record["learned"] |= int(data[0x2f + index]) << (8 * index)
	record["learned"] &= (1 << 41) - 1
	for field: String in TEXT_FIELDS:
		var span: Vector2i = TEXT_FIELDS[field]
		var contents := data.slice(span.x, span.x + span.y)
		var value := Encoding.decode(contents)
		if contents[0] != 0 and value.is_empty():
			return {}
		record[field] = value
	return record if Registry.valid(record) else {}


static func _relation(id: int) -> int:
	return id if id < 850 else -1
