class_name San9ObserverDispatch
extends RefCounted
## Original433990/433AA0 dispatch in the explicitly bound document/map
## context. Plans freeze source data; preparing them never mutates World.
const Queue=preload("res://scripts/original/notification_queue.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const Query=preload("res://scripts/original/military_query.gd")
const Geometry=preload("res://scripts/original/unit_geometry.gd")

static func prepare_events(world: RefCounted,events: Array,map_data: RefCounted,context: Dictionary) -> Dictionary:
	var plans: Array[Dictionary]=[]
	var deferred: bool=bool(context["campaign_document_present"]) and bool(context["map_view_present"]) and bool(context["deferred_mode"])
	for event: Dictionary in events:
		match int(event["entry_va"]):
			0x433990:
				if not deferred:continue #Original observer returns without logging.
				var prepared:=_speech(world,event,map_data)
				if int(prepared["error"])!=OK:return prepared
				if prepared["queued"]:plans.append(prepared)
			0x433aa0:
				if not deferred:return {"error":ERR_UNAVAILABLE,"required_original_va":0x433490}
				var text: Dictionary=event["second_text"]
				if not bool(text["resolved"]):return {"error":ERR_UNAVAILABLE,"required_original_va":0x566ed0}
				var args: Array=event["source_arguments"]
				var prepared:=Queue.prepare(world,text["display_bytes"],int(args[0]),int(event["square_index"]),int(event["force_index"]))
				if int(prepared["error"])!=OK:return prepared
				if prepared["queued"]:plans.append(prepared)
			_:return {"error":ERR_UNAVAILABLE,"required_original_va":event["entry_va"]}
	return {"error":OK,"plans":plans}

static func _speech(world: RefCounted,event: Dictionary,map_data: RefCounted) -> Dictionary:
	var person_index:=int(event["commander_person_ref"])
	if person_index<0:return {"error":OK,"queued":false}
	var text: Dictionary=event["text"]
	if not bool(text["resolved"]):return {"error":ERR_UNAVAILABLE,"required_original_va":0x566ed0}
	var object: Dictionary=event["map_object"]
	#Only the actual military v+C(0) caller is restored here. Other source
	#classes/selectors require their own original object-identity contract.
	var args: Array=event["source_tail_arguments"]
	if str(object["kind"])!="military" or int(args[1])!=0:
		return {"error":ERR_UNAVAILABLE,"required_original_va":0x52dcd0}
	var index:=int(object["reference"])
	var person: Dictionary=world.persons[person_index]
	var military: Dictionary=world.militaries[index]
	var color:=int(args[0])
	var force:=Membership.raw_force(person,world.militaries)
	if color==-1 and Query.force_valid(world,force):
		color=int(world.forces[int(world.forces[force]["parent_force_index"])]["color_index"])
	var name: PackedByteArray=person["surname_bytes"].duplicate()
	name.append_array(person["given_name_bytes"])
	name.append(0)
	var center:=Geometry.subcell_center(military["subcell_rect"])
	var point:=Vector2i(center.x/5,center.y/5) #44AF20→44AC70→449D50.
	var position: Vector2i=map_data.tile_center(point) #51C970→51C930.
	return {"error":OK,"queued":true,"entry":{"type_code":13,
		"trait_raw":int(person["native_field_78"]),"portrait_index":int(person["native_field_40"]),
		"text_bytes":Queue.fixed_cstring(text["display_bytes"],0xc9),"name_bytes":Queue.fixed_cstring(name,9),"color_index":color,
		"map_position":position,"follow_military_index":index,"field_10_raw":int(args[2]),"field_f8_raw":int(args[1])}}
