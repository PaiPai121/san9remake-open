class_name San9PersonFree
extends RefCounted
## Original452690 normal Force-flag branch. Random placement uses the exact
## source City/building order and SanCalc stream11; no nearest-city fallback.
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const PersonData=preload("res://scripts/original/person_data.gd")
const Stats=preload("res://scripts/original/person_stats.gd")
const Repair=preload("res://scripts/original/world_runtime_repair.gd")
const ForceInitialization=preload("res://scripts/original/force_initialization.gd")
const CityGraph=preload("res://scripts/original/city_placement_graph.gd")
const Grid=preload("res://scripts/original/world_grid_initialization.gd")
const State=preload("res://scripts/original/world_state_transaction.gd")
const EXCLUDED_RANDOM_LOCATIONS: Array[int]=[45,46,47,48,49,184,185,186]

func prepare(world: RefCounted,person_ref: int,preferred_building_ref: int=-1,detach_old: bool=true) -> Dictionary:
	var candidate: RefCounted=State.copy_gameplay_state(world)
	var result:=free_in_staged_world(candidate,person_ref,preferred_building_ref,detach_old)
	if int(result["error"])==OK:result["world_state"]=candidate
	return result

func free_in_staged_world(world: RefCounted,person_ref: int,preferred_building_ref: int=-1,detach_old: bool=true) -> Dictionary:
	var services: RefCounted=Repair._services(world)
	var person: Dictionary=world.persons[person_ref]
	var raw_owner:=Membership.raw_force(person,world.militaries)
	var canonical: int=services._canonical_force_index(raw_owner)
	if _force_flag4(world,services,canonical):
		var death: RefCounted=load("res://scripts/original/person_death.gd").new()
		var result: Dictionary=death.process_in_staged_world(world,person_ref,detach_old,false,false)
		if int(result["error"])==OK:result["native_return"]=1
		return result
	var target:=preferred_building_ref
	if target!=-1 and not world.source_objects.has(target):return _error(0x452690,"Unknown explicit source building")
	if target==-1 or not world.source_object_valid(target):
		if person.get("source_reference_f0")==null:return _error(0x44c060,"Original Person+F0 reference unknown")
		var source:=int(person["source_reference_f0"])
		var city_ref: int=-1
		if source!=-1 and world.source_object_valid(source):city_ref=int(world.source_objects[source]["parent_city_object_ref"])
		else:
			var location:=int(person["location_military_index"])
			if location<0 or location>=1100:return _error(0x452722,"Original Person+F4 military pointer required")
			var military: Dictionary=world.militaries[location]
			if (int(military["flags_raw"])&2)!=0:
				source=int(military["reference_64"])
				if source==-1 or not services._source_valid(source):
					var choice:=_random_source(world)
					if int(choice["error"])!=OK:return choice
					source=int(choice["source_ref"])
				city_ref=int(world.source_objects[source]["parent_city_object_ref"])
			elif (int(military["flags_raw"])&1)!=0:
				source=int(military["reference_64"])
				if source!=-1 and world.source_object_valid(source):city_ref=int(world.source_objects[source]["parent_city_object_ref"])
			else:
				var square:=int(military["current_square_index"])
				if square<0 or square>=world.grid.record_count:return _error(0x462700,"Original military currentSquare required")
				var region:=Grid._source_building(world,square)
				if not region.is_empty() and world.source_object_valid(int(region["object_ref"])):city_ref=int(region["parent_city_object_ref"])
		if city_ref==-1:return _error(0x43af60,"Original source parent City unresolved")
		var graph:=CityGraph.new()
		var error:=graph.build(world)
		if error!=OK:return graph.last_error
		var choices:=graph.city_candidates(world,city_ref)
		if int(choices["error"])!=OK:return choices
		var buildings: Array[int]=[]
		for adjacent: int in choices["city_refs"]:
			#43B440(...,0,1) appends each filtered250-building scan. No sort,
			#distance ranking or guessed ownership rule is inserted.
			for index in 250:
				var object: Dictionary=world.cities[index] if index<50 else world.facilities[index-50]
				var reference:=int(object["object_ref"])
				if world.source_object_valid(reference) and int(object["parent_city_object_ref"])==adjacent:buildings.append(reference)
		var selected: int=world.calc.rnd(buildings.size(),11,1)
		target=buildings[selected] if selected>=0 and selected<buildings.size() else -1
	if target==-1 or not world.source_object_valid(target):return {"error":OK,"native_return":0,"target_source_ref":-1}
	if not int(world.source_objects[target]["identity_type_code"]) in [4,5]:return _error(0x435bb0,"Original free-person target class unsupported")
	var removal: Dictionary={"force_index":-1}
	if int(person["status_code"])==2:
		removal=ForceInitialization.new()._advisor_removal(world,person_ref,services)
		if int(removal["error"])!=OK:return removal
	if detach_old:Membership.detach(person_ref,world.persons,world.militaries)
	if int(person["status_code"]) in [0,1,2,3] and services._force_valid(canonical):
		var parent:=int(world.forces[canonical]["parent_force_index"])
		var affinity_index:=int(world.forces[parent]["identity_index"])
		if affinity_index>=0 and affinity_index<50:
			var affinity: PackedByteArray=person["force_affinity_raw"]
			affinity[affinity_index]=mini(int(affinity[affinity_index]),45)
			person["force_affinity_raw"]=affinity
	if int(removal["force_index"])>=0:world.forces[int(removal["force_index"])]["advisor_person_ref"]=-1
	person["status_code"]=5
	person["native_field_88"]=Calc.limsub_i32(int(world.calendar.date()["year"]),130) #44D6A0→44BF10.
	if int(person["official_rank_index"])!=-1:
		person["official_rank_index"]=-1
		var result:=Stats.refresh(person,world.items,world.definitions)
		if int(result["error"])!=OK:return result
	person["native_field_98"]=0
	person["flags_raw"]=Calc.set_bit_u32(Calc.u32((int(person["flags_raw"])&~(4|0x8000))|0x1000),0x1f0000,9)
	person["prisoner_force_index"]=-1
	var target_military:=int(world.source_objects[target]["military_index"])
	person["location_military_index"]=target_military
	world.militaries[target_military]["members_status5"].append(person_ref) #435BB0→45E4E0, no dedup.
	PersonData.set_source_reference_f0(person,-1)
	return {"error":OK,"native_return":1,"target_source_ref":target}

func free_with_source_in_staged_world(world: RefCounted,person_ref: int,source_ref: int) -> Dictionary:
	#452920: invalid source is the original no-op. A valid source is stored
	#in F0 independently, then452690(NULL,1) and453AA0 always run in order.
	if source_ref==-1 or not world.source_object_valid(source_ref):return {"error":OK,"applied":false}
	var error:=PersonData.set_source_reference_f0(world.persons[person_ref],source_ref)
	if error!=OK:return _error(0x44c060,"Original452920 source class unresolved")
	var result:=free_in_staged_world(world,person_ref,-1,true)
	if int(result["error"])!=OK:return result
	var loss: RefCounted=load("res://scripts/original/unit_loss.gd").new()
	error=loss._check_order_reference_refresh(world,person_ref)
	if error!=OK:return loss.last_error
	result["applied"]=true
	return result

static func _force_flag4(world: RefCounted,services: RefCounted,canonical: int) -> bool:
	if not services._force_valid(canonical):return false
	var parent:=int(world.forces[canonical]["parent_force_index"])
	if not services._force_valid(parent):return false
	return (int(world.forces[int(world.forces[parent]["parent_force_index"])]["flags_raw"])&4)!=0

static func _random_source(world: RefCounted) -> Dictionary:
	var eligible:=false
	for index in 187:
		var reference:=0x50000+index if index<50 else 0x40000+index-50
		if not index in EXCLUDED_RANDOM_LOCATIONS and world.source_object_valid(reference):eligible=true
	if not eligible:return _error(0x455d40,"Original random-source retry has no eligible building")
	while true:
		var index: int=world.calc.rnd(187,11,1)
		var reference:=0x50000+index if index<50 else 0x40000+index-50
		if not index in EXCLUDED_RANDOM_LOCATIONS and world.source_object_valid(reference):return {"error":OK,"source_ref":reference}
	return _error(0x455d40,"Unreachable original retry state")

static func _error(address: int,field: String) -> Dictionary:return {"error":ERR_UNAVAILABLE,"required_original_va":address,"field":field}
