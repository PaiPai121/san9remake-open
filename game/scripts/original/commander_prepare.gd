class_name San9CommanderPrepare
extends RefCounted
##453420/462800 sequential pure preparation, including the source-time paired
##messages. No live World/queue/scene mutation or modal execution.
const State=preload("res://scripts/original/world_state_transaction.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const Query=preload("res://scripts/original/military_query.gd")
const Dispatch=preload("res://scripts/original/daily_dispatch.gd")

static func prepare_original(world: RefCounted,vm: RefCounted,notify_change: bool=true,preserve_rng_base: bool=false,context: Dictionary={}) -> Dictionary:
	var candidate: RefCounted=State.copy_gameplay_state(world,preserve_rng_base)
	var sequence: Array[int]=[]
	var flow: Array[Dictionary]=[]
	for index in 1100:
		var military: Dictionary=candidate.militaries[index]
		if not Membership.military_valid(military) or military["members_main"].is_empty():continue
		sequence.append(index)
		var old_commander:=Membership.commander(military,candidate.persons)
		var selection:=Membership.commander_selection_plan(index,candidate.persons,candidate.militaries,candidate.definitions,false,false)
		if int(selection["error"])!=OK:return selection
		#462800 clears non-ruler flags in its scan and calls460BC0 before
		#checking whether the old/candidate pointer change needs a message.
		Membership.apply_commander_selection(selection,candidate.persons,candidate.militaries)
		var person:=int(selection["candidate_ref"])
		var owner:=int(military["owner_force_index"])
		var visible:=Query.force_valid(candidate,owner) and (int(candidate.forces[owner]["flags_raw"])&1)!=0
		if person<0 or not notify_change or person==old_commander or not visible or (int(military["flags_raw"])&2)!=0:continue
		if vm==null:return _missing(index,0x566ed0,"Actual paired commander message VM required")
		var embedded: bool=(int(military["flags_raw"])&1)!=0
		var arguments: Array=[person]
		if embedded:arguments.append({"kind":"military","reference":index})
		var texts: Array[Dictionary]=[]
		for message_id in ([0x1d14,0x2752] if embedded else [0x1d54,0x279c]):
			var text: Dictionary=vm.prepare(candidate,message_id,arguments)
			if not bool(text["resolved"]):return _missing(index,0x566ed0,str(text["error"]))
			candidate.calc.random_state=int(text["random_state_after"])
			texts.append(text)
			flow.append({"kind":"message","military_index":index,"entry_va":0x566ed0,"message":{"message_id":message_id,"arguments":arguments.duplicate(),"text":text}})
		var event: Dictionary={"entry_va":0x433b40,"first_text":texts[0],"second_text":texts[1],"style":1,
			"square_index":int(military["current_square_index"]),"force_index":Query.canonical_force(candidate,military),
			"source_tail_arguments":[0xaa,0x1b]}
		var row: Dictionary={"kind":"observer","military_index":index,"event":event}
		if not context.is_empty():
			var prepared:=Dispatch.prepare_event(candidate,event,context)
			if int(prepared["error"])!=OK:return prepared
			row["prepared_dispatch"]=prepared
		flow.append(row)
	return {"error":OK,"candidate_world":candidate,"military_sequence":sequence,"execution_flow":flow,
		"random_state_before":int(world.calc.random_state),"random_state_after":int(candidate.calc.random_state),
		"random_transaction_base":int(candidate.get_meta("original_rng_base")),"original_entry_va":0x453420,
		"live_apply_available":false,"all_commander_branches_verified":false}

static func _missing(index: int,entry: int,field: String) -> Dictionary:
	return {"error":ERR_UNAVAILABLE,"military_index":index,"required_original_va":entry,"field":field,"live_apply_available":false}
