class_name San9ForceMerge
extends RefCounted
##441950: receiver is ECX, retiring force is the stack operand. The original
##paired message is a real dependency; this port never substitutes a callback.
const Membership=preload("res://scripts/original/person_membership.gd")
const Repair=preload("res://scripts/original/world_runtime_repair.gd")
const State=preload("res://scripts/original/world_state_transaction.gd")
const Calc=preload("res://scripts/original/san_calc.gd")
const Lifecycle=preload("res://scripts/original/unit_lifecycle.gd")

func prepare(world: RefCounted,receiver_index: int,retiring_index: int,spatial_cache: RefCounted=null) -> Dictionary:
	var candidate: RefCounted=State.copy_gameplay_state(world)
	var result:=process_in_staged_world(candidate,receiver_index,retiring_index,spatial_cache)
	if int(result["error"])==OK:result["world_state"]=candidate
	return result

func process_in_staged_world(world: RefCounted,receiver_index: int,retiring_index: int,spatial_cache: RefCounted=null) -> Dictionary:
	var services: RefCounted=Repair._services(world)
	if not services._force_valid(retiring_index):return {"error":OK,"native_return":null,"changed":false}
	var retiring: Dictionary=world.forces[retiring_index]
	#43F9D0 v3C follows one parent before reading v40/flags bit0.
	if (int(world.forces[int(retiring["parent_force_index"])]["flags_raw"])&1)!=0:
		return {"error":ERR_UNAVAILABLE,"required_original_va":0x433b40,"message_ids":[0x1c0e,0x2707],"receiver_force_index":receiver_index,"field":"Original paired merge notification required"}
	if spatial_cache==null:return {"error":ERR_UNCONFIGURED,"required_original_va":0x475980,"field":"Actual Doc-retained force cache required"}
	#The cache is prepared before any candidate writes and committed with the
	#world only after every original operand has been resolved.
	var cache_check: Dictionary=spatial_cache.prepare_invalidation(world,receiver_index)
	if int(cache_check["error"])!=OK:return cache_check
	var receiver: Dictionary=world.forces[receiver_index]
	#43E140/471700: all valid Persons with this raw force, including EC prisoners.
	for slot in 850:
		var person: Dictionary=world.persons[0x20000+slot]
		if not Membership.person_valid(person) or Membership.raw_force(person,world.militaries)!=retiring_index:continue
		if int(person["status_code"])==0:receiver["leader_person_index"]=slot #43E540.
		elif int(person["status_code"])==1:person["status_code"]=3 #44D540(3,0).
	#43FD70/90 copy and clear the original +98 list, then 43E460 AddTail.
	var units: Array=retiring["members_military"].duplicate()
	retiring["members_military"].clear()
	for index: int in units:Lifecycle.register_with_force(index,receiver_index,world.militaries,world.forces)
	#43FD00/20 copy and clear +78;4356F0 writes the embedded owner's pointer.
	var cities: Array=retiring["members_city"].duplicate()
	retiring["members_city"].clear()
	for reference: int in cities:
		if not services._source_valid(reference):continue
		receiver["members_city"].append(reference)
		world.militaries[int(world.source_objects[reference]["military_index"])]["owner_force_index"]=receiver_index
	#43E2E0/46CDB0 runs after city owners changed. Class7..10 facilities
	#inherit city ownership; they are excluded, rather than written directly.
	for index in 250:
		var reference:=0x50000+index if index<50 else 0x40000+index-50
		if not services._source_valid(reference):continue
		var object: Dictionary=world.source_objects[reference]
		var kind:=int(object["type_index"])
		var category: int=Lifecycle.FACILITY_CLASSES[kind] if kind>=0 and kind<17 else 11
		if ((kind<0 or kind>=17) and int(object["durability_raw"])==0) or (category>=7 and category<=10):continue
		if services._source_raw_force(reference)==retiring_index:world.militaries[int(object["military_index"])]["owner_force_index"]=receiver_index
	#4556B0 considers every valid Person, without a status predicate.
	if retiring_index!=receiver_index:
		for person: Dictionary in world.persons.values():
			if Membership.person_valid(person) and int(person["prisoner_force_index"])==retiring_index:person["prisoner_force_index"]=receiver_index
	receiver["funds"]=Calc.limadd_i32(int(receiver["funds"]),int(retiring["funds"]),1000000)
	receiver["food"]=Calc.limadd_i32(int(receiver["food"]),int(retiring["food"]),1000000)
	#455500's packed object is Force+0C, independent of other_force_index+C4.
	clear_force_references_in_staged_world(world,retiring_index)
	reset_force(retiring,retiring_index)
	var cache_plan: Dictionary=spatial_cache.prepare_invalidation(world,receiver_index)
	return {"error":OK,"native_return":null,"changed":true,"spatial_cache":spatial_cache,"cache_plan":cache_plan}

static func clear_force_references_in_staged_world(world: RefCounted,retiring_index: int) -> void:
	var services: RefCounted=Repair._services(world)
	for force: Dictionary in world.forces:
		if not services._force_valid(int(force["identity_index"])):continue
		if int(force["other_force_index"])==retiring_index:force["other_force_index"]=-1
		var packed:=int(force["native_field_c"])
		var selector_kind:=Calc.get_bit_u32(packed,0xf000)
		var selector_index:=Calc.get_bit_u32(packed,0x0fff0000)-1
		if selector_kind==2 and selector_index==retiring_index:
			force["native_field_c"]=Calc.i32(Calc.set_bit_u32(Calc.set_bit_u32(packed,0xf000,0),0x0fff0000,0))

func apply(world: RefCounted,plan: Dictionary) -> Error:
	if int(plan["error"])!=OK:return int(plan["error"]) as Error
	if not State.rng_is_current(world,plan["world_state"]):return ERR_BUSY
	if bool(plan["changed"]):
		var error: Error=plan["spatial_cache"].apply_prepared(plan["cache_plan"])
		if error!=OK:return error
	State.commit_gameplay_state(world,plan["world_state"])
	return OK

static func reset_force(force: Dictionary,index: int) -> void:
	#4403C0 preserves identity,+0C,+28,+2C and untouched bytes. It does not
	#replace the entity with a constructor template or clear unknown fields.
	force["country_title_index"]=-1
	for field in ["funds","food","native_field_1c","native_field_20","native_field_24"]:force[field]=0
	force["rank_code"]=8
	force["flags_raw"]=0xf00
	force["relations"].fill(50)
	force["tactic_flags_raw"].fill(0)
	force["members_city"].clear()
	force["members_military"].clear()
	force["leader_person_index"]=-1
	force["advisor_person_ref"]=-1
	force["other_force_index"]=-1
	force["parent_force_index"]=index
	force["native_field_c8"]=0
	force["native_field_cc"]=-1
	force["native_field_d0"]=0
