extends RefCounted
## The second defense of Chaisang and the Qiao sisters' escape.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const SUN_QUAN := 349
const LU_XUN := 590
const LIU_BEI := 621
const ZHUGE_LIANG := 278
const CAO_CAO := 326
const DA_QIAO := 686
const XIAO_QIAO := 687
const GUAN_LU := 680
const REPORTER := 695
const CHAISANG := 26
const XINYE := 28
const GUIYANG := 34
const XUNYANG := 122
const JIUJIANG := 129
const LUKOU := 134
const START := Vector3i(221, 5, 1)
const ILLUSION_WARNING := 221 * 360 + 4 * 30 + 10
const DEADLINE := 222 * 360 + 30
const GUIDE_MESSAGE := 0x3729


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var lines := [[0x34be, SUN_QUAN], [0x34bf, LU_XUN], [0x34c0, SUN_QUAN], [0x34c1, LU_XUN]]
	var bonus := History.sun_relic_bonus(state, 0x34c2)
	lines.append_array(bonus)
	var opening := Dialogue.prepare(state, CHAISANG, lines)
	if opening["error"] == OK:
		opening["events"][0]["messages"][3]["guide_after"] = GUIDE_MESSAGE
		if not bonus.is_empty():
			History.maximize_readiness(state, state.player_force)
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var sun := History.realm(state, state.person_force(SUN_QUAN))
	if sun == null or sun.ruler != SUN_QUAN or state.persons[SUN_QUAN].status != 0:
		return GameState.Outcome.DEFEAT
	if [CHAISANG, XINYE, GUIYANG].all(func(city: int) -> bool: return History.realm(state, state.cities[city].owner) == sun):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array[Dictionary] = []
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	var liu := History.realm(state, state.person_force(LIU_BEI))
	if date >= ILLUSION_WARNING and not state.red_cliffs_rematch_warning_seen and not state.red_cliffs_rematch_illusion \
			and liu != null and liu.ruler == LIU_BEI and History.realm(state, state.cities[GUIYANG].owner) == liu:
		var warning := Dialogue.prepare(state, GUIYANG, [[0x3750, LU_XUN], [0x3751, ZHUGE_LIANG, liu.id], [0x3752, LU_XUN]])
		if warning["error"] != OK:
			return warning
		events.append_array(warning["events"])
		state.red_cliffs_rematch_warning_seen = true
	if state.red_cliffs_rematch_sisters_missing:
		state.red_cliffs_rematch_search_started = true
	var cao := History.realm(state, state.person_force(CAO_CAO))
	var camp := state.building(JIUJIANG)
	if cao != null and cao.ruler == CAO_CAO and History.realm(state, camp.owner) == cao:
		for column: Array in [[[CAO_CAO, 58, 137, 314, 321], 55000], [[395, 422, 279, 550, 597], 50000],
				[[82, 324, 65, 72, 446], 50000], [[323, 213, 319, 366, 626], 45000]]:
			if camp.soldiers < 3000:
				break
			var officers: Array[int] = []
			officers.assign(column[0])
			var sent := Sortie.attack(state, terrain, cao.id, Vector2i(JIUJIANG, CHAISANG), officers, mini(column[1], camp.soldiers), 2, 20)
			if sent["error"] != OK:
				return sent
	return {"error": OK, "events": events}


static func building_entered(state: GameState, location: int, force: int) -> Dictionary:
	var court := History.realm(state, force)
	if court == null:
		return {"error": OK, "events": []}
	if location == LUKOU and court.ruler == CAO_CAO and not state.red_cliffs_rematch_sisters_missing \
			and History.realm(state, state.building(XUNYANG).owner) != History.realm(state, state.player_force):
		var escape := Dialogue.prepare(state, LUKOU, [[0x34cd, CAO_CAO, court.id], [0x34ce, DA_QIAO], [0x34cf, CAO_CAO, court.id],
			[0x34d0, XIAO_QIAO], [0x34d1, CAO_CAO, court.id], [0x34d2, REPORTER, court.id], [0x34d3, DA_QIAO],
			[0x34d4, XIAO_QIAO], [0x34d5, REPORTER, court.id], [0x34d6, CAO_CAO, court.id],
			[0x34d7, SUN_QUAN], [0x34d8, LU_XUN], [0x34d9, SUN_QUAN]])
		if escape["error"] == OK:
			state.red_cliffs_rematch_sisters_missing = true
		return escape
	if location == XUNYANG and court.ruler == SUN_QUAN and state.red_cliffs_rematch_search_started and not state.red_cliffs_rematch_sisters_found:
		var rescue := Dialogue.prepare(state, XUNYANG, [[0x34da, LU_XUN], [0x34db, DA_QIAO], [0x34dc, XIAO_QIAO],
			[0x34dd, LU_XUN], [0x34de, DA_QIAO], [0x34df, LU_XUN], [0x34e0, SUN_QUAN]])
		if rescue["error"] == OK:
			History.adjust_morale(History.realm_military(state, court.id), 100)
			state.red_cliffs_rematch_sisters_found = true
		return rescue
	if location == GUIYANG and court.ruler == SUN_QUAN and not state.red_cliffs_rematch_illusion:
		var cao := History.realm(state, state.person_force(CAO_CAO))
		if cao != null and cao.ruler == CAO_CAO and state.armies.values().any(func(unit: GameState.Army) -> bool:
				return unit.military_status == 1 and History.realm(state, unit.owner) == cao):
			var illusion := Dialogue.prepare(state, GUIYANG, [[0x34ca, LU_XUN], [0x34cb, CAO_CAO, cao.id], [0x34cc, REPORTER, -1]])
			if illusion["error"] == OK:
				History.insert_disorder(state, illusion, 1, LU_XUN, state.person_force(CAO_CAO), 30)
				state.red_cliffs_rematch_illusion = true
			return illusion
	return {"error": OK, "events": []}


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374c, GUAN_LU, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x34e1, SUN_QUAN], [0x34e2, LU_XUN], [0x34e3, SUN_QUAN], [0x34e4]]
	var result := Dialogue.prepare(state, CHAISANG, lines)
	if result["error"] == OK:
		result["events"][0]["messages"].back()["still_id"] = 287 if outcome == GameState.Outcome.VICTORY else 290
	return result
