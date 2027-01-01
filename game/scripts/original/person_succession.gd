class_name San9PersonSuccession
extends RefCounted
## Original successor keys/ordering and isolated state continuation. Actual
## dialog results and441C30's portrait/paired consumers remain prerequisites.
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const Repair=preload("res://scripts/original/world_runtime_repair.gd")
const State=preload("res://scripts/original/world_state_transaction.gd")
const Stats=preload("res://scripts/original/person_stats.gd")
const ForceInitialization=preload("res://scripts/original/force_initialization.gd")
#44D9D0 real byte/jump tables44DA34/44DA44/44DA80, source Person+3C.
const ALIAS_PRIORITY: Dictionary={3:1,4:1,66:1,36:2,61:2,64:2,5:3,27:3,32:3,38:3,60:3,62:3,63:3,74:3,68:4,520:4,530:4}

static func key(world: RefCounted,person_ref: int) -> Dictionary:
	var person: Dictionary=world.persons[person_ref]
	for field in ["identity_index","native_field_48","native_field_90","native_field_94","native_field_3c","native_field_50","native_field_58","native_field_60","native_field_68"]:
		if not person.has(field) or person[field]==null:return {"error":ERR_UNAVAILABLE,"required_native_field":"Person."+field}
	var services: RefCounted=Repair._services(world)
	var canonical: int=services._canonical_force_index(Membership.raw_force(person,world.militaries))
	var ruler_ref: int=0x20000+int(services._force_leader(canonical)) if services._force_valid(canonical) else -1
	var younger_related:=false
	var same_94:=false
	var same_90:=false
	if ruler_ref!=-1 and Membership.person_valid(world.persons[ruler_ref]):
		var ruler: Dictionary=world.persons[ruler_ref]
		#44CFB0 checks either identity against the other Person+94;
		#44CE30 then compares live44CDD0 values. No family-name matching.
		var related: bool=int(person["identity_index"])==int(ruler["native_field_94"]) or int(person["native_field_94"])==int(ruler["identity_index"])
		younger_related=related and _age(world,person)<_age(world,ruler)
		same_94=int(person["native_field_94"])!=-1 and int(person["native_field_94"])==int(ruler["native_field_94"])
		same_90=int(person["native_field_90"])!=-1 and int(person["native_field_90"])==int(ruler["native_field_90"])
	var relation_bits: int=((2 if younger_related else 0)|(1 if same_94 else 0))<<8
	var age_value: int=_age(world,person) if same_90 else 0
	#44D9D0 never writes EDX. The original44DB70 preserves age_value
	#in that register across its alias-table call; decompiled u64 is an artifact.
	var packed: int=Calc.u32((int(ALIAS_PRIORITY.get(int(person["native_field_3c"]),0))|Calc.u32((age_value|relation_bits)<<4))<<12)
	var total:=Calc.i32(int(person["native_field_50"])+int(person["native_field_58"])+int(person["native_field_60"])+int(person["native_field_68"]))
	return {"error":OK,"key":Calc.u32(total|packed)}

static func _age(world: RefCounted,person: Dictionary) -> int:
	return Calc.i32(int(world.calendar.date()["year"])-Calc.i32(int(person["native_field_48"])+130)+1)

static func ranked_candidates(world: RefCounted,force_index: int,player_dialog: bool=false) -> Dictionary:
	#443610→43FC40→43DE70: original850 Person enumeration, validity,
	#status mask0F and44C0B0/441810 raw-Force ruler-pointer equality.
	var services: RefCounted=Repair._services(world)
	if not services._force_valid(force_index):return {"error":OK,"person_refs":[],"keys":[]}
	var ruler: int=services._force_leader(force_index)
	var people: Array[int]=[]
	var keys: Array[int]=[]
	for slot in 850:
		var reference:=0x20000+slot
		var person: Dictionary=world.persons[reference]
		if not Membership.person_valid(person) or not int(person["status_code"]) in [0,1,2,3]:continue
		var owner:=Membership.raw_force(person,world.militaries)
		if not services._force_valid(owner) or services._force_leader(owner)!=ruler:continue
		var result:=player_key(world,reference) if player_dialog else key(world,reference)
		if int(result["error"])!=OK:return result
		people.append(reference)
		keys.append(int(result["key"]))
	#46F610(callback43FFA0,0)→46F430 is stable insertion descending by
	#SIGNED32 key (46F534 JGE), not unsigned sorting or an ID tie breaker.
	for index in range(1,people.size()):
		var position:=index
		while position>=1 and Calc.i32(keys[position-1])<Calc.i32(keys[position]):
			var old_ref:=people[position-1]
			var old_key:=keys[position-1]
			people[position-1]=people[position]
			keys[position-1]=keys[position]
			people[position]=old_ref
			keys[position]=old_key
			position-=1
	return {"error":OK,"person_refs":people,"keys":keys}

static func player_key(world: RefCounted,person_ref: int) -> Dictionary:
	#443510 copies the same candidate list but uses43FFE0, not43FFA0.
	var person: Dictionary=world.persons[person_ref]
	var packed:=Calc.u32(Calc.i32(10-int(person["status_code"]))<<8)
	var rank:=int(person["official_rank_index"])
	if rank>=0 and rank<77:packed|=77-rank
	var total:=Calc.i32(int(person["native_field_50"])+int(person["native_field_58"])+int(person["native_field_60"])+int(person["native_field_68"]))
	return {"error":OK,"key":Calc.u32(total|Calc.u32(packed<<12))}

static func player_selection_request(world: RefCounted,force_index: int) -> Dictionary:
	#This describes the unresolved actual570380 call. Returning a request is
	#not a dialog result and never triggers441C30 or cancellation441DB0.
	var ranked:=ranked_candidates(world,force_index,true)
	if int(ranked["error"])!=OK:return ranked
	return {"error":ERR_UNAVAILABLE,"required_original_va":0x570380,"field":"Original Person successor-selection modal required",
		"before_message_id":0x1c0f,"title_message_id":0x1c10,"caller_pointer":0x66c7c0,"mode_raw":2,"last_argument_raw":0,
		"person_refs":ranked["person_refs"],"keys":ranked["keys"],"cancel_entry_va":0x441db0,"accepted_entry_va":0x441c30}

static func adjust_affinity_in_staged_world(world: RefCounted,force_index: int) -> Dictionary:
	#440050/43DDE0 includes all valid raw-force ruler matches, including
	#status4 via saved EC. This selector has no43DE70 status0..3 filter.
	var services: RefCounted=Repair._services(world)
	var ruler:=int(services._force_leader(force_index))
	var ruler_ref:=0x20000+ruler
	var matched: Array[int]=[]
	for slot in 850:
		var reference:=0x20000+slot
		var person: Dictionary=world.persons[reference]
		if not Membership.person_valid(person):continue
		var owner:=Membership.raw_force(person,world.militaries)
		if not services._force_valid(owner) or services._force_leader(owner)!=ruler:continue
		if reference==ruler_ref:continue
		#44CEC0: original SanCalc calc_nisa,150 circular wrap, signed min50.
		var distance:=50
		if Membership.person_valid(world.persons[ruler_ref]):
			distance=Calc.calc_nisa(int(person["native_field_6c"]),int(world.persons[ruler_ref]["native_field_6c"]))
			if distance>75:distance=Calc.i32(150-distance)
			distance=Calc.min_i32(distance,50)
		#44DE60→44DDB0→44CA60 decrements the relevant affinity byte.
		var canonical: int=services._canonical_force_index(owner)
		if services._force_valid(canonical):
			var affinity_index:=int(world.forces[int(world.forces[canonical]["parent_force_index"])]["identity_index"])
			if affinity_index>=0 and affinity_index<50:
				var affinity: PackedByteArray=person["force_affinity_raw"]
				affinity[affinity_index]=Calc.limsub_i32(int(affinity[affinity_index]),distance/2)&255
				person["force_affinity_raw"]=affinity
		matched.append(reference)
	return {"error":OK,"native_return":null,"person_refs":matched}

static func prepare_selected_state_after_observers(world: RefCounted,force_index: int,selected_ref: int,spatial_cache: RefCounted=null) -> Dictionary:
	#Only441D01..441D6F's state continuation, after the real433490/433B40
	#events. This helper has no live apply API and does not stand in for441C30.
	var candidate: RefCounted=State.copy_gameplay_state(world)
	var selected: Dictionary=candidate.persons[selected_ref]
	var services: RefCounted=Repair._services(candidate)
	var old_ruler:=int(services._force_leader(force_index))
	var old_parent:=int(candidate.forces[force_index]["parent_force_index"])
	#44D540(0,0) unregisters a previous advisor through its current realm.
	if int(selected["status_code"])==2:
		var removal: Dictionary=ForceInitialization.new()._advisor_removal(candidate,selected_ref,services)
		if int(removal["error"])!=OK:return removal
		if int(removal["force_index"])>=0:candidate.forces[int(removal["force_index"])]["advisor_person_ref"]=-1
	selected["status_code"]=0
	if int(selected["official_rank_index"])!=-1:
		selected["official_rank_index"]=-1
		var refreshed:=Stats.refresh(selected,candidate.items,candidate.definitions)
		if int(refreshed["error"])!=OK:return refreshed
	#441D1B calls selected.v34 AFTER the status store, not the input force.
	var raw_force:=Membership.raw_force(selected,candidate.militaries)
	var raw_leader:=int(candidate.forces[raw_force]["leader_person_index"])
	if raw_leader!=old_ruler and raw_leader!=selected_ref-0x20000:
		var former: Dictionary=candidate.persons[0x20000+raw_leader]
		if int(former["status_code"])==2:
			var removal: Dictionary=ForceInitialization.new()._advisor_removal(candidate,0x20000+raw_leader,services)
			if int(removal["error"])!=OK:return removal
			if int(removal["force_index"])>=0:candidate.forces[int(removal["force_index"])]["advisor_person_ref"]=-1
		former["status_code"]=3
	candidate.forces[raw_force]["leader_person_index"]=selected_ref-0x20000 #43E540 this=rawForce.
	Membership.attach(selected_ref,int(selected["location_military_index"]),false,candidate.persons,candidate.militaries)
	var merge_plan: Dictionary={}
	if old_parent!=raw_force:
		merge_plan=load("res://scripts/original/force_merge.gd").new().process_in_staged_world(candidate,old_parent,raw_force,spatial_cache)
		if int(merge_plan["error"])!=OK:return merge_plan
	var affinity:=adjust_affinity_in_staged_world(candidate,force_index)
	if int(affinity["error"])!=OK:return affinity
	var loss: RefCounted=load("res://scripts/original/unit_loss.gd").new()
	var error: Error=loss._check_order_reference_refresh(candidate,selected_ref)
	if error!=OK:return loss.last_error
	return {"error":OK,"world_state":candidate,"merge_plan":merge_plan,"required_prior_observer_entries":PackedInt32Array([0x433490,0x433b40]),"state_start_va":0x441d01,"state_end_va":0x441d6f}

static func governor_key(world: RefCounted,person_ref: int) -> Dictionary:
	#440160 calls44DAA0, NOT44DBE0. Rank NULL contributes0 and a valid
	#rank always contributes77-index;44DBE0 has different fallback/thresholds.
	var person: Dictionary=world.persons[person_ref]
	var services: RefCounted=Repair._services(world)
	var owner:=Membership.raw_force(person,world.militaries)
	var raw_leader: bool=services._force_valid(owner) and int(world.forces[owner]["leader_person_index"])==person_ref-0x20000
	var status:=int(person["status_code"])
	var bits: int=((((2 if status==0 else 0)|(1 if raw_leader else 0))<<1)|(1 if status==1 else 0))<<8
	var rank:=int(person["official_rank_index"])
	var rank_part:=0
	var priority:=0
	if rank>=0 and rank<77:
		rank_part=Calc.i32(int(world.definitions.ranks[rank]["soldier_limit"]))/1000
		priority=77-rank
	return {"error":OK,"key":Calc.u32(((Calc.u32((rank_part|bits)<<8)|priority)<<8)|int(person["native_field_68"]))}
