extends RefCounted
## Puyang's defense and the capture of Ye in the Guandu trial.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const Duel := preload("res://core/sim/trial_duel.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const FieldAllegiance := preload("res://core/sim/field_allegiance.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")
const Return := preload("res://core/commands/personnel_return.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const CAO_CAO := 326
const LIU_BEI := 621
const YUAN_SHAO := 16
const YUAN_SHANG := 15
const XUN_YU := 244
const GUO_JIA := 60
const XU_CHU := 137
const ZHANG_HE := 395
const XU_YOU := 138
const WUHUAN_KING := 655
const YU_JI := 678
const YE := 5
const PUYANG := 9
const DUNQIU := 65
const JULU := 67
const BAIMA := 69
const GUANDU := 98
const START := Vector3i(200, 9, 1)
const WUHUAN_ARRIVAL := Vector3i(200, 10, 1)
const DEADLINE := 201 * 360 + 5 * 30
const GUIDE_MESSAGE := 0x3721


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	for force: GameState.Force in state.forces.values():
		force.relation_flags &= ~4
	var yuan := state.person_force(YUAN_SHAO)
	var opening := Dialogue.prepare(state, YE, [[0x337f, YUAN_SHAO, yuan], [0x3380, 463, yuan],
		[0x3381, LIU_BEI, state.person_force(LIU_BEI)], [0x3382, 336, yuan], [0x3383, YUAN_SHAO, yuan]])
	if opening["error"] != OK:
		return opening
	var bonus := History.three_relic_bonus(state, 0x3384, YU_JI, CAO_CAO)
	var messages: Array = opening["events"][0]["messages"]
	if bonus.is_empty():
		messages.back()["guide_after"] = GUIDE_MESSAGE
	else:
		var gift := Dialogue.prepare(state, PUYANG, bonus)
		if gift["error"] != OK:
			return gift
		gift["events"][0]["messages"][0]["guide"] = GUIDE_MESSAGE
		opening["events"].append_array(gift["events"])
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var cao := History.realm(state, state.person_force(CAO_CAO))
	if cao == null or cao.ruler != CAO_CAO or state.persons[CAO_CAO].status != 0:
		return GameState.Outcome.DEFEAT
	if History.realm(state, state.cities[YE].owner) == cao and History.realm(state, state.cities[PUYANG].owner) == cao:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var yuan := History.realm(state, state.person_force(YUAN_SHAO))
	if yuan == null or yuan.ruler != YUAN_SHAO:
		return idle
	var reinforcement := _reinforce(state, terrain, yuan.id)
	if reinforcement["error"] != OK:
		return reinforcement
	if History.realm(state, state.building(GUANDU).owner) != yuan or History.realm(state, state.building(BAIMA).owner) != yuan:
		return reinforcement
	if not state.guandu_baima_deployed and state.building(BAIMA).soldiers >= 60000:
		var baima := _launch_wave(state, terrain, yuan.id, BAIMA, [[[289, 204, 335, 629], 35000], [[ZHANG_HE], 25000]])
		if baima["error"] != OK:
			return baima
		state.guandu_baima_deployed = baima["deployed"]
	elif state.guandu_baima_deployed and not state.guandu_ye_deployed and state.cities[YE].soldiers >= 75000:
		var ye := _launch_wave(state, terrain, yuan.id, YE, [[[YUAN_SHAO, 12, 291, 256, 537], 40000], [[18, 290], 35000]])
		if ye["error"] != OK:
			return ye
		state.guandu_ye_deployed = ye["deployed"]
	return reinforcement


static func _launch_wave(state: GameState, terrain: RefCounted, owner: int, departure: int, units: Array) -> Dictionary:
	var deployed := false
	for unit: Array in units:
		var officers: Array[int] = []
		officers.assign(unit[0])
		var order := Sortie.attack(state, terrain, owner, Vector2i(departure, PUYANG), officers, unit[1], 2, 20)
		if order["error"] != OK:
			return order
		deployed = deployed or order.has("army")
	return {"error": OK, "deployed": deployed}


static func _reinforce(state: GameState, terrain: RefCounted, yuan: int) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if state.guandu_wuhuan_arrived:
		return idle
	var date := Vector3i(state.year, state.month, state.day)
	if date != WUHUAN_ARRIVAL and not History.army_near(state, terrain, state.player_force, BAIMA, 5):
		return idle
	var wuhuan := History.realm(state, state.person_force(WUHUAN_KING))
	if wuhuan == null or wuhuan.ruler != WUHUAN_KING:
		return idle
	var launched := Sortie.attack(state, terrain, wuhuan.id, Vector2i(JULU, PUYANG), [WUHUAN_KING, 659], 20000, 16, 26)
	if launched["error"] != OK:
		return launched
	if not launched.has("army"):
		return idle
	var report := Dialogue.prepare(state, JULU, [[0x338e, WUHUAN_KING, wuhuan.id], [0x338f, 695, -1],
		[0x3390, CAO_CAO], [0x3391, YUAN_SHAO, yuan]])
	if report["error"] == OK:
		state.guandu_wuhuan_arrived = true
		History.adjust_morale(History.realm_military(state, state.player_force), -20)
		History.adjust_morale(History.realm_military(state, yuan), 20)
	return report


static func building_entered(state: GameState, location: int, force: int) -> Dictionary:
	var cao := History.realm(state, force)
	if location != DUNQIU or state.guandu_xu_you_event_seen or cao == null or cao.ruler != CAO_CAO \
		or History.realm(state, state.building(DUNQIU).owner) != cao:
		return {"error": OK, "events": []}
	var yuan := state.person_force(YUAN_SHAO)
	var result := Dialogue.prepare(state, DUNQIU, [[0x339e, XU_YOU, -1], [0x339f, CAO_CAO], [0x33a0, XU_YOU, -1],
		[0x33a1, YUAN_SHANG, yuan], [0x33a2, YUAN_SHAO, yuan], [0x33a3, YUAN_SHANG, yuan]])
	if result["error"] == OK:
		History.insert_disorder(state, result, 5, CAO_CAO, yuan, -1)
		state.guandu_xu_you_event_seen = true
	return result


static func encounter(state: GameState, terrain: RefCounted, attacker: GameState.Army, defender: GameState.Army) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if state.guandu_zhang_he_dueled or not Duel.armies_in_contact(terrain, attacker, defender):
		return idle
	var xu := attacker if XU_CHU in attacker.officers else defender
	var zhang := defender if xu == attacker else attacker
	if XU_CHU not in xu.officers or ZHANG_HE not in zhang.officers:
		return idle
	var cao := History.realm(state, state.player_force)
	var yuan := History.realm(state, zhang.owner)
	var square := xu.position / 5
	var result := Duel.prepare(state, square, Vector2i(XU_CHU, ZHANG_HE), Vector2i(cao.id, yuan.id),
		[[0x3392, 0], [0x3393, 1]], [[[0x3397, 1], [0x3398, 0], [0x3399, 1], [0x339a, 0], [0x339b, 1]], []])
	if result["error"] != OK:
		return result
	if zhang.officers[0] == ZHANG_HE:
		var allegiance := FieldAllegiance.defect(state, terrain, zhang, cao, true, 100)
		if allegiance["error"] != OK:
			return allegiance
		result["events"].append_array(allegiance["events"])
	else:
		var refuge := Return.closest_owned_site(state, zhang.position, cao.id)
		var joined := Return.to_site(state, terrain, refuge, zhang.position / 5, [ZHANG_HE])
		if joined["error"] != OK:
			return joined
		zhang.officers.erase(ZHANG_HE)
		var officer: GameState.Person = state.persons[ZHANG_HE]
		Definitions.new(state.scenario_id).remove_rank(officer)
		officer.status = 3
		officer.service_year_offset = state.year - 130
		officer.force_affinity[cao.id] = 100
	History.adjust_morale(History.realm_military(state, cao.id), 15)
	History.adjust_morale(History.realm_military(state, yuan.id), -15)
	state.guandu_zhang_he_dueled = true
	return result


static func courts_collapsed(state: GameState, terrain: RefCounted, reports: Array) -> Dictionary:
	if reports.any(func(report: Dictionary) -> bool: return report["type"] == "realm_collapsed" and report["ruler"] == LIU_BEI):
		for officer: GameState.Person in state.persons.values():
			if officer.status == 5:
				var lost := Lifecycle.resolve_death(state, terrain, officer)
				if lost["error"] != OK:
					return lost
	return {"error": OK, "events": []}


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374b, YU_JI, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x33a4, XUN_YU], [0x33a5, CAO_CAO], [0x33a6, GUO_JIA], [0x33a7, CAO_CAO], [0x33a8]]
	var result := Dialogue.prepare(state, PUYANG, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		messages.back()["still_id"] = 286 if outcome == GameState.Outcome.VICTORY else 290
	return result


static func next_route(_state: GameState) -> int:
	return -1
