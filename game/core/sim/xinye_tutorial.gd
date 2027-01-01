extends RefCounted
## Objective checks and original dialogue for the two Xinye preparation lessons.

enum Objective { ENLIST_XU_SHU, RESTORE_ORDER, DEVELOP, RECRUIT_ZHAO_YUN, COMPLETE }
enum Preparation { RECRUIT, TRAIN, REPAIR, BEFRIEND_LIU_BIAO }

const Instruction = preload("res://core/sim/scripted_dialogue.gd")
const XINYE := 28
const LIU_BEI := 621
const XU_SHU := 281
const ZHANG_FEI := 416
const ZHAO_YUN := 376
const ZHOU_CANG := 230
const LIAO_HUA := 630
const LIU_BIAO_FORCE := 6

const BRIEFINGS := [
	[[0x26a1], [0x269c], [0x24d5], [0x24d8, LIU_BEI], [0x24d9, XU_SHU], [0x24da, LIU_BEI], [0x24d7]],
	[[0x24de], [0x24e1, LIU_BEI], [0x24e2, XU_SHU], [0x24e0]],
	[[0x24ea], [0x24ef, LIU_BEI], [0x24f0, XU_SHU], [0x24ec]],
	[[0x2505], [0x2509, LIU_BEI], [0x250a, XU_SHU], [0x2507]],
]
const SUCCESSES := [
	[[0x2640], [0x24db, LIU_BEI], [0x24dc, XU_SHU]],
	[[0x2641], [0x24e3, LIU_BEI], [0x24e4, XU_SHU]],
	[[0x2642], [0x24f1, LIU_BEI], [0x24f2, XU_SHU]],
	[[0x2643], [0x250b, LIU_BEI], [0x250c, XU_SHU], [0x250f], [0x26a5, XU_SHU]],
]
const MILITARY_BRIEFINGS := [
	[[0x26a2], [0x269d], [0x24f9], [0x24fc, LIU_BEI], [0x24fd, XU_SHU], [0x24fb]],
	[[0x2510], [0x2513, LIU_BEI], [0x2514, XU_SHU], [0x2512]],
	[[0x2647], [0x264b, LIU_BEI], [0x264c, XU_SHU], [0x2649]],
	[[0x25ba], [0x25bd, ZHANG_FEI], [0x25be, XU_SHU], [0x25bc]],
]
const MILITARY_SUCCESSES := [
	[[0x2644], [0x24fe, LIU_BEI], [0x24ff, XU_SHU]],
	[[0x2645], [0x2515, LIU_BEI], [0x2516, XU_SHU]],
	[[0x264a], [0x264d, LIU_BEI], [0x264e, XU_SHU]],
	[[0x2646], [0x25bf, LIU_BEI], [0x25c0, XU_SHU], [0x25b9], [0x26a6, ZHANG_FEI]],
]


static func applies(state: GameState) -> bool:
	return state.campaign_id in ["tutorial_01", "tutorial_02"]


static func opening(state: GameState) -> Dictionary:
	return Instruction.prepare(state, XINYE, MILITARY_BRIEFINGS[0] if state.campaign_id == "tutorial_02" else BRIEFINGS[0])


static func complete(state: GameState) -> bool:
	return applies(state) and state.tutorial_phase == Objective.COMPLETE


static func advance(state: GameState) -> Dictionary:
	var objective := state.tutorial_phase
	var city: GameState.City = state.cities[XINYE]
	var military := state.campaign_id == "tutorial_02"
	if objective == Objective.COMPLETE:
		return {"error": OK, "events": []}
	if military and not _military_reached(state, city):
		return _military_reminder(state, city)
	if not military and not _domestic_reached(state, city):
		return _domestic_reminder(state, city)
	var successes := MILITARY_SUCCESSES if military else SUCCESSES
	var briefings := MILITARY_BRIEFINGS if military else BRIEFINGS
	var lines: Array = successes[objective].duplicate()
	var next := objective + 1
	# The original omits the training or repair briefing when that goal was already exceeded.
	if military:
		if next == Preparation.TRAIN and city.morale == 100:
			next += 1
		if next == Preparation.REPAIR and city.durability >= 500:
			next += 1
	if next < Objective.COMPLETE:
		lines.append_array(briefings[next])
	var result := Instruction.prepare(state, XINYE, lines)
	if result["error"] == OK:
		state.tutorial_phase = next
	return result


static func _domestic_reminder(state: GameState, city: GameState.City) -> Dictionary:
	match state.tutorial_phase:
		Objective.ENLIST_XU_SHU:
			return Instruction.repeat_help(state, XINYE, [0x24dd, LIU_BEI], 0x24d7, 0x24cf)
		Objective.RESTORE_ORDER:
			if city.order >= 482:
				return Instruction.prepare(state, XINYE, [[0x24e7, XU_SHU], [0x24e8, ZHANG_FEI]])
			return Instruction.repeat_help(state, XINYE, [0x24e9, XU_SHU], 0x24e0)
		Objective.DEVELOP:
			if city.agriculture >= 200:
				return Instruction.prepare(state, XINYE, [[0x24f3, XU_SHU], [0x24f4, LIU_BEI], [0x24ed]])
			if city.commerce >= 200:
				return Instruction.prepare(state, XINYE, [[0x24f5, XU_SHU], [0x24f6, LIU_BEI], [0x24ee]])
			if city.commerce > 181 or city.agriculture > 175:
				return Instruction.prepare(state, XINYE, [[0x24f7, XU_SHU]])
			return Instruction.repeat_help(state, XINYE, [0x24f8, XU_SHU], 0x24ec)
		Objective.RECRUIT_ZHAO_YUN:
			if not _serves_player(state, ZHOU_CANG) and not _serves_player(state, LIAO_HUA):
				for person: GameState.Person in state.persons.values():
					if person.location == XINYE and person.status == 5:
						return Instruction.prepare(state, XINYE, [[0x2508]])
				return Instruction.repeat_help(state, XINYE, [0x250e, XU_SHU], 0x2507)
			match state.persons[ZHAO_YUN].status:
				5: return Instruction.prepare(state, XINYE, [[0x2508]])
				6: return Instruction.prepare(state, XINYE, [[0x250d, XU_SHU]])
	return {"error": OK, "events": []}


static func _military_reminder(state: GameState, city: GameState.City) -> Dictionary:
	match state.tutorial_phase:
		Preparation.RECRUIT:
			if city.soldiers >= 11201:
				return Instruction.prepare(state, XINYE, [[0x2502, XU_SHU], [0x2503, LIU_BEI]])
			return Instruction.repeat_help(state, XINYE, [0x2504, XU_SHU], 0x24fb)
		Preparation.TRAIN:
			if city.morale > 79:
				return Instruction.prepare(state, XINYE, [[0x2517, XU_SHU]])
			return Instruction.repeat_help(state, XINYE, [0x2518, XU_SHU], 0x2512)
		Preparation.REPAIR:
			if city.durability >= 484:
				return Instruction.prepare(state, XINYE, [[0x264f, XU_SHU], [0x2650, ZHANG_FEI]])
			return Instruction.repeat_help(state, XINYE, [0x2651, XU_SHU], 0x2649)
		Preparation.BEFRIEND_LIU_BIAO:
			var court: GameState.Force = state.forces.get(LIU_BIAO_FORCE)
			if court != null and court.relations[state.player_force] == 78:
				return Instruction.repeat_help(state, XINYE, [0x25c2, XU_SHU], 0x25bc)
			return Instruction.prepare(state, XINYE, [[0x25c1, XU_SHU]])
	return {"error": OK, "events": []}


static func _domestic_reached(state: GameState, city: GameState.City) -> bool:
	match state.tutorial_phase:
		Objective.ENLIST_XU_SHU: return _serves_player(state, XU_SHU)
		Objective.RESTORE_ORDER: return city.order >= 500
		Objective.DEVELOP: return city.commerce >= 200 and city.agriculture >= 200
		Objective.RECRUIT_ZHAO_YUN: return _serves_player(state, ZHAO_YUN)
	return false


static func _military_reached(state: GameState, city: GameState.City) -> bool:
	match state.tutorial_phase:
		Preparation.RECRUIT: return city.soldiers >= 18000
		Preparation.TRAIN: return city.morale >= 95
		Preparation.REPAIR: return city.durability >= 500
		Preparation.BEFRIEND_LIU_BIAO:
			var court: GameState.Force = state.forces.get(LIU_BIAO_FORCE)
			return court != null and court.relations[state.player_force] >= 80
	return false


static func _serves_player(state: GameState, officer: int) -> bool:
	if state.persons[officer].status not in [1, 2, 3]:
		return false
	var owner: GameState.Force = state.forces.get(state.person_force(officer))
	return owner != null and owner.parent_force == state.player_force
