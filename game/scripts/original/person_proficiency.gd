class_name San9PersonProficiency
extends RefCounted
## Original44C940/44C980/44CC70/44DC80. The nine groups remain source indices.
const Calc=preload("res://scripts/original/san_calc.gd")

static func valid_group(group: int) -> bool:
	return Calc.i32(group)>=0 and Calc.i32(group)<9 #44C920, no person predicate.

static func value(person: Dictionary,group: int) -> Dictionary:
	if not valid_group(group):return {"error":OK,"value":0}
	if not _has_values(person):return {"error":ERR_UNAVAILABLE,"field":"Person+A4 nine u16 values"}
	return {"error":OK,"value":Calc.u16(int(person["proficiency"][group]))}

static func adjust(person: Dictionary,group: int,amount: int) -> Dictionary:
	#44C980: signed32 limadd with upper1000, then44C960 truncates to u16.
	#Negative values are not clamped to0 before the original word write.
	var current:=value(person,group)
	if int(current["error"])!=OK or not valid_group(group):return current
	var updated:=Calc.u16(Calc.limadd_i32(int(current["value"]),amount,1000))
	person["proficiency"][group]=updated
	return {"error":OK,"value":updated}

static func award(person: Dictionary,group: int,amount: int) -> Dictionary:
	#44DC80 triples the supplied amount only if Person+E8 has8<<group set.
	#This bit does not establish any broader gameplay eligibility rule.
	if not valid_group(group):return {"error":OK,"value":0}
	if not _has_values(person) or not person.has("flags_raw") or person["flags_raw"]==null:
		return {"error":ERR_UNAVAILABLE,"field":"Person+A4/+E8"}
	var multiplier:=3 if (int(person["flags_raw"])&(8<<group))!=0 else 1
	return adjust(person,group,Calc.i32(Calc.mul_low32(amount,multiplier)))

static func _has_values(person: Dictionary) -> bool:
	if not person.has("proficiency") or person["proficiency"]==null or person["proficiency"].size()!=9:return false
	for entry: Variant in person["proficiency"]:
		if entry==null:return false
	return true
