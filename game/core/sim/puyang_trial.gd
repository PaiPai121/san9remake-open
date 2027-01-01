extends RefCounted
## The defense of Puyang in the Cao family story.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")
const Commander := preload("res://core/rules/city_commander.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")

const CAO_CAO := 326
const LU_BU := 642
const GUO_JIA := 60
const XUN_YU := 244
const DIAN_WEI := 458
const XU_CHU := 137
const CHEN_GONG := 429
const SUN_ZHONG := 359
const YU_JI := 678
const REPORTER := 695
const PUYANG := 9
const CHENLIU := 10
const ZHONGMOU := 89
const QIAOXIAN := 91
const START := Vector3i(194, 4, 1)
const XU_CHU_HINT := Vector3i(194, 4, 11)
const DEADLINE := 194 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x371d


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	return Dialogue.prepare(state, PUYANG, [[0x32c3, CAO_CAO], [0x32c4, XUN_YU], [0x32c5, CAO_CAO],
		[0x32c6, REPORTER, -1], [0x32c7, CAO_CAO]])


static func settle(state: GameState) -> GameState.Outcome:
	var cao := _ruling_force(state, CAO_CAO)
	if cao == null or History.realm(state, state.cities[PUYANG].owner) != cao:
		return GameState.Outcome.DEFEAT
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.VICTORY if date >= DEADLINE or _ruling_force(state, LU_BU) == null else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array[Dictionary] = []
	var cao := _ruling_force(state, CAO_CAO)
	if not state.puyang_xu_chu_hint and Vector3i(state.year, state.month, state.day) == XU_CHU_HINT \
			and History.realm(state, state.building(QIAOXIAN).owner) != cao:
		var advice := Dialogue.prepare(state, QIAOXIAN, [[0x32ce, GUO_JIA], [0x32cf, CAO_CAO], [0x32d0, GUO_JIA],
			[0x32d1, DIAN_WEI], [0x32d2, CAO_CAO]])
		if advice["error"] != OK:
			return advice
		state.puyang_xu_chu_hint = true
		events.append_array(advice["events"])
	if state.puyang_xu_chu_hint and not state.puyang_xu_chu_joined and History.realm(state, state.building(QIAOXIAN).owner) == cao:
		var meeting := Dialogue.prepare(state, QIAOXIAN, [[0x32d3, GUO_JIA], [0x32d4, CAO_CAO], [0x32d5, REPORTER, -1],
			[0x32d6, XU_CHU], [0x32d7, CAO_CAO], [0x32d8, XU_CHU]])
		if meeting["error"] != OK:
			return meeting
		var recruit: GameState.Person = state.persons[XU_CHU]
		var garrison := state.building(recruit.location)
		if recruit.status in [5, 6] and garrison != null and History.realm(state, garrison.owner) == cao:
			recruit.status = 3
			garrison.officers.append(XU_CHU)
			Commander.select(state, garrison)
		state.puyang_xu_chu_joined = true
		events.append_array(meeting["events"])
	var lu := _ruling_force(state, LU_BU)
	if lu != null:
		var attack := Vector2i(CHENLIU, PUYANG)
		var dispatched := Sortie.attack(state, terrain, lu.id, attack, [LU_BU, CHEN_GONG, 164, 122], 20000, 2, 20)
		if dispatched["error"] != OK:
			return dispatched
		dispatched = Sortie.attack(state, terrain, lu.id, attack, [422, 160, 325, 414], 15000, 2, 20)
		if dispatched["error"] != OK:
			return dispatched
	return {"error": OK, "events": events}


static func building_entered(state: GameState, location: int, force_id: int) -> Dictionary:
	var cao := _ruling_force(state, CAO_CAO)
	if location != ZHONGMOU or not state.xuzhou_mirror_seen or state.yuan_shu_jade_seen \
			or cao == null or History.realm(state, force_id) != cao:
		return {"error": OK, "events": []}
	var result := Dialogue.prepare(state, ZHONGMOU, [[0x32c8, REPORTER, -1], [0x32c9, CAO_CAO],
		[0x32ca, YU_JI, -1], [0x32cb, REPORTER, -1], [0x32cc, YU_JI, -1], [0x32cd, CAO_CAO]])
	if result["error"] == OK:
		Dialogue.insert_treasure(result, state, 2, 90, 162)
		result["events"][0]["yuan_shu_jade"] = true
		state.yuan_shu_jade_seen = true
	return result


static func courts_collapsed(state: GameState, terrain: RefCounted, reports: Array) -> Dictionary:
	var events: Array[Dictionary] = []
	for report: Dictionary in reports:
		if report["type"] != "realm_collapsed":
			continue
		var result := _court_collapsed(state, terrain, report)
		if result["error"] != OK:
			return result
		events.append_array(result["events"])
	return {"error": OK, "events": events}


static func _court_collapsed(state: GameState, terrain: RefCounted, collapse: Dictionary) -> Dictionary:
	if collapse["ruler"] == LU_BU and not state.puyang_lu_bu_fate:
		var result := Dialogue.prepare(state, PUYANG, [[0x32d9, LU_BU, -1], [0x32da, CHEN_GONG, -1]])
		if result["error"] == OK:
			var event: Dictionary = result["events"][0]
			event["square"] = collapse["square"]
			event["messages"].append_array(Feedback.ruler_death(state.persons[LU_BU], -1, collapse["square"])["messages"])
			state.puyang_lu_bu_fate = true
		return result
	if collapse["ruler"] == SUN_ZHONG:
		for officer: GameState.Person in state.persons.values():
			if officer.status == 5:
				var lost := Lifecycle.resolve_death(state, terrain, officer)
				if lost["error"] != OK:
					return lost
	return {"error": OK, "events": []}


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374b, YU_JI, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x3756], [0x32e0, CAO_CAO], [0x32e1, GUO_JIA], [0x32e2, CAO_CAO], [0x32e3]]
		if state.puyang_lu_bu_fate:
			lines = [[0x3757], [0x32db, CAO_CAO], [0x32dc, XUN_YU], [0x32dd, GUO_JIA], [0x32de, CAO_CAO], [0x32df]]
	var result := Dialogue.prepare(state, PUYANG, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if outcome == GameState.Outcome.VICTORY:
			messages[0]["still_id"] = 284
		else:
			messages[1]["still_id"] = 290
	return result


static func next_route(state: GameState) -> int:
	return 5 if state.puyang_lu_bu_fate else 4


static func _ruling_force(state: GameState, officer: int) -> GameState.Force:
	var force := History.realm(state, state.person_force(officer))
	return force if force != null and state.persons[officer].status == 0 and force.ruler == officer else null
