class_name San9UnitLifecycle
extends RefCounted
## Original independent Unit reuse/reset. This is not the whole465450 caller.
## Fields correspond to native offsets; untouched fields and identity index stay.
const Membership = preload("res://scripts/original/person_membership.gd")
const Calc = preload("res://scripts/original/san_calc.gd")
const Military = preload("res://scripts/original/military_data.gd")
const Order = preload("res://scripts/original/order_data.gd")
const Attack = preload("res://scripts/original/attack_flags.gd")
const FACILITY_CLASSES := [0,1,2,2,2,2,3,4,5,6,7,7,8,8,9,9,10]
var militaries: Array = [] # Common1100 stable component references.
var forces: Array = [] # Actual50 runtime forces, including ordered+98 list.
var persons: Dictionary = {} # Stable person references, not copied values.
var source_objects: Dictionary = {} # Source object's stable reference→native record.
var map_dimensions := Vector2i.ZERO
var definitions: RefCounted
var geometry: RefCounted
var native_operations: Dictionary = {} # Actual native ports keyed by VA.
var phase_context: Variant # Original485FA0's caller/controller this operand.
var world_context: RefCounted # Only whole-world fallbacks need Items/calendar/RNG.

func find_return_target(force_index: int, square_index: int, excluded_military_ref: int, canonical_candidates: bool=false) -> Dictionary:
	#4416C0 uses43E250(raw force);441580(...,0) uses43DF00(canonical leader).
	#Its optional441580 city-only list mode is outside this API.
	if square_index<0 or square_index>=40000:
		return {"error":OK,"target_object_ref":-1}
	if not _force_valid(force_index):
		return {"error":OK,"target_object_ref":-1}
	var candidates: Array[int]=[]
	for location in 250:
		#CChiikiBuildingList:46C9A0 count250;477100→454DF0 in this exact order.
		var reference:=0x50000+location if location<50 else 0x40000+location-50
		if not source_objects.has(reference):
			return {"error":ERR_UNAVAILABLE,"required_native_field":"complete250 building objects","missing_object_ref":reference}
		if not _source_valid(reference): continue
		var object: Dictionary=source_objects[reference]
		var type_index:=int(object["type_index"])
		var category: int=FACILITY_CLASSES[type_index] if type_index>=0 and type_index<17 else 11
		var durability:=int(object["durability_raw"])
		#46CD40/46CC80 reject empty, bit15 and class7..10.
		if ((type_index<0 or type_index>=17) and durability==0) or (durability & 0x8000)!=0 or (category>=7 and category<=10): continue
		var owner:=_source_raw_force(reference)
		var matches: bool
		if canonical_candidates:
			var canonical:=_canonical_force_index(owner)
			var leader: int=_force_leader(canonical) if _force_valid(canonical) else -1
			matches=leader==_force_leader(force_index)
		else:
			matches=owner==force_index
		if matches: candidates.append(reference)
	if excluded_military_ref>=0:
		var excluded: Dictionary=militaries[excluded_military_ref]
		if Membership.military_valid(excluded) and (int(excluded["flags_raw"]) & 1)!=0:
			var source_ref:=int(excluded["reference_64"])
			if source_ref!=-1 and _source_valid(source_ref):
				var index:=candidates.find(source_ref)
				if index>=0: candidates.remove_at(index)
	#43FC70→45CF30 uses actual component current-square pointers, not path costs.
	var origin:=_square_center(square_index)
	var best_ref: int=-1
	var best_distance:=0
	for reference: int in candidates:
		var component: Dictionary=militaries[int(source_objects[reference]["military_index"])]
		if not component.has("current_square_index") or component["current_square_index"]==null or (int(component["current_square_index"])<0 or int(component["current_square_index"])>=40000):
			return {"error":ERR_UNAVAILABLE,"required_native_field":"candidate military+0x78","candidate_ref":reference}
		var target:=_square_center(int(component["current_square_index"]))
		var dx:=Calc.i32(origin.x-target.x)
		var dy:=Calc.i32(origin.y-target.y)
		var distance:=Calc.sqr(Calc.i32(Calc.mul_low32(dx,dx)+Calc.mul_low32(dy,dy)))
		if distance==0: return {"error":OK,"target_object_ref":reference}
		if distance>0 and (best_ref<0 or distance<best_distance):
			best_ref=reference
			best_distance=distance
	return {"error":OK,"target_object_ref":best_ref}

func _square_center(square_index: int) -> Vector2i:
	return Vector2i(square_index % map_dimensions.x,square_index / map_dimensions.x)*5+Vector2i(2,2)

func _force_valid(index: int) -> bool:
	if index<0 or index>=forces.size(): return false
	var force: Dictionary=forces[index]
	return int(force["identity_type_code"])==1 and (int(force["identity_index"]) & 65535)!=65535 and int(force["leader_person_index"])>=0

func _force_leader(index: int) -> int:
	#43FDE0 follows one parent when this is not its own parent; no extra filter.
	var parent:=int(forces[index]["parent_force_index"])
	assert(parent>=0 and parent<forces.size())
	return int(forces[parent]["leader_person_index"])

func cancel_personnel_original(unit_ref: int, notify: bool, preferred_force_index: int=-1, target_object_ref: int=-1) -> Dictionary:
	#465BB0 reuses personnel Units or allocates4655B0 for other military types.
	#Unported missing-target/pool-full/messages block before world mutation.
	var unit: Dictionary=militaries[unit_ref]
	if unit["members_main"].is_empty(): return {"error":OK,"applied":false}
	var old_personnel: bool=(int(unit["flags_raw"]) & 2)!=0
	var force_index:=preferred_force_index if _force_valid(preferred_force_index) else int(unit["owner_force_index"])
	var target:=target_object_ref
	var order: RefCounted=unit["order"]
	var kind: int=order.current_type(int(unit["military_status_code"]))
	if target==-1 or not _source_valid(target):target=int(unit["reference_64"]) if old_personnel or (kind>=38 and kind<=52) else -1
	var changed_owner:=false
	if target==-1 or not _source_valid(target):
		var search:=find_return_target(force_index,int(unit["current_square_index"]),unit_ref)
		if int(search["error"])!=OK: return search
		target=int(search["target_object_ref"])
		if target==-1 or not _source_valid(target):
			search=find_return_target(force_index,int(unit["current_square_index"]),unit_ref,true)
			if int(search["error"])!=OK: return search
			target=int(search["target_object_ref"])
			changed_owner=target!=-1 and _source_valid(target)
	if target==-1 or not _source_valid(target):
		return _free_members_without_return_target(unit_ref)
	if changed_owner:force_index=_source_raw_force(target)
	var first_person: int=int(unit["members_main"][0]) #460F20: first valid, no commander bit.
	if old_personnel and notify and kind!=37:
		var canonical:=_canonical_force_index(_source_raw_force(target)) if changed_owner else _canonical_force(unit)
		if _force_valid(canonical):
			if not forces[canonical].has("flags_raw") or forces[canonical]["flags_raw"]==null:
				return {"error":ERR_UNAVAILABLE,"required_native_field":"canonical force+0x34"}
			if (int(forces[canonical]["flags_raw"]) & 1)!=0 and Membership.person_valid(persons[first_person]):
				return {"error":ERR_UNAVAILABLE,"required_original_va":0x566f70}
	var destination_unit:=unit_ref
	var pool_full:=false
	if not old_personnel:
		if not _force_valid(force_index):return {"error":ERR_UNAVAILABLE,"required_original_va":0x465450,"field":"Unresolved4655B0 force"}
		var statuses:=PackedInt32Array()
		for ordinal in 850:statuses.append(int(militaries[250+ordinal]["military_status_code"]))
		var ordinal:=Military.first_unused_independent_unit(statuses)
		pool_full=ordinal<0
		if not pool_full:
			destination_unit=250+ordinal
			if int(militaries[destination_unit]["identity_index"])==65535:return {"error":ERR_UNAVAILABLE,"required_original_va":0x4655b0,"field":"Unverified reserved-slot identity domain"}
	if not pool_full:
		var plan:=_withdraw_origin(unit_ref,target,old_personnel)
		if int(plan["error"])!=OK:return plan
	if changed_owner:
		#Canonical fallback alone writes45E200 rawowner directly, with no registry edit.
		unit["owner_force_index"]=_source_raw_force(target)
		for person_ref: int in unit["members_main"].duplicate():
			if Membership.person_valid(persons[person_ref]) and int(persons[person_ref]["status_code"])==1:
				persons[person_ref]["status_code"]=3
	if pool_full:
		#465BB0 copies the original main list,455700 detaches, then435970
		#dispatches building+58→463270. It returns without reset/withdraw.
		var members: Array=unit["members_main"].duplicate()
		Membership.detach_many(members,persons,militaries)
		destination_unit=int(source_objects[target]["military_index"])
		Membership.attach_many(members,destination_unit,persons,militaries)
		return {"error":OK,"applied":true,"target_object_ref":target,"changed_owner":changed_owner,"destination_unit_ref":destination_unit,"pool_full_direct_transfer":true}
	if not old_personnel:
		var created:=initialize_personnel_original(destination_unit,force_index,target,unit["members_main"].duplicate(),int(unit["current_square_index"]),0)
		if int(created["error"])!=OK:return created
	if not Membership.military_valid(militaries[destination_unit]):return {"error":OK,"applied":false}
	var result:=withdraw_original(destination_unit,target,old_personnel)
	result["target_object_ref"]=target
	result["changed_owner"]=changed_owner
	result["destination_unit_ref"]=destination_unit
	return result

func _free_members_without_return_target(unit_ref: int) -> Dictionary:
	#465F27: currentSquare→45C8A0 region building; repeatedly RemoveHead,
	#452920(source). The original Unit is not reset here. Stage the complete
	#loop so an unresolved later death/order dependency cannot partially write.
	if world_context==null:return {"error":ERR_UNAVAILABLE,"required_original_va":0x452920,"field":"Whole-world source/Items/calendar/RNG context required"}
	var transaction: Variant=load("res://scripts/original/world_state_transaction.gd")
	var candidate: RefCounted=transaction.copy_gameplay_state(world_context)
	var unit: Dictionary=candidate.militaries[unit_ref]
	var square:=int(unit["current_square_index"])
	if square<0 or square>=candidate.grid.record_count:return {"error":ERR_UNAVAILABLE,"required_original_va":0x45c8a0,"field":"Original currentSquare pointer required"}
	var grid_services: Variant=load("res://scripts/original/world_grid_initialization.gd")
	var source: Dictionary=grid_services._source_building(candidate,square)
	var source_ref: int=-1 if source.is_empty() else int(source["object_ref"])
	var free: RefCounted=load("res://scripts/original/person_free.gd").new()
	while not unit["members_main"].is_empty():
		var person_ref:=int(unit["members_main"].pop_front())
		var result: Dictionary=free.free_with_source_in_staged_world(candidate,person_ref,source_ref)
		if int(result["error"])!=OK:return result
	if not transaction.rng_is_current(world_context,candidate):return {"error":ERR_UNAVAILABLE,"required_original_va":0x10016080,"field":"Original RNG changed during fallback preparation"}
	transaction.commit_gameplay_state(world_context,candidate)
	return {"error":OK,"applied":true,"no_return_source_free":true,"target_object_ref":-1}

func cancel_after_invalid_order(unit_ref: int, tagged_ref: int, notify: bool, force_index: int=-1) -> Dictionary:
	#468620 rewrites the personnel branch's stack to(1,0,0) before tail465BB0.
	#The nonpersonnel468570 path remains unavailable, not a no-op substitute.
	if (int(militaries[unit_ref]["flags_raw"]) & 2)!=0:
		return cancel_personnel_original(unit_ref,true,-1,-1)
	var military: Dictionary=militaries[unit_ref]
	var command: int=military["order"].current_type(int(military["military_status_code"]))
	if command<38 or command>52:return {"error":OK,"applied":false}
	var canonical:=_canonical_force(military)
	var flagged: bool=_force_valid(canonical) and (int(forces[int(forces[canonical]["parent_force_index"])]["flags_raw"])&4)!=0
	if flagged and source_objects.has(tagged_ref) and (Calc.u32(tagged_ref)>>16) in [4,5] and _source_valid(tagged_ref):return retreat_after_invalid_order(unit_ref)
	var source:=int(military["reference_64"])
	if source==-1 or not _source_valid(source):return {"error":OK,"applied":false}
	if int(military["military_status_code"]) in [1,8] and _force_valid(force_index) and int(military["order"].target_ref_raw)==tagged_ref and tagged_ref!=-1:
		return _cancel_target_without_retarget(unit_ref,tagged_ref,notify)
	return {"error":ERR_UNAVAILABLE,"required_original_va":0x468570,
		"next_original_va":0x467190,"source_operands":[tagged_ref,notify,force_index]}

func _cancel_target_without_retarget(unit_ref: int,tagged_ref: int,notify: bool) -> Dictionary:
	#467190's reached467232..299 early exit. State1/8 makes the actual
	#461A90 return without an observer. Force argument is already valid.
	var military: Dictionary=militaries[unit_ref]
	var attack_plan: Dictionary={"error":OK,"flags":{}}
	if notify:
		attack_plan=Attack.prepare_clear(self,unit_ref)
		if int(attack_plan["error"])!=OK:return attack_plan
	#46A570's this is Unit+4C: it stores ORDER+14, not World.calendar.
	military["order"].elapsed_raw=0
	if notify:
		for index: int in attack_plan["flags"]:militaries[index]["flags_raw"]=int(attack_plan["flags"][index])
		military["order"].target_ref_raw=-1
		military["reference_7c"]=-1
	return {"error":OK,"applied":true,"native_return":null,"original_467190_early_exit":true}

func retreat_after_invalid_order(unit_ref: int) -> Dictionary:
	#4642B0: this is the direct retreat assignment, distinct from4632D0's
	#personnel travel/distance update. It has no invented path-speed operand.
	var military: Dictionary=militaries[unit_ref]
	var command: int=military["order"].current_type(int(military["military_status_code"]))
	var source:=int(military["reference_64"])
	if command<38 or command>52 or source==-1 or not _source_valid(source):return {"error":OK,"applied":false,"native_return":0}
	#462670 may demolish a real temporary facility. Keep its actual dependency
	#before the reset/type assignment instead of clearing bit80000 alone.
	if (int(military["flags_raw"])&0x80000)!=0:return {"error":ERR_UNAVAILABLE,"required_original_va":0x462670,"field":"Original temporary-building demolition required"}
	military["order"].change_type_effects(-1,true)
	military["order"].set_subject(52,int(source_objects[source]["object_ref"])) #46BF20→461E40.
	military["reference_7c"]=-1
	military["flags_raw"]=Calc.u32(int(military["flags_raw"])|0x1000000|0x40000)
	military["native_field_48"]=0 #45DF60, not military+44/progress.
	military["field80_square_index"]=-1 #45E3C0.
	return {"error":OK,"applied":true,"native_return":1}

func _withdraw_origin(unit_ref: int, target_object_ref: int, use_command_destination: bool) -> Dictionary:
	if target_object_ref == -1 or not _source_valid(target_object_ref):
		return {"error":OK,"applied":false}
	if not int(source_objects[target_object_ref]["identity_type_code"]) in [4,5]:
		return {"error":ERR_UNAVAILABLE,"required_original_va":0x44abb0,"unresolved_target_object_ref":target_object_ref}
	var unit: Dictionary=militaries[unit_ref]
	var order: RefCounted=unit["order"]
	if use_command_destination:
		var status:=int(unit["military_status_code"])
		var kind: int=order.current_type(status)
		var effective: PackedInt32Array=order.effective_payload(status,int(unit["reference_64"]),true)
		if kind==38:
			#462000 table[38-21]→462385→46B500. The latter first writes
			#POINT(0,0), then tries target Building/Unit and subject Building/
			#Unit. Both exact−1 operands leave that source zero point intact.
			if int(effective[0])==-1 and int(effective[1])==-1:return {"error":OK,"origin":Vector2i.ZERO}
			return {"error":ERR_UNAVAILABLE,"required_original_va":0x46b500,"unresolved_type_code":kind}
		if not kind in [21,22,23,30,31,37,52]:
			return {"error":ERR_UNAVAILABLE,"required_original_va":0x462000,"unresolved_type_code":kind}
		return {"error":OK,"origin":_building_subject_center(int(effective[0]))}
	var square:=int(unit["current_square_index"])
	if square < 0 or square >= 40000:
		return {"error":ERR_UNAVAILABLE,"required_original_va":0x45c970}
	return {"error":OK,"origin":_square_center(square)}

func withdraw_original(unit_ref: int, target_object_ref: int, use_command_destination: bool) -> Dictionary:
	#4632D0 after actual465BB0 target/notification resolution, or a direct caller.
	var plan:=_withdraw_origin(unit_ref,target_object_ref,use_command_destination)
	if int(plan["error"])!=OK or plan.has("applied"): return plan
	var unit: Dictionary=militaries[unit_ref]
	var order: RefCounted=unit["order"]
	var status:=int(unit["military_status_code"])
	var first: Vector2i=plan["origin"]
	var target: Vector2i=geometry.subcell_center(source_objects[target_object_ref]["subcell_rect"])
	var dx:=Calc.i32(first.x-target.x)
	var dy:=Calc.i32(first.y-target.y)
	var nearest:=Calc.sqr(Calc.i32(Calc.mul_low32(dx,dx)+Calc.mul_low32(dy,dy)))
	var direct:=Calc.i32(nearest+29) / 30
	var rounded:=Calc.max_i32(Calc.i32(Calc.mul_low32(Calc.i32(direct+9)/10,10)),10)
	#All required native coordinate operands now resolved; mutate in original order.
	for person_ref: int in unit["members_main"]:
		var person: Dictionary=persons[person_ref]
		assert(Membership.person_valid(person))
		person["native_field_98"]=0
		person["flags_raw"]=Calc.set_bit_u32(int(person["flags_raw"]),0x1f0000,9)
	unit["progress_raw"]=order.withdrawn_progress(int(unit["progress_raw"]),direct,rounded,status)
	var payload: PackedInt32Array=order.effective_payload(status,int(unit["reference_64"]),true)
	var cargo:=Calc.u32(int(payload[1]))
	var cargo_kind:=cargo >> 20
	var replacement:=Order.new()
	replacement.set_subject(37,target_object_ref) #46B420:撤回37, not撤退52.
	order.copy_from(replacement)
	var effects: Dictionary=order.assignment_effects(int(unit["flags_raw"]))
	unit["reference_7c"]=int(effects["reference_7c"])
	unit["flags_raw"]=int(effects["flags_raw"])
	if cargo_kind in [7,100,101,102]:
		order.target_ref_raw=Calc.i32(cargo)
	return {"error":OK,"applied":true}

func _building_subject_center(subject_tagged_id: int) -> Vector2i:
	#46AD20 initializes(0,0), then454E70→valid building→44ABB0.
	var bits:=Calc.u32(subject_tagged_id)
	var kind:=bits >> 16
	var ordinal:=bits & 65535
	if (kind!=4 and kind!=5) or ordinal >= (200 if kind==4 else 50) or not source_objects.has(bits) or not _source_valid(bits):
		return Vector2i.ZERO
	return geometry.subcell_center(source_objects[bits]["subcell_rect"])

func launch_original(slot: Dictionary, source_object_ref: int, person_refs: Array, start_square_index: int,
		native_field_6c_ref: int, requested_soldiers: int, flag_100000: bool, flag_200000: bool) -> Dictionary:
	#485FA0 after the action's UI/eligibility checks, not a replacement for them.
	var source: Dictionary = source_objects[source_object_ref]
	#For other source classes, the original post-deduction v+C0 path remains open.
	if not int(source["identity_type_code"]) in [4,5]:
		return {"error":ERR_UNAVAILABLE,"required_original_va":0x45dd40,"unresolved_source_object_ref":source_object_ref}
	var source_component: Dictionary = militaries[int(source["military_index"])]
	if (int(source_component["flags_raw"]) & 1) == 0:
		return {"error":ERR_UNAVAILABLE,"required_original_va":0x461500,"unresolved_source_object_ref":source_object_ref}
	var force_index := _source_raw_force(source_object_ref)
	assert(force_index >= 0 and force_index < forces.size()) # Original caller requires an owner.
	var needs_pane := (int(forces[force_index]["flags_raw"]) & 1) != 0
	if needs_pane:
		for address: int in [0x508010,0x5333a0,0x533580]:
			if not native_operations.has(address):
				return {"error":ERR_UNAVAILABLE,"required_original_va":address}
	var unit_ref := int(slot["unit_ref"])
	if unit_ref < 0:
		var statuses := PackedInt32Array()
		for ordinal in 850:
			statuses.append(int(militaries[250+ordinal]["military_status_code"]))
		var ordinal := Military.first_unused_independent_unit(statuses)
		assert(ordinal >= 0) # Original485FA0 itself has no NULL allocation branch.
		unit_ref=250+ordinal
		slot["unit_ref"]=unit_ref
	var result := initialize_original(unit_ref,force_index,source_object_ref,person_refs,start_square_index,native_field_6c_ref,requested_soldiers)
	if int(result["error"]) != OK:
		return result
	#45DD40 subtracts the ORIGINAL requested operand, not the cap-adjusted value.
	source_component["soldiers"] = Calc.limsub_i32(int(source_component["soldiers"]),requested_soldiers)
	#City/facility embedded military has bit0 and original461500 preserves RECT.
	if flag_100000:
		militaries[unit_ref]["flags_raw"] = Calc.u32(int(militaries[unit_ref]["flags_raw"]) | 0x100000)
	if flag_200000:
		militaries[unit_ref]["flags_raw"] = Calc.u32(int(militaries[unit_ref]["flags_raw"]) | 0x200000)
	if needs_pane:
		#508010 returns the real pane. It is a getter, not an update notification.
		var pane: Variant = native_operations[0x508010].call(phase_context)
		native_operations[0x5333a0].call(pane,unit_ref)
		pane = native_operations[0x508010].call(phase_context)
		native_operations[0x533580].call(pane,source_object_ref)
	return {"error":OK,"unit_ref":unit_ref,"assigned_soldiers":result["assigned_soldiers"]}

func _source_raw_force(source_ref: int) -> int:
	#436300 v+34; cityclass0 owns directly, facilities can inherit parent city.
	var object: Dictionary = source_objects[source_ref]
	if int(object["identity_type_code"]) in [4,5]:
		var kind := int(object["type_index"])
		var category: int = FACILITY_CLASSES[kind] if kind >= 0 and kind < 17 else 11
		var empty := (kind < 0 or kind >= 17) and int(object["durability_raw"]) == 0
		if category != 0 and (empty or (category >= 7 and category <= 10)):
			var parent := int(object["parent_city_object_ref"])
			return _source_raw_force(parent) if _source_valid(parent) else -1
	return int(militaries[int(object["military_index"])]["owner_force_index"])

func initialize_personnel_original(unit_ref: int,force_index: int,source_object_ref: int,person_refs: Array,
		start_square_index: int,requested_soldiers: int) -> Dictionary:
	#4655B0: five operands, with NULL definition inserted before the last one.
	var result:=initialize_original(unit_ref,force_index,source_object_ref,person_refs,start_square_index,-1,requested_soldiers)
	if int(result["error"])!=OK:return result
	militaries[unit_ref]["flags_raw"]=Calc.u32(int(militaries[unit_ref]["flags_raw"])|2)
	return result

func initialize_original(unit_ref: int, force_index: int, source_object_ref: int, person_refs: Array,
		start_square_index: int, native_field_6c_ref: int, requested_soldiers: int) -> Dictionary:
	#465450's six operands, after the caller453380 has chosen a real slot.
	#Known source v+84 domains are Unit and city/facility forwarding components.
	#Other source classes are unresolved and must not silently use a morale value.
	if source_object_ref != -1 and not int(source_objects[source_object_ref]["identity_type_code"]) in [3,4,5]:
		return {"error":ERR_UNAVAILABLE,"required_original_va":0x405840,"unresolved_source_object_ref":source_object_ref}
	#Morale is copied from real source v+84; an unresolved nullable bootstrap
	#field must not become0 through int(null) after the Unit has been reset.
	if Calc.i32(requested_soldiers)>0 and _source_valid(source_object_ref):
		var source_component: Dictionary=militaries[int(source_objects[source_object_ref]["military_index"])]
		if not source_component.has("morale") or source_component["morale"]==null:
			return {"error":ERR_UNAVAILABLE,"required_native_field":"source v+84 /military+0x38"}
	elif Calc.i32(requested_soldiers)>0:
		var source_force:=_canonical_force_index(force_index)
		if _force_valid(source_force) and (not forces[source_force].has("native_field_20") or forces[source_force]["native_field_20"]==null):
			return {"error":ERR_UNAVAILABLE,"required_native_field":"canonical force+0x20"}
	var unit: Dictionary = militaries[unit_ref]
	reset_independent(unit)
	unit["military_status_code"] = 1 #45EBB0(1) also clears+28.
	unit["status_timer_raw"] = 0
	unit["owner_force_index"] = force_index
	register_with_force(unit_ref,force_index,militaries,forces)
	unit["reference_64"] = source_object_ref
	Membership.detach_many(person_refs,persons,militaries)
	Membership.attach_many(person_refs,unit_ref,persons,militaries)
	unit["reference_6c"] = native_field_6c_ref
	Membership.select_first_as_commander(unit,persons)
	var canonical := _canonical_force(unit)
	#Force+30 is forc86+26 rank_code/kans index, not country_title_index+16.
	var kans_index: int = int(forces[canonical]["rank_code"]) if canonical >= 0 else -1
	var limit: int = definitions.military_soldier_limit(unit,persons,kans_index)
	var assigned := Calc.min_i32(requested_soldiers,limit)
	unit["soldiers"] = Calc.min_i32(assigned,60000)
	#Reset explicitly cleared+78 and+70.461500 thus uses the troop-side branch.
	geometry.rebuild_after_soldiers(unit,map_dimensions,-1,-1)
	if assigned > 0:
		if _source_valid(source_object_ref):
			var component := int(source_objects[source_object_ref]["military_index"])
			unit["morale"] = int(militaries[component]["morale"]) # Source v+84.
		else:
			#Unit v+38=446890→v+30→43F830; invalid force returns0.
			unit["morale"] = Calc.i32(40 + Calc.sqr(int(forces[canonical]["native_field_20"]))) if _force_valid(canonical) else 0
	if start_square_index >= 0 and start_square_index < 40000:
		#44AD30→45CE60 reads the real square ID using native map width.
		var map_point := Vector2i(start_square_index % map_dimensions.x,start_square_index / map_dimensions.x)
		geometry.set_subcell_position(unit,map_point * 5 + Vector2i(2,2),map_dimensions.x)
	return {"error":OK,"native_return":1,"assigned_soldiers":assigned}

func _canonical_force(unit: Dictionary) -> int:
	#45E0B0/43ECB0/43E4C0: force validity checks its own leader pointer.
	return _canonical_force_index(int(unit["owner_force_index"]))

func _canonical_force_index(owner: int) -> int:
	if owner < 0 or owner >= forces.size():
		return -1
	var force: Dictionary = forces[owner]
	if int(force["identity_type_code"]) != 1 or (int(force["identity_index"]) & 65535) == 65535 or int(force["leader_person_index"]) < 0:
		return -1
	return int(force["parent_force_index"])

func building_subject_valid(unit_ref: int, subject_tagged_id: int) -> bool:
	#46B230 shared by originalMove22 and other specific command classes.
	#454E70 resolves only tagged type4/5, then435380 nonempty and45E1B0
	#canonical-pointer equality. NULL==NULL remains true in the last predicate.
	var bits := Calc.u32(subject_tagged_id)
	var kind := bits >> 16
	var ordinal := bits & 65535
	if (kind != 4 and kind != 5) or ordinal >= (200 if kind == 4 else 50):
		return false
	#source_objects here is indexed by each original object's tagged identity.
	if not source_objects.has(bits) or not _source_valid(bits):
		return false
	var object: Dictionary = source_objects[bits]
	var type_index := int(object["type_index"])
	if (type_index < 0 or type_index >= 17) and int(object["durability_raw"]) == 0:
		return false
	return _canonical_force(militaries[unit_ref]) == _canonical_force_index(_source_raw_force(bits))

func transfer_subject_valid(unit_ref: int,subject_tagged_id: int) -> bool:
	#46BFF0 used by type23: unlike46B230 it permits an empty source and
	#a NULL/invalid target canonical Force. Otherwise45E1B0 compares the
	#Unit's v30 with the target canonical Force's own v30 pointer.
	var bits:=Calc.u32(subject_tagged_id)
	var kind:=bits>>16
	var ordinal:=bits&65535
	if not kind in [4,5] or ordinal>=(200 if kind==4 else 50):return false
	if not source_objects.has(bits) or not _source_valid(bits):return false
	var canonical:=_canonical_force_index(_source_raw_force(bits))
	if not _force_valid(canonical):return true
	return _canonical_force(militaries[unit_ref])==int(forces[canonical]["parent_force_index"])

func _source_valid(source_ref: int) -> bool:
	if source_ref == -1:
		return false
	var object: Dictionary = source_objects[source_ref]
	var component: Dictionary = militaries[int(object["military_index"])]
	if int(object["identity_type_code"]) == 3:
		return Membership.military_valid(component)
	#43AC60/435D40 andv+44=4350C0→military rawstate==0.
	return (int(object["identity_index"]) & 65535) != 65535 and int(component["military_status_code"]) != 0

static func reset_independent(unit: Dictionary) -> void:
	#4615E0→44AAE0 clears common+08/RECT;4467B0 changes only identity type.
	unit["native_field_08"] = 0
	unit["identity_type_code"] = 3
	unit["owner_force_index"] = -1
	unit["flags_raw"] = 0
	unit["military_status_code"] = 0
	unit["status_timer_raw"] = 0 #46A690 ->+28
	unit["soldiers"] = 0 #45DCE0; v+C0 sees state0 and leaves an empty RECT.
	unit["secondary_count_raw"] = 0
	unit["progress_raw"] = 0
	unit["native_field_48"] = 0
	unit["native_field_2c"] = 4
	#45EC50(-1,0) alone retains the other payload words; the next two native
	#calls45DED0/45DEE0 explicitly clear subject/target. Option/elapsed survive.
	unit["order"].change_type_effects(-1, false)
	unit["order"].subject_ref_raw = -1
	unit["order"].target_ref_raw = -1
	unit["reference_64"] = -1
	unit["reference_68"] = -1
	#44AEF0(0,0) sets a point; its transient square is then explicitly cleared.
	unit["subcell_rect"] = Rect2i()
	unit["current_square_index"] = -1
	unit["reference_7c"] = -1
	unit["reference_6c"] = -1
	unit["reference_70"] = -1
	for key: String in ["members_main", "members_prisoner", "members_status5", "members_status6"]:
		unit[key].clear() #5180E0 removes all nodes in each original CPtrList.
	unit["field80_square_index"] = -1
	#No write to+38 morale,+3C,+40 or identity's low16 occurs in4615E0.

static func register_with_force(unit_ref: int, force_index: int, militaries: Array, forces: Array) -> void:
	#43E460 checks the military operand, AddTail without dedup, then writes+74.
	var unit: Dictionary = militaries[unit_ref]
	if Membership.military_valid(unit):
		forces[force_index]["members_military"].append(unit_ref)
		unit["owner_force_index"] = force_index

static func remove_from_force_list(unit_ref: int, militaries: Array, forces: Array) -> bool:
	#45DE30→43E490 removes first matching+98 node. It DOES NOT clear owner+74.
	#The native result says whether the owner force was valid, not node removal.
	var unit: Dictionary = militaries[unit_ref]
	var owner := int(unit["owner_force_index"])
	if owner < 0 or owner >= forces.size():
		return false
	var force: Dictionary = forces[owner]
	if int(force["identity_type_code"]) != 1 or (int(force["identity_index"]) & 65535) == 65535 or int(force["leader_person_index"]) < 0:
		return false
	if Membership.military_valid(unit):
		var index: int = force["members_military"].find(unit_ref)
		if index >= 0:
			force["members_military"].remove_at(index)
	return true

static func set_field80_square_index(military: Dictionary,square_index: int) -> void:
	#45E3C0 stores a Square pointer; engine callers pass a real typed Square
	#index or−1(NULL). Native addresses are confined to source-data decoding.
	military["field80_square_index"]=square_index
