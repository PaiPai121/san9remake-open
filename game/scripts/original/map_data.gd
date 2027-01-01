class_name San9MapData
extends RefCounted
## Original SAN9 PK map records and native static resource selection.
## Input: tools/decode_original_map.py --engine-output game/assets/original/map
## Evidence: docs/map-format-evidence.md. No rendering or invented overlay rules.

const DEFAULT_BUNDLE: String = "res://assets/original/map/map.bin"
const SOURCE_MAP_SHA256: String = "26dab106b716ffc1c9db7c04aebea99b1031532bba900865f81bfe41768c046d"
const RECORD_SIZE: int = 13
const LAND_GRAPHIC_BASE: int = 10006
const MASK_GRAPHIC_BASE: int = 10806
const LAND_PALETTE_BASE: int = 91

var width: int = 0
var height: int = 0
var record_count: int = 0
var metadata: Dictionary = {}

var _bytes: PackedByteArray
var _payload_offset: int = 0
var _land_offset: int = 0
var _cell_offsets: PackedInt32Array
var _cell_parts: PackedInt32Array
var _base_records: PackedInt32Array
var _palette_ids: PackedInt32Array
var _variable_terrains: PackedInt32Array


func load_bundle(path: String = DEFAULT_BUNDLE) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var data := file.get_buffer(file.get_length())
	file.close()
	if data.size() < 12 or data.slice(0, 8).get_string_from_ascii() != "SAN9MAP1":
		return ERR_FILE_UNRECOGNIZED
	var metadata_size := data.decode_u32(8)
	if 12 + metadata_size > data.size():
		return ERR_FILE_CORRUPT
	var parsed: Variant = JSON.parse_string(data.slice(12, 12 + metadata_size).get_string_from_utf8())
	if not parsed is Dictionary or int(parsed.get("format_version", 0)) != 1:
		return ERR_FILE_CORRUPT
	var source: Dictionary = parsed
	var payload_offset := 12 + metadata_size
	for block: Dictionary in source.blocks.values():
		var start := payload_offset + int(block.offset)
		var end := start + int(block.length)
		if start < payload_offset or end > data.size() or end < start:
			return ERR_FILE_CORRUPT
		if _sha256(data.slice(start, end)) != block.sha256:
			return ERR_FILE_CORRUPT
	var land: Dictionary = source.blocks.land
	if land.sha256 != SOURCE_MAP_SHA256:
		return ERR_FILE_CORRUPT
	var land_offset := payload_offset + int(land.offset)
	var count := data.decode_u32(land_offset)
	if int(land.length) != 8 + count * RECORD_SIZE or data.decode_u32(land_offset + 4) != 0:
		return ERR_FILE_CORRUPT
	_bytes = data
	metadata = source
	_payload_offset = payload_offset
	_land_offset = land_offset
	width = int(source.map_width)
	height = int(source.map_height)
	record_count = count
	_variable_terrains = PackedInt32Array(source.selection_tables.variable_terrains)
	_palette_ids.resize(1070)
	_palette_ids.fill(-1)
	var palettes := _block_offset("resource_palettes")
	for i in int(source.blocks.resource_palettes.count):
		var at := palettes + i * 8
		var graphic := _bytes.decode_u32(at)
		_palette_ids[graphic - 10000] = _bytes.decode_s32(at + 4)
	return _index_cells()


func contains_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func cell_part_indices(cell: Vector2i) -> PackedInt32Array:
	assert(contains_cell(cell))
	var index := cell.y * width + cell.x
	return _cell_parts.slice(_cell_offsets[index], _cell_offsets[index + 1])


func base_record_index(cell: Vector2i) -> int:
	assert(contains_cell(cell))
	return _base_records[cell.y * width + cell.x]


func source_record_bytes(index: int) -> PackedByteArray:
	assert(index >= 0 and index < record_count)
	var start := _land_offset + 8 + index * RECORD_SIZE
	return _bytes.slice(start, start + RECORD_SIZE)


func record(index: int) -> Dictionary:
	assert(index >= 0 and index < record_count)
	var at := _land_offset + 8 + index * RECORD_SIZE
	return {
		"index": index, "source_offset": 8 + index * RECORD_SIZE,
		"sort_key": _bytes.decode_u32(at),
		"map_x": int(_bytes[at + 4]), "map_y": int(_bytes[at + 5]),
		"level": int(_bytes[at + 6]), "part_slot": int(_bytes[at + 7]),
		"terrain_code": int(_bytes[at + 8]), "variant_bits": int(_bytes[at + 9]),
		"state_code": int(_bytes[at + 10]), "mask_mode": int(_bytes[at + 11]),
		"terminator": int(_bytes[at + 12]),
	}


func expanded_cache_record(index: int) -> PackedByteArray:
	#517EF0 constructor +517FF0 loader: original48-byte draw-record ABI.
	#Only this requested record is expanded; authoritative13-byte storage stays
	#in map.bin, including the source terminator that the native loader ignores.
	var source:=source_record_bytes(index)
	var raw:=PackedByteArray()
	raw.resize(0x30)
	raw.encode_u32(0x0c,source.decode_u32(0))
	for pair: Array in [[0,4],[4,5],[8,6],[0x10,7],[0x14,8],[0x18,9],[0x1c,10],[0x24,11]]:
		raw.encode_u32(int(pair[0]),int(source[int(pair[1])]))
	var point:=tile_center(Vector2i(int(source[4]),int(source[5])))
	raw.encode_s32(0x28,point.x)
	raw.encode_s32(0x2c,point.y)
	return raw


func tile_top_left(cell: Vector2i) -> Vector2i:
	# San9PK.exe 0x51C8C0; map projection before per-level/art adjustments.
	return Vector2i((width - cell.y + cell.x) * 32 - 32, (cell.x + cell.y) * 16)


func tile_center(cell: Vector2i) -> Vector2i:
	# 0x51C930 adds (32,16) to the preceding top-left result.
	return tile_top_left(cell) + Vector2i(32, 16)


func native_sort_key(terrain: int, level: int, variant: int, state: int) -> int:
	# 0x5193A0. Names of unresolved terrain/state enums are not inferred here.
	var tables: Dictionary = metadata.selection_tables
	var variant_term := 0
	if terrain in _variable_terrains:
		var bits := variant
		var bit_count := 0
		while bits > 0:
			bit_count += bits & 1
			bits >>= 1
		match bit_count:
			1, 3: variant_term = 4
			2: variant_term = 12 if variant == 5 or variant == 9 else 8
	var state_term := state
	if terrain in [9, 10, 15, 16]:
		state_term = [3, 1, 2, 0, 1, 2][state]
	return level * 272 + int(tables.terrain_remap[terrain]) * 16 + variant_term + state_term


func land_graphic_id(terrain: int, level: int, variant: int, state: int) -> int:
	# 0x5184E0: the variable-terrain level stride remains *9 at its top level.
	var tables: Dictionary = metadata.selection_tables
	var result := int(tables.land_bases[terrain])
	var low := int(tables.level_bounds[terrain][0])
	var high := int(tables.level_bounds[terrain][1])
	var stride := int(tables.strides[terrain])
	var direction := int(tables.state_offsets[state])
	var variant_offset := 0
	if terrain in _variable_terrains:
		stride *= 9
		if level != high:
			direction *= 9
			variant_offset = int(tables.variant_offsets[variant])
	if level >= low and level <= high:
		result += (level - low) * stride + direction + variant_offset
	return result


static func mask_graphic_id(variant: int, mode: int, slot: int) -> int:
	# 0x518F60 / 0x519020; base slot9 uses 0x519D20 with mode0.
	if slot == 9:
		mode = 0
	var mask_set := variant
	if variant == 0:
		if mode & 1:
			mask_set = 16
		elif mode & 2:
			mask_set = 17
	return MASK_GRAPHIC_BASE + mask_set * 9 + (0 if slot == 9 else slot)


func source_selection(index: int, season: int) -> Dictionary:
	assert(season >= 0 and season < 4)
	var part := record(index)
	var graphic := land_graphic_id(part.terrain_code, part.level, part.variant_bits, part.state_code)
	var palette := _palette_ids[graphic - 10000]
	var mask := mask_graphic_id(part.variant_bits, part.mask_mode, part.part_slot)
	return {
		"land_member": "San9 Tc/G_LLand.s9", "land_image_index": graphic - LAND_GRAPHIC_BASE,
		"global_graphic_id": graphic, "palette_id": palette,
		"palette_member": metadata.season_palette_members[season],
		"palette_index": palette - LAND_PALETTE_BASE,
		"mask_member": "San9 Tc/G_MASK.s9", "mask_image_index": mask - MASK_GRAPHIC_BASE,
		"mask_palette_member": "San9 Tc/P_MASK.s9", "mask_palette_index": 0,
	}


func record_draw_origin(index: int) -> Vector2i:
	# 0x51BF50. Uses the level of the base cell, not the neighboring material.
	var part := record(index)
	var cell := Vector2i(part.map_x, part.map_y)
	var slot := 0 if part.part_slot == 9 else int(part.part_slot)
	var variant := int(part.variant_bits)
	var at := _block_offset("draw_offsets") + (variant * 9 + slot) * 8
	var offset := Vector2i(_bytes.decode_s32(at), _bytes.decode_s32(at + 4))
	var baseline := _bytes.decode_s32(_block_offset("draw_y_baselines") + variant * 4)
	var base_level := int(record(base_record_index(cell)).level)
	return tile_center(cell) + offset - Vector2i(64, 54 + baseline + 10 * base_level)


func city_coordinates(ordinal: int) -> Vector2i:
	# Original scenario city record +44/+46, as read by native 0x43A8E0.
	assert(ordinal >= 0 and ordinal < int(metadata.blocks.city.count))
	var at := _block_offset("city") + ordinal * int(metadata.blocks.city.stride)
	return Vector2i(_bytes.decode_u16(at + 44), _bytes.decode_u16(at + 46))


func facility_coordinates(ordinal: int) -> Vector2i:
	# Empty original slots keep (65535,65535); never relocate them onto the map.
	assert(ordinal >= 0 and ordinal < int(metadata.blocks.bldg.count))
	var at := _block_offset("bldg") + ordinal * int(metadata.blocks.bldg.stride)
	return Vector2i(_bytes.decode_u16(at + 18), _bytes.decode_u16(at + 20))


func _block_offset(name: String) -> int:
	return _payload_offset + int(metadata.blocks[name].offset)


func _index_cells() -> Error:
	var counts := PackedInt32Array()
	counts.resize(width * height)
	_base_records.resize(width * height)
	_base_records.fill(-1)
	for index in record_count:
		var at := _land_offset + 8 + index * RECORD_SIZE
		var x := int(_bytes[at + 4])
		var y := int(_bytes[at + 5])
		var slot := int(_bytes[at + 7])
		if x >= width or y >= height or slot < 1 or slot > 9 or _bytes[at + 12] != 255:
			return ERR_FILE_CORRUPT
		var cell := y * width + x
		counts[cell] += 1
		if slot == 9:
			if _base_records[cell] != -1:
				return ERR_FILE_CORRUPT
			_base_records[cell] = index
	_cell_offsets.resize(width * height + 1)
	_cell_offsets[0] = 0
	for cell in width * height:
		if _base_records[cell] == -1:
			return ERR_FILE_CORRUPT
		_cell_offsets[cell + 1] = _cell_offsets[cell] + counts[cell]
	var cursors := _cell_offsets.duplicate()
	_cell_parts.resize(record_count)
	for index in record_count:
		var at := _land_offset + 8 + index * RECORD_SIZE
		var cell := int(_bytes[at + 5]) * width + int(_bytes[at + 4])
		_cell_parts[cursors[cell]] = index
		cursors[cell] += 1
	return OK


static func _sha256(data: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return context.finish().hex_encode()
