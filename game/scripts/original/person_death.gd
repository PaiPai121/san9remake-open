class_name San9PersonDeath
extends RefCounted
## Original452190. All mutations below belong to a candidate world only.
## Unresolved succession/collapse/visible observers stop the outer plan.
const Membership=preload("res://scripts/original/person_membership.gd")
const Repair=preload("res://scripts/original/world_runtime_repair.gd")
const ForceInitialization=preload("res://scripts/original/force_initialization.gd")
const ItemTransfer=preload("res://scripts/original/person_item_transfer.gd")
const State=preload("res://scripts/original/world_state_transaction.gd")
const Succession=preload("res://scripts/original/person_succession.gd")
var last_error: Dictionary={}

func prepare(world: RefCounted,person_ref: int,detach_old: bool=true,notify: bool=false,alternate_style: bool=false,message_vm: RefCounted=null) -> Dictionary:
	var candidate: RefCounted=State.copy_gameplay_state(world)
	var result:=process_in_staged_world(candidate,person_ref,detach_old,notify,alternate_style,message_vm)
	if int(result["error"])==OK:result["world_state"]=candidate
	return result

func process_in_staged_world(world: RefCounted,person_ref: int,detach_old: bool,notify: bool=false,_alternate_style: bool=false,message_vm: RefCounted=null) -> Dictionary:
	var person: Dictionary=world.persons[person_ref]
	var services: RefCounted=Repair._services(world)
	var old_status:=int(person["status_code"])
	var ruler: bool=old_status==0 or (old_status==4 and (int(person["flags_raw"])&0x2000)!=0)
	var owner:=Membership.raw_force(person,world.militaries)
	var canonical: int=services._canonical_force_index(owner)
	var location:=int(person["location_military_index"])
	var old_commander: bool=(int(person["flags_raw"])&4)!=0
	var in_service: bool=old_status in [0,1,2,3]
	var actor_events: Array[Dictionary]=[]
	var notifications: Array[Dictionary]=[]
	if notify:return _error(0x433820,"Original death portrait-message observer required")
	if ruler:return _ruler_requirements(world,person_ref,detach_old,canonical,services)
	if detach_old:Membership.detach(person_ref,world.persons,world.militaries)
	var recipient: int=_leader(services,canonical)
	if old_status==2:
		var removal:=ForceInitialization.new()._advisor_removal(world,person_ref,services)
		if int(removal["error"])!=OK:return removal
		if int(removal["force_index"])>=0:world.forces[int(removal["force_index"])] ["advisor_person_ref"]=-1
	person["status_code"]=8
	if old_status==1:
		var retirement:=Repair.new()
		var guards:=retirement.force_retirement_requirements(world,owner)
		if bool(guards["merge"]):
			var error:=retirement.check_force_retirement(world,owner)
			if error!=OK:return retirement.last_error
		else:
			var error:=retirement.refresh_force_leaders(world,owner)
			if error!=OK:return retirement.last_error
	if old_commander or (in_service and ruler) or old_status==1:
		var military: Dictionary=world.militaries[location]
		if military["members_main"].is_empty():
			var command: int=military["order"].current_type(int(military["military_status_code"]))
			if command>=38 and command<=52:
				var loss: RefCounted=load("res://scripts/original/unit_loss.gd").new()
				var lost: Dictionary=loss.prepare_no_opponent(world,location,true,person_ref,message_vm)
				if int(lost["error"])!=OK:return lost
				actor_events.append_array(lost["required_actor_events"])
				notifications.append_array(lost["pending_notifications"])
				State.commit_gameplay_state(world,lost["world_state"])
			elif (int(military["flags_raw"])&1)==0:
				var raw_owner:=int(military["owner_force_index"])
				if services._force_valid(raw_owner):Membership._remove_first(world.forces[raw_owner]["members_military"],location)
				var loss: RefCounted=load("res://scripts/original/unit_loss.gd").new()
				var error: Error=loss.finalize_state(world,location)
				if error!=OK:return loss.last_error
		else:
			var raw_owner:=int(military["owner_force_index"])
			var visible: bool=services._force_valid(raw_owner) and (int(world.forces[raw_owner]["flags_raw"])&1)!=0
			var selected:=Membership.select_commander(location,world.persons,world.militaries,world.definitions,true,visible)
			if int(selected["error"])!=OK:return selected
	if old_status==4:
		#Old prisoners transfer Items to the captor military's current ruler,
		#not their saved EC owner.45E0D0 is the ruler getter, not commander.
		recipient=_leader(services,services._canonical_force(world.militaries[location]))
	var item_result:=ItemTransfer.transfer_all(world,person_ref,recipient,true) if recipient!=-1 and Membership.person_valid(world.persons[recipient]) else ItemTransfer.clear_all(world,person_ref,false)
	if int(item_result["error"])!=OK:return item_result
	var loss: RefCounted=load("res://scripts/original/unit_loss.gd").new()
	var error: Error=loss._check_order_reference_refresh(world,person_ref)
	if error!=OK:return loss.last_error
	return {"error":OK,"native_return":null,"item_recipient_ref":recipient,"required_actor_events":actor_events,"pending_notifications":notifications}

func apply(world: RefCounted,plan: Dictionary,queue: RefCounted=null,registry: RefCounted=null,deferred_context: Variant=null) -> Error:
	if int(plan["error"])!=OK:return int(plan["error"]) as Error
	#The shared event/state commit contract is the actual UnitLoss consumer.
	#Its commit-needed flag is internal;452190 itself has a void native return.
	var commit_plan:=plan.duplicate()
	commit_plan["native_return"]=1
	commit_plan["required_actor_events"]=plan.get("required_actor_events",[])
	commit_plan["pending_notifications"]=plan.get("pending_notifications",[])
	var loss: RefCounted=load("res://scripts/original/unit_loss.gd").new()
	var error: Error=loss.apply_no_opponent(world,commit_plan,queue,registry,deferred_context)
	last_error=loss.last_error.duplicate()
	return error

static func _leader(services: RefCounted,canonical: int) -> int:
	return 0x20000+int(services._force_leader(canonical)) if services._force_valid(canonical) else -1

func _ruler_requirements(world: RefCounted,person_ref: int,detach_old: bool,canonical: int,services: RefCounted) -> Dictionary:
	#This runs only inside the isolated outer plan. Recover the actual next
	#consumer and its original candidates, without committing status8 or
	#pretending that441C30's portrait/paired operations are an empty sink.
	if not services._force_valid(canonical):return _error(0x440440,"Original ruler realm pointer required")
	var property_force:=int(world.forces[canonical]["parent_force_index"])
	var flags:=int(world.forces[property_force]["flags_raw"])
	if int(world.head_field_18_raw)>0 and (flags&(0x20|0x40))!=0:return _error(0x458a60,"Original ruler game-mode transition required")
	if detach_old:Membership.detach(person_ref,world.persons,world.militaries)
	world.persons[person_ref]["status_code"]=8 #44D540 before440440/443610.
	var guards:=Repair.new().force_retirement_requirements(world,canonical)
	if bool(guards["collapse"]):return _error(0x441ec0,"Original ruler death collapses realm")
	var candidates:=Succession.ranked_candidates(world,canonical)
	if int(candidates["error"])!=OK:return candidates
	if (flags&1)!=0:
		var required:=_error(0x443510,"Original player successor selection dialog required")
		var selection:=Succession.player_selection_request(world,canonical)
		required["candidate_refs"]=selection["person_refs"]
		required["selection_request"]=selection
		return required
	var required:=_error(0x433490,"Original441C30 portrait and paired successor observers required")
	required["paired_entry_va"]=0x433b40
	required["candidate_refs"]=candidates["person_refs"]
	required["selected_person_ref"]=int(candidates["person_refs"][0]) if not candidates["person_refs"].is_empty() else -1
	required["old_ruler_ref"]=person_ref
	required["force_index"]=canonical
	return required

static func _error(address: int,field: String) -> Dictionary:return {"error":ERR_UNAVAILABLE,"required_original_va":address,"field":field}
