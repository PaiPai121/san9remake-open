class_name San9PlayerReport
extends RefCounted
## Original153F120/44B5E0 history: eight ruler banks,100 original32-byte
## records per bank. This is the source ring, not notification/news text.
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const ActorWorld=preload("res://scripts/original/actor_world.gd")
const Entities=preload("res://scripts/original/selection_entity_data.gd")
const STRIDE:=0xc88
var raw:=PackedByteArray()

func _init() -> void:
	reset_original() #44B5E0→44B550, before any campaign loads.

func reset_original() -> void:
	raw.resize(8*STRIDE)
	raw.fill(0)
	for index in 8:
		raw.encode_u16(index*STRIDE,65535)
		raw.encode_u32(index*STRIDE+4,0xffffffff)

func reset_slot(index: int) -> void:
	assert(index>=0 and index<8)
	for offset in STRIDE:raw[index*STRIDE+offset]=0
	raw.encode_u16(index*STRIDE,65535)
	raw.encode_u32(index*STRIDE+4,0xffffffff)

func ruler_slot(world: RefCounted,reference: int) -> int:
	#44AFB0 may assign an empty bank, or retire an old VALID ruler bank
	#not in the current controlled-ruler list. Invalid old rulers are kept.
	if reference<0 or not Membership.person_valid(world.persons[reference]):return 0
	var identity:=int(world.persons[reference]["identity_index"])
	for index in 8:
		if raw.decode_s16(index*STRIDE)==identity:return index
	for index in 8:
		if raw.decode_s16(index*STRIDE)==-1:
			raw.encode_u16(index*STRIDE,identity)
			return index
	var rulers: Array[int]=[]
	for index in 50:
		if not ActorWorld._force_valid(world,index):continue
		var owner:=ActorWorld._property_force(world,index)
		if (int(world.forces[owner]["flags_raw"])&1)==0:continue
		var ruler:=Entities._ruler(world,index)
		if ruler>=0 and Membership.person_valid(world.persons[0x20000+ruler]):rulers.append(ruler)
		if rulers.size()>=8:break
	for index in 8:
		var old:=raw.decode_s16(index*STRIDE)
		if old!=-1 and old not in rulers and Membership.person_valid(world.persons[0x20000+old]):reset_slot(index)
	for index in 8:
		if raw.decode_s16(index*STRIDE)==-1:
			raw.encode_u16(index*STRIDE,identity)
			return index
	return 0

func first_report_needed(world: RefCounted,reference: int) -> bool:
	#44B570 tests the FIRST record's year, not the circular write cursor.
	return raw.decode_s16(ruler_slot(world,reference)*STRIDE+8)==0

func append_original(world: RefCounted,type: int,force_index: int,reference: int,arguments: PackedInt32Array) -> Dictionary:
	assert(arguments.size()==4)
	if not ActorWorld._force_valid(world,force_index) or (int(world.forces[force_index]["flags_raw"])&1)==0:return {"error":OK,"appended":false}
	if reference<0 or not Membership.person_valid(world.persons[reference]):return {"error":OK,"appended":false}
	var person: Dictionary=world.persons[reference]
	var owner: Variant=Entities._person_raw_force(world,person)
	if owner==null:return {"error":ERR_UNAVAILABLE,"required_original_va":0x44b5a0}
	#44B600 first calls44B5A0 with Person.v30, even for an ignored type.
	if ActorWorld._force_valid(world,int(owner)):
		var bank:=ruler_slot(world,0x20000+Entities._ruler(world,int(owner)))
		#43ED00 is the one-parent raw Country identity, not Entity col6's
		#sort-key conversion. In particular the original absent value is−1.
		var property:=ActorWorld._property_force(world,int(owner))
		raw.encode_u32(bank*STRIDE+4,Calc.u32(int(world.forces[property]["country_title_index"])))
	if type<0 or type>=91:return {"error":OK,"appended":false}
	var bank:=ruler_slot(world,reference)
	var cursor:=int(raw[bank*STRIDE+2])
	var date: Dictionary=world.calendar.date()
	var colour:=int(world.forces[ActorWorld._property_force(world,force_index)]["color_index"])
	var record:=PackedByteArray()
	#The three padding bytes after colour retain their existing source data.
	var target:=bank*STRIDE+8+cursor*32
	record=raw.slice(target,target+32)
	record.encode_u16(0,int(date["year"]));record[2]=int(date["month"]);record[3]=int(date["day"])
	record.encode_u32(4,Calc.u32(type));record[8]=colour&255
	record.encode_u32(12,Calc.u32(int(person["identity_index"])))
	for index in 4:record.encode_u32(16+index*4,Calc.u32(arguments[index]))
	if cursor>0:
		var previous:=raw.slice(target-32,target)
		var same:=true
		for offset in [0,1,2,3,4,5,6,7,8,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31]:
			if previous[offset]!=record[offset]:same=false;break
		if same:return {"error":OK,"appended":false,"bank":bank}
	for offset in 32:raw[target+offset]=record[offset]
	raw[bank*STRIDE+2]=0 if cursor+1>=100 else cursor+1 #44B1E0 wraps, never shifts.
	return {"error":OK,"appended":true,"bank":bank}

func initialize_ruler_reports(world: RefCounted,index: int) -> Dictionary:
	#516439..5164CF: first ten days, one-time ruler/city/title/advisor
	#records. No new dialogue or replacement history prose is produced.
	if world.calendar.elapsed_days()>=10:return {"error":OK}
	var ruler:=0x20000+Entities._ruler(world,index)
	var person: Dictionary=world.persons[ruler]
	if Entities._person_raw_force(world,person)==null:return {"error":ERR_UNAVAILABLE,"required_original_va":0x44b5a0}
	if not first_report_needed(world,ruler):return {"error":OK}
	var location:=int(person["location_military_index"])
	if location>=0 and Membership.military_valid(world.militaries[location]):
		var military: Dictionary=world.militaries[location]
		var flags:=int(military["flags_raw"])
		var order: int=military["order"].current_type(int(military["military_status_code"]))
		if (flags&1)!=0 or ((flags&2)==0 and (order<38 or order>52)):
			var city:=int(military["reference_64"])
			if city>=0 and city>>16==5 and world.source_object_valid(city):
				var rank:=int(world.forces[index]["rank_code"])
				var result:=append_original(world,int(rank!=8),index,ruler,PackedInt32Array([int(world.source_objects[city]["identity_index"]),0 if rank==8 else rank,0,0]))
				if int(result["error"])!=OK:return result
	var root:=index
	while int(world.forces[root]["parent_force_index"])!=root:root=int(world.forces[root]["parent_force_index"])
	var advisor:=int(world.forces[root]["advisor_person_ref"])
	if advisor>=0 and Membership.person_valid(world.persons[advisor]):return append_original(world,2,index,ruler,PackedInt32Array([int(world.persons[advisor]["identity_index"]),0,0,0]))
	return {"error":OK}
