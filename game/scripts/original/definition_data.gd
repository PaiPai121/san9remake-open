class_name San9DefinitionData
extends RefCounted
## Actual kans14/shak18/hiho38/fbld28 definitions and original PK name bytes.
## Unresolved fields retain offsets/raw names; names stay PK message references.
const Calc = preload("res://scripts/original/san_calc.gd")
const Text = preload("res://scripts/original/text_data.gd")
const TACTIC_DEFAULT_PATH: String = "res://assets/original/entities/tactic-default.json"
const Membership = preload("res://scripts/original/person_membership.gd")
var titles: Array[Dictionary] = []
var ranks: Array[Dictionary] = []
var tactics: Array[Dictionary] = []
var building_types: Array[Dictionary] = []
const BUILDING_CLASSES: Array[int] = [0,1,2,2,2,2,3,4,5,6,7,7,8,8,9,9,10]
var last_error: String = ""

func load_scenario(scenario: RefCounted) -> Error:
	last_error=""
	var kans: PackedByteArray = scenario.get_chunk_bytes("kans")
	var shak: PackedByteArray = scenario.get_chunk_bytes("shak")
	if kans.size() != 9 * 14 or shak.size() != 77 * 18:
		return ERR_FILE_CORRUPT
	titles.clear()
	ranks.clear()
	for ordinal in 9:
		var raw := kans.slice(ordinal * 14, (ordinal + 1) * 14)
		titles.append({"ordinal":ordinal, "source_chunk":"kans", "source_raw":raw,
			"source_offset":int(scenario.chunks["kans"]["data_offset"]) + ordinal * 14,
			#4493D8 stores firstu32 at runtime+34; no scale or clamp.
			"soldier_limit":Calc.i32(raw.decode_u32(0)), "identity_raw":raw.decode_u16(4),
			"native_field_24":raw.decode_u16(6), "native_field_28":raw.decode_u16(8),
			"native_field_30":raw.decode_u16(10), "native_field_2c":raw.decode_u16(12),
			"name_message_id":1652 + 2 * ordinal, "reading_message_id":1653 + 2 * ordinal})
	for ordinal in 77:
		var raw := shak.slice(ordinal * 18, (ordinal + 1) * 18)
		var title_index := int(raw.decode_u16(10))
		ranks.append({"ordinal":ordinal, "source_chunk":"shak", "source_raw":raw,
			"source_offset":int(scenario.chunks["shak"]["data_offset"]) + ordinal * 18,
			#45C448 stores firstu32 at runtime+34; loopordinal becomes nativeID.
			"soldier_limit":Calc.i32(raw.decode_u32(0)), "identity_raw":raw.decode_u16(4),
			"native_field_28":raw.decode_u16(6), "native_field_2c":raw.decode_u16(8),
			"title_index":title_index if title_index < 9 else -1,
			"native_field_30":raw.decode_u16(12), "native_field_38":raw.decode_u16(14),
			"native_field_3c":raw.decode_u16(16),
			"name_message_id":5065 + 2 * ordinal, "reading_message_id":5066 + 2 * ordinal})
	var error:=_load_building_types(scenario)
	return _load_tactics(scenario) if error==OK else error

func _load_building_types(scenario: RefCounted) -> Error:
	#453FC4→43D220:17fbld records of28 bytes, native type12/stride50.
	#567C60 is tag12/base03BF/stride1. This loader has ONE name at+10;
	#it has no reading field or second text binding.567CE0/D00 are Items.
	var compact: PackedByteArray=scenario.get_chunk_bytes("fbld")
	if compact.size()!=17*28:
		last_error="Original fbld length differs"
		return ERR_FILE_CORRUPT
	var text:=Text.new()
	var error:=text.load_bundle()
	if error!=OK:return error
	var loaded: Array[Dictionary]=[]
	for ordinal in 17:
		var raw:=compact.slice(ordinal*28,(ordinal+1)*28)
		var literal:=text.literal_message(0x3bf+ordinal)
		if not bool(literal["resolved"]):
			last_error="Original BuildingType name literal unresolved"
			return ERR_UNAVAILABLE
		var output: PackedByteArray=literal["display_bytes"]
		var end:=output.find(0)
		if end<0 or end>=8:
			last_error="Original BuildingType+10 name exceeds native field"
			return ERR_FILE_CORRUPT
		var tactic_index:=int(raw.decode_u16(20))
		var record: Dictionary={"ordinal":ordinal,"object_ref":0xc0000+ordinal,"identity_type_code":12,"identity_index":ordinal,
			"source_chunk":"fbld","source_raw":raw,"source_offset":int(scenario.chunks["fbld"]["data_offset"])+ordinal*28,
			"source_member":str(scenario.source_metadata["source_member"]),"source_sha256":str(scenario.source_metadata["sha256"]),
			"identity_raw":int(raw.decode_u16(0)),"class_code":BUILDING_CLASSES[ordinal],
			"name_message_id":0x3bf+ordinal,"name_bytes":output.slice(0,end),"has_native_reading_field":false,
			#453720 validates0..40 before mapping the actual Tactic object.
			"native_tactic_ref_40":0xa0000+tactic_index if tactic_index<41 else -1,
			#447560 copies all six bytes into CFlag+4, not a u32 truncation.
			"native_flags_48":raw.slice(22,28)}
		for pair: Array in [[0x18,2],[0x1c,4],[0x20,6],[0x24,8],[0x28,10],[0x38,12],[0x3c,14],[0x30,16],[0x34,18]]:
			record["native_field_%x"%int(pair[0])]=int(raw.decode_u16(int(pair[1])))
		loaded.append(record)
	building_types=loaded
	return OK

func person_soldier_limit(person: Dictionary, canonical_force_title_index: int) -> int:
	#44D700: ruler uses canonicalforce's title; others use personal rank.
	#The caller must resolve44DE80/441260, not substitute a guessed faction.
	if int(person["status_code"]) == 0:
		return int(titles[canonical_force_title_index]["soldier_limit"]) if canonical_force_title_index >= 0 and canonical_force_title_index < 9 else 20000
	var rank_index := int(person["official_rank_index"])
	return int(ranks[rank_index]["soldier_limit"]) if rank_index >= 0 and rank_index < 77 else 10000

func military_soldier_limit(military: Dictionary, persons: Dictionary, canonical_force_title_index: int) -> int:
	#4617B0: mask0x2 forbids soldiers; mask0x1 uses60000; else valid head's cap.
	var flags := int(military["flags_raw"])
	if (flags & 2) != 0:
		return 0
	if (flags & 1) != 0:
		return 60000
	var person_ref := Membership.commander(military, persons)
	return person_soldier_limit(persons[person_ref], canonical_force_title_index) if person_ref >= 0 else 60000

func person_command_metric(person: Dictionary) -> int:
	#44DBE0 composes native status/rank bits and person+68. +68 is not guessed
	#from the disk leadership field: caller must supply its actual runtime value.
	var status := int(person["status_code"])
	var status_bits := (2 if status == 0 else 1 if status == 1 else 0) << 8
	var rank_index := int(person["official_rank_index"])
	var valid_rank := rank_index >= 0 and rank_index < 77
	var rank_part := int(ranks[rank_index]["soldier_limit"]) / 1000 if valid_rank else 10
	var packed := Calc.i32((rank_part | status_bits) << 8)
	var rank_priority := 77 - rank_index if valid_rank and int(ranks[rank_index]["soldier_limit"]) > 10000 else 0
	return Calc.i32(((packed | rank_priority) << 8) | int(person["native_field_68"]))


func _load_tactics(scenario: RefCounted) -> Error:
	#446FD0: hiho38×41 -> type10/8C; +54 remains an untranslated source field.
	var hiho: PackedByteArray=scenario.get_chunk_bytes("hiho")
	if hiho.size()!=41*38:
		last_error="Original hiho length differs"
		return ERR_FILE_CORRUPT
	var defaults: Variant=JSON.parse_string(FileAccess.get_file_as_string(TACTIC_DEFAULT_PATH))
	if not defaults is Dictionary or int(defaults.get("format_version",0))!=1:
		last_error="Missing original hiho reset record"
		return ERR_FILE_CORRUPT
	var template: PackedByteArray=str(defaults["native_raw_hex"]).hex_decode()
	if template.size()!=0x8c or _tactic_sha(template)!=str(defaults["sha256"]):
		last_error="Original hiho reset record differs"
		return ERR_FILE_CORRUPT
	var text:=Text.new()
	var error:=text.load_bundle()
	if error!=OK:return error
	var loaded: Array[Dictionary]=[]
	for ordinal in 41:
		var raw:=hiho.slice(ordinal*38,(ordinal+1)*38)
		var native:=template.duplicate()
		native.encode_u32(4,0xa0000+ordinal) #Source+0 identity is consumed/discarded.
		for index in 16:native.encode_u32(0x48+index*4,raw.decode_u16(2+index*2))
		for index in 4:native[0x88+index]=raw[34+index]
		for part in 3:
			var literal:=text.literal_message(0x4c3+ordinal*3+part)
			if not bool(literal["resolved"]):
				last_error="Original hiho name/reading/description literal unresolved"
				return ERR_UNAVAILABLE
			var output: PackedByteArray=literal["display_bytes"]
			var destination: int=[0x10,0x15,0x1e][part]
			for index in output.size():native[destination+index]=output[index]
		var record: Dictionary={"ordinal":ordinal,"object_ref":0xa0000+ordinal,"identity_type_code":10,"identity_index":ordinal,
			"source_chunk":"hiho","source_raw":raw,"source_offset":int(scenario.chunks["hiho"]["data_offset"])+ordinal*38,
			"source_member":str(scenario.source_metadata["source_member"]),"source_sha256":str(scenario.source_metadata["sha256"]),
			"native_raw":native,"native_four_bytes":raw.slice(34,38),"native_field_88":native.decode_u32(0x88),
			"name_message_id":0x4c3+ordinal*3,"reading_message_id":0x4c4+ordinal*3,"description_message_id":0x4c5+ordinal*3,
			"name_bytes":_tactic_cstring(native,0x10),"reading_bytes":_tactic_cstring(native,0x15),"description_bytes":_tactic_cstring(native,0x1e)}
		for offset in range(0x48,0x88,4):record["native_field_%x"%offset]=native.decode_s32(offset)
		loaded.append(record)
	tactics=loaded
	return OK

static func _tactic_cstring(raw: PackedByteArray,start: int) -> PackedByteArray:
	var end:=raw.find(0,start)
	return raw.slice(start,end if end>=0 else raw.size())
static func _tactic_sha(raw: PackedByteArray) -> String:
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	return hash.finish().hex_encode()
