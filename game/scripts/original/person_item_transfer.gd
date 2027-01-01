class_name San9PersonItemTransfer
extends RefCounted
## Original450A70/450A10,4509A0 and447E00. Called on staged world state.
const Membership=preload("res://scripts/original/person_membership.gd")
const Stats=preload("res://scripts/original/person_stats.gd")

static func transfer_all(world: RefCounted,source_ref: int,target_ref: int,refresh_target: bool) -> Dictionary:
	#450A70 snapshots the source's original+108 ordered Item list, then
	#450A10 calls4509A0(...,0) per Item and refreshes target once at the end.
	var items: Array=world.persons[source_ref]["items"].duplicate()
	if target_ref!=-1 and Membership.person_valid(world.persons[target_ref]):
		for item_ref: int in items:
			var result:=give_item(world,item_ref,target_ref,false)
			if int(result["error"])!=OK:return result
		if refresh_target:return Stats.refresh(world.persons[target_ref],world.items,world.definitions)
	return {"error":OK}

static func clear_all(world: RefCounted,source_ref: int,refresh_source: bool) -> Dictionary:
	#44F7D0 snapshots the next node before each447E00(NULL,0).
	for item_ref: int in world.persons[source_ref]["items"].duplicate():
		var result:=drop_item(world,item_ref,false)
		if int(result["error"])!=OK:return result
	return Stats.refresh(world.persons[source_ref],world.items,world.definitions) if refresh_source else {"error":OK}

static func give_item(world: RefCounted,item_ref: int,target_ref: int,refresh: bool) -> Dictionary:
	var item: Dictionary=world.items[item_ref]
	if not _valid(item):return {"error":OK}
	var previous:=int(item["owner_person_ref"])
	if previous!=-1 and Membership.person_valid(world.persons[previous]):
		Membership._remove_first(world.persons[previous]["items"],item_ref)
		item["owner_person_ref"]=-1 #44F790 before target append.
		if refresh:
			var result:=Stats.refresh(world.persons[previous],world.items,world.definitions)
			if int(result["error"])!=OK:return result
	if not world.persons[target_ref]["items"].has(item_ref):world.persons[target_ref]["items"].append(item_ref)
	item["owner_person_ref"]=target_ref
	return Stats.refresh(world.persons[target_ref],world.items,world.definitions) if refresh else {"error":OK}

static func drop_item(world: RefCounted,item_ref: int,refresh: bool) -> Dictionary:
	var item: Dictionary=world.items[item_ref]
	var previous:=int(item["owner_person_ref"])
	if previous!=-1 and Membership.person_valid(world.persons[previous]):
		Membership._remove_first(world.persons[previous]["items"],item_ref)
		item["owner_person_ref"]=-1
		if refresh:
			var result:=Stats.refresh(world.persons[previous],world.items,world.definitions)
			if int(result["error"])!=OK:return result
		#447E00 retains old owner locally;44C080 resolves valid F4→Source64.
		var military:=int(world.persons[previous]["location_military_index"])
		if military>=0 and Membership.military_valid(world.militaries[military]):
			var source:=int(world.militaries[military]["reference_64"])
			if source!=-1 and world.source_object_valid(source):
				var object: Dictionary=world.source_objects[source]
				item["native_field_50"]=int(object["identity_index"])+(50 if int(object["identity_type_code"])==4 else 0)
	item["owner_person_ref"]=-1
	item["native_field_4c"]=1
	item["native_valid"]=_valid(item)
	return {"error":OK}

static func _valid(item: Dictionary) -> bool:
	return int(item["identity_type_code"])==7 and (int(item["identity_index"])&65535)!=65535 and int(item["native_field_4c"])!=0
