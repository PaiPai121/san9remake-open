class_name San9MilitaryData
extends RefCounted
## Exact arithmetic and flag operations called by original daily military passes.
## Source462E20/43DA50/45DDF0/45DE10; docs/commands-time-evidence.md.
## These operations do not replace the original object lists, supply selection,
## casualty application, status recovery, notifications or complete daily phase.
const Calc = preload("res://scripts/original/san_calc.gd")
const Membership = preload("res://scripts/original/person_membership.gd")

static func power_formula(leadership: int,soldiers: int,status_factor: int,morale: int,divisor: int) -> int:
	#41D3C0/41D390. Preserve the original temporary arguments left on the
	#cdecl stack; Ghidra's implicit v88 argument types do not establish order.
	var limit:=Calc.muldiv_i32(leadership,5,2)
	limit=Calc.mul_low32(limit,limit)
	var bounded:=Calc.min_i32(soldiers,limit)
	var root:=Calc.sqr(bounded/divisor)
	var score:=Calc.i32(root/6+Calc.mul_low32(leadership,2)+30)
	score=Calc.mul_low32(score,status_factor)/10
	score=Calc.mul_low32(score,5)/Calc.i32(divisor+4)
	return Calc.mul_low32(score,Calc.i32(morale+100))/200

static func unit_power_rate(military: Dictionary,persons: Dictionary,divisor: int) -> Dictionary:
	#463B90 non-embedded Unit branch. vBC→45EB30 reads commander's
	#cached leadership+68; a missing commander contributes original0.
	if (int(military["flags_raw"])&1)!=0:return {"error":ERR_UNAVAILABLE,"required_original_va":0x463b99,"field":"Original source building v88 power required"}
	var status:=int(military["military_status_code"])
	var kind: int=military["order"].current_type(status)
	if kind<38 or kind>52:return {"error":OK,"value":0}
	var commander:=Membership.commander(military,persons)
	var leadership: int=0 if commander==-1 else int(persons[commander]["native_field_68"])
	var factor:=6 if status==7 else(8 if status==6 else 10)
	return {"error":OK,"value":power_formula(leadership,int(military["soldiers"]),factor,int(military["morale"]),divisor)}

static func unit_total_power(military: Dictionary,persons: Dictionary,divisor: int) -> Dictionary:
	#4355A0: v88(divisor)×v80(soldiers)/100, signed low32 muldiv; max1.
	var rate:=unit_power_rate(military,persons,divisor)
	if int(rate["error"])!=OK:return rate
	return {"error":OK,"value":Calc.max_i32(1,Calc.muldiv_i32(int(rate["value"]),int(military["soldiers"]),100))}

static func combat_flag_predicate(flags: int) -> bool:
	#461730: v+A0=45EA80(bit22), v+98=45EA60(bit2).
	return (flags&0x400000)!=0 if (flags&1)!=0 else (flags&(4|0x400000))!=0

static func effective_definition(world: RefCounted,military: Dictionary) -> Dictionary:
	#4646A0, including453890(27/20) and actual405840 checks for+70.
	for field in ["order","military_status_code","reference_6c","reference_70","current_square_index"]:
		if not military.has(field) or military[field]==null:return {"error":ERR_UNAVAILABLE,"field":"Military."+field}
	var status:=int(military["military_status_code"])
	var command: int=military["order"].current_type(status)
	var reference:=int(military["reference_6c"])
	if command>=38 and command<=52:
		if status>=5 and status<=7:reference=0x130000+27
		else:
			var square:=int(military["current_square_index"])
			if square< -1 or square>=world.grid.record_count:return {"error":ERR_UNAVAILABLE,"field":"Military+78"}
			if square>=0 and world.grid.terrain_group(square)==4:
				reference=int(military["reference_70"])
				if reference!=-1:
					var ship:=reference-0x130000
					if ship<0 or ship>=world.formations.size():return {"error":ERR_UNAVAILABLE,"field":"Military+70"}
					if not world.formations[ship].has("identity_index") or world.formations[ship]["identity_index"]==null:return {"error":ERR_UNAVAILABLE,"field":"jnki identity"}
					if int(world.formations[ship]["identity_index"])==65535:reference=-1
				if reference==-1:reference=0x130000+20
	if reference==-1:return {"error":OK,"reference":-1,"identity_index":-1,"valid":false}
	var ordinal:=reference-0x130000
	if ordinal<0 or ordinal>=world.formations.size():return {"error":ERR_UNAVAILABLE,"field":"Military effective definition"}
	var definition: Dictionary=world.formations[ordinal]
	if not definition.has("identity_index") or definition["identity_index"]==null:return {"error":ERR_UNAVAILABLE,"field":"jnki identity"}
	var identity:=int(definition["identity_index"])
	return {"error":OK,"reference":reference,"identity_index":identity,"valid":identity!=65535}

static func execution_metric(world: RefCounted,military: Dictionary) -> Dictionary:
	#45EB90→vAC→45DE70: an invalid definition remains0. Only a valid
	#definition reaches41D680, which reads its original native+5C.
	var definition:=effective_definition(world,military)
	if int(definition["error"])!=OK:return definition
	if not bool(definition["valid"]):return {"error":OK,"value":0}
	var ordinal:=int(definition["reference"])-0x130000
	return {"error":OK,"value":int(world.formations[ordinal]["native_field_5c"])}

static func first_unused_independent_unit(status_codes: PackedInt32Array) -> int:
	#453380 iterates850 independentslots in order, not the full1100 military
	#enumeration. It calls v+44=45EBD0(raw+24==0), without a validity/ID check.
	#The returned ordinal maps to the common military enumeration at250+ordinal.
	assert(status_codes.size() == 850)
	for ordinal in range(850):
		if status_codes[ordinal] == 0:
			return ordinal
	return -1

static func food_requirement(soldiers: int, secondary_count: int, military_flags: int, period_count: int = 1) -> int:
	#462E20 branches on rawmilitary+20 bit0. Its game meaning is not guessed.
	#Native+30 and+34 both enter this sum; no omission of the second count.
	var total := Calc.i32(soldiers + secondary_count)
	var amount: int
	if (military_flags & 1) != 0:
		amount = Calc.i32(total + 499) / 500
	else:
		amount = Calc.muldiv_i32(Calc.i32(total + 333), 3, 1000)
	return Calc.i32(Calc.mul_low32(amount, period_count))

static func subtract_force_food(available: int, amount: int) -> int:
	#43DA50: max(amount,0), then signed limsub againstForce+18.
	return Calc.limsub_i32(available, Calc.max_i32(amount, 0))

static func add_force_funds(available: int, amount: int, limit: int) -> int:
	#43D8A0 writesForce+14.4688A0's returncargo tag100 caller passes1000000.
	#Other callers must provide their actual cap; it is not a global default.
	return Calc.limadd_i32(available, Calc.max_i32(amount, 0), limit)

static func add_force_food(available: int, amount: int, limit: int) -> int:
	#43DA20 writesForce+18; same native arithmetic, distinct resource field.
	return Calc.limadd_i32(available, Calc.max_i32(amount, 0), limit)

static func add_morale(current: int, amount: int) -> int:
	#45DDF0 writes military+38 with original signed limadd cap100.
	return Calc.limadd_i32(current, amount, 100)

static func subtract_morale(current: int, amount: int) -> int:
	#45DE10 writes military+38 with original signed limsub.
	return Calc.limsub_i32(current, amount)

static func subtract_status_timer(current: int, amount: int) -> int:
	#45EC20 ->46A690 writes military+28 with original signed limsub.
	return Calc.limsub_i32(current, amount)
