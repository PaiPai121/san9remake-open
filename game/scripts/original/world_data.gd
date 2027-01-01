class_name San9WorldData
extends RefCounted
## Engine-owned world assembled from original compact records. No executable is
## used at runtime. native_raw is an immutable initial-layout comparison shadow;
## mutable relationships below use stable IDs and the common1100 enumeration.
const Calc=preload("res://scripts/original/san_calc.gd")
const PersonData=preload("res://scripts/original/person_data.gd")
const Text=preload("res://scripts/original/text_data.gd")
const Grid=preload("res://scripts/original/grid_data.gd")
const Definitions=preload("res://scripts/original/definition_data.gd")
const Geometry=preload("res://scripts/original/unit_geometry.gd")
const Order=preload("res://scripts/original/order_data.gd")
const Calendar=preload("res://scripts/original/calendar_data.gd")
const PlayerReport=preload("res://scripts/original/player_report.gd")
const UserHeishi=preload("res://scripts/original/user_heishi_data.gd")
const DEFAULTS_PATH: String="res://assets/original/entities/world-defaults.json"
var scenario: RefCounted
var persons: Dictionary={}
var items: Dictionary={}
var forces: Array=[]
var militaries: Array=[]
var source_objects: Dictionary={}
var cities: Array=[]
var facilities: Array=[]
var areas: Array=[]
var countries: Array=[]
var formations: Array=[]
var definitions:=Definitions.new()
var building_types: Array:
	get:return definitions.building_types
var geometry:=Geometry.new()
var grid:=Grid.new()
var calc:=Calc.new()
var calendar:=Calendar.new()
var player_report:=PlayerReport.new()
var heishi_people: Array=[] #Original type21 slots; active training not yet ported.
var force_turn_order: Array[int]=[]
var head_mode_raw: int=0
var head_state_raw: int=0
var head_title_ordinal_raw: int=0
var head_field_18_raw: int=0
var map_dimensions:=Vector2i.ZERO
var clock_flags:=PackedInt32Array()
var square_flags:=PackedInt32Array()
var valid_city_count: int=0
var person_order: Array[int]=[]
var phase: String="empty"
var provenance: Dictionary={}
var last_error: String=""
var _defaults: Dictionary={}
var _text:=Text.new()

func load_compact(input_scenario: RefCounted) -> Error:
	last_error=""
	phase="empty"
	scenario=input_scenario
	var defaults: Variant=JSON.parse_string(FileAccess.get_file_as_string(DEFAULTS_PATH))
	if not defaults is Dictionary or int(defaults.get("format_version",0))!=1:return _fail("Missing world reset records",ERR_FILE_CORRUPT)
	_defaults=defaults["records"]
	for tag: String in _defaults:
		var template:=str(_defaults[tag]["native_raw_hex"]).hex_decode()
		if template.size()!=int(_defaults[tag]["stride"]) or _sha(template)!=str(_defaults[tag]["sha256"]):return _fail("World reset record differs: "+tag,ERR_FILE_CORRUPT)
	var special_people:=UserHeishi.load_initial()
	if int(special_people["error"])!=OK:return _fail("Original type21 reset records",int(special_people["error"]) as Error)
	heishi_people=special_people["records"]
	map_dimensions=Vector2i(int(scenario.head["map_width"]),int(scenario.head["map_height"]))
	var head_raw: PackedByteArray=scenario.get_chunk_bytes("head")
	calendar.set_counter(head_raw.decode_u16(24),head_raw.decode_u16(24))
	force_turn_order.clear() #46ABC0→46AB30→46AB20; no initial current Force.
	head_title_ordinal_raw=head_raw.decode_u16(20)
	head_mode_raw=(int(head_raw.decode_u16(22))>>8)&15
	head_state_raw=int(head_raw.decode_u16(22))&255
	#446B60 reads the next compactu16 after date into head+18; the live
	#field remains signed32 for later452190/ruler gates and runtime writes.
	head_field_18_raw=head_raw.decode_u16(26)
	clock_flags=PackedInt32Array()
	for index in 4:clock_flags.append(head_raw.decode_s32(4+index*4))
	var error:=grid.load_squa(scenario.get_chunk_bytes("squa"),map_dimensions.x,map_dimensions.y)
	if error!=OK:return _fail("Original grid differs",error)
	square_flags.resize(40000)
	for index in 40000:
		var source: PackedByteArray=grid.source_record_bytes(index)
		#The compact edge byte is stored at native+36, inside native flags+34.
		square_flags[index]=int(source.decode_u16(2))|(int(source[13])<<16)
	error=definitions.load_scenario(scenario)
	if error!=OK:return _fail("Original definitions differ",error)
	error=geometry.load_rules()
	if error!=OK:return _fail("Original footprint rules differ",error)
	error=_text.load_bundle()
	if error!=OK:return _fail(_text.last_error,error)
	error=_load_world_definitions()
	if error!=OK:return error
	var people:=PersonData.new()
	error=people.load_compact(scenario)
	if error!=OK:return _fail(people.last_error,error)
	persons=people.persons
	items=people.items
	forces=[]
	militaries=[]
	source_objects={}
	cities=[]
	facilities=[]
	for slot in 50:
		var raw:=_record("forc",slot,86)
		var native:=_reset_record("force",slot)
		_write(native,4,0x10000+slot)
		for offsets: Array in [[0,0x14],[4,0x18],[8,0x34]]:_write(native,offsets[1],raw.decode_u32(offsets[0]))
		var parent:=int(raw.decode_u16(14))
		_write(native,0xb8,0x1253c38+(parent if parent<50 else slot)*0xd4)
		_write(native,0x10,_index(raw.decode_u16(16),20))
		_write(native,0xbc,_pointer(raw.decode_u16(18),850,0x1258ee0,0x128))
		_write(native,0x1c,raw.decode_u16(20))
		_write(native,0x20,raw.decode_u16(22))
		_write(native,0xc4,_pointer(raw.decode_u16(24),50,0x1253c38,0xd4))
		_write(native,0x30,_index(raw.decode_u16(26),9))
		_write(native,0x2c,raw.decode_u16(28))
		_copy(native,0x70,raw.slice(30,36))
		_copy(native,0x38,raw.slice(36,86))
		var force: Dictionary={"object_ref":0x10000+slot,"identity_type_code":1,"identity_index":slot,
			"parent_force_index":parent if parent<50 else slot,"leader_person_index":_index(raw.decode_u16(18),850),
			"advisor_person_ref":-1,"country_title_index":native.decode_s32(0x10),"funds":native.decode_s32(0x14),
			"food":native.decode_s32(0x18),"flags_raw":native.decode_u32(0x34),"rank_code":native.decode_s32(0x30),
			"color_index":native.decode_s32(0x2c),"other_force_index":_index(raw.decode_u16(24),50),
			"relations":native.slice(0x38,0x6a),"tactic_flags_raw":native.slice(0x70,0x76),"members_military":[],"members_city":[],"native_raw":native}
		for offset in [0xc,0x1c,0x20,0x24,0x28,0xc8,0xcc,0xd0]:force["native_field_%x"%offset]=native.decode_s32(offset)
		_source(force,"forc",slot,86,raw)
		forces.append(force)
	for slot in 50:
		var raw:=_record("city",slot,56)
		var native:=_reset_record("city",slot)
		_write(native,4,0x50000+slot)
		_write(native,0x5c,0x30000+slot)
		for offsets: Array in [[0,0x1e0],[4,0x1bc],[8,0x1c0]]:_write(native,offsets[1],raw.decode_u32(offsets[0]))
		_write(native,0x88,Calc.min_i32(raw.decode_s32(12),500000))
		_write(native,0x34,raw.decode_u16(18))
		_write(native,0x38,raw.decode_u16(20))
		_write(native,0x1ec,_pointer(raw.decode_u16(22),15,0x14fd028,0x28))
		for offsets: Array in [[24,0x1e4],[26,0x1e8],[30,0x1c4],[32,0x1d4],[34,0x1d8],[36,0x1cc],[38,0x1d0],[42,0x1c8],[48,0x1dc]]:_write(native,offsets[1],raw.decode_u16(offsets[0]))
		_write(native,0xcc,_pointer(raw.decode_u16(28),50,0x1253c38,0xd4))
		native.encode_u16(0x3c,raw.decode_u16(40))
		_set_building_position(native,Vector2i(raw.decode_u16(44),raw.decode_u16(46)))
		_copy(native,0x50,raw.slice(50,56))
		error=_building_names(native,721)
		if error!=OK:return error
		var object:=_building_record(native,slot,0x50000+slot)
		_source(object,"city",slot,56,raw)
		object["population_civilian"]=native.decode_s32(0x1bc)
		object["population_military"]=native.decode_s32(0x1c0)
		object["flags_raw"]=native.decode_u32(0x1e0)
		object["area_index"]=_index(raw.decode_u16(22),15)
		for offset in range(0x1c4,0x1ec,4):object["native_field_%x"%offset]=native.decode_s32(offset)
		cities.append(object)
		source_objects[0x50000+slot]=object
		militaries.append(_military_record(native.slice(0x58,0x15c),slot))
	for slot in 200:
		var raw:=_record("bldg",slot,28)
		var native:=_reset_record("facility",slot)
		_write(native,4,0x40000+slot)
		_write(native,0x5c,0x30000+slot)
		#4373A0 asks4361C0 before assigning compact type; reset type is NULL.
		_write(native,0x88,Calc.min_i32(raw.decode_s32(0),250000))
		_write(native,0x48,_pointer(raw.decode_u16(6),17,0x14fd4a0,0x50))
		_write(native,0x34,raw.decode_u16(8))
		_write(native,0x38,raw.decode_u16(10))
		_write(native,0xcc,_pointer(raw.decode_u16(12),50,0x1253c38,0xd4))
		_write(native,0x44,_pointer(raw.decode_u16(14),50,0x124db58,0x1f0))
		native.encode_u16(0x3c,raw.decode_u16(16))
		_set_building_position(native,Vector2i(raw.decode_u16(18),raw.decode_u16(20)))
		#Loader v+C0=437310 runs before the late slots137+ state reset.
		#The source type dimensions are expanded to subcells, preserving center.
		var type_index:=_index(raw.decode_u16(6),17)
		if type_index>=0 or native.decode_s16(0x3c)!=0:
			var sizes: PackedByteArray=scenario.get_chunk_bytes("fbld")
			var size:=Vector2i(sizes.decode_u16(type_index*28+12),sizes.decode_u16(type_index*28+14))*5 if type_index>=0 else Vector2i(5,5)
			var center:=Geometry.subcell_center(_rect(native,0x10))
			_write_rect(native,0x10,Rect2i(center-Vector2i(size.x/2,size.y/2),size))
		_copy(native,0x50,raw.slice(22,28))
		if slot>136:_write(native,0x7c,0)
		error=_building_names(native,166)
		if error!=OK:return error
		var object:=_building_record(native,slot+50,0x40000+slot)
		_source(object,"bldg",slot,28,raw)
		facilities.append(object)
		source_objects[0x40000+slot]=object
		militaries.append(_military_record(native.slice(0x58,0x15c),slot+50))
	for slot in 850:
		var native:=_reset_record("unit",slot)
		var raw:=PackedByteArray()
		if slot<800:
			raw=_record("unit",slot,40)
			_write(native,4,0x30000+slot)
			_write(native,0x34,Calc.min_i32(raw.decode_s32(4),50000))
			_write(native,0x50,raw.decode_u32(8))
			_write(native,0x20,raw.decode_u32(12))
			_write(native,0x24,raw.decode_u16(18))
			_write(native,0x28,raw.decode_u16(20))
			_write(native,0x38,raw.decode_u16(22))
			var order:=Order.new()
			order.subject_ref_raw=native.decode_s32(0x50)
			order.change_type_effects(raw.decode_u16(24),false)
			var words:=order.payload_words()
			for index in 5:_write(native,0x50+index*4,words[index])
			_write(native,0x64,_building_pointer(raw.decode_u16(30)))
			_write(native,0x74,_pointer(raw.decode_u16(32),50,0x1253c38,0xd4))
			_write(native,0x6c,_pointer(raw.decode_u16(34),28,0x1500b70,0x88))
			var position:=Vector2i(-1 if raw.decode_u16(36)==65535 else int(raw.decode_u16(36)),-1 if raw.decode_u16(38)==65535 else int(raw.decode_u16(38)))
			_write_rect(native,0x10,Rect2i(position*5+Vector2i(2,2),Vector2i.ZERO))
			var square:=Geometry.current_square_index(_rect(native,0x10),map_dimensions.x)
			_write(native,0x78,_pointer(square,40000,0x12965b0,0x38))
			_write(native,0x30,Calc.min_i32(raw.decode_s32(0),60000))
			var geometry_record:=_military_record(native,250+slot)
			geometry.rebuild_after_soldiers(geometry_record,map_dimensions,grid.terrain_group(square) if square>=0 else 2,-1)
			_write_rect(native,0x10,geometry_record["subcell_rect"])
		var unit:=_military_record(native,250+slot)
		unit["native_raw"]=native
		unit["object_ref"]=0x30000+slot
		unit["military_index"]=250+slot
		if slot<800:_source(unit,"unit",slot,40,raw)
		else:unit["source_record_loaded"]=false
		militaries.append(unit)
		source_objects[0x30000+slot]=unit
	phase="compact_loaded"
	provenance={"source_scenario":scenario.source_metadata.duplicate(true),"defaults_reference_sha256":defaults["reference_sha256"],
		"native_stage":"Original constructors/reset and full453F60 compact load; before45AE90 and external patches",
		"native_raw_pointer_encoding":"Original VAs for initial byte comparison only; live relationships use typed fields"}
	return OK

func _reset_record(tag: String,slot: int) -> PackedByteArray:
	var spec: Dictionary=_defaults[tag]
	var result:=str(spec["native_raw_hex"]).hex_decode()
	for offset: Variant in spec["self_pointer_offsets"]:_write(result,int(offset),result.decode_u32(int(offset))+slot*int(spec["stride"]))
	return result

func _record(tag: String,slot: int,stride: int) -> PackedByteArray:
	var start:=int(scenario.chunks[tag]["data_offset"])+slot*stride
	return scenario.read_payload(start,stride)

func _building_names(native: PackedByteArray,base: int) -> Error:
	for part in 2:
		var literal:=_text.literal_message(base+native.decode_s32(0x34+part*4)*2+part)
		if not bool(literal["resolved"]):return _fail("Original building name unresolved",ERR_UNAVAILABLE)
		_copy(native,0x20 if part==0 else 0x27,literal["display_bytes"])
	return OK

func _set_building_position(native: PackedByteArray,position: Vector2i) -> void:
	var rectangle:=Rect2i(position*5+Vector2i(2,2),Vector2i.ZERO)
	_write_rect(native,0x10,rectangle)
	_write(native,0xd0,_pointer(Geometry.current_square_index(rectangle,map_dimensions.x),40000,0x12965b0,0x38))

static func _building_record(native: PackedByteArray,military_index: int,reference: int) -> Dictionary:
	var identity:=native.decode_u32(4)
	var parent:=native.decode_u32(0x44)
	var type_pointer:=native.decode_u32(0x48)
	return {"object_ref":reference,"identity_type_code":identity>>16,"identity_index":identity&65535,
		"military_index":military_index,"native_raw":native,"native_field_c":native.decode_s32(0xc),"subcell_rect":_rect(native,0x10),
		"type_index":(type_pointer-0x14fd4a0)/0x50 if type_pointer!=0 else -1,"durability_raw":native.decode_u16(0x3c),
		"parent_city_index":(parent-0x124db58)/0x1f0 if parent!=0 else -1,
		"parent_city_object_ref":0x50000+(parent-0x124db58)/0x1f0 if parent!=0 else -1,
		"name_bytes":_cstring(native,0x20),"reading_bytes":_cstring(native,0x27),
		"name_alias_index":native.decode_s32(0x34),"reading_alias_index":native.decode_s32(0x38),
		"native_field_3e":native.decode_u16(0x3e),"native_field_40":native.decode_s32(0x40),"native_six_bytes":native.slice(0x50,0x56)}

static func _military_record(native: PackedByteArray,index: int) -> Dictionary:
	var identity:=native.decode_u32(4)
	var order:=Order.new()
	order.subject_ref_raw=native.decode_s32(0x50)
	order.target_ref_raw=native.decode_s32(0x54)
	order.type_code=native.decode_s32(0x58)
	order.option_raw=native.decode_s32(0x5c)
	order.elapsed_raw=native.decode_s32(0x60)
	var force_pointer:=native.decode_u32(0x74)
	var square_pointer:=native.decode_u32(0x78)
	var field80_pointer:=native.decode_u32(0x80)
	var result: Dictionary={"military_index":index,"identity_type_code":identity>>16,"identity_index":identity&65535,
		"flags_raw":native.decode_u32(0x20),"military_status_code":native.decode_s32(0x24),"status_timer_raw":native.decode_s32(0x28),
		"soldiers":native.decode_s32(0x30),"secondary_count_raw":native.decode_s32(0x34),"morale":native.decode_s32(0x38),
		"progress_raw":native.decode_s32(0x44),"subcell_rect":_rect(native,0x10),"order":order,
		"owner_force_index":(force_pointer-0x1253c38)/0xd4 if force_pointer!=0 else -1,
		"current_square_index":(square_pointer-0x12965b0)/0x38 if square_pointer!=0 else -1,
		"field80_square_index":(field80_pointer-0x12965b0)/0x38 if field80_pointer!=0 else -1,
		"reference_7c":_military_square_reference(native.decode_u32(0x7c)),
		"reference_64":_object_reference(native.decode_u32(0x64)),"reference_68":_object_reference(native.decode_u32(0x68)),
		"reference_6c":_definition_reference(native.decode_u32(0x6c)),"reference_70":_definition_reference(native.decode_u32(0x70)),
		"members_main":[],"members_prisoner":[],"members_status5":[],"members_status6":[]}
	for offset in [0x08,0x2c,0x3c,0x40,0x48]:result["native_field_%02x"%offset]=native.decode_s32(offset)
	return result

static func _military_square_reference(pointer: int) -> int:
	if pointer==0:return -1
	var delta:=pointer-0x12965b0
	if delta>=0 and delta%0x38==0 and delta/0x38<40000:return 0x90000|(delta/0x38)
	#Existing native clear-only probes intentionally supplied9/99. Preserve
	#these unresolved tag0 identities; they are never interpreted as Square IDs.
	return pointer

func _load_world_definitions() -> Error:
	areas=[]
	countries=[]
	formations=[]
	for slot in 15:
		var raw:=_record("area",slot,6)
		var area: Dictionary={"identity_type_code":8,"identity_index":slot,"object_ref":0x80000+slot,
			"native_field_1c":raw.decode_u16(2),"native_field_20":raw.decode_u16(4),"country_index":-1}
		#434D40 ->567B80/567BA0 ->567B30: two original PK strings.
		for part in 2:
			var literal:=_text.literal_message(0x88+slot*2+part)
			if not bool(literal["resolved"]):return _fail("Original Area name unresolved",ERR_UNAVAILABLE)
			var output: PackedByteArray=literal["display_bytes"]
			area["name_bytes" if part==0 else "reading_bytes"]=output.slice(0,output.find(0))
		_source(area,"area",slot,6,raw)
		areas.append(area)
	for slot in 20:
		var raw:=_record("kkgu",slot,12)
		var country: Dictionary={"identity_type_code":18,"identity_index":slot,"object_ref":0x120000+slot,
			"native_field_1c":raw.decode_u16(2),"native_field_20":raw.decode_u16(4),
			"bloodline_index":_index(raw.decode_u16(6),1050),"area_indices":PackedInt32Array([_index(raw.decode_u16(8),15),_index(raw.decode_u16(10),15)])}
		#4499F0 ->567FE0/568000: runtime Country+10/+15 source strings.
		for part in 2:
			var literal:=_text.literal_message(0x14c3+slot*2+part)
			if not bool(literal["resolved"]):return _fail("Original Country name unresolved",ERR_UNAVAILABLE)
			var output: PackedByteArray=literal["display_bytes"]
			country["name_bytes" if part==0 else "reading_bytes"]=output.slice(0,output.find(0))
		_source(country,"kkgu",slot,12,raw)
		countries.append(country)
	for slot in 28:
		var raw:=_record("jnki",slot,32)
		var formation: Dictionary={"identity_type_code":19,"identity_index":slot,"object_ref":0x130000+slot,
			"member_positions":raw.slice(26,31)}
		for offsets: Array in [[2,0x50],[4,0x54],[6,0x58],[8,0x60],[10,0x64],[12,0x68],[14,0x6c],[16,0x5c],[18,0x70],[20,0x74],[22,0x78],[24,0x7c]]:
			formation["native_field_%x"%int(offsets[1])]=raw.decode_u16(int(offsets[0]))
		_source(formation,"jnki",slot,32,raw)
		formations.append(formation)
	return OK

func set_building_type(building: Dictionary,type_index: int) -> void:
	#435910→437310. Separate outer RECT; embedded military RECT stays intact.
	building["type_index"]=type_index
	var military: Dictionary=militaries[int(building["military_index"])]
	if int(building["identity_index"])==65535 or int(military["military_status_code"])==0:return
	if type_index<0 and int(building["durability_raw"])==0:return
	var fbld: PackedByteArray=scenario.get_chunk_bytes("fbld")
	var size:=Vector2i(fbld.decode_u16(type_index*28+12),fbld.decode_u16(type_index*28+14))*5 if type_index>=0 else Vector2i(5,5)
	var center:=Geometry.subcell_center(building["subcell_rect"])
	building["subcell_rect"]=Rect2i(center-Vector2i(size.x/2,size.y/2),size)

func source_raw_force(reference: int) -> int:
	#436300, v+34; canonical resolution is the separate v+30 operation.
	var object: Dictionary=source_objects[reference]
	if int(object["identity_type_code"]) in [4,5]:
		var kind:=int(object["type_index"])
		var category: int=scenario.FACILITY_CLASSES[kind] if kind>=0 and kind<17 else 11
		if category!=0 and ((kind<0 and int(object["durability_raw"])==0) or (category>=7 and category<=10)):
			var parent:=int(object["parent_city_object_ref"])
			return source_raw_force(parent) if source_object_valid(parent) else -1
	return int(militaries[int(object["military_index"])]["owner_force_index"])

func source_object_valid(reference: int) -> bool:
	if reference==-1:return false
	var object: Dictionary=source_objects[reference]
	return int(object["identity_index"])!=65535 and int(militaries[int(object["military_index"])]["military_status_code"])!=0

func replace_force_turn_order(source: Array[int]) -> void:
	#46AB10→46F200 clears the old CForceData list and copies AddTail order.
	#No deduplication, sorting or invented initial player is applied.
	force_turn_order.assign(source)

func clear_force_turn_order() -> void:
	#46AB20 clears Clock+38; it does not change any Force flag.
	force_turn_order.clear()

func current_force_index() -> int:
	#46AAD0 reads only the first node atClock+3C, then native validity/RTTI.
	if force_turn_order.is_empty():return -1
	var index:=force_turn_order[0]
	if index<0 or index>=forces.size():return -1
	var force: Dictionary=forces[index]
	if int(force["identity_type_code"])!=1 or Calc.u16(int(force["identity_index"]))==65535 or int(force["leader_person_index"])<0:return -1
	return index

func advance_force_turn_order() -> Dictionary:
	#Complete46AC10 for a valid typed Force head: pop, set+34 bit2, next head.
	if force_turn_order.is_empty():return {"error":OK,"force_index":-1}
	var index:=current_force_index()
	#The source invalid-head branch calls440D80 withNULL. That is outside
	#the live typed-list contract, not permission to choose another Force.
	if index<0:return {"error":ERR_UNAVAILABLE,"required_original_va":0x440d80}
	force_turn_order.pop_front()
	forces[index]["flags_raw"]=Calc.u32(int(forces[index]["flags_raw"])|2)
	return {"error":OK,"force_index":current_force_index()}

static func _definition_reference(pointer: int) -> int:return 0x130000+(pointer-0x1500b70)/0x88 if pointer!=0 else -1
static func _object_reference(pointer: int) -> int:
	if pointer==0:return -1
	if pointer>=0x124db58 and pointer<0x124db58+50*0x1f0:return 0x50000+(pointer-0x124db58)/0x1f0
	if pointer>=0x1238078 and pointer<0x1238078+200*0x1bc:return 0x40000+(pointer-0x1238078)/0x1bc
	return 0x30000+(pointer-0x14b93b0)/0x104
static func _building_pointer(index: int) -> int:
	if index<50:return 0x124db58+index*0x1f0
	if index<250:return 0x1238078+(index-50)*0x1bc
	return 0
static func _pointer(index: int,count: int,base: int,stride: int) -> int:return base+index*stride if index>=0 and index<count else 0
static func _index(value: int,count: int) -> int:return value if value>=0 and value<count else -1
static func _rect(raw: PackedByteArray,offset: int) -> Rect2i:
	var position:=Vector2i(raw.decode_s32(offset),raw.decode_s32(offset+4))
	return Rect2i(position,Vector2i(raw.decode_s32(offset+8),raw.decode_s32(offset+12))-position)
static func _write_rect(raw: PackedByteArray,offset: int,rectangle: Rect2i) -> void:
	_write(raw,offset,rectangle.position.x)
	_write(raw,offset+4,rectangle.position.y)
	_write(raw,offset+8,rectangle.end.x)
	_write(raw,offset+12,rectangle.end.y)
static func _write(raw: PackedByteArray,offset: int,value: int) -> void:raw.encode_u32(offset,Calc.u32(value))
static func _copy(target: PackedByteArray,offset: int,source: PackedByteArray) -> void:
	for index in source.size():target[offset+index]=source[index]
static func _cstring(raw: PackedByteArray,offset: int) -> PackedByteArray:
	var end:=raw.find(0,offset)
	return raw.slice(offset,end if end>=0 else raw.size())
func _source(record: Dictionary,tag: String,slot: int,stride: int,raw: PackedByteArray) -> void:
	record.merge({"source_record_loaded":true,"source_chunk":tag,"source_offset":int(scenario.chunks[tag]["data_offset"])+slot*stride,
		"source_raw":raw,"source_member":str(scenario.source_metadata["source_member"]),"source_sha256":str(scenario.source_metadata["sha256"])})
static func _sha(raw: PackedByteArray) -> String:
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	return hash.finish().hex_encode()
func _fail(message: String,error: Error) -> Error:
	last_error=message
	return error
