class_name San9AttackFlags
extends RefCounted
##459950/466900 reciprocal attack flags. Context is the existing World or
##Lifecycle service holding the same live militaries/forces/source_objects.
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const Query=preload("res://scripts/original/military_query.gd")

static func targets_military(context: RefCounted,source_index: int,target_index: int) -> Dictionary:
	#4626B0→460900: raw target equality, not order subject or enemy relation.
	var source: Dictionary=context.militaries[source_index]
	var target: Dictionary=context.militaries[target_index]
	if not Membership.military_valid(target) or (int(source["flags_raw"])&3)!=0:return {"error":OK,"value":false}
	var identity:=0x30000|int(target["identity_index"])
	if (int(target["flags_raw"])&1)!=0:
		var object:=_source_object(context,int(target["reference_64"]))
		if object.is_empty():return _missing(0x45def0,"Original embedded source MapObject required")
		identity=(int(object["identity_type_code"])<<16)|int(object["identity_index"])
	return {"error":OK,"value":identity!=-1 and int(source["order"].target_ref_raw)==identity}

static func within_range(context: RefCounted,source_index: int,target_index: int,map_range: int) -> Dictionary:
	#462E80 common military target domain. Bit0 uses its actual outer source
	#rectangle; independent Units use+10 RECT. Only the source is inflated.
	var source:=_rectangle(context,source_index)
	if int(source["error"])!=OK:return source
	var target:=_rectangle(context,target_index)
	if int(target["error"])!=OK:return target
	var a: Rect2i=source["rectangle"]
	var b: Rect2i=target["rectangle"]
	var amount:=Calc.mul_low32(map_range,5)
	var left:=Calc.i32(a.position.x-amount)
	var top:=Calc.i32(a.position.y-amount)
	var right:=Calc.i32(a.end.x+amount)
	var bottom:=Calc.i32(a.end.y+amount)
	return {"error":OK,"value":right>left and bottom>top and b.end.x>b.position.x and b.end.y>b.position.y and mini(right,b.end.x)>maxi(left,b.position.x) and mini(bottom,b.end.y)>maxi(top,b.position.y)}

static func remaining_attackers(context: RefCounted,target_index: int,excluded_tagged_id: int) -> Dictionary:
	#466900 scans850 independent slots, not1100 or a Force member list.
	var target: Dictionary=context.militaries[target_index]
	if (int(target["flags_raw"])&2)!=0:return {"error":OK,"value":false}
	for index in range(250,1100):
		var source: Dictionary=context.militaries[index]
		var identity: int=(int(source["identity_type_code"])<<16)|int(source["identity_index"])
		if identity==excluded_tagged_id or index==target_index or not Membership.military_valid(source):continue
		var kind: int=source["order"].current_type(int(source["military_status_code"]))
		if kind<38 or kind>52 or Query.canonical_force(context,target)==Query.canonical_force(context,source):continue
		var targeting:=targets_military(context,index,target_index)
		if int(targeting["error"])!=OK:return targeting
		if not bool(targeting["value"]):continue
		var nearby:=within_range(context,index,target_index,1)
		if int(nearby["error"])!=OK:return nearby
		if bool(nearby["value"]):return {"error":OK,"value":true,"first_source_index":index}
	return {"error":OK,"value":false}

static func prepare_clear(context: RefCounted,source_index: int) -> Dictionary:
	var source: Dictionary=context.militaries[source_index]
	if not Membership.military_valid(source):return {"error":OK,"flags":{}}
	var excluded_identity: int=(int(source["identity_type_code"])<<16)|int(source["identity_index"])
	if (int(source["flags_raw"])&1)!=0:
		#459950 tail-calls4559D0 with the actual+64 outer object. Its own
		#embedded command/flags are used, and exclusion is OUTER tagged ID.
		var object:=_source_object(context,int(source["reference_64"]))
		if object.is_empty():return {"error":OK,"flags":{}}
		source_index=int(object["military_index"])
		source=context.militaries[source_index]
		excluded_identity=(int(object["identity_type_code"])<<16)|int(object["identity_index"])
	var target_index:=-1
	var reference:=int(source["order"].target_ref_raw)
	var type:=reference>>16
	if type in [4,5]:
		var building:=_source_object(context,reference)
		if not building.is_empty():target_index=int(building["military_index"])
	elif type==3 and (reference&65535)<850 and Membership.military_valid(context.militaries[250+(reference&65535)]):target_index=250+(reference&65535)
	var updates: Dictionary={}
	if target_index!=-1:
		var other:=remaining_attackers(context,target_index,excluded_identity)
		if int(other["error"])!=OK:return other
		if not bool(other["value"]):updates[target_index]=Calc.u32(int(context.militaries[target_index]["flags_raw"])&~0x400000)
	updates[source_index]=Calc.u32(int(updates.get(source_index,source["flags_raw"]))&~4)
	return {"error":OK,"flags":updates,"source_index":source_index,"target_index":target_index}

static func clear_in_staged_world(context: RefCounted,source_index: int) -> Dictionary:
	var plan:=prepare_clear(context,source_index)
	if int(plan["error"])!=OK:return plan
	for index: int in plan["flags"]:context.militaries[index]["flags_raw"]=int(plan["flags"][index])
	return plan

static func _rectangle(context: RefCounted,index: int) -> Dictionary:
	var military: Dictionary=context.militaries[index]
	if (int(military["flags_raw"])&1)!=0:
		var object:=_source_object(context,int(military["reference_64"]))
		if object.is_empty():return _missing(0x462740,"Original outer source rectangle required")
		return {"error":OK,"rectangle":object["subcell_rect"]}
	return {"error":OK,"rectangle":military["subcell_rect"]}

static func _source_object(context: RefCounted,reference: int) -> Dictionary:
	if not context.source_objects.has(reference):return {}
	var object: Dictionary=context.source_objects[reference]
	if int(object["identity_type_code"])==3:return object if Membership.military_valid(object) else {}
	if int(object["identity_type_code"]) not in [4,5] or (int(object["identity_index"])&65535)==65535:return {}
	#43AC60/435D40 validate the outer identity and embedded raw state;
	#they do not dispatch the independent Unit identity predicate45E990.
	return object if int(context.militaries[int(object["military_index"])]["military_status_code"])!=0 else {}

static func _missing(entry: int,field: String) -> Dictionary:
	return {"error":ERR_UNAVAILABLE,"required_original_va":entry,"field":field}
