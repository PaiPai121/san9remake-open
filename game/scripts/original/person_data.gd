class_name San9PersonData
extends RefCounted
## Original ctor/reset + compact44F830/447ED0. No45AE90 list/cache processing.
## native_raw is an immutable initial-layout shadow using original source VAs;
## live refs use stable tagged IDs / the shared1100 military enumeration.
const Calc=preload("res://scripts/original/san_calc.gd")
const Text=preload("res://scripts/original/text_data.gd")
const DEFAULTS_PATH: String="res://assets/original/entities/person-item-defaults.json"
const PERSON_U16_TO_NATIVE := {6:0x2c,8:0x30,10:0x34,12:0x38,14:0x40,16:0x3c,18:0x44,20:0x48,22:0x88,
	30:0x64,32:0x4c,34:0x54,36:0x5c,40:0x7c,42:0x80,48:0x6c,50:0x70,52:0x74,54:0x78}
const ITEM_U16_TO_NATIVE := {2:0x30,4:0x34,6:0x3c,8:0x38,10:0x40,12:0x44,18:0x4c}
var persons: Dictionary={}
var items: Dictionary={}
var provenance: Dictionary={}
var last_error: String=""

func load_compact(scenario: RefCounted) -> Error:
	last_error=""
	var defaults: Variant=JSON.parse_string(FileAccess.get_file_as_string(DEFAULTS_PATH))
	if not defaults is Dictionary or int(defaults.get("format_version",0))!=1:return _fail("Missing source defaults",ERR_FILE_CORRUPT)
	var prsn: PackedByteArray=scenario.get_chunk_bytes("prsn")
	var item: PackedByteArray=scenario.get_chunk_bytes("item")
	if prsn.size()!=800*134 or item.size()!=120*22:return _fail("Original compact block length differs",ERR_FILE_CORRUPT)
	var person_default: PackedByteArray=str(defaults["records"]["person"]["native_raw_hex"]).hex_decode()
	var item_default: PackedByteArray=str(defaults["records"]["item"]["native_raw_hex"]).hex_decode()
	if person_default.size()!=0x128 or item_default.size()!=0x58 or _sha(person_default)!=str(defaults["records"]["person"]["sha256"]) or _sha(item_default)!=str(defaults["records"]["item"]["sha256"]):
		return _fail("Original reset record differs",ERR_FILE_CORRUPT)
	var text:=Text.new()
	var error: Error=text.load_bundle()
	if error!=OK:return _fail(text.last_error,error)
	var new_persons: Dictionary={}
	var new_items: Dictionary={}
	for slot in 850:
		var native:=person_default.duplicate()
		var source_raw:=PackedByteArray()
		if slot<800:
			source_raw=prsn.slice(slot*134,(slot+1)*134)
			_write(native,4,0x20000+slot)
			_write(native,0xe8,source_raw.decode_u32(0))
			for source_offset: int in PERSON_U16_TO_NATIVE:
				_write(native,int(PERSON_U16_TO_NATIVE[source_offset]),source_raw.decode_u16(source_offset))
			var status:=int(source_raw.decode_u16(28))
			_write(native,0x84,status if status<10 else -1)
			var rank:=int(source_raw.decode_u16(38))
			_write(native,0x8c,rank if rank<76 else -1) #44F120 also maps76→−1.
			_write(native,0x90,_index(source_raw.decode_u16(44),1050))
			_write(native,0x94,_index(source_raw.decode_u16(46),1031))
			_write(native,0xf4,_military_pointer(source_raw.decode_u16(24)))
			var tactic:=int(source_raw.decode_u16(74))
			_write(native,0xf8,0x14fdad0+tactic*0x8c if tactic<41 else 0)
			_write(native,0x9c,-1 if source_raw.decode_u16(76)==65535 else int(source_raw.decode_u16(76)))
			_copy(native,0xa4,source_raw.slice(56,74))
			_copy(native,0xb6,source_raw.slice(78,128))
			_copy(native,0x100,source_raw.slice(128,134))
			for part in 4:
				var alias:=native.decode_s32(0x2c+part*4)
				if alias<700:
					var literal:=text.literal_message(1678+alias*4+part)
					if not bool(literal["resolved"]):return _fail("Unresolved person literal",ERR_UNAVAILABLE)
					_copy(native,0x10+part*5,literal["display_bytes"])
				elif alias>799:
					return _fail("Alternate alias800+ source getter not yet ported",ERR_UNAVAILABLE)
		var record:=_person_record(slot,native)
		if slot<800:_source(record,scenario,"prsn",slot,134,source_raw)
		else:record["source_record_loaded"]=false
		new_persons[0x20000+slot]=record
	for slot in 120:
		var native:=item_default.duplicate()
		var source_raw:=item.slice(slot*22,(slot+1)*22)
		_write(native,4,0x70000+slot)
		for source_offset: int in ITEM_U16_TO_NATIVE:_write(native,int(ITEM_U16_TO_NATIVE[source_offset]),source_raw.decode_u16(source_offset))
		_write(native,0x48,_index(source_raw.decode_u16(14),41))
		_write(native,0x50,_index(source_raw.decode_u16(20),250))
		var owner:=int(source_raw.decode_u16(16))
		_write(native,0x54,0x1258ee0+owner*0x128 if owner<850 else 0)
		if slot<100:
			for part in 2:
				var literal:=text.literal_message(0x570+slot*2+part)
				if not bool(literal["resolved"]):return _fail("Unresolved Item literal",ERR_UNAVAILABLE)
				_copy(native,0x10+part*13,literal["display_bytes"])
		var record:=_item_record(slot,native)
		_source(record,scenario,"item",slot,22,source_raw)
		new_items[0x70000+slot]=record
	persons=new_persons
	items=new_items
	provenance={"defaults":defaults,"source_scenario":scenario.source_metadata.duplicate(true),
		"native_stage":"after original453F60 compact load, before45AE90; no external patches",
		"native_raw_pointer_encoding":"Original preferred source VAs for byte comparison only; live refs use typed fields"}
	return OK

static func _person_record(slot: int,native: PackedByteArray) -> Dictionary:
	var identity:=native.decode_u32(4)
	var location_pointer:=native.decode_u32(0xf4)
	var tactic_pointer:=native.decode_u32(0xf8)
	var prisoner_force_pointer:=native.decode_u32(0xec)
	var source_f0_pointer:=native.decode_u32(0xf0)
	var record: Dictionary={"slot":slot,"object_ref":0x20000+slot,"identity_type_code":identity>>16,"identity_index":identity&65535,
		"native_raw":native,"flags_raw":native.decode_u32(0xe8),"status_code":native.decode_s32(0x84),
		"official_rank_index":native.decode_s32(0x8c),"health_code":native.decode_s32(0x80),
		"strength":native.decode_s32(0x4c),"intelligence":native.decode_s32(0x54),"politics":native.decode_s32(0x5c),"leadership":native.decode_s32(0x64),
		"location_military_index":_military_index(location_pointer),"default_tactic_index":(tactic_pointer-0x14fdad0)/0x8c if tactic_pointer!=0 else -1,
		"prisoner_force_index":(prisoner_force_pointer-0x1253c38)/0xd4 if prisoner_force_pointer!=0 else -1,
		"source_reference_f0":_source_reference_f0(source_f0_pointer),
		"force_affinity_raw":native.slice(0xb6,0xe8),"learned_tactics_raw":native.slice(0x100,0x106),"items":[],
		"surname_bytes":_cstring(native,0x10),"given_name_bytes":_cstring(native,0x15),"courtesy_name_bytes":_cstring(native,0x1a),"reading_bytes":_cstring(native,0x1f),
		"name_message_ids":PackedInt32Array(),"proficiency":PackedInt32Array()}
	for offset in [0x2c,0x30,0x34,0x38,0x3c,0x40,0x44,0x48,0x50,0x58,0x60,0x68,0x6c,0x70,0x74,0x78,0x7c,0x88,0x90,0x94,0x98,0x9c,0xa0]:
		record["native_field_%x"%offset]=native.decode_s32(offset)
	for part in 4:
		var alias:=native.decode_s32(0x2c+part*4)
		record["name_message_ids"].append(1678+alias*4+part if slot<800 and alias<700 else -1)
	for index in 9:record["proficiency"].append(native.decode_u16(0xa4+index*2))
	return record

static func _source_reference_f0(pointer: int) -> Variant:
	#44C060 stores a building pointer independently of44C070's militaryF4.
	#Only actually observed target classes4/5 are decoded; unknown nonNULL
	#pointers remain null with their original bytes retained in native_raw.
	if pointer==0:return -1
	for shape: Array in [[0x124db58,50,0x1f0,0x50000],[0x1238078,200,0x1bc,0x40000]]:
		var delta:=pointer-int(shape[0])
		if delta>=0 and delta%int(shape[2])==0 and delta/int(shape[2])<int(shape[1]):return int(shape[3])+delta/int(shape[2])
	return null

static func set_source_reference_f0(person: Dictionary,reference: int) -> Error:
	#Modern typed equivalent of the verified44C060 building-pointer store.
	if reference!=-1:
		var kind:=Calc.u32(reference)>>16
		var slot:=Calc.u32(reference)&65535
		if not kind in [4,5] or slot>=(200 if kind==4 else 50):return ERR_UNAVAILABLE
	person["source_reference_f0"]=reference
	return OK

static func _item_record(slot: int,native: PackedByteArray) -> Dictionary:
	var identity:=native.decode_u32(4)
	var owner_pointer:=native.decode_u32(0x54)
	var record: Dictionary={"slot":slot,"object_ref":0x70000+slot,"identity_type_code":identity>>16,"identity_index":identity&65535,
		"native_raw":native,"native_valid":(identity>>16)==7 and (identity&65535)!=65535 and native.decode_u32(0x4c)!=0,
		"owner_person_ref":0x20000+(owner_pointer-0x1258ee0)/0x128 if owner_pointer!=0 else -1,
		"name_bytes":_cstring(native,0x10),"reading_bytes":_cstring(native,0x1d),
		"name_message_ids":PackedInt32Array([0x570+slot*2,0x571+slot*2]) if slot<100 else PackedInt32Array([-1,-1])}
	for offset in range(0x30,0x54,4):record["native_field_%x"%offset]=native.decode_s32(offset)
	return record

static func _source(record: Dictionary,scenario: RefCounted,tag: String,ordinal: int,stride: int,raw: PackedByteArray) -> void:
	record["source_record_loaded"]=true
	record["source_chunk"]=tag
	record["source_offset"]=int(scenario.chunks[tag]["data_offset"])+ordinal*stride
	record["source_raw"]=raw
	record["source_member"]=str(scenario.source_metadata["source_member"])
	record["source_sha256"]=str(scenario.source_metadata["sha256"])

static func _military_pointer(index: int) -> int:
	if index<50:return 0x124db58+index*0x1f0+0x58
	if index<250:return 0x1238078+(index-50)*0x1bc+0x58
	if index<1100:return 0x14b93b0+(index-250)*0x104
	return 0

static func _military_index(pointer: int) -> int:
	if pointer==0:return -1
	if pointer>=0x124db58+0x58 and pointer<0x124db58+50*0x1f0:return (pointer-0x124db58-0x58)/0x1f0
	if pointer>=0x1238078+0x58 and pointer<0x1238078+200*0x1bc:return 50+(pointer-0x1238078-0x58)/0x1bc
	return 250+(pointer-0x14b93b0)/0x104

static func _index(value: int,count: int) -> int:return value if value<count else -1
static func _write(raw: PackedByteArray,offset: int,value: int) -> void:raw.encode_u32(offset,Calc.u32(value))
static func _copy(target: PackedByteArray,offset: int,source: PackedByteArray) -> void:
	for index in source.size():target[offset+index]=source[index]
static func _cstring(raw: PackedByteArray,start: int) -> PackedByteArray:
	var end:=raw.find(0,start)
	return raw.slice(start,end if end>=0 else raw.size())
static func _sha(raw: PackedByteArray) -> String:
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	return hash.finish().hex_encode()
func _fail(message: String,error: Error) -> Error:
	last_error=message
	return error
