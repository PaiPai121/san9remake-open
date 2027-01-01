extends RefCounted
## Lü Bu's breakout from the siege of Xiapi.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const LU_BU := 642
const CHEN_GONG := 429
const ZHANG_LIAO := 422
const CAO_CAO := 326
const LIU_BEI := 621
const NAN_DOU := 692
const BEIHAI := 8
const XIAPI := 11
const LINZI := 78
const HUAIYIN := 87
const START := Vector3i(198, 10, 1)
const DEADLINE := 199 * 360 + 3 * 30
const GUIDE_MESSAGE := 0x3733
const GRANARY_JAR := 1


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var opening := Dialogue.prepare(state, XIAPI, [[0x3655, LU_BU], [0x3656, CHEN_GONG],
		[0x3657, ZHANG_LIAO], [0x3658, CHEN_GONG], [0x3660, CHEN_GONG], [0x3661, LU_BU]])
	if opening["error"] == OK:
		opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return opening


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var waves := [[LIU_BEI, HUAIYIN, [LIU_BEI, 95, 416, 432, 440], 20000, 1, XIAPI],
		[CAO_CAO, 88, [74, 314, 550, 597, 637], 30000, 8, XIAPI]]
	var lu: GameState.Army = state.armies.get(state.persons[LU_BU].location)
	if lu != null and History.is_field_unit(lu):
		waves.append_array([[CAO_CAO, 86, [CAO_CAO, 60, 82, 137], 35000, 5, lu.id],
			[CAO_CAO, 79, [319, 320, 279, 596, 250], 30000, 2, lu.id]])
	for wave: Array in waves:
		var court := History.realm(state, state.person_force(wave[0]))
		var site := state.building(wave[1])
		if court == null or site.soldiers < 3000:
			continue
		var roster: Array[int] = []
		roster.assign(wave[2])
		var ordered := Sortie.attack(state, terrain, court.id, Vector2i(wave[1], wave[5]), roster,
			mini(wave[3], site.soldiers), wave[4], 20)
		if ordered["error"] != OK:
			return ordered
	return idle


static func army_arrived(state: GameState, army: GameState.Army, destination: int) -> Dictionary:
	if destination == BEIHAI and LU_BU in army.officers and History.realm(state, army.owner) == History.realm(state, state.player_force):
		state.xiapi_beihai_reached = true
	return building_entered(state, destination, army.owner)


static func building_entered(state: GameState, site: int, force: int) -> Dictionary:
	var court := History.realm(state, force)
	if court == null or court.ruler != LU_BU:
		return {"error": OK, "events": []}
	if site == BEIHAI and state.persons[LU_BU].location == BEIHAI:
		state.xiapi_beihai_reached = true
	if site != HUAIYIN or state.lu_bu_relics & GRANARY_JAR:
		return {"error": OK, "events": []}
	var result := Dialogue.prepare(state, HUAIYIN, [[0x3659, CHEN_GONG], [0x365a, LU_BU], [0x365b, CHEN_GONG], [0x0628],
		[0x365c, NAN_DOU, -1], [0x365d, CHEN_GONG], [0x365e, NAN_DOU, -1], [0x365f, LU_BU]])
	if result["error"] == OK:
		result["events"][0]["messages"][3]["still_id"] = 164
		result["events"][0]["lu_bu_relic"] = GRANARY_JAR
		state.lu_bu_relics |= GRANARY_JAR
	return result


static func settle(state: GameState) -> GameState.Outcome:
	var court := History.realm(state, state.person_force(LU_BU))
	if state.persons[LU_BU].status != 0 or court == null:
		return GameState.Outcome.DEFEAT
	if (state.xiapi_beihai_reached and History.realm(state, state.cities[XIAPI].owner) == court) or _pursuers_defeated(state):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	if outcome != GameState.Outcome.VICTORY:
		var failure := Dialogue.prepare(state, XIAPI, [[0x374e, NAN_DOU, -1], [0x3753]])
		if failure["error"] == OK:
			failure["events"][0]["messages"].back()["still_id"] = 290
		return failure
	var result := Dialogue.prepare(state, BEIHAI, [[0x377b if _pursuers_defeated(state) else 0x3765],
		[0x3662, CHEN_GONG], [0x3663, LU_BU], [0x3664, CHEN_GONG], [0x3665, LU_BU], [0x3666]])
	if result["error"] == OK:
		result["events"][0]["messages"][0]["still_id"] = 284
	return result


static func next_route(_state: GameState) -> int:
	return 28


static func _pursuers_defeated(state: GameState) -> bool:
	return state.persons[CAO_CAO].status != 0 and state.persons[LIU_BEI].status != 0
