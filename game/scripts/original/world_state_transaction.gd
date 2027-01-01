class_name San9WorldStateTransaction
extends RefCounted
## Engine planning state only. Keeps real typed records/list identities at commit;
## no native pointers execute and immutable initial raw shadows stay untouched.
## Current scope stages persons/forces/militaries/buildings and the real Calc
## RNG state. Calendar/grid are shared read-only in these branches.
const World=preload("res://scripts/original/world_data.gd")
const Order=preload("res://scripts/original/order_data.gd")

static func copy_gameplay_state(world: RefCounted,preserve_rng_base: bool=false) -> RefCounted:
	var result:=World.new()
	for field in ["scenario","areas","countries","formations","definitions","geometry","grid","calendar","head_mode_raw","head_state_raw","head_title_ordinal_raw","head_field_18_raw","map_dimensions","clock_flags","square_flags","valid_city_count","person_order","phase","provenance","_text"]:result.set(field,world.get(field))
	result.calc.random_state=world.calc.random_state
	result.player_report.raw=world.player_report.raw.duplicate()
	result.heishi_people=world.heishi_people.duplicate(true)
	result.force_turn_order.assign(world.force_turn_order)
	#Only an explicitly nested plan inherits the outer transaction baseline.
	#A new plan on a previously cloned/live world starts at its current RNG.
	result.set_meta("original_rng_base",world.get_meta("original_rng_base",world.calc.random_state) if preserve_rng_base else world.calc.random_state)
	result.persons=world.persons.duplicate(true)
	result.items=world.items.duplicate(true)
	result.forces=world.forces.duplicate(true)
	for original: Dictionary in world.militaries:
		#reference_7c is the sole typed Square/NULL/unresolved identity. It
		#copies with the record; immutable native_raw is never a second cache.
		var military:=original.duplicate(true)
		var order:=Order.new()
		order.copy_from(original["order"])
		military["order"]=order
		result.militaries.append(military)
	for reference: int in world.source_objects:
		var original: Dictionary=world.source_objects[reference]
		result.source_objects[reference]=result.militaries[int(original["military_index"])] if int(original["identity_type_code"])==3 else original.duplicate(true)
	for original: Dictionary in world.cities:result.cities.append(result.source_objects[int(original["object_ref"])])
	for original: Dictionary in world.facilities:result.facilities.append(result.source_objects[int(original["object_ref"])])
	return result

static func commit_gameplay_state(world: RefCounted,candidate: RefCounted) -> void:
	#Preserve live record/list/Order identities held by the UI and other modules.
	for reference: int in world.persons:_copy_fields(world.persons[reference],candidate.persons[reference])
	for reference: int in world.items:_copy_fields(world.items[reference],candidate.items[reference])
	for index in 50:_copy_fields(world.forces[index],candidate.forces[index])
	for index in 1100:_copy_fields(world.militaries[index],candidate.militaries[index])
	for reference: int in world.source_objects:
		if int(world.source_objects[reference]["identity_type_code"])!=3:_copy_fields(world.source_objects[reference],candidate.source_objects[reference])
	if world.player_report.raw!=candidate.player_report.raw:world.player_report.raw=candidate.player_report.raw.duplicate()
	for index in world.heishi_people.size():_copy_fields(world.heishi_people[index],candidate.heishi_people[index])
	#An unchanged branch must not rewind unrelated host draws. A branch that
	#did draw is checked before any actor/queue/live write by its apply caller.
	if int(candidate.calc.random_state)!=int(candidate.get_meta("original_rng_base")):world.calc.random_state=candidate.calc.random_state

static func rng_is_current(world: RefCounted,candidate: RefCounted) -> bool:
	var base_state:=int(candidate.get_meta("original_rng_base"))
	return int(candidate.calc.random_state)==base_state or int(world.calc.random_state)==base_state

static func _copy_fields(target: Dictionary,source: Dictionary) -> void:
	for key: String in source:
		if key=="native_raw":continue #Immutable initial comparison shadow.
		if key=="order":target[key].copy_from(source[key])
		elif target[key] is Array:
			if target[key]!=source[key]:
				target[key].clear()
				target[key].append_array(source[key])
		elif target[key]!=source[key]:target[key]=source[key]

