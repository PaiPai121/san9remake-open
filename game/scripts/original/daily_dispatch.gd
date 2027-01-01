class_name San9DailyDispatch
extends RefCounted
## Source-time pure preparation for50BD00 observers. This never appends to a
## live queue or presents a modal dialog. Call it with the World at the event.
const Queue=preload("res://scripts/original/notification_queue.gd")
const Observer=preload("res://scripts/original/observer_dispatch.gd")
const Membership=preload("res://scripts/original/person_membership.gd")

static func prepare_event(world: RefCounted,event: Dictionary,context: Dictionary) -> Dictionary:
	var entry:=int(event["entry_va"])
	var document: bool=bool(context["campaign_document_present"])
	var view: bool=document and bool(context["map_view_present"])
	var deferred: bool=bool(context["deferred_mode"])
	if entry==0x433d80:
		if not view:return {"error":OK,"plans":[]}
		var object: Dictionary=event["map_object"]
		var building: bool=object["kind"]=="building"
		if not deferred:return {"error":ERR_UNAVAILABLE,"required_original_va":0x533580 if building else 0x533470,"field":"Actual immediate actor Scene consumer required"}
		#52D4D0/52DF80 freeze the source-time snapshot. Recovery already
		#prepared it through ActorWorld before any later pass can change it.
		if bool(event["valid"]) and bool(event["renderable"]):
			return {"error":OK,"plans":[{"error":OK,"queued":true,"entry":{"type_code":7 if building else 8,"snapshot":event["frozen_snapshot"].duplicate()}}]}
		var source: int=int(world.source_objects[int(object["reference"])]["military_index"]) if building else int(object["reference"])
		return {"error":OK,"plans":[{"error":OK,"queued":true,"entry":{"type_code":21 if building else 9,"source_index":source,"transfer_index":-1}}]}
	if entry in [0x5084a0,0x433c90]:
		var source:=int(event["source_military_index"])
		if entry==0x5084a0:
			var military: Dictionary=world.militaries[source]
			var command:=int(military["order"].current_type(int(military["military_status_code"])))
			if command<38 or command>52:return {"error":OK,"plans":[]}
			if not view:return {"error":ERR_UNAVAILABLE,"required_original_va":0x508010,"field":"Actual pre-loss map pane required"}
		elif not view:return {"error":OK,"plans":[]}
		if not deferred:return {"error":ERR_UNAVAILABLE,"required_original_va":0x52cf40,"field":"Actual immediate removal Scene/RNG boundary required"}
		if source<250:return {"error":ERR_UNAVAILABLE,"required_original_va":entry,"field":"Actual embedded pre-loss removal route required"}
		return {"error":OK,"plans":[{"error":OK,"queued":true,"entry":{"type_code":9,"source_index":source,
			"transfer_index":int(event["transfer_military_index"])}}]}
	if entry==0x47ee60:
		#47EE60→433380→52D640→52CE90→537070/5370C0. This
		#is the original type0 dialog record, not type12 history or speech13.
		if not (view and deferred):return {"error":ERR_UNAVAILABLE,"required_original_va":0x433380,"field":"Actual synchronous modal route required"}
		var message: Dictionary=event["text"]
		if not bool(message["resolved"]):return {"error":ERR_UNAVAILABLE,"required_original_va":0x566ed0}
		return {"error":OK,"plans":[{"error":OK,"queued":true,"entry":{"type_code":0,
			"field_08_raw":-1,"field_0c_raw":int(event["source_argument2"]),"field_10_raw":int(event["source_argument3"]),
			"field_14_raw":0,"field_18_raw":-1,"text_bytes":Queue.fixed_cstring(message["display_bytes"],201),
			"name1_bytes":PackedByteArray([0]),"name2_bytes":PackedByteArray([0])}}]}
	if entry==0x433f30:
		#52D9A0→536BA0(type19)→535200 stores only the two common
		#indices. It does not freeze actor cache or create message history.
		var source:=int(event["source_military_index"])
		var target:=int(event["target_military_index"])
		if source<0 or source>=1100 or target<0 or target>=1100 or not Membership.military_valid(world.militaries[source]) or not Membership.military_valid(world.militaries[target]) or not (view and deferred):return {"error":OK,"plans":[]}
		return {"error":OK,"plans":[{"error":OK,"queued":true,"entry":{"type_code":19,"source_index":source,"target_index":target}}]}
	if entry==0x433990:
		if view and deferred and not context.has("map_data"):
			return {"error":ERR_UNAVAILABLE,"required_original_va":0x51c970,"field":"Actual MapData required for source-time speech position"}
		return Observer.prepare_events(world,[event],context.get("map_data"),context)
	var text: Dictionary
	match entry:
		0x433b40:
			#433B93's ESP-relative operand is the SECOND original text.
			#The fallback instead presents first_text through433380.
			if not (view and deferred):
				return {"error":ERR_UNAVAILABLE,"required_original_va":0x433380,"field":"Original paired-message modal presentation required"}
			text=event["second_text"]
		0x433bd0:
			#The original accepts only global==1. Its actual4327F0 setter
			#admits0/1; context therefore binds that explicit boolean domain.
			if not deferred or not view:return {"error":OK,"plans":[]}
			text=event["text"]
		0x47eea0:
			#47EEA0→4338E0 does not test global122833C.
			if not view:return {"error":OK,"plans":[]}
			text=event["text"]
		_:
			return {"error":ERR_UNAVAILABLE,"required_original_va":entry}
	if not bool(text["resolved"]):return {"error":ERR_UNAVAILABLE,"required_original_va":0x566ed0}
	var prepared:=Queue.prepare(world,text["display_bytes"],int(event["style"]),int(event["square_index"]),int(event["force_index"]))
	if int(prepared["error"])!=OK:return prepared
	return {"error":OK,"plans":[prepared] if bool(prepared["queued"]) else []}

static func comparison_dialog_record_bytes(entry: Dictionary) -> PackedByteArray:
	return Queue.comparison_record_bytes(entry)
