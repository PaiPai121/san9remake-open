class_name San9DailySupplySelection
extends RefCounted
## Original50C7E0 selection/aggregation prefix only; no resource mutation.
const Membership=preload("res://scripts/original/person_membership.gd")
const Military=preload("res://scripts/original/military_data.gd")
const Calc=preload("res://scripts/original/san_calc.gd")
var last_error: String=""

func select_food_targets(world: RefCounted,force_index: int) -> Dictionary:
	last_error=""
	if force_index<0 or force_index>=50 or world.militaries.size()!=1100:return _missing("Original50 Force /1100 military enumeration required")
	var related: Array[int]=[]
	var combat: Array[int]=[]
	var built: Array[int]=[]
	for index in 1100:
		var military: Dictionary=world.militaries[index]
		for field in ["identity_type_code","identity_index","military_status_code","owner_force_index"]:
			if not military.has(field) or military[field]==null:return _missing("Military %d lacks %s"%[index,field])
		if not Membership.military_valid(military) or int(military["owner_force_index"])!=force_index:continue
		related.append(index) #43E0B0/4744B0, v+34 returns raw+74.
		for field in ["order","flags_raw","reference_64","soldiers","secondary_count_raw"]:
			if not military.has(field) or military[field]==null:return _missing("Military %d lacks %s"%[index,field])
		var command: int=military["order"].current_type(int(military["military_status_code"]))
		if command>=38 and command<=52:combat.append(index) #473D70
		if (int(military["flags_raw"])&1)==0:continue
		var reference:=int(military["reference_64"])
		if not world.source_objects.has(reference):return _missing("Military %d lacks original+64 building"%index)
		var building: Dictionary=world.source_objects[reference]
		for field in ["identity_type_code","type_index","durability_raw"]:
			if not building.has(field) or building[field]==null:return _missing("Source %x lacks %s"%[reference,field])
		if not int(building["identity_type_code"]) in [4,5]:return _missing("474A00 source class is unresolved: %x"%reference)
		var kind:=int(building["type_index"])
		var packed:=int(building["durability_raw"])
		var category: int=world.scenario.FACILITY_CLASSES[kind] if kind>=0 and kind<17 else 11
		if ((kind<0 or kind>=17) and packed==0) or (packed&0x8000)!=0 or (category>=7 and category<=10):continue
		built.append(index)
	#46F9D0 preserves all first-list entries, then appends missing second entries.
	var targets: Array[int]=combat.duplicate()
	for index in built:
		if not targets.has(index):targets.append(index)
	var requirement:=0
	for index in targets:
		var military: Dictionary=world.militaries[index]
		requirement=Calc.i32(requirement+Military.food_requirement(int(military["soldiers"]),int(military["secondary_count_raw"]),int(military["flags_raw"]),1))
	return {"error":OK,"related":related,"combat":combat,"built":built,"targets":targets,"requirement":requirement}

func _missing(message: String) -> Dictionary:
	last_error=message
	return {"error":ERR_UNAVAILABLE,"field":message}
