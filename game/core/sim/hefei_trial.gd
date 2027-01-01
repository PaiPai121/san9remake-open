extends RefCounted
## The Hefei garrison's ambush and Sun Quan's northern offensive.

const Defeat := preload("res://core/sim/army_defeat.gd")
const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const SUN_QUAN := 349
const ZHOU_YU := 235
const TAISHI_CI := 370
const CAO_CAO := 326
const ZHANG_LIAO := 422
const YUE_JIN := 66
const GUAN_LU := 680
const REPORTER := 695
const SHOUCHUN := 21
const MOLING := 23
const GUANGLING := 85
const HEFEI := 119
const SHITING := 121
const XUNYANG := 122
const START := Vector3i(209, 5, 1)
const COUNTERATTACK := 209 * 360 + 4 * 30 + 10
const DEADLINE := 209 * 360 + 10 * 30
const GUIDE_MESSAGE := 0x3724


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var opening := Dialogue.prepare(state, HEFEI, [[0x33fe, SUN_QUAN], [0x33ff, TAISHI_CI],
		[0x3400, ZHOU_YU], [0x3401, TAISHI_CI]])
	if opening["error"] == OK:
		opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var sun := History.realm(state, state.person_force(SUN_QUAN))
	if sun == null or sun.ruler != SUN_QUAN or state.persons[SUN_QUAN].status != 0:
		return GameState.Outcome.DEFEAT
	if [SHOUCHUN, HEFEI, MOLING].all(func(site: int) -> bool: return History.realm(state, state.building(site).owner) == sun):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	var cao := History.realm(state, state.person_force(CAO_CAO))
	if date < COUNTERATTACK or cao == null or cao.ruler != CAO_CAO:
		return idle
	for assignment: Array in [[GUANGLING, [58, 597], 25000], [XUNYANG, [ZHANG_LIAO, 550], 30000]]:
		var site: int = assignment[0]
		var officers: Array[int] = []
		officers.assign(assignment[1])
		var garrison := state.building(site)
		if garrison.soldiers == 0:
			continue
		var sent := Sortie.attack(state, terrain, cao.id, Vector2i(site, MOLING), officers, mini(garrison.soldiers, assignment[2]), 4, 21)
		if sent["error"] != OK:
			return sent
	return idle


static func building_entered(state: GameState, location: int, force: int) -> Dictionary:
	if location != SHITING:
		return {"error": OK, "events": []}
	return lamp_at(state, SHITING, force, [[0x3402, REPORTER, -1], [0x0618], [0x3403, SUN_QUAN],
		[0x3404, GUAN_LU, -1], [0x3405, SUN_QUAN], [0x3406, GUAN_LU, -1], [0x3407, SUN_QUAN]])


static func lamp_at(state: GameState, location: int, force: int, lines: Array) -> Dictionary:
	var sun := History.realm(state, force)
	if sun == null or sun.ruler != SUN_QUAN or not state.red_cliffs_censer_seen or state.hefei_lamp_seen:
		return {"error": OK, "events": []}
	var scene := Dialogue.prepare(state, location, lines)
	if scene["error"] == OK:
		var report: Dictionary = scene["events"][0]
		report["messages"][1]["still_id"] = 156
		report["hefei_lamp"] = true
		state.hefei_lamp_seen = true
	return scene


static func garrison_encounter(state: GameState, terrain: RefCounted, army: GameState.Army, location: int) -> Dictionary:
	var sun := History.realm(state, army.owner)
	var garrison := state.building(HEFEI)
	var cao := History.realm(state, garrison.owner)
	if location != HEFEI or state.hefei_ambush_seen or sun == null or sun.ruler != SUN_QUAN or cao == null or cao.ruler != CAO_CAO:
		return {"error": OK, "events": []}
	if TAISHI_CI not in army.officers:
		var report := Dialogue.prepare(state, HEFEI, [[0x3777, REPORTER, -1], [0x3778, ZHANG_LIAO, cao.id], [0x3779, SUN_QUAN]])
		if report["error"] == OK:
			garrison.soldiers = 20000
			state.hefei_ambush_seen = true
		return report
	var lead := Dialogue.prepare(state, HEFEI, [[0x3408, TAISHI_CI], [0x3409, REPORTER, -1], [0x340a, YUE_JIN, cao.id]])
	if lead["error"] != OK:
		return lead
	var injury := Dialogue.prepare(state, HEFEI, [[0x340b, TAISHI_CI], [0x340c, REPORTER, -1], [0x340d, TAISHI_CI]])
	if injury["error"] != OK:
		return injury
	var ambush := Feedback.arrow_ambush(state, terrain, garrison, army, YUE_JIN, injury["events"][0]["messages"])
	ambush["lead_in"] = lead["events"][0]
	var events: Array[Dictionary] = [ambush]
	var region := Defeat.dispersal_destination(state, terrain, army, History.square(army, terrain))
	if region["error"] != OK:
		return region
	var removed := Defeat.disperse(state, terrain, army, region["region"])
	if removed != OK:
		return {"error": removed}
	events.append({"type": "actor_removal", "army": army.id})
	var death := Lifecycle.resolve_death(state, terrain, state.persons[TAISHI_CI])
	if death["error"] != OK:
		return death
	var result := Dialogue.prepare(state, MOLING, [[0x340e, ZHOU_YU], [0x340f, SUN_QUAN]])
	if result["error"] != OK:
		return result
	garrison.soldiers = 5000
	History.insert_disorder(state, result, 1, CAO_CAO, state.person_force(SUN_QUAN), -1)
	events.append_array(result["events"])
	state.hefei_ambush_seen = true
	state.hefei_taishi_fell = true
	return {"error": OK, "events": events}


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374c, GUAN_LU, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x375b], [0x3415, SUN_QUAN], [0x3416, ZHOU_YU], [0x3417, SUN_QUAN], [0x3418, ZHOU_YU], [0x3419]]
		if state.hefei_taishi_fell:
			lines = [[0x375b], [0x3410, SUN_QUAN], [0x3411, ZHOU_YU], [0x3412, SUN_QUAN], [0x3413, ZHOU_YU], [0x3414]]
	var result := Dialogue.prepare(state, HEFEI, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if outcome == GameState.Outcome.VICTORY:
			messages[0]["still_id"] = 284
			messages.back()["still_id"] = 286
		else:
			messages[1]["still_id"] = 290
	return result


static func next_route(state: GameState) -> int:
	return 12 if state.hefei_taishi_fell else 13
