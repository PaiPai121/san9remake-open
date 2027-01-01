class_name San9GridData
extends RefCounted
## Original scenario squa records and directional field access.
## Read with scenario_data.get_chunk_bytes("squa"); no duplicate grid asset.
## These edge queries do not implement complete unit passability or path costs.
## Evidence: docs/grid-path-evidence.md; San9PK.exe 0x45C9B0 / 0x45CCA0.

const RECORD_SIZE: int = 14
const ORIGINAL_WIDTH: int = 200
const ORIGINAL_HEIGHT: int = 200
const ORIGINAL_SQUA_SHA256: String = "6bcc8afebac8a852a7d723acaae6515092d2f7bda62598153d545948bbdeeaab"
const DIRECTION_STEPS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
]
const TERRAIN_GROUPS: Array[int] = [0, 6, 1, 2, 1, 2, 3, 1, 2, 7, 4, 5, 7, 6, 6, 4, 4]
const TERRAIN_GROUP_LABELS: Array[String] = ["森", "土", "草", "濕地", "水域", "橋", "岩", "淺瀨"]

var width: int = 0
var height: int = 0
var record_count: int = 0
var source_payload_sha256: String = ""
var _bytes: PackedByteArray


func load_squa(data: PackedByteArray, map_width: int = ORIGINAL_WIDTH, map_height: int = ORIGINAL_HEIGHT) -> Error:
	if map_width != ORIGINAL_WIDTH or map_height != ORIGINAL_HEIGHT or data.size() != map_width * map_height * RECORD_SIZE:
		return ERR_FILE_CORRUPT
	var count := map_width * map_height
	for index in count:
		if data.decode_u16(index * RECORD_SIZE) != index:
			return ERR_FILE_CORRUPT
	_bytes = data
	width = map_width
	height = map_height
	record_count = count
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(data)
	source_payload_sha256 = digest.finish().hex_encode()
	return OK


func contains_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func cell_index(cell: Vector2i) -> int:
	# 0x453280: y*global_width+x, then 0x453260 indexes the 0x38-byte object.
	assert(contains_cell(cell))
	return cell.y * width + cell.x


func cell_coordinates(index: int) -> Vector2i:
	# 0x45C910 uses identity/global_width to recover remainder and quotient.
	assert(index >= 0 and index < record_count)
	return Vector2i(index % width, index / width)


func source_record_bytes(index: int) -> PackedByteArray:
	assert(index >= 0 and index < record_count)
	return _bytes.slice(index * RECORD_SIZE, (index + 1) * RECORD_SIZE)


func record(index: int) -> Dictionary:
	assert(index >= 0 and index < record_count)
	var at := index * RECORD_SIZE
	var region := _bytes.decode_u16(at + 4)
	return {
		"identity_index": _bytes.decode_u16(at), "source_chunk_offset": at,
		"flags_raw": _bytes.decode_u16(at + 2),
		"region_building_index": -1 if region == 65535 else region,
		# Native +6 compares the zero-extended byte with 0xFFFF, leaving 0xFF as255.
		"unknown_byte_6": int(_bytes[at + 6]),
		"render_part_flags": int(_bytes[at + 7]),
		"level": _native_byte_or_minus_one(_bytes[at + 8]),
		"terrain_code": _native_byte_or_minus_one(_bytes[at + 9]),
		"variant_bits": _native_byte_or_minus_one(_bytes[at + 10]),
		"state_code": _native_byte_or_minus_one(_bytes[at + 11]),
		"bridge_code": 0 if _bytes[at + 12] == 255 else int(_bytes[at + 12]),
		"edge_layers_raw": int(_bytes[at + 13]),
	}


func directional_flag(index: int, direction: int) -> bool:
	# 0x45CCA0 / 0x45CB10: the first direction bit is bit1, not bit0.
	if direction < 0 or direction >= 8:
		return false
	return (_bytes.decode_u16(index * RECORD_SIZE + 2) & (2 << direction)) != 0


func any_directional_flags(index: int) -> bool:
	# 0x45CCF0.
	return (_bytes.decode_u16(index * RECORD_SIZE + 2) & 0x1fe) != 0


func all_directional_flags(index: int) -> bool:
	# 0x45CCD0 extracts mask0x1FE then compares with0xFF.
	return (_bytes.decode_u16(index * RECORD_SIZE + 2) & 0x1fe) == 0x1fe


func edge_layer_low(index: int, direction: int) -> bool:
	# 0x45CE30; named by its source bit location, not an inferred road enum.
	if direction < 0 or direction >= 4:
		return false
	return (_bytes[index * RECORD_SIZE + 13] & (1 << direction)) != 0


func edge_layer_high(index: int, direction: int) -> bool:
	# 0x45CE00.
	if direction < 0 or direction >= 4:
		return false
	return (_bytes[index * RECORD_SIZE + 13] & (16 << direction)) != 0


func terrain_group(index: int) -> int:
	return terrain_group_for_code(int(_bytes[index * RECORD_SIZE + 9]))


static func terrain_group_for_code(terrain: int) -> int:
	# 0x45C820: unsigned comparison also sends negative codes to group2.
	return TERRAIN_GROUPS[terrain] if terrain >= 0 and terrain <= 16 else 2


func terrain_group_label(index: int) -> String:
	# 0x5682F0 -> original CP950 string pointers at0x66ABEC.
	return TERRAIN_GROUP_LABELS[terrain_group(index)]


func unflagged_cardinal_neighbors(index: int) -> PackedInt32Array:
	# The source-edge and bounds part of0x476AF0, in original E/S/W/N order.
	# That caller also filters target objects; this method does not claim a full move.
	var cell := cell_coordinates(index)
	var result := PackedInt32Array()
	for direction in [2, 4, 6, 0]:
		if directional_flag(index, direction):
			continue
		var adjacent: Vector2i = cell + DIRECTION_STEPS[direction]
		if contains_cell(adjacent):
			result.append(cell_index(adjacent))
	return result


func native_path_duration(indices: PackedInt32Array, land_speed: int, water_speed: int) -> int:
	# 0x44A4C0. Consume the caller's path list as supplied: no implicit endpoint trim.
	# Speeds come from the original caller; this method assigns no movement values.
	assert(land_speed > 0 and water_speed > 0)
	var land_count := 0
	var water_count := 0
	for index in indices:
		if terrain_group(index) == 4:
			water_count += 1
		else:
			land_count += 1
	return (land_count * 10 + land_speed - 1) / land_speed + (water_count * 10 + water_speed - 1) / water_speed


static func adjacent_cells(a: Vector2i, b: Vector2i) -> bool:
	# 0x45CD70 tests the two differences independently and excludes the same cell.
	var delta := (a - b).abs()
	return delta.x <= 1 and delta.y <= 1 and delta.x + delta.y > 0


static func _native_byte_or_minus_one(value: int) -> int:
	return -1 if value == 255 else value
