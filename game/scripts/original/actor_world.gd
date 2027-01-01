class_name San9ActorWorld
extends RefCounted
## Original52E4F0 snapshots from live world fields. Immutable native_raw is not
## used to obtain any mutable rendering value. Source bytes stay in their owner.
const Calc=preload("res://scripts/original/san_calc.gd")
const Geometry=preload("res://scripts/original/unit_geometry.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const Military=preload("res://scripts/original/military_data.gd")
const Squares=preload("res://scripts/original/world_grid_initialization.gd")
const Forces=preload("res://scripts/original/force_initialization.gd")
const Order=preload("res://scripts/original/order_data.gd")
const CLASSES: Array[int]=[0,1,2,2,2,2,3,4,5,6,7,7,8,8,9,9,10]
var actors: RefCounted

func _init(original_actors: RefCounted) -> void:
	actors=original_actors

static func set_unit_motion_origin(cache: PackedByteArray,point: Vector2i) -> void:
	#52F880, called by5360B0 before motion layers.52FAF0 ordinarily writes
	#both points from the same snapshot; this origin is an explicit motion input.
	cache.encode_u32(0x88,Calc.u32(point.x))
	cache.encode_u32(0x8c,Calc.u32(point.y))

static func _force_valid(world: RefCounted,index: int) -> bool:
	if index<0 or index>=50:return false
	var force: Dictionary=world.forces[index]
	#43ECB0/43DB20 checks the leader pointer, not that person's current status.
	return int(force["identity_type_code"])==1 and (int(force["identity_index"])&65535)!=65535 and int(force["leader_person_index"])>=0

static func _canonical_force(world: RefCounted,raw_owner: int) -> int:
	#45E0B0/436300->43E4C0 returns the actual single+B8 pointer.
	return int(world.forces[raw_owner]["parent_force_index"]) if _force_valid(world,raw_owner) else -1

static func _property_force(world: RefCounted,canonical: int) -> int:
	#43F920/43F9D0/43FDE0 select self when43E510, otherwise its+B8.
	return int(world.forces[canonical]["parent_force_index"]) if _force_valid(world,canonical) else -1

static func military_render_flags(world: RefCounted,military: Dictionary) -> int:
	#52EEF0 calls461730(v90), then4468C0(v3C).
	var active:=Military.combat_flag_predicate(int(military["flags_raw"]))
	var result:=3 if active else 1
	var owner:=_property_force(world,_canonical_force(world,int(military["owner_force_index"])))
	if owner>=0 and (int(world.forces[owner]["flags_raw"])&1)!=0:result|=0x10
	return result

static func _commander(world: RefCounted,military: Dictionary) -> Dictionary:
	var reference:=Membership.commander(military,world.persons)
	return world.persons[reference] if reference>=0 else {}

func military_emblem(world: RefCounted,military: Dictionary) -> int:
	#462A20 separates embedded flag1 objects from independent commanders.
	if (int(military["flags_raw"])&1)==0:
		var person:=_commander(world,military)
		if person.is_empty():return -1
		return 0 if int(person["status_code"])==0 else int(person["native_field_9c"])
	var owner:=_property_force(world,_canonical_force(world,int(military["owner_force_index"])))
	if owner<0:return -1
	var force: Dictionary=world.forces[owner]
	var title:=int(force["country_title_index"])
	if title!=-1:return int(actors.rules["country_flag_emblems"][title])
	return int(world.persons[0x20000+int(force["leader_person_index"])]["native_field_9c"])

static func _military_color(world: RefCounted,military: Dictionary) -> int:
	#460C60->43F920; invalid force returns50.
	var owner:=_property_force(world,_canonical_force(world,int(military["owner_force_index"])))
	return int(world.forces[owner]["color_index"]) if owner>=0 else 50

static func _copy_fixed(destination: PackedByteArray,offset: int,source: PackedByteArray,count: int) -> void:
	for index in mini(source.size(),count):destination[offset+index]=source[index]

static func _write(destination: PackedByteArray,offset: int,value: int) -> void:
	destination.encode_u32(offset,Calc.u32(value))

static func _building_person_count(world: RefCounted,reference: int) -> int:
	#437BC0 selector22->437590->436C20: original850-person enumeration,
	#471870 location->military+64 equality, then471030 status mask0xF.
	var count:=0
	for person: Dictionary in world.persons.values():
		if not Membership.person_valid(person):continue
		var location:=int(person["location_military_index"])
		if location<0 or not Membership.military_valid(world.militaries[location]):continue
		if int(world.militaries[location]["reference_64"])!=reference:continue
		if int(person["status_code"])>=0 and int(person["status_code"])<4:count+=1
	return count

static func _leader_name(world: RefCounted,source_ref: int) -> PackedByteArray:
	#439B80 selector18->4428F0->440DD0/43FE00->44BC50: canonical force
	#leader's surname+given name, distinct from this building's commander.
	var owner:=_property_force(world,_canonical_force(world,world.source_raw_force(source_ref)))
	if owner<0:return PackedByteArray()
	var person: Dictionary=world.persons[0x20000+int(world.forces[owner]["leader_person_index"])]
	if not Membership.person_valid(person):return PackedByteArray() #655CC4->5FF5F8 empty literal
	var raw: PackedByteArray=person["surname_bytes"].duplicate()
	raw.append_array(person["given_name_bytes"])
	return raw

func building_snapshot(world: RefCounted,source_ref: int) -> Dictionary:
	var object: Dictionary=world.source_objects[source_ref]
	var military: Dictionary=world.militaries[int(object["military_index"])]
	var kind:=int(object["type_index"])
	var raw:=PackedByteArray()
	raw.resize(0x78)
	var combined:=int(object["identity_index"])+(50 if int(object["identity_type_code"])==4 else 0)
	_write(raw,0,combined)
	#52E4C0 also requires a valid type pointer; a military-valid empty region
	#does not acquire a substitute sprite or an initialized render cache.
	if not world.source_object_valid(source_ref) or kind<0 or kind>=17:
		return {"valid":false,"source_ref":source_ref,"snapshot":raw}
	var center:=Geometry.subcell_center(object["subcell_rect"])
	var x: int=center.x/5
	var y: int=center.y/5
	_write(raw,4,Calc.i32(Calc.i32(int(world.map_dimensions.x)-y+x)*64)/2)
	_write(raw,8,Calc.i32(Calc.i32(x+y+1)*32)/2)
	_write(raw,0xc,int(military["soldiers"]))
	_write(raw,0x10,int(military["morale"]))
	raw.encode_u16(0x14,int(object["durability_raw"])&0x7fff)
	var fbld: PackedByteArray=world.scenario.get_chunk_bytes("fbld")
	raw.encode_u16(0x16,int(object["native_field_1c8"]) if int(object["identity_type_code"])==5 else fbld.decode_u16(kind*28+8))
	_write(raw,0x18,_military_color(world,military))
	_write(raw,0x1c,military_emblem(world,military))
	if CLASSES[kind]==0:
		_write(raw,0x20,int(object["native_field_1c4"]))
		_write(raw,0x24,int(object["native_field_1d0"]))
		_write(raw,0x28,int(object["native_field_1cc"]))
		_write(raw,0x2c,int(object["native_field_1dc"]))
	_write(raw,0x30,(int(object["durability_raw"])>>15)&1)
	_write(raw,0x34,military_render_flags(world,military))
	_write(raw,0x38,fbld.decode_u16(kind*28))
	_copy_fixed(raw,0x3c,object["name_bytes"],7)
	var commander:=_commander(world,military)
	if not commander.is_empty():
		_copy_fixed(raw,0x43,commander["surname_bytes"],5)
		_copy_fixed(raw,0x48,commander["given_name_bytes"],5)
	_write(raw,0x50,int(military["military_status_code"]))
	_write(raw,0x54,_building_person_count(world,source_ref))
	_copy_fixed(raw,0x58,_leader_name(world,source_ref),12)
	var rectangle: Rect2i=object["subcell_rect"]
	for row: Array in [[0x64,rectangle.position.x],[0x68,rectangle.position.y],[0x6c,rectangle.end.x],[0x70,rectangle.end.y]]:_write(raw,int(row[0]),int(row[1]))
	_write(raw,0x74,military["members_main"].size())
	var state: Dictionary=actors.read_building_snapshot(raw)
	state["source_ref"]=source_ref
	return {"valid":true,"source_ref":source_ref,"snapshot":raw,"state":state}

func building_states(world: RefCounted) -> Array[Dictionary]:
	#Source pool order is50 cities then200 facilities. Preserve invalid slots
	#as decisions so callers can remove previous live children when needed.
	var result: Array[Dictionary]=[]
	for object: Dictionary in world.cities+world.facilities:
		result.append(building_snapshot(world,int(object["object_ref"])))
	return result

static func _is_military_order(military: Dictionary) -> bool:
	var kind: int=military["order"].current_type(int(military["military_status_code"]))
	return kind>=38 and kind<=52

static func _water(world: RefCounted,military: Dictionary) -> bool:
	var square:=int(military["current_square_index"])
	return square>=0 and world.grid.terrain_group(square)==4

static func _definition_ordinal(reference: int) -> int:
	return reference&65535 if reference>=0 else -1

static func _effective_formation(world: RefCounted,military: Dictionary) -> int:
	#4646A0, including its27/20 source fallback definitions.462B80's flags
	#gate is separate and must not be folded into this45E390 water check.
	if _is_military_order(military):
		if int(military["military_status_code"])>=5 and int(military["military_status_code"])<=7:return 27
		if _water(world,military):
			var boat:=_definition_ordinal(int(military["reference_70"]))
			return boat if boat>=0 else 20
	return _definition_ordinal(int(military["reference_6c"]))

static func _target_building(world: RefCounted,military: Dictionary) -> Dictionary:
	#462630->462560 uses the effective command's SUBJECT square and its region
	#association, not a footprint hit-test or the second command operand.
	if (int(military["flags_raw"])&0x80000)==0:return {}
	var order: RefCounted=military["order"]
	var kind: int=order.current_type(int(military["military_status_code"]))
	if kind<40 or kind>50:return {}
	var subject:=int(order.effective_payload(int(military["military_status_code"]),int(military["reference_64"]))[0])
	if (Calc.u32(subject)&0xffff0000)!=0x90000:return {}
	var square:=subject&65535
	if square>=40000:return {}
	var region:=int(world.grid.record(square)["region_building_index"])
	if region<0 or region>=250:return {}
	var object: Dictionary=world.cities[region] if region<50 else world.facilities[region-50]
	return object if world.source_object_valid(int(object["object_ref"])) and (int(object["durability_raw"])&0x8000)!=0 else {}

func _unit_types(world: RefCounted,military: Dictionary) -> Dictionary:
	#52F9E0 uses the actual+6C/+70 fields, distinct from4646A0's getter.
	var water:=_water(world,military) and (int(military["flags_raw"])&3)==0
	var definition:=_definition_ordinal(int(military["reference_70"] if water else military["reference_6c"]))
	if definition<0:return {"error":ERR_UNAVAILABLE,"required_native_field":"Unit+70" if water else "Unit+6C"}
	var mapped:=int(actors.rules["unit_definition_sprite_types"][definition])
	var types:=PackedInt32Array()
	if water:
		types=PackedInt32Array([mapped if definition>=20 and definition<=26 else 16,-1,-1,-1,-1])
	elif definition>=8 and definition<=11:
		types=PackedInt32Array([mapped,0,0,0,0])
	else:
		types=PackedInt32Array([mapped,mapped,mapped,mapped,mapped])
	var canonical:=_canonical_force(world,int(military["owner_force_index"]))
	var owner:=_property_force(world,_canonical_force(world,canonical))
	var replace_zero:=false
	if owner>=0:
		replace_zero=int(world.forces[owner]["rank_code"])==0 #443360->43F980(0)
		if not replace_zero:
			var emperor:=Forces.new().emperor_source(world)
			if int(emperor["error"])!=OK:return emperor
			var source:=int(emperor["source_object_ref"])
			if source!=-1 and world.source_object_valid(source):
				var emperor_force:=_property_force(world,_canonical_force(world,world.source_raw_force(source)))
				replace_zero=emperor_force>=0 and int(world.forces[emperor_force]["leader_person_index"])==int(world.forces[owner]["leader_person_index"])
	if replace_zero:
		for index in 5:
			if types[index]==0:types[index]=3
	return {"error":OK,"types":types}

func _source_building_name(world: RefCounted,reference: int) -> PackedByteArray:
	if not world.source_object_valid(reference):return PackedByteArray()
	var object: Dictionary=world.source_objects[reference]
	assert(int(object["identity_type_code"]) in [4,5]) #435EF0's actual building domain
	var result: PackedByteArray=object["name_bytes"].duplicate()
	var type_index:=int(object["type_index"])
	var category: int=CLASSES[type_index] if type_index>=0 else 11
	if category!=0 and category!=2 and category<11:result.append_array(str(actors.rules["building_class_label_hex"][category]).hex_decode())
	return result

func unit_snapshot(world: RefCounted,military_index: int) -> Dictionary:
	#530030 snapshot is0x7C bytes. The destination render cache is0x90; these
	#are two different source ABIs. Outer52F3C0 additionally checks463B70.
	var military: Dictionary=world.militaries[military_index]
	var raw:=PackedByteArray()
	raw.resize(0x7c)
	var identity:=Calc.u16(int(military["identity_index"]))
	_write(raw,0,identity if identity!=65535 else -1)
	if not Membership.military_valid(military) or (int(military["flags_raw"])&1)!=0:
		return {"error":OK,"valid":false,"renderable":false,"snapshot":raw}
	var commander:=_commander(world,military)
	assert(not commander.is_empty()) #530030 dereferences the actual vBC commander
	var types:=_unit_types(world,military)
	if int(types["error"])!=OK:return types
	var area:=Squares.military_in_controlled_city_area(world,military)
	if int(area["error"])!=OK:return area
	var position: Vector2i=actors.project_unit_rect(military["subcell_rect"])
	_write(raw,4,position.x)
	_write(raw,8,position.y)
	_write(raw,0xc,Calc.i32(military["subcell_rect"].size.x-4))
	_write(raw,0x10,int(military["soldiers"]))
	_write(raw,0x14,int(military["morale"]))
	_write(raw,0x18,_military_color(world,military))
	_write(raw,0x1c,military_emblem(world,military))
	raw.encode_u16(0x20,Calc.u16(int(military["native_field_2c"])))
	raw.encode_u16(0x22,Calc.u16(_effective_formation(world,military)))
	var native_flags:=int(military["flags_raw"])
	var flags:=int(area["value"])|(2 if (native_flags&0x100000)!=0 else 0)|(4 if (native_flags&0x200000)!=0 else 0)
	var target:=_target_building(world,military)
	if (native_flags&0x80000)!=0:
		flags|=8
		if not target.is_empty():
			var kind:=int(target["type_index"])
			var category: int=CLASSES[kind] if kind>=0 else 11
			if category>=7 and category<=10:flags|=0x10
	_write(raw,0x24,flags)
	_write(raw,0x28,military_render_flags(world,military))
	var bank:=1 if not target.is_empty() and Order.displayed_military_status(int(military["military_status_code"]),Military.combat_flag_predicate(native_flags))==1 else 0
	for index in 5:
		_write(raw,0x2c+index*4,bank)
		_write(raw,0x40+index*4,int(types["types"][index]))
	_copy_fixed(raw,0x54,commander["surname_bytes"],5)
	_copy_fixed(raw,0x59,commander["given_name_bytes"],5)
	_write(raw,0x60,int(military["military_status_code"]))
	_write(raw,0x64,military["members_main"].size()) #469730 selector1D reads+90
	var canonical:=_property_force(world,_canonical_force(world,int(military["owner_force_index"])))
	if canonical>=0:
		var leader: Dictionary=world.persons[0x20000+int(world.forces[canonical]["leader_person_index"])]
		if Membership.person_valid(leader):
			var name: PackedByteArray=leader["surname_bytes"].duplicate()
			name.append_array(leader["given_name_bytes"])
			_copy_fixed(raw,0x68,name,9)
	_copy_fixed(raw,0x71,_source_building_name(world,int(military["reference_64"])),11)
	return {"error":OK,"valid":true,"renderable":_is_military_order(military),"snapshot":raw}

func unit_snapshots(world: RefCounted) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for slot in 850:
		var snapshot:=unit_snapshot(world,250+slot)
		snapshot["military_index"]=250+slot
		result.append(snapshot)
	return result

static func new_unit_render_cache() -> PackedByteArray:
	#52F960/52EFF0/52F720. Native vtable value is provenance only; it is never
	#invoked by the engine. This opaque byte cache preserves the source ABI.
	var result:=PackedByteArray()
	result.resize(0x90)
	_write(result,0,0x615e9c)
	_write(result,0x30,5)
	for index in 10:_write(result,0x54+index*4,-1)
	return result

static func reset_render_cache(cache: PackedByteArray,independent_unit: bool) -> void:
	#52ED10 +52F720/52E1C0 reset only the original fields. In particular,
	#trailing name bytes, building RECT and Unit previous point survive.
	for offset in range(4,0x24,4):_write(cache,offset,0)
	for offset in [0x24,0x29,0x38]:cache[offset]=0
	_write(cache,0x30,5)
	_write(cache,0x34,0)
	if independent_unit:
		for offset in range(0x44,0x54,4):_write(cache,offset,0)
		for offset in range(0x54,0x7c,4):_write(cache,offset,-1)
		cache[0x7c]=0
	else:
		for offset in range(0x44,0x60,4):_write(cache,offset,0)
		_write(cache,0x60,-1)
		cache[0x64]=0
		_write(cache,0x7c,0)

static func new_building_render_cache() -> PackedByteArray:
	var result:=PackedByteArray()
	result.resize(0x80)
	_write(result,0,0x615d30)
	reset_render_cache(result,false)
	return result

func apply_building_snapshot(cache: PackedByteArray,source: PackedByteArray) -> Dictionary:
	#52E760/52F080 writes the source render ABI, including fixed7-byte name
	#and the actual16-byte subcell RECT; no Unicode reformatting.
	for row: Array in [[4,0],[8,4],[0xc,8],[0x10,0xc],[0x14,0x10],[0x18,0x18],[0x1c,0x1c],[0x20,0x34],[0x30,0x50],[0x34,0x54],[0x44,0x30],[0x54,0x24],[0x58,0x28],[0x5c,0x2c],[0x60,0x38],[0x7c,0x74]]:_write(cache,int(row[0]),source.decode_s32(int(row[1])))
	_write(cache,0x48,source.decode_s16(0x14))
	_write(cache,0x4c,source.decode_s16(0x16))
	_copy_string(cache,0x24,source,0x43)
	_copy_string(cache,0x29,source,0x48)
	_copy_string(cache,0x38,source,0x58)
	for index in 7:cache[0x64+index]=source[0x3c+index]
	for index in 16:cache[0x6c+index]=source[0x64+index]
	return actors.read_building_render_object(cache)

static func _copy_string(destination: PackedByteArray,offset: int,source: PackedByteArray,start: int) -> void:
	#Source setters copy through NUL, leaving following cached bytes untouched.
	var index:=start
	while true:
		destination[offset+index-start]=source[index]
		if source[index]==0:break
		index+=1

func apply_unit_snapshot(cache: PackedByteArray,source: PackedByteArray) -> Dictionary:
	#52FAF0->52F080 writes the real cache and retains untouched bytes.
	for row: Array in [[0x44,0x24],[0x48,0xc],[4,0],[8,4],[0xc,8],[0x10,0x10],[0x14,0x14],[0x18,0x18],[0x1c,0x1c],[0x20,0x28],[0x30,0x60],[0x34,0x64],[0x88,4],[0x8c,8]]:_write(cache,int(row[0]),source.decode_s32(int(row[1])))
	_write(cache,0x4c,source.decode_s16(0x20))
	_write(cache,0x50,source.decode_s16(0x22))
	for index in 5:
		_write(cache,0x54+index*4,source.decode_s32(0x2c+index*4))
		_write(cache,0x68+index*4,source.decode_s32(0x40+index*4))
	_copy_string(cache,0x7c,source,0x71)
	_copy_string(cache,0x24,source,0x54)
	_copy_string(cache,0x29,source,0x59)
	_copy_string(cache,0x38,source,0x68)
	return actors.read_unit_render_object(cache)

static func _same_source_string(first: PackedByteArray,at_first: int,second: PackedByteArray,at_second: int) -> bool:
	#Original inline strcmp equality stops at NUL; unused bytes are ignored.
	while first[at_first]==second[at_second]:
		if first[at_first]==0:return true
		at_first+=1
		at_second+=1
	return false

static func unit_snapshot_changes(cache: PackedByteArray,source: PackedByteArray) -> int:
	#52FBA0 compares actual90h render cache with incoming7Ch snapshot. Several
	#snapshot fields are intentionally not compared by this original function.
	var changed:=0
	for row: Array in [[4,0,1],[8,4,2],[0xc,8,2],[0x10,0x10,8],[0x14,0x14,0x10],
		[0x18,0x18,0x20],[0x1c,0x1c,0x20],[0x30,0x60,0x2000]]:
		if cache.decode_s32(int(row[0]))!=source.decode_s32(int(row[1])):changed|=int(row[2])
	var old_size:=cache.decode_s32(0x48)
	var new_size:=source.decode_s32(0xc)
	if new_size!=old_size:changed|=4 if new_size<old_size else 1
	if cache.decode_s32(0x4c)!=source.decode_s16(0x20):changed|=0x40
	if cache.decode_s32(0x50)!=source.decode_s16(0x22):changed|=0x80
	if ((cache.decode_u32(0x20)^source.decode_u32(0x28))&2)!=0:changed|=0x100
	var flags:=cache.decode_u32(0x44)^source.decode_u32(0x24)
	if (flags&1)!=0:changed|=0x200
	if (flags&8)!=0:changed|=0x4000
	for layer in 5:
		if cache.decode_s32(0x54+layer*4)!=source.decode_s32(0x2c+layer*4):changed|=0x400
		if cache.decode_s32(0x68+layer*4)!=source.decode_s32(0x40+layer*4):changed|=0x800
	if not _same_source_string(cache,0x24,source,0x54) or not _same_source_string(cache,0x29,source,0x59):changed|=0x1000
	return changed

func building_snapshot_changes(cache: PackedByteArray,source: PackedByteArray) -> int:
	#52EB60: source78h/cache80h, including exact EqualRect LONG equality.
	var changed:=0
	for row: Array in [[4,0,1],[8,4,2],[0xc,8,2],[0x10,0xc,4],[0x14,0x10,8],
		[0x18,0x18,0x20],[0x1c,0x1c,0x20],[0x60,0x38,1],[0x30,0x50,0x200]]:
		if cache.decode_s32(int(row[0]))!=source.decode_s32(int(row[1])):changed|=int(row[2])
	if cache.decode_s32(0x48)!=source.decode_s16(0x14) or cache.decode_s32(0x4c)!=source.decode_s16(0x16):changed|=0x10
	var incoming_template: int=actors.building_template_index(source.decode_s32(0x38),source.decode_u32(0x30)&1,source.decode_s16(0x14),source.decode_s32(0x2c))
	var old_template: int=actors.building_template_index(cache.decode_s32(0x60),cache.decode_u32(0x44)&1,cache.decode_s32(0x48),cache.decode_s32(0x5c))
	if incoming_template!=old_template:changed|=1
	if ((source.decode_u32(0x34)^cache.decode_u32(0x20))&2)!=0:changed|=0x40
	if ((cache.decode_u32(0x44)^source.decode_u32(0x30))&1)!=0:changed|=0x80
	if not _same_source_string(cache,0x64,source,0x3c) or not _same_source_string(cache,0x24,source,0x43) or not _same_source_string(cache,0x29,source,0x48):changed|=0x100
	if source.slice(0x64,0x74)!=cache.slice(0x6c,0x7c):changed|=1
	return changed
