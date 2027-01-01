extends RefCounted
## The 198 expedition to eliminate Lu Bu while holding Puyang and Chenliu.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const TrialDuel := preload("res://core/sim/trial_duel.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const Orders := preload("res://core/commands/army_order.gd")

const CAO_CAO := 326
const LU_BU := 642
const LIU_BEI := 621
const XUN_YU := 244
const GUO_JIA := 60
const YU_JI := 678
const WUHUAN_KING := 655
const XU_CHU := 137
const REPORTER := 695
const PUYANG := 9
const CHENLIU := 10
const XIAPI := 11
const XIAOPEI := 12
const DONGWU := 79
const GUANGLING := 85
const START := Vector3i(198, 10, 1)
const WUHUAN_EARLIEST := 198 * 360 + 10 * 30
const DEADLINE := 199 * 360 + 3 * 30
const GUIDE_MESSAGE := 0x371e


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var result := Dialogue.prepare(state, XIAPI, [[0x32e5, CAO_CAO], [0x32e6, GUO_JIA],
		[0x32e7, CAO_CAO], [0x32e8, GUO_JIA]])
	if result["error"] == OK:
		for force: GameState.Force in state.forces.values():
			force.relation_flags &= ~4
	return result


static func settle(state: GameState) -> GameState.Outcome:
	var cao := History.realm(state, state.person_force(CAO_CAO))
	if cao == null or cao.ruler != CAO_CAO or state.persons[CAO_CAO].status != 0:
		return GameState.Outcome.DEFEAT
	var lu := History.realm(state, state.person_force(LU_BU))
	if (lu == null or lu.ruler != LU_BU or state.persons[LU_BU].status != 0) \
			and History.realm(state, state.cities[PUYANG].owner) == cao and History.realm(state, state.cities[CHENLIU].owner) == cao:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var reinforcements := _wuhuan_reinforcements(state, terrain)
	if reinforcements["error"] != OK:
		return reinforcements
	var liu := History.realm(state, state.person_force(LIU_BEI))
	if liu != null and liu.ruler == LIU_BEI and state.cities[XIAOPEI].soldiers >= 20000:
		var detachment := Sortie.attack(state, terrain, liu.id, Vector2i(XIAOPEI, XIAPI), [LIU_BEI, 95, 117, 416, 431], 20000, 5, 20)
		if detachment["error"] != OK:
			return detachment
	return reinforcements


static func building_entered(state: GameState, location: int, force_id: int) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if location != DONGWU or not state.yuan_shu_jade_seen or state.lu_bu_bronze_bird_seen:
		return idle
	var cao := History.realm(state, state.person_force(CAO_CAO))
	if cao == null or History.realm(state, force_id) != cao:
		return idle
	var result := Dialogue.prepare(state, DONGWU, [[0x32e9, REPORTER, -1], [0x32ea, CAO_CAO], [0x612],
		[0x32eb, YU_JI, -1], [0x32ec, REPORTER, -1], [0x32ed, YU_JI, -1], [0x32ee, CAO_CAO]])
	if result["error"] == OK:
		var event: Dictionary = result["events"][0]
		event["messages"][2]["still_id"] = 153
		event["lu_bu_bronze_bird"] = true
		state.lu_bu_bronze_bird_seen = true
	return result


static func encounter(state: GameState, terrain: RefCounted, first: GameState.Army, second: GameState.Army) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if state.lu_bu_wuhuan_defeated:
		return idle
	var liu := first if LIU_BEI in first.officers else second
	var wuhuan := second if liu == first else first
	if LIU_BEI not in liu.officers or WUHUAN_KING not in wuhuan.officers:
		return idle
	if not TrialDuel.armies_in_contact(terrain, liu, wuhuan):
		return idle
	var champion: GameState.Person = state.persons[XU_CHU]
	var cao := History.realm(state, state.person_force(XU_CHU))
	var tribe := History.realm(state, wuhuan.owner)
	if champion.status not in [1, 2, 3] or cao == null or cao.ruler != CAO_CAO or tribe == null or tribe.ruler != WUHUAN_KING:
		return idle
	var events: Array[Dictionary] = []
	for officer: GameState.Person in state.persons.values():
		if officer.id == WUHUAN_KING or officer.status not in [1, 2, 3, 4] or History.realm(state, state.person_force(officer.id)) != tribe:
			continue
		var station := officer.location
		var removed := Lifecycle.resolve_death(state, terrain, officer)
		if removed["error"] != OK:
			return removed
		if station >= 250 and not state.armies.has(station):
			events.append({"type": "actor_removal", "army": station})
	var square := wuhuan.position / 5
	var officers := Vector2i(XU_CHU, WUHUAN_KING)
	var owners := Vector2i(cao.id, tribe.id)
	var prepared := TrialDuel.prepare(state, square, officers, owners, [[0x32f3, 0], [0x32f4, 1]], [[[0x32f8, 1], [0x32f9, 0]], []])
	if prepared["error"] != OK:
		return prepared
	events.append_array(prepared["events"])
	var loser: int = prepared["loser"]
	var fallen: GameState.Person = state.persons[officers[loser]]
	var home := fallen.location
	wuhuan.soldiers = 0
	wuhuan.secondary_soldiers = 0
	var resolved := Lifecycle.resolve_death(state, terrain, fallen)
	if resolved["error"] != OK:
		return resolved
	events.append_array(Feedback.duel_death(fallen, owners[loser], square))
	events.append_array(resolved["events"])
	if home >= 250 and not state.armies.has(home) and not resolved["events"].any(func(event: Dictionary) -> bool:
			return event["type"] == "actor_removal" and event["army"] == home):
		events.append({"type": "actor_removal", "army": home})
	if state.armies.has(wuhuan.id):
		var recalled := Orders.assign_return(state, wuhuan.id, terrain)
		if recalled != OK:
			return {"error": recalled}
	state.lu_bu_wuhuan_defeated = true
	return {"error": OK, "events": events}


static func _wuhuan_reinforcements(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	if date < WUHUAN_EARLIEST or state.lu_bu_wuhuan_arrived:
		return idle
	var cao := History.realm(state, state.person_force(CAO_CAO))
	var wuhuan := History.realm(state, state.person_force(WUHUAN_KING))
	if cao == null or History.realm(state, state.cities[PUYANG].owner) != cao or wuhuan == null or wuhuan.ruler != WUHUAN_KING:
		return idle
	var east := Sortie.attack(state, terrain, wuhuan.id, Vector2i(DONGWU, PUYANG), [WUHUAN_KING, 656, 657], 20000, Definitions.WUHUAN, 26)
	if east["error"] != OK:
		return east
	if not east.has("army"):
		return idle
	var south := Sortie.attack(state, terrain, wuhuan.id, Vector2i(GUANGLING, PUYANG), [658, 659], 10000, Definitions.WUHUAN, 26)
	if south["error"] != OK:
		return south
	var lu := History.realm(state, state.person_force(LU_BU))
	var lu_force := lu.id if lu != null else -1
	var result := Dialogue.prepare(state, DONGWU, [[0x32ef, CAO_CAO], [0x32f0, WUHUAN_KING, wuhuan.id],
		[0x32f1, LU_BU, lu_force], [0x32f2, GUO_JIA], [0x377a, XU_CHU]])
	if result["error"] == OK:
		state.lu_bu_wuhuan_arrived = true
		History.adjust_morale(History.realm_military(state, lu_force), 20)
		History.adjust_morale(History.realm_military(state, cao.id), -20)
	return result


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374b, YU_JI, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x3758], [0x3307, CAO_CAO], [0x3308, XUN_YU], [0x3309, CAO_CAO],
			[0x330a, GUO_JIA], [0x330b, CAO_CAO], [0x330c]]
		if state.lu_bu_wuhuan_defeated:
			lines = [[0x3758], [0x3300, CAO_CAO], [0x3301, XUN_YU], [0x3302, GUO_JIA], [0x3303, CAO_CAO],
				[0x3304, GUO_JIA], [0x3305, CAO_CAO], [0x3306]]
	var result := Dialogue.prepare(state, XIAPI, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if outcome == GameState.Outcome.VICTORY:
			messages[0]["still_id"] = 284
		else:
			messages[1]["still_id"] = 290
	return result


static func next_route(state: GameState) -> int:
	return 6 if state.lu_bu_wuhuan_defeated else 7
