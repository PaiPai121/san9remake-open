class_name San9PersonMembership
extends RefCounted
## Original ordered military/person links:44D5F0/4631E0/460BC0/463270.
## References are caller-owned stable IDs, not copied dictionaries or names.
## Military references use the common1100 enumeration; source raw stays separate.
## Required record fields and native offsets are documented in the evidence report.
const Calc = preload("res://scripts/original/san_calc.gd")
const STATUS_LISTS := ["members_main", "members_main", "members_main", "members_main",
	"members_prisoner", "members_status5", "members_status6"]

static func person_valid(person: Dictionary) -> bool:
	#44CAD0: type2or17, v+4C(identity)!=-1, v+44(status==-1)false.
	return int(person["identity_type_code"]) in [2, 17] and Calc.u16(int(person["identity_index"])) != 65535 and int(person["status_code"]) != -1

static func military_valid(military: Dictionary) -> bool:
	#45E990: type3, identity!=-1, v+44(rawstatus==0)false.
	return int(military["identity_type_code"]) == 3 and Calc.u16(int(military["identity_index"])) != 65535 and int(military["military_status_code"]) != 0

static func raw_force(person: Dictionary,militaries: Array) -> int:
	#44DEE0: a prisoner returns its saved EC pointer, even while held by an
	#opposing military.44BEF0 restricts other statuses to0..3 before readingF4.
	if int(person["status_code"])==4:return int(person["prisoner_force_index"])
	if not int(person["status_code"]) in [0,1,2,3]:return -1
	var location:=int(person["location_military_index"])
	return int(militaries[location]["owner_force_index"]) if location>=0 and military_valid(militaries[location]) else -1

static func commander(military: Dictionary, persons: Dictionary) -> int:
	#4627A0: only the first main-list member, and only while its flag4 is set.
	var members: Array = military["members_main"]
	if members.is_empty():
		return -1
	var person_ref := int(members[0])
	var person: Dictionary = persons[person_ref]
	return person_ref if person_valid(person) and (int(person["flags_raw"]) & 4) != 0 else -1

static func detach(person_ref: int, persons: Dictionary, militaries: Array) -> bool:
	#44D5F0 removes from the status-selected old list without clearing+F4.
	var person: Dictionary = persons[person_ref]
	var location := int(person["location_military_index"])
	if location < 0 or location >= militaries.size() or not military_valid(militaries[location]):
		return false
	var status := int(person["status_code"])
	if status < 0 or status > 6:
		return false
	_remove_first(militaries[location][STATUS_LISTS[status]], person_ref)
	return true # Original44D5F0 does not forward the list-remove result.

static func attach(person_ref: int, target_index: int, force_commander: bool, persons: Dictionary, militaries: Array) -> void:
	#4631E0 does not detach from the old location.455700/44D5F0 is separate.
	var person: Dictionary = persons[person_ref]
	if not person_valid(person):
		return
	if force_commander or int(person["status_code"]) in [0, 1]:
		person["flags_raw"] = Calc.u32(int(person["flags_raw"]) | 4)
	if (int(person["flags_raw"]) & 4) != 0:
		if make_commander(person_ref, target_index, persons, militaries):
			return
		if int(person["status_code"]) == 1:
			person["status_code"] = 3 #44D540(old1,new3,0) is a direct store.
	var military: Dictionary = militaries[target_index]
	_remove_first(military["members_main"], person_ref)
	person["flags_raw"] = Calc.u32(int(person["flags_raw"]) & ~4)
	military["members_main"].append(person_ref)
	person["location_military_index"] = target_index #44C070 ->person+F4

static func make_commander(person_ref: int, target_index: int, persons: Dictionary, militaries: Array) -> bool:
	#460BC0 promotes to list head, preserving original ruler/governor restrictions.
	var person: Dictionary = persons[person_ref]
	if not person_valid(person):
		return false
	var military: Dictionary = militaries[target_index]
	var old_ref := commander(military, persons)
	if old_ref >= 0 and old_ref != person_ref:
		var old: Dictionary = persons[old_ref]
		if int(old["status_code"]) == 0:
			return false
		if int(old["status_code"]) == 1:
			if int(person["status_code"]) != 0:
				return false
			old["status_code"] = 3
		old["flags_raw"] = Calc.u32(int(old["flags_raw"]) & ~4)
	_remove_first(military["members_main"], person_ref)
	person["flags_raw"] = Calc.u32(int(person["flags_raw"]) | 4)
	military["members_main"].push_front(person_ref)
	person["location_military_index"] = target_index
	return true

static func attach_many(person_refs: Array, target_index: int, persons: Dictionary, militaries: Array) -> void:
	#463270 clears flag4 before each ordinary4631E0 call, preserving source order.
	for reference: int in person_refs:
		persons[reference]["flags_raw"] = Calc.u32(int(persons[reference]["flags_raw"]) & ~4)
		attach(reference, target_index, false, persons, militaries)

static func detach_many(person_refs: Array, persons: Dictionary, militaries: Array) -> void:
	#455700 iterates its selected source list and calls44D5F0.
	for reference: int in person_refs:
		detach(reference, persons, militaries)

static func select_first_as_commander(military: Dictionary, persons: Dictionary) -> void:
	#460A40 keeps list order, clears every member's mask0x4, then sets only head.
	#The native list contains valid CPersonData pointers, not arbitrary objects.
	var first := true
	for person_ref: int in military["members_main"]:
		var person: Dictionary = persons[person_ref]
		assert(person_valid(person))
		person["flags_raw"] = Calc.u32(int(person["flags_raw"]) & ~4)
		if first:
			person["flags_raw"] = Calc.u32(int(person["flags_raw"]) | 4)
			first = false

static func select_commander(military_ref: int, persons: Dictionary, militaries: Array, definitions: RefCounted,
		notify_change: bool, native_v40_result: bool) -> Dictionary:
	var plan:=commander_selection_plan(military_ref,persons,militaries,definitions,notify_change,native_v40_result)
	if int(plan["error"])==OK:apply_commander_selection(plan,persons,militaries)
	return plan

static func commander_selection_plan(military_ref: int, persons: Dictionary, militaries: Array, definitions: RefCounted,
		notify_change: bool, native_v40_result: bool) -> Dictionary:
	#462800. Choose before mutation so unresolved native messages cannot disappear
	#on a retry merely because flags/list head were partially changed last time.
	var military: Dictionary = militaries[military_ref]
	var old_commander := commander(military,persons)
	var candidate := -1
	var best_metric := -1
	var special_seen := false
	for reference: int in military["members_main"]:
		var person: Dictionary = persons[reference]
		assert(person_valid(person))
		if int(person["status_code"]) in [0,1]:
			special_seen=true
			candidate=reference # Original last encountered status0/1 wins selection.
		elif not special_seen:
			if not person.has("native_field_68") or person["native_field_68"] == null:
				return {"error":ERR_UNAVAILABLE,"required_native_field":"person+0x68","person_ref":reference}
			var metric: int = definitions.person_command_metric(person)
			if candidate < 0 or best_metric < metric:
				best_metric=metric
				candidate=reference
	var needs_message: bool = candidate >= 0 and notify_change and candidate != old_commander and native_v40_result and (int(military["flags_raw"]) & 2) == 0
	if needs_message:
		#1D54/279C or1D14/2752 plus433B40 original notification flow remains open.
		return {"error":ERR_UNAVAILABLE,"required_original_va":0x566ed0,"candidate_ref":candidate}
	return {"error":OK,"military_index":military_ref,"candidate_ref":candidate,"old_commander_ref":old_commander}

static func apply_commander_selection(plan: Dictionary,persons: Dictionary,militaries: Array) -> void:
	var military_ref:=int(plan["military_index"])
	var military: Dictionary=militaries[military_ref]
	for reference: int in military["members_main"]:
		if not int(persons[reference]["status_code"]) in [0,1]:
			persons[reference]["flags_raw"] = Calc.u32(int(persons[reference]["flags_raw"]) & ~4)
	var candidate:=int(plan["candidate_ref"])
	if candidate >= 0:
		#Original ignores460BC0's result. Preserve ruler protection and list order.
		make_commander(candidate,military_ref,persons,militaries)

static func _remove_first(members: Array, person_ref: int) -> void:
	#46EE50 ->Find thenRemoveAt removes only the first matching node.
	var index := members.find(person_ref)
	if index >= 0:
		members.remove_at(index)
