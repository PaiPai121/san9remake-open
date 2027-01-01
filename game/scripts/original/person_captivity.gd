class_name San9PersonCaptivity
extends RefCounted
## Original450710(Unit target),44F0C0 and466610 no-opponent Unit return.
## No capture probability is selected here: the original caller decides that.
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const Stats=preload("res://scripts/original/person_stats.gd")
const ForceInitialization=preload("res://scripts/original/force_initialization.gd")
const Repair=preload("res://scripts/original/world_runtime_repair.gd")
const State=preload("res://scripts/original/world_state_transaction.gd")
const PersonData=preload("res://scripts/original/person_data.gd")
const PersonFree=preload("res://scripts/original/person_free.gd")
const Grid=preload("res://scripts/original/world_grid_initialization.gd")
var last_error: Dictionary={}

func capture_to_unit(world: RefCounted,person_ref: int,target_index: int,detach_old: bool) -> Dictionary:
	last_error={}
	var target: Dictionary=world.militaries[target_index]
	if not Membership.military_valid(target):return {"error":OK,"native_return":0}
	if target_index<250:return _error(0x450710,"Building target dispatch not restored")
	var services: RefCounted=Repair._services(world)
	var person: Dictionary=world.persons[person_ref]
	var owner:=_person_raw_force(world,person)
	var canonical: int=services._canonical_force(target)
	if services._force_valid(canonical):
		var parent:=int(world.forces[canonical]["parent_force_index"])
		if (int(world.forces[parent]["flags_raw"])&1)!=0:return _error(0x40cb40,"Original visible capture document update required")
	var proposed:=person.duplicate(true)
	var removal: Dictionary={"force_index":-1}
	if int(person["status_code"])==2:
		removal=ForceInitialization.new()._advisor_removal(world,person_ref,services)
		if int(removal["error"])!=OK:return removal
	if int(person["status_code"])==0:proposed["flags_raw"]=Calc.u32(int(proposed["flags_raw"])|0x2000)
	proposed["status_code"]=4
	proposed["native_field_98"]=0
	if int(proposed["official_rank_index"])!=-1:
		proposed["official_rank_index"]=-1
		var result:=Stats.refresh(proposed,world.items,world.definitions)
		if int(result["error"])!=OK:return result
	proposed["flags_raw"]=Calc.set_bit_u32(Calc.u32(int(proposed["flags_raw"])&~(4|0x1000)),0x1f0000,9)
	proposed["prisoner_force_index"]=owner
	proposed["location_military_index"]=target_index
	if detach_old:Membership.detach(person_ref,world.persons,world.militaries)
	if int(removal["force_index"])>=0:world.forces[int(removal["force_index"])]["advisor_person_ref"]=-1
	for key in ["flags_raw","status_code","native_field_98","official_rank_index","prisoner_force_index","location_military_index","native_field_50","native_field_58","native_field_60","native_field_68"]:person[key]=proposed[key]
	#45E480→46EF70 is AddTail without deduplication; this is not4631E0.
	target["members_prisoner"].append(person_ref)
	return {"error":OK,"native_return":1}

static func release_status(person: Dictionary) -> void:
	#44F0C0 deliberately does not clear nativeEC. The captured-ruler marker
	#alone chooses0 instead of3, then clears only mask2000.
	assert(int(person["status_code"])==4)
	if int(person["status_code"])==4 and (int(person["flags_raw"])&0x2000)!=0:
		person["status_code"]=0
		person["flags_raw"]=Calc.u32(int(person["flags_raw"])&~0x2000)
	else:person["status_code"]=3

func prepare_no_opponent_return(world: RefCounted,index: int,preserve_rng_base: bool=false) -> Dictionary:
	last_error={}
	var candidate: RefCounted=State.copy_gameplay_state(world,preserve_rng_base)
	var military: Dictionary=candidate.militaries[index]
	if (int(military["flags_raw"])&1)!=0 and not military["members_prisoner"].is_empty():return _error(0x466610,"Embedded prisoner-retention branch requires original opponent context")
	var original_people: Array=military["members_prisoner"].duplicate()
	var services: RefCounted=Repair._services(candidate)
	var created_units: Array[int]=[]
	var square:=int(military["current_square_index"])
	while not military["members_prisoner"].is_empty():
		var reference:=int(military["members_prisoner"].pop_front())
		var person: Dictionary=candidate.persons[reference]
		var owner:=int(person["prisoner_force_index"])
		if not services._force_valid(owner):
			#466640 obtains the actual currentSquare region building, stores it
			#through44C060 independently of F4, then calls452690(NULL,1).
			var region:=Grid._source_building(candidate,square)
			if region.is_empty():return _error(0x462740,"Original currentSquare region building required")
			var source_error:=PersonData.set_source_reference_f0(person,int(region["object_ref"]))
			if source_error!=OK:return _error(0x44c060,"Unsupported original region building reference")
			var freed:=PersonFree.new().free_in_staged_world(candidate,reference,-1,true)
			if int(freed["error"])!=OK:return freed
			continue
		var search: Dictionary=services.find_return_target(owner,square,index)
		if int(search["error"])!=OK:return search
		var target:=int(search["target_object_ref"])
		if target==-1:
			var region:=Grid._source_building(candidate,square)
			var source_ref: int=-1 if region.is_empty() else int(region["object_ref"])
			var free:=PersonFree.new()
			var result:=free.free_with_source_in_staged_world(candidate,reference,source_ref)
			if int(result["error"])!=OK:return result
			#No return building: do not44F0C0 before452920. Each sameEC
			#tail member is removed/freed separately in the original loop.
			var remaining: Array=military["members_prisoner"].duplicate()
			remaining.reverse()
			for other: int in remaining:
				if int(candidate.persons[other]["prisoner_force_index"])!=owner:continue
				Membership._remove_first(military["members_prisoner"],other)
				result=free.free_with_source_in_staged_world(candidate,other,source_ref)
				if int(result["error"])!=OK:return result
			continue
		var group: Array[int]=[reference]
		release_status(person)
		#466794 traverses the remaining original list TAIL→HEAD. Matching EC
		#groups are appended in that order, not sorted into Person ordinal order.
		var remaining: Array=military["members_prisoner"].duplicate()
		remaining.reverse()
		for other: int in remaining:
			if int(candidate.persons[other]["prisoner_force_index"])!=owner:continue
			Membership._remove_first(military["members_prisoner"],other)
			group.append(other)
			release_status(candidate.persons[other])
		var new_index:= -1
		for slot in range(250,1100):
			if int(candidate.militaries[slot]["military_status_code"])==0:
				new_index=slot
				break
		if new_index==-1:
			#435970 is precisely building+58→463270. The original jumps to
			#its cleanup/tail after this first group; later prisoners stay held.
			Membership.attach_many(group,int(candidate.source_objects[target]["military_index"]),candidate.persons,candidate.militaries)
			break
		if int(candidate.militaries[new_index]["identity_index"])==65535:return _error(0x4655b0,"Reserved identity slot not verified for prisoner return")
		var created: Dictionary=services.initialize_personnel_original(new_index,owner,target,group,square,0)
		if int(created["error"])!=OK:return created
		var withdrawn: Dictionary=services.withdraw_original(new_index,target,false)
		if int(withdrawn["error"])!=OK:return withdrawn
		created_units.append(new_index)
	#456A00→4686B0 checks both stored command references against the ORIGINAL
	#copied prisoner list. It requests45EED0(...,0), not a derived retreat.
	for other_index in 1100:
		var other: Dictionary=candidate.militaries[other_index]
		if not Membership.military_valid(other):continue
		var payload: PackedInt32Array=other["order"].effective_payload(int(other["military_status_code"]),int(other["reference_64"]),false)
		for part in 2:
			var operand:=int(payload[part])
			if (Calc.u32(operand)>>16)==2 and candidate.persons.has(operand) and Membership.person_valid(candidate.persons[operand]) and original_people.has(operand):return _error(0x468620,"Original prisoner-dependent command cancellation required")
	return {"error":OK,"world_state":candidate,"created_unit_indices":created_units}

static func _person_raw_force(world: RefCounted,person: Dictionary) -> int:
	#44DEE0: status4 returnsEC directly; other statuses use44BEF0(mask0F)
	#then valid+F4 military.v34. Invalid source is a real NULL, not fallback.
	return Membership.raw_force(person,world.militaries)

static func _error(address: int,field: String) -> Dictionary:return {"error":ERR_UNAVAILABLE,"required_original_va":address,"field":field}
