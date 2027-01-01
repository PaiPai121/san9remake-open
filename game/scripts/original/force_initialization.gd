class_name San9ForceInitialization
extends RefCounted
## Original455210 pass; source43xxxx instructions are evidence, not a backend.
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const Lifecycle=preload("res://scripts/original/unit_lifecycle.gd")
var last_error: Dictionary={}

func prepare_forces(world: RefCounted,new_game: bool) -> Error:
	#Plan every required source operand before writing any force/person state.
	last_error={}
	if world.clock_flags.size()!=4:return _missing("clock+04 four flag DWORDs",0)
	var services:=Lifecycle.new()
	services.militaries=world.militaries
	services.forces=world.forces
	services.source_objects=world.source_objects
	for index in 50:
		var force: Dictionary=world.forces[index]
		for field: String in ["identity_type_code","identity_index","leader_person_index"]:
			if not _known(force,field):return _missing("force."+field,index)
		if _force_valid(world,index) and not _known(force,"parent_force_index"):return _missing("force+B8",index)
	for slot in 850:
		var ref:=0x20000+slot
		if not world.persons.has(ref):return _missing("Person record",ref)
		for field: String in ["identity_type_code","identity_index","status_code"]:
			if not _known(world.persons[ref],field):return _missing("Person."+field,ref)
	var plans: Array=[]
	for index in 50:
		var force: Dictionary=world.forces[index]
		if not _force_valid(world,index):continue
		if not _known(force,"parent_force_index"):return _missing("force+B8",index)
		var plan: Dictionary={"index":index,"canonical":int(force["parent_force_index"])==index}
		if bool(plan["canonical"]):
			var result:=_metric(world,index,services)
			if int(result["error"])!=OK:return result["error"] as Error
			plan["native_field_20"]=int(result["value"])
			if not _known(force,"country_title_index") or not _known(force,"flags_raw"):return _missing("force+10/+34",index)
			plan["mark_flag4"]=new_game and int(force["country_title_index"])>=4 and int(force["country_title_index"])<=8
		var result:=_personnel(world,index)
		if int(result["error"])!=OK:return result["error"] as Error
		var people: Array=result["persons"]
		var count:=0
		for ref: int in people:
			if int(world.persons[ref]["status_code"]) in [0,1]:count+=1
		plan["personnel"]=people
		plan["normalize_leader"]=count>1
		if count>1:
			var leader:=int(force["leader_person_index"])
			var leader_ref:=0x20000+leader
			if not world.persons.has(leader_ref):return _missing("force+BC Person",index)
			if Membership.person_valid(world.persons[leader_ref]):
				var person: Dictionary=world.persons[leader_ref]
				if not _known(person,"location_military_index") or not _known(person,"flags_raw"):return _missing("leader+F4/+E8",leader_ref)
				var location:=int(person["location_military_index"])
				if location<0 or location>=1100 or not Membership.military_valid(world.militaries[location]):return _missing("4436F0 leader location military",leader_ref)
				for key: String in ["members_main","members_prisoner","members_status5","members_status6"]:
					if not _known(world.militaries[location],key):return _missing("leader military."+key,location)
				if int(person["status_code"])==2:
					var removal:=_advisor_removal(world,leader_ref,services)
					if int(removal["error"])!=OK:return removal["error"] as Error
					plan["clear_advisor_index"]=int(removal["force_index"])
				plan["leader_ref"]=leader_ref
		plans.append(plan)
	for plan: Dictionary in plans:
		var index:=int(plan["index"])
		var force: Dictionary=world.forces[index]
		if bool(plan["canonical"]):
			force["native_field_20"]=int(plan["native_field_20"]) #43F810→46A670 writes+20; +1C is input only.
			if bool(plan["mark_flag4"]):force["flags_raw"]=Calc.u32(int(force["flags_raw"])|4) #4433E0(1).
		if bool(plan["normalize_leader"]) and plan.has("leader_ref"):
			#455210 passes this force's CURRENT+BC;4436F0's change notification
			#condition(new!=old) is consequently false in this initialization call.
			for person_ref: int in plan["personnel"]:
				if int(world.persons[person_ref]["status_code"])==1:world.persons[person_ref]["status_code"]=3
			var leader_ref:=int(plan["leader_ref"])
			var leader: Dictionary=world.persons[leader_ref]
			if plan.has("clear_advisor_index") and int(plan["clear_advisor_index"])>=0:
				world.forces[int(plan["clear_advisor_index"])]["advisor_person_ref"]=-1
			if int(leader["status_code"])!=0:leader["status_code"]=1
			Membership.attach(leader_ref,int(leader["location_military_index"]),false,world.persons,world.militaries)
			force["leader_person_index"]=leader_ref-0x20000 #43E540 unconditional+BC.
	return OK

func _metric(world: RefCounted,index: int,services: RefCounted) -> Dictionary:
	#4432D0: one sealed-Item term, one emperor-location term, raw+1C, cities.
	var force: Dictionary=world.forces[index]
	if not _known(force,"native_field_1c"):return _error("force+1C",index)
	var leader:=_leader(world,index)
	var sealed:=false
	if leader>=0 and world.persons.has(0x20000+leader) and Membership.person_valid(world.persons[0x20000+leader]):
		var seal_ref:=0x70000+79
		if not world.items.has(seal_ref):return _error("Item79",seal_ref)
		var seal: Dictionary=world.items[seal_ref]
		for field: String in ["identity_type_code","identity_index","native_field_4c"]:
			if not _known(seal,field):return _error("Item79."+field,seal_ref)
		if int(seal["identity_type_code"])==7 and (int(seal["identity_index"]) & 65535)!=65535 and int(seal["native_field_4c"])!=0:
			if not _known(world.persons[0x20000+leader],"items"):return _error("leader+108 Item list",leader)
			sealed=world.persons[0x20000+leader]["items"].has(seal_ref)
	var result:=_emperor_source(world)
	if int(result["error"])!=OK:return result
	var emperor_source:=int(result["source_object_ref"])
	var controls_emperor:=false
	if emperor_source!=-1:
		if not world.source_objects.has(emperor_source):return _error("4585D0 source object",emperor_source)
		if services._source_valid(emperor_source):
			var object: Dictionary=world.source_objects[emperor_source]
			if int(object["identity_type_code"]) in [4,5]:
				for key: String in ["type_index","durability_raw","parent_city_object_ref"]:
					if not _known(object,key):return _error("building."+key,emperor_source)
			var canonical: int=services._canonical_force_index(services._source_raw_force(emperor_source))
			controls_emperor=leader==(_leader(world,canonical) if _force_valid(world,canonical) else -1)
	var city_value:=0
	#43DC00 includes every valid force with the same canonical leader pointer.
	for related in 50:
		if not _force_valid(world,related) or _leader(world,related)!=leader:continue
		var other: Dictionary=world.forces[related]
		if not _known(other,"members_city"):return _error("force+78 city list",related)
		for city_ref: int in other["members_city"]:
			if not world.source_objects.has(city_ref):return _error("force city record",city_ref)
			var city: Dictionary=world.source_objects[city_ref]
			for field: String in ["population_civilian","population_military","native_field_1c4"]:
				if not _known(city,field):return _error("city."+field,city_ref)
			var population:=Calc.i32(int(city["population_civilian"])+int(city["population_military"]))
			var support:=Calc.limsub_i32(int(city["native_field_1c4"]),300)
			city_value=Calc.i32(city_value+Calc.muldiv_i32(population,support,1000)/5000)
	var total:=Calc.i32(int(force["native_field_1c"])+city_value+(100 if sealed else 0)+(100 if controls_emperor else 0))
	return {"error":OK,"value":Calc.minmax_i32(total,0,1000)}

func emperor_source(world: RefCounted) -> Dictionary:
	#Shared original458540/44F460 lookup; callers still resolve442660 themselves.
	return _emperor_source(world)

func _emperor_source(world: RefCounted) -> Dictionary:
	#458540: clock bit0 disables this lookup; else portrait-key563/564/565.
	if (int(world.clock_flags[0]) & 1)!=0:return {"error":OK,"source_object_ref":-1}
	var chosen: Dictionary={}
	for key in [563,564,565]:
		for slot in 850:
			var person: Dictionary=world.persons[0x20000+slot]
			if not Membership.person_valid(person):continue
			if not _known(person,"native_field_3c"):return _error("Person+3C legacy key",0x20000+slot)
			if int(person["native_field_3c"])==key:
				if int(person["status_code"])!=8:chosen=person
				break #455660 returns the first valid key match, even when status8.
		if not chosen.is_empty():break
	if chosen.is_empty():return {"error":OK,"source_object_ref":-1}
	if not _known(chosen,"location_military_index"):return _error("emperor Person+F4",0)
	var location:=int(chosen["location_military_index"])
	if location<0 or not Membership.military_valid(world.militaries[location]):return {"error":OK,"source_object_ref":-1}
	var component: Dictionary=world.militaries[location]
	if not _known(component,"flags_raw") or not _known(component,"reference_64"):return _error("emperor military+20/+64",location)
	var flags:=int(component["flags_raw"])
	if (flags & 1)!=0:return {"error":OK,"source_object_ref":int(component["reference_64"])}
	if (flags & 2)!=0:return {"error":OK,"source_object_ref":-1}
	if not _known(component,"order"):return _error("emperor military command",location)
	var kind: int=component["order"].current_type(int(component["military_status_code"]))
	return {"error":OK,"source_object_ref":-1 if kind>=38 and kind<=52 else int(component["reference_64"])}

func _personnel(world: RefCounted,index: int) -> Dictionary:
	#43E1D0: global Person order,471700 raw-force filter then471030 statuses0..3.
	var people: Array[int]=[]
	for slot in 850:
		var ref:=0x20000+slot
		var person: Dictionary=world.persons[ref]
		if not Membership.person_valid(person) or not int(person["status_code"]) in [0,1,2,3]:continue
		if not _known(person,"location_military_index"):return _error("Person+F4",ref)
		var location:=int(person["location_military_index"])
		if location<0:continue
		var component: Dictionary=world.militaries[location]
		if not Membership.military_valid(component):continue
		if not _known(component,"owner_force_index"):return _error("military+74",location)
		if int(component["owner_force_index"])==index:people.append(ref)
	return {"error":OK,"persons":people}

func _advisor_removal(world: RefCounted,person_ref: int,services: RefCounted) -> Dictionary:
	#44D540(old2,new1,0)→44DE80→43E580 and conditional43E5B0(0).
	var person: Dictionary=world.persons[person_ref]
	var location:=int(person["location_military_index"])
	var canonical: int=services._canonical_force(world.militaries[location])
	if not _force_valid(world,canonical):return {"error":OK,"force_index":-1}
	var root:=canonical
	var seen: Dictionary={}
	while true:
		if seen.has(root):return _error("43E580 nonterminating parent cycle",root)
		seen[root]=true
		if not _known(world.forces[root],"parent_force_index"):return _error("force+B8",root)
		var parent:=int(world.forces[root]["parent_force_index"])
		if parent==root:break
		if parent<0 or parent>=50:return _error("43E580 parent pointer",root)
		root=parent
	if not _known(world.forces[root],"advisor_person_ref"):return _error("force+C0",root)
	var clear: bool=root==canonical and int(world.forces[root]["advisor_person_ref"])==person_ref
	return {"error":OK,"force_index":canonical if clear else -1}

static func _force_valid(world: RefCounted,index: int) -> bool:
	if index<0 or index>=50:return false
	var force: Dictionary=world.forces[index]
	return int(force["identity_type_code"])==1 and (int(force["identity_index"]) & 65535)!=65535 and int(force["leader_person_index"])>=0
static func _leader(world: RefCounted,index: int) -> int:
	return int(world.forces[int(world.forces[index]["parent_force_index"])]["leader_person_index"])
static func _known(record: Dictionary,field: String) -> bool:return record.has(field) and record[field]!=null
func _error(field: String,ref: int) -> Dictionary:
	_missing(field,ref)
	return last_error
func _missing(field: String,ref: int) -> Error:
	last_error={"error":ERR_UNAVAILABLE,"required_native_field":field,"entity_ref":ref}
	return ERR_UNAVAILABLE
