class_name San9UnitLoss
extends RefCounted
## Original4669A0 no-opponent gameplay preparation and4617F0 finalization.
## Map/Doc observer consumption is a required independent apply dependency.
const Order=preload("res://scripts/original/order_data.gd")
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const Lifecycle=preload("res://scripts/original/unit_lifecycle.gd")
const State=preload("res://scripts/original/world_state_transaction.gd")
const Repair=preload("res://scripts/original/world_runtime_repair.gd")
const Grid=preload("res://scripts/original/world_grid_initialization.gd")
const Notifications=preload("res://scripts/original/notification_queue.gd")
const Captivity=preload("res://scripts/original/person_captivity.gd")
const Commanders=preload("res://scripts/original/commander_prepare.gd")
const Dispatch=preload("res://scripts/original/daily_dispatch.gd")
var last_error: Dictionary={}

func process_no_opponent(world: RefCounted,index: int,forced: bool,person_ref: int=-1,message_vm: RefCounted=null,
		notification_queue: RefCounted=null,actor_registry: RefCounted=null,deferred_context: Variant=null) -> Dictionary:
	var result:=prepare_no_opponent(world,index,forced,person_ref,message_vm)
	if int(result["error"])==OK:
		var error:=apply_no_opponent(world,result,notification_queue,actor_registry,deferred_context)
		if error!=OK:
			result["error"]=error
			result["dependency"]=last_error.duplicate()
	#The pure preparation API exposes the candidate for composition; the live
	#one-call API releases it after applying or reporting its concrete blocker.
	result.erase("world_state")
	return result

func prepare_no_opponent(world: RefCounted,index: int,forced: bool,person_ref: int=-1,message_vm: RefCounted=null) -> Dictionary:
	return _prepare_no_opponent(world,index,forced,person_ref,message_vm,false,false,{})

func prepare_ordered_no_opponent(world: RefCounted,index: int,forced: bool,person_ref: int=-1,message_vm: RefCounted=null,preserve_rng_base: bool=false,context: Dictionary={}) -> Dictionary:
	var result:=_prepare_no_opponent(world,index,forced,person_ref,message_vm,true,preserve_rng_base,context)
	if int(result["error"])!=OK:return result
	result["ordered_only"]=true
	result["live_apply_available"]=false
	if int(result["native_return"])==0:
		result["world_state"]=State.copy_gameplay_state(world,preserve_rng_base)
		result["execution_flow"]=[]
	else:
		result["world_state"].set_meta("original_rng_base",world.get_meta("original_rng_base",world.calc.random_state) if preserve_rng_base else world.calc.random_state)
	return result

func _prepare_no_opponent(world: RefCounted,index: int,forced: bool,person_ref: int,message_vm: RefCounted,ordered: bool,preserve_rng_base: bool,context: Dictionary) -> Dictionary:
	last_error={}
	var original: Dictionary=world.militaries[index]
	var flags:=int(original["flags_raw"])
	if (flags&1)!=0:return _error(0x438ea0,"Embedded building loss uses its original building entry")
	var command: int=original["order"].current_type(int(original["military_status_code"]))
	var combat:=command>=38 and command<=52
	if not forced and (not combat or int(original["morale"])>0) and (not combat or int(original["soldiers"])>0) and not original["members_main"].is_empty():return {"error":OK,"native_return":0}
	#5B22E0/5B2340/5B2310 use real head+C. Normal mode returns0/1/token;
	#mode9 invokes an actual observer interface and cannot be guessed here.
	if int(world.head_mode_raw)==9:return _error(0x5b22e0,"Mode9 loss observer required")
	var candidate:=State.copy_gameplay_state(world,preserve_rng_base)
	var flow: Array[Dictionary]=[]
	var commander_sequence: Array[int]=[]
	var military: Dictionary=candidate.militaries[index]
	var services: RefCounted=Repair._services(candidate)
	var raw_owner:=int(military["owner_force_index"])
	var canonical: int=services._canonical_force(military)
	var source:=int(military["reference_64"])
	var source_valid: bool=source!=-1 and services._source_valid(source)
	var old_id:=0x30000+int(military["identity_index"])
	var actor_events: Array[Dictionary]=[]
	#462770's independent bit1-clear branch is433C90(this). It is an
	#actual Doc/MapView call, not world-grid removal or a no-op notification.
	if (flags&2)==0:
		actor_events.append({"entry_va":0x433c90,"military_index":index,"source_function":0x462770})
		if ordered:
			var actor: Dictionary={"entry_va":0x433c90,"source_military_index":index,"transfer_military_index":-1}
			var prepared:=_ordered_observer(candidate,index,actor,context,"actor_removal")
			if int(prepared["error"])!=OK:return prepared
			flow.append(prepared["row"])
	Lifecycle.remove_from_force_list(index,candidate.militaries,candidate.forces)
	if not candidate.persons.has(person_ref) or not Membership.person_valid(candidate.persons[person_ref]):person_ref=Membership.commander(military,candidate.persons)
	var notification_events: Array[Dictionary]=[]
	if person_ref!=-1 and candidate.persons.has(person_ref) and Membership.person_valid(candidate.persons[person_ref]) and services._force_valid(canonical):
		if message_vm==null:return _error(0x566ed0,"Original Unit-loss message VM required")
		var visible: bool=services._force_valid(raw_owner) and (int(candidate.forces[raw_owner]["flags_raw"])&1)!=0
		var message_id:=0x26ff if int(military["morale"])<1 else (0x2709 if visible else 0x270a)
		var arguments: Array=[{"kind":"military","reference":index}]
		#466EFC..466F11 passes canonicalForce then Unit for BOTH positive-
		#morale messages.2709's text may not read Force, but its caller does.
		if message_id!=0x26ff:arguments=[0x10000+canonical,{"kind":"military","reference":index}]
		var text: Dictionary=message_vm.prepare(candidate,message_id,arguments)
		if not bool(text["resolved"]):return _error(0x566ed0,str(text["error"]))
		var event: Dictionary={"entry_va":0x433bd0,"message_id":message_id,"arguments":arguments,"text":text,
			"style":1 if message_id!=0x270a else 2,"square_index":int(military["current_square_index"]),"force_index":canonical if message_id!=0x270a else -1}
		notification_events.append(event)
		if ordered:
			candidate.calc.random_state=int(text["random_state_after"])
			flow.append({"kind":"message","military_index":index,"entry_va":0x566ed0,"message":{"message_id":message_id,"arguments":arguments,"text":text}})
			var prepared:=_ordered_observer(candidate,index,event,context,"observer")
			if int(prepared["error"])!=OK:return prepared
			flow.append(prepared["row"])
	var returning:=Calc.i32(int(military["soldiers"])+int(military["secondary_count_raw"]))
	if source_valid:
		returning=returning>>1 #466B10 uses SAR, including a negative low32 sum.
		var object: Dictionary=candidate.source_objects[source]
		if not int(object["identity_type_code"]) in [4,5]:return _error(0x437420,"Return source is not a building")
		var component: Dictionary=candidate.militaries[int(object["military_index"])]
		var kind:=int(object["type_index"])
		var category: int=Lifecycle.FACILITY_CLASSES[kind] if kind>=0 and kind<17 else 11
		component["secondary_count_raw"]=Calc.limadd_i32(int(component["secondary_count_raw"]),returning,500000 if category==0 else 250000)
	var square:=int(military["current_square_index"])
	if square<0 or square>=candidate.grid.record_count:return _error(0x462700,"Loss currentSquare unresolved")
	var region:=Grid._source_building(candidate,square)
	if region.is_empty() or not candidate.source_object_valid(int(region["object_ref"])):return _error(0x462700,"Loss square source building unresolved")
	var parent:=int(region["parent_city_object_ref"])
	if parent==-1 or not candidate.source_objects.has(parent):return _error(0x43a380,"Loss square parent City unresolved")
	var city: Dictionary=candidate.source_objects[parent]
	city["population_military"]=Calc.limadd_i32(int(city["population_military"]),returning,500000)
	var error:=_check_order_reference_refresh(candidate,old_id)
	if error!=OK:return last_error
	#465FA0(NULL,token): every main member escapes; no random capture path.
	#The scratch RemoveHead/copy preserves the ordered list passed465BB0.
	if not military["members_main"].is_empty():
		var transfer: Dictionary=services.cancel_personnel_original(index,false)
		if int(transfer["error"])!=OK:return transfer
	if not military["members_prisoner"].is_empty():
		var returned:=Captivity.new().prepare_no_opponent_return(candidate,index,true)
		if int(returned["error"])!=OK:return returned
		candidate=returned["world_state"]
		military=candidate.militaries[index]
		services=Repair._services(candidate)
	if (int(military["flags_raw"])&0x80000)!=0:return _error(0x462630,"Temporary building cleanup requires original source association")
	#459950 resolves the effective target. Invalid targets only clear v9C
	#(mask4); valid building/Unit targets require reciprocal-reference checks.
	var payload: PackedInt32Array=military["order"].effective_payload(int(military["military_status_code"]),int(military["reference_64"]),true)
	var target:=int(payload[1])
	if candidate.source_objects.has(target) and candidate.source_object_valid(target):return _error(0x459950,"Reciprocal order target cleanup required")
	military["flags_raw"]=Calc.u32(int(military["flags_raw"])&~4)
	error=finalize_state(candidate,index)
	if error!=OK:return last_error
	var repair:=Repair.new()
	if services._force_valid(raw_owner):
		error=repair.check_force_retirement(candidate,raw_owner)
		if error!=OK:return repair.last_error
	error=repair.refresh_force_leaders(candidate)
	if error!=OK:return repair.last_error
	if ordered:
		var commanders:=Commanders.prepare_original(candidate,message_vm,true,true,context)
		if int(commanders["error"])!=OK:return commanders
		candidate=commanders["candidate_world"]
		flow.append_array(commanders["execution_flow"])
		commander_sequence.assign(commanders["military_sequence"])
	else:
		error=repair.select_commanders(candidate,true)
		if error!=OK:return repair.last_error
	error=repair.repair_unit_sources(candidate)
	if error!=OK:return repair.last_error
	error=_check_order_reference_refresh(candidate,old_id)
	if error!=OK:return last_error
	var result: Dictionary={"error":OK,"native_return":1,"military_index":index,"world_state":candidate,"pending_notifications":notification_events,"required_actor_events":actor_events}
	if ordered:
		result["execution_flow"]=flow
		result["commander_military_sequence"]=commander_sequence
	return result

func _ordered_observer(world: RefCounted,index: int,event: Dictionary,context: Dictionary,kind: String) -> Dictionary:
	if context.is_empty():return _error(int(event["entry_va"]),"Actual ordered loss dispatch context required")
	var prepared:=Dispatch.prepare_event(world,event,context)
	if int(prepared["error"])!=OK:return prepared
	return {"error":OK,"row":{"kind":kind,"military_index":index,"event":event,"prepared_dispatch":prepared}}

func apply_no_opponent(world: RefCounted,plan: Dictionary,notification_queue: RefCounted=null,
		actor_registry: RefCounted=null,deferred_context: Variant=null) -> Error:
	if int(plan["error"])!=OK:return int(plan["error"]) as Error
	if int(plan["native_return"])==0:return OK
	if bool(plan.get("ordered_only",false)):
		last_error=_error(0x4669a0,"Ordered pure loss requires its complete source-time event consumer")
		return ERR_UNAVAILABLE
	if not State.rng_is_current(world,plan["world_state"]):
		last_error=_error(0x10016080,"Original RNG changed after loss preparation; prepare again before applying")
		return ERR_UNAVAILABLE
	if not plan["required_actor_events"].is_empty():
		if actor_registry==null:
			last_error=_error(0x433c90,"Actual Doc/MapView consumer required before commit")
			return ERR_UNAVAILABLE
		if deferred_context==null:
			last_error=_error(0x122833c,"Original map-host deferred context required")
			return ERR_UNAVAILABLE
		if not is_same(actor_registry.notification_queue,notification_queue):
			last_error=_error(0x535200,"Actor and text events require the same original MapView+F8 queue")
			return ERR_UNAVAILABLE
	var batch: Dictionary={"error":OK,"plans":[]}
	if not plan["pending_notifications"].is_empty():
		if notification_queue==null:
			last_error=_error(0x433bd0,"Actual notification queue required")
			return ERR_UNAVAILABLE
		batch=Notifications.prepare_events(world,plan["pending_notifications"])
		if int(batch["error"])!=OK:return int(batch["error"]) as Error
	#433C90 is consumed with the old entity still valid, before the message
	#queue and logical state writes. Deferred motions remain in the real queue.
	for event: Dictionary in plan["required_actor_events"]:
		var error: Error=actor_registry.notify_removal(int(event["military_index"]),bool(deferred_context))
		if error!=OK:return error
	if notification_queue!=null:notification_queue.append_prepared_events(batch["plans"])
	_commit_gameplay_state(world,plan["world_state"])
	return OK

func _check_order_reference_refresh(world: RefCounted,tagged_id: int) -> Error:
	#453AA0→4687B0: ordinary commands compare the stored two references.
	#Effective type23 performs46BFF0 even if neither stored reference matches.
	var services: RefCounted=Repair._services(world)
	for index in 1100:
		var military: Dictionary=world.militaries[index]
		if not Membership.military_valid(military):continue
		var order: RefCounted=military["order"]
		if int(order.current_type(int(military["military_status_code"])))==23:
			var payload: PackedInt32Array=order.effective_payload(int(military["military_status_code"]),int(military["reference_64"]),true)
			if services.transfer_subject_valid(index,int(payload[0])):continue
			last_error=_error(0x468620,"Invalid type23 requires actual command cancellation")
			return ERR_UNAVAILABLE
		if int(order.subject_ref_raw)==tagged_id or int(order.target_ref_raw)==tagged_id:
			last_error=_error(0x468620,"Dependent command cancellation required")
			return ERR_UNAVAILABLE
	return OK

static func _copy_gameplay_state(world: RefCounted) -> RefCounted:
	return State.copy_gameplay_state(world)

static func _commit_gameplay_state(world: RefCounted,candidate: RefCounted) -> void:
	State.commit_gameplay_state(world,candidate)

static func _error(address: int,field: String) -> Dictionary:return {"error":ERR_UNAVAILABLE,"required_original_va":address,"field":field}

func finalize_state(world: RefCounted,index: int) -> Error:
	last_error={}
	var original: Dictionary=world.militaries[index]
	for field in ["flags_raw","identity_type_code","identity_index","military_status_code","subcell_rect","current_square_index","reference_70","order"]:
		if not original.has(field) or original[field]==null:
			last_error={"required_native_field":"Military."+field}
			return ERR_UNAVAILABLE
	var proposed:=original.duplicate()
	proposed["status_timer_raw"]=0
	proposed["soldiers"]=0
	var square:=int(original["current_square_index"])
	var ship:=int(original["reference_70"])
	var ship_id: int=-1
	if ship!=-1:
		var slot:=ship-0x130000
		if slot<0 or slot>=world.formations.size() or world.formations[slot].get("identity_index")==null:
			last_error={"required_native_field":"Military+70 definition identity"}
			return ERR_UNAVAILABLE
		ship_id=int(world.formations[slot]["identity_index"])
		if ship_id==65535:ship_id=-1
	world.geometry.rebuild_after_soldiers(proposed,world.map_dimensions,world.grid.terrain_group(square) if square>=0 and square<world.grid.record_count else -1,ship_id)
	proposed["secondary_count_raw"]=0
	proposed["morale"]=0
	var replacement:=Order.new()
	replacement.change_type_effects(-1,true)
	proposed["owner_force_index"]=-1
	proposed["progress_raw"]=0
	proposed["reference_7c"]=-1
	proposed["flags_raw"]=int(original["flags_raw"])&1
	if (int(proposed["flags_raw"])&1)!=0:proposed["military_status_code"]=1
	else:
		proposed["reference_6c"]=-1
		proposed["reference_70"]=-1
		proposed["reference_64"]=-1
		proposed["reference_68"]=-1
		proposed["military_status_code"]=0
	for field in ["status_timer_raw","soldiers","secondary_count_raw","morale","owner_force_index","progress_raw","reference_7c","flags_raw","military_status_code","subcell_rect"]:
		original[field]=proposed[field]
	if (int(proposed["flags_raw"])&1)==0:
		for field in ["reference_6c","reference_70","reference_64","reference_68"]:original[field]=proposed[field]
	original["order"].copy_from(replacement)
	#Native+78, identity, unknown fields and all four member lists are preserved.
	return OK
