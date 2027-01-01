extends RefCounted
## The second Cao Cao trial, from the march on Shouchun through its two endings.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const Orders := preload("res://core/commands/army_order.gd")
const Engagement := preload("res://core/sim/engagement.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Relief := preload("res://core/rules/relief_agreement.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")
const CAO_CAO := 326
const XUN_YU := 244
const GUO_JIA := 60
const YUAN_SHU := 14
const YU_JI := 678
const LU_BU := 642
const SUN_CE := 351
const REPORTER := 695
const CHENLIU := 10
const XIAOPEI := 12
const SHOUCHUN := 21
const LUJIANG := 22
const RENCHENG := 84
const SHITING := 121
const DRAGON_JADE := 90
const IMPERIAL_SEAL := 79
const START := Vector3i(194, 4, 1)
const REINFORCEMENTS := Vector3i(194, 4, 11)
const FLOOD_START := 194 * 360 + 4 * 30
const DEADLINE := 194 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x371c


static func applies(state: GameState) -> bool:
	return state.campaign_id == "trial_02"


static func introduction_pending(state: GameState) -> bool:
	return applies(state) and not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	return Dialogue.prepare(state, SHOUCHUN, [[0x329f, CAO_CAO], [0x32a0, XUN_YU], [0x32a1, CAO_CAO]])


static func settle(state: GameState) -> GameState.Outcome:
	var cao := _ruling_force(state, CAO_CAO)
	if cao < 0:
		return GameState.Outcome.DEFEAT
	var court: GameState.Force = state.forces.get(state.cities[XIAOPEI].owner)
	if court != null and court.parent_force == cao and _ruling_force(state, YUAN_SHU) < 0:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func building_entered(state: GameState, location: int, force_id: int) -> Dictionary:
	var cao := _ruling_force(state, CAO_CAO)
	var force: GameState.Force = state.forces.get(force_id)
	if force == null or force.parent_force != cao:
		return {"error": OK, "events": []}
	if location == SHITING and state.yuan_shu_flood_seen and not state.yuan_shu_flood_overcome:
		var recovery := Dialogue.prepare(state, SHITING, [[0x32ab, XUN_YU], [0x32ac, CAO_CAO], [0x32ad, REPORTER, -1]])
		if recovery["error"] == OK:
			History.adjust_morale(History.realm_military(state, cao), 20)
			state.yuan_shu_flood_overcome = true
		return recovery
	if location != RENCHENG or not state.xuzhou_mirror_seen or state.yuan_shu_jade_seen:
		return {"error": OK, "events": []}
	var result := Dialogue.prepare(state, RENCHENG, [[0x32a2, REPORTER, -1], [0x32a3, CAO_CAO, cao],
		[0x32a4, YU_JI, -1], [0x32a5, REPORTER, -1], [0x32a6, YU_JI, -1], [0x32a7, CAO_CAO, cao]])
	if result["error"] == OK:
		var event: Dictionary = result["events"][0]
		Dialogue.insert_treasure(result, state, 2, DRAGON_JADE, 162)
		event["yuan_shu_jade"] = true
		state.yuan_shu_jade_seen = true
	return result


static func flood(state: GameState) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	if state.yuan_shu_flood_seen or date < FLOOD_START:
		return idle
	var cao := _ruling_force(state, CAO_CAO)
	var owner: GameState.Force = state.forces.get(state.building(SHITING).owner)
	if cao < 0 or (owner != null and owner.parent_force == cao):
		return idle
	var military := History.realm_military(state, cao)
	if not military.any(func(unit: RefCounted) -> bool: return unit is GameState.Army) or \
			not military.all(func(unit: RefCounted) -> bool: return unit.morale >= 50):
		return idle
	var result := Dialogue.prepare(state, SHITING, [[0x32a8, CAO_CAO], [0x32a9, XUN_YU], [0x32aa, CAO_CAO]])
	if result["error"] == OK:
		History.adjust_morale(military, -20)
		state.yuan_shu_flood_seen = true
	return result


static func shouchun_encounter(state: GameState, terrain: RefCounted, army: GameState.Army) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if state.yuan_shu_seal_exchanged or army.combat_target != SHOUCHUN or LU_BU not in army.officers:
		return idle
	var lu := _ruling_force(state, LU_BU)
	var yuan := _ruling_force(state, YUAN_SHU)
	if lu < 0 or yuan < 0 or _realm(state, army.owner) != lu or _realm(state, state.cities[SHOUCHUN].owner) != yuan:
		return idle
	var result := Dialogue.prepare(state, SHOUCHUN, [[0x32b3, LU_BU, lu], [0x32b4, YUAN_SHU, yuan],
		[0x32b5, LU_BU, lu], [0x32b6, YUAN_SHU, yuan], [0x32b7, LU_BU, lu], [0x32b8, YUAN_SHU, yuan], [0x32b9, CAO_CAO]])
	if result["error"] != OK:
		return result
	Dialogue.insert_treasure(result, state, 4, IMPERIAL_SEAL, 151)
	Relief.set_relation(state.forces[lu], state.forces[yuan], 100)
	var withdrawn := _withdraw_between(state, terrain, lu, yuan)
	if withdrawn != OK:
		return {"error": withdrawn, "reason": "Cannot withdraw the truce armies from Shouchun"}
	state.yuan_shu_seal_exchanged = true
	return result


static func _withdraw_between(state: GameState, terrain: RefCounted, first: int, second: int) -> Error:
	for unit: GameState.Army in state.armies.values():
		var owner := _realm(state, unit.owner)
		if owner not in [first, second] or unit.military_status == 0 or (unit.military_flags & 3) != 0:
			continue
		var other := second if owner == first else first
		var objective := unit.target_army if unit.target_army >= 250 else unit.target_building
		if unit.order_type == 38 and _target_realm(state, objective) == other:
			var recalled := Orders.assign_return(state, unit.id, terrain)
			if recalled != OK:
				return recalled
		elif _target_realm(state, unit.combat_target) == other:
			Engagement.apply(state, Engagement.prepare_clear(state, terrain, unit.id))
			unit.combat_target = -1
			unit.waypoint = -1
	return OK


static func _target_realm(state: GameState, target: int) -> int:
	if target < 0:
		return -1
	var military: RefCounted = state.armies.get(target) if target >= 250 else state.building(target)
	return _realm(state, military.owner) if military != null else -1


static func _realm(state: GameState, force_id: int) -> int:
	var force: GameState.Force = state.forces.get(force_id)
	return force.parent_force if force != null else -1


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var result := flood(state)
	if result["error"] != OK:
		return result
	var reinforcement := reinforce(state, terrain)
	if reinforcement["error"] != OK:
		return reinforcement
	result["events"].append_array(reinforcement["events"])
	return result


static func reinforce(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array[Dictionary] = []
	if state.yuan_shu_allies_arrived or Vector3i(state.year, state.month, state.day) != REINFORCEMENTS:
		return {"error": OK, "events": events}
	var lu := _ruling_force(state, LU_BU)
	var sun := _ruling_force(state, SUN_CE)
	var yuan := _ruling_force(state, YUAN_SHU)
	var detachment := Sortie.attack(state, terrain, lu, Vector2i(CHENLIU, SHOUCHUN), [LU_BU, 429, 422, 160, 164], 20000, 9, 20)
	if detachment["error"] != OK:
		return detachment
	if detachment.has("army"):
		var speech := Dialogue.prepare(state, CHENLIU, [[0x32ae, LU_BU, lu], [0x32af, YUAN_SHU, yuan]])
		if speech["error"] != OK:
			return speech
		events.append_array(speech["events"])
	detachment = Sortie.attack(state, terrain, sun, Vector2i(LUJIANG, SHOUCHUN), [SUN_CE, 235, 453, 155, 111], 20000, 5, 22)
	if detachment["error"] != OK:
		return detachment
	if detachment.has("army"):
		var speech := Dialogue.prepare(state, LUJIANG, [[0x32b0, SUN_CE, sun], [0x32b1, CAO_CAO], [0x32b2, YUAN_SHU, yuan]])
		if speech["error"] != OK:
			return speech
		events.append_array(speech["events"])
	History.adjust_morale(History.realm_military(state, yuan), -20)
	state.yuan_shu_allies_arrived = true
	return {"error": OK, "events": events}


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	if outcome == GameState.Outcome.VICTORY:
		var lines := [[0x3755], [0x32be, CAO_CAO], [0x32bf, GUO_JIA], [0x32c0, CAO_CAO], [0x32c1]]
		if state.yuan_shu_seal_exchanged:
			lines = [[0x3755], [0x32ba, CAO_CAO], [0x32bb, GUO_JIA], [0x32bc, CAO_CAO], [0x32bd]]
		var result := Dialogue.prepare(state, SHOUCHUN, lines)
		if result["error"] == OK:
			result["events"][0]["messages"][0]["still_id"] = 284
		return result
	var result := Dialogue.prepare(state, SHOUCHUN, [[0x374b, YU_JI, -1], [0x3753]])
	if result["error"] == OK:
		result["events"][0]["messages"][1]["still_id"] = 290
	return result


static func next_route(state: GameState) -> int:
	return 2 if state.yuan_shu_seal_exchanged else 3


static func _ruling_force(state: GameState, id: int) -> int:
	if state.persons[id].status != 0:
		return -1
	var court: GameState.Force = state.forces.get(_realm(state, state.person_force(id)))
	return court.id if court != null and court.ruler == id else -1
