class_name San9WorldRuntimeRepair
extends RefCounted
## Original453120/453420/453470 passes used after Unit loss. Each pass
## prepares all source operands before changing live objects. Unported ruler
## succession, notification and free-person branches remain explicit errors.
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const ForceInitialization=preload("res://scripts/original/force_initialization.gd")
const Lifecycle=preload("res://scripts/original/unit_lifecycle.gd")
const State=preload("res://scripts/original/world_state_transaction.gd")
var last_error: Dictionary={}

func force_retirement_requirements(world: RefCounted,index: int) -> Dictionary:
	#440440/43E7E0 are the two ordered442470 guards. These selectors scan
	#live global arrays; members_city/members_military are not substitutes.
	var services:=_services(world)
	if not services._force_valid(index):return {"error":OK,"valid":false,"collapse":false,"merge":false}
	var leader: int=services._force_leader(index)
	var parent:=int(world.forces[index]["parent_force_index"])
	var city_query_leader: int=services._force_leader(parent)
	var realm_cities:=0
	var raw_cities:=0
	for city: Dictionary in world.cities:
		var reference:=int(city["object_ref"])
		if not world.source_object_valid(reference):continue
		var owner: int=world.source_raw_force(reference)
		if owner==index:raw_cities+=1
		var city_leader: int=-1
		if services._force_valid(owner):
			var canonical:=int(world.forces[owner]["parent_force_index"])
			if services._force_valid(canonical):city_leader=services._force_leader(canonical)
		if city_leader==city_query_leader:realm_cities+=1
	var raw_personnel:=0
	var realm_personnel:=0
	for slot in 850:
		var person: Dictionary=world.persons[0x20000+slot]
		if not Membership.person_valid(person) or not int(person["status_code"]) in [0,1,2,3]:continue
		var location:=int(person["location_military_index"])
		if location<0 or not Membership.military_valid(world.militaries[location]):continue
		var owner:=int(world.militaries[location]["owner_force_index"])
		if owner==index:raw_personnel+=1
		if services._force_valid(owner) and services._force_leader(owner)==leader:realm_personnel+=1
	var related_forces:=0
	for other in 50:
		if services._force_valid(other) and services._force_leader(other)==city_query_leader:related_forces+=1
	return {"error":OK,"valid":true,"collapse":realm_cities==0 or realm_personnel==0,
		"merge":raw_personnel==0 or (raw_cities==0 and related_forces>1)}

func check_force_retirement(world: RefCounted,index: int) -> Error:
	var result:=force_retirement_requirements(world,index)
	if bool(result["collapse"]):return _missing(0x441ec0,index,"Original realm collapse required")
	if bool(result["merge"]):return _missing(0x441950,index,"Original force merge required")
	return OK

func refresh_force_leaders(world: RefCounted,only_index: int=-1) -> Error:
	last_error={}
	var initialization:=ForceInitialization.new()
	var services:=_services(world)
	var plans: Array[Dictionary]=[]
	for index in 50:
		if only_index!=-1 and index!=only_index:continue
		if not services._force_valid(index):continue
		var force: Dictionary=world.forces[index]
		var self_parent: bool=int(force["parent_force_index"])==index
		var leader_slot: int=services._force_leader(index) if self_parent else int(force["leader_person_index"])
		var leader_ref:=0x20000+leader_slot
		var valid_leader: bool=world.persons.has(leader_ref) and Membership.person_valid(world.persons[leader_ref])
		var owned:=false
		if valid_leader:
			var person: Dictionary=world.persons[leader_ref]
			owned=Membership.raw_force(person,world.militaries)==index
			#440110 permits status0 or44EDD0(flags2000 && status4).
			if self_parent and (not owned or (int(person["status_code"])!=0 and not ((int(person["flags_raw"])&0x2000)!=0 and int(person["status_code"])==4))):
				return _missing(0x443610,index,"Original ruler succession required")
		elif self_parent:return _missing(0x443610,index,"Original ruler succession required")
		var result: Dictionary=initialization._personnel(world,index)
		if int(result["error"])!=OK:
			last_error=result
			return int(result["error"]) as Error
		var count:=0
		for reference: int in result["persons"]:
			if int(world.persons[reference]["status_code"]) in [0,1]:count+=1
		#43E630 returns count>1, not the raw count.443980 reselects a
		#noncanonical governor only in this exact reached condition.
		if not self_parent:
			if not valid_leader or int(world.persons[leader_ref]["status_code"])!=1 or not owned or count>1:
				#4438B0 copies43E1D0 raw-force/status0..3 order, then
				#46F610(callback440160,0).440160 uses44DAA0's signed key.
				if result["persons"].is_empty():continue
				var selected: int=-1
				var best:=0
				var succession: Variant=load("res://scripts/original/person_succession.gd")
				for reference: int in result["persons"]:
					var score: Dictionary=succession.governor_key(world,reference)
					if int(score["error"])!=OK:
						last_error=score
						return int(score["error"]) as Error
					var value:=Calc.i32(int(score["key"]))
					if selected==-1 or value>best:
						selected=reference
						best=value
				var parent:=int(force["parent_force_index"])
				if selected!=leader_ref and (int(world.forces[parent]["flags_raw"])&1)!=0:
					return _missing(0x433b40,index,"Original4436F0 governor-change paired messages required")
				leader_ref=selected
			else:continue
		elif count<=1:continue
		var person: Dictionary=world.persons[leader_ref]
		var location:=int(person["location_military_index"])
		if location<0 or not Membership.military_valid(world.militaries[location]):return _missing(0x4436f0,index,"Current ruler location unavailable")
		var plan: Dictionary={"force_index":index,"person_ref":leader_ref,"personnel":result["persons"]}
		if int(person["status_code"])==2:
			var removal: Dictionary=initialization._advisor_removal(world,leader_ref,services)
			if int(removal["error"])!=OK:
				last_error=removal
				return int(removal["error"]) as Error
			plan["clear_advisor_index"]=int(removal["force_index"])
		plans.append(plan)
	for plan: Dictionary in plans:
		for reference: int in plan["personnel"]:
			if int(world.persons[reference]["status_code"])==1:world.persons[reference]["status_code"]=3
		var reference:=int(plan["person_ref"])
		var person: Dictionary=world.persons[reference]
		if plan.has("clear_advisor_index") and int(plan["clear_advisor_index"])>=0:world.forces[int(plan["clear_advisor_index"])]["advisor_person_ref"]=-1
		if int(person["status_code"])!=0:person["status_code"]=1
		Membership.attach(reference,int(person["location_military_index"]),false,world.persons,world.militaries)
		world.forces[int(plan["force_index"])]["leader_person_index"]=reference-0x20000
	return OK

func select_commanders(world: RefCounted,notify_change: bool=true) -> Error:
	last_error={}
	var plans: Array[Dictionary]=[]
	var services:=_services(world)
	for index in 1100:
		var military: Dictionary=world.militaries[index]
		if not Membership.military_valid(military) or military["members_main"].is_empty():continue
		#4468F0 uses raw v34 Force, then Force.v40 bit0. No parent lookup.
		var owner:=int(military["owner_force_index"])
		var visible: bool=services._force_valid(owner) and (int(world.forces[owner]["flags_raw"])&1)!=0
		var plan:=Membership.commander_selection_plan(index,world.persons,world.militaries,world.definitions,notify_change,visible)
		if int(plan["error"])!=OK:
			last_error=plan
			return int(plan["error"]) as Error
		plans.append(plan)
	for plan: Dictionary in plans:Membership.apply_commander_selection(plan,world.persons,world.militaries)
	return OK

func repair_unit_sources(world: RefCounted) -> Error:
	last_error={}
	var candidate: RefCounted=State.copy_gameplay_state(world)
	var error:=_repair_unit_sources_in_staged_world(candidate)
	if error!=OK:return error
	if not State.rng_is_current(world,candidate):return _missing(0x10016080,-1,"Original RNG changed during source repair preparation")
	State.commit_gameplay_state(world,candidate)
	return OK

func _repair_unit_sources_in_staged_world(world: RefCounted) -> Error:
	last_error={}
	var services:=_services(world)
	for index in range(250,1100):
		var military: Dictionary=world.militaries[index]
		if not Membership.military_valid(military):continue
		var owner:=int(military["owner_force_index"])
		if not services._force_valid(owner) or (int(military["flags_raw"])&1)!=0:continue
		var source:=int(military["reference_64"])
		if source!=-1 and world.source_object_valid(source):
			var object: Dictionary=world.source_objects[source]
			if not (int(object["type_index"])<0 and int(object["durability_raw"])==0) and world.source_raw_force(source)==owner:continue
		var kind: int=military["order"].current_type(int(military["military_status_code"]))
		if kind==51:
			var payload: PackedInt32Array=military["order"].effective_payload(int(military["military_status_code"]),source,true)
			var target:=int(payload[0])
			if (Calc.u32(target)>>16) in [4,5] and world.source_objects.has(target) and world.source_object_valid(target) and world.source_raw_force(target)==owner:
				military["reference_64"]=target
				continue
		var people: Array=[]
		for reference: int in military["members_main"]:
			if Membership.person_valid(world.persons[reference]):people.append(reference)
		for reference: int in people:world.persons[reference]["flags_raw"]=Calc.u32(int(world.persons[reference]["flags_raw"])&~0x8000)
		var result: Dictionary=services.find_return_target(owner,int(military["current_square_index"]),-1)
		if int(result["error"])!=OK:
			last_error=result
			return int(result["error"]) as Error
		var target:=int(result["target_object_ref"])
		if target!=-1:military["reference_64"]=target
		elif (int(military["flags_raw"])&2)==0:military["reference_68"]=-1
		else:
			var square:=int(military["current_square_index"])
			var grid_services: Variant=load("res://scripts/original/world_grid_initialization.gd")
			var region_building: Dictionary=grid_services._source_building(world,square)
			var source_ref: int=-1 if region_building.is_empty() else int(region_building["object_ref"])
			var free: RefCounted=load("res://scripts/original/person_free.gd").new()
			while not military["members_main"].is_empty():
				var reference:=int(military["members_main"].pop_front())
				var freed: Dictionary=free.free_with_source_in_staged_world(world,reference,source_ref)
				if int(freed["error"])!=OK:
					last_error=freed
					return int(freed["error"]) as Error
	return OK

static func _services(world: RefCounted) -> RefCounted:
	var services:=Lifecycle.new()
	services.militaries=world.militaries
	services.forces=world.forces
	services.persons=world.persons
	services.source_objects=world.source_objects
	services.map_dimensions=world.map_dimensions
	services.definitions=world.definitions
	services.geometry=world.geometry
	services.world_context=world
	return services

func _missing(address: int,index: int,field: String) -> Error:
	last_error={"error":ERR_UNAVAILABLE,"required_original_va":address,"entity_index":index,"field":field}
	return ERR_UNAVAILABLE
