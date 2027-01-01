extends RefCounted
## Lü Bu marches south against Cao Cao at Guandu.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const LU_BU := 642
const CHEN_GONG := 429
const CAO_CAO := 326
const NAN_DOU := 692
const YE := 5
const PUYANG := 9
const DUNQIU := 65
const BAIMA := 69
const DONGE := 80
const GUANDU := 98
const HULAO := 99
const START := Vector3i(207, 4, 1)
const DEADLINE := 207 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x3735
const GOLD_INLAID_JAR := 2
const DRAGON_JAR := 4
const DONGE_ROSTER: Array[int] = [314, 320, 551, 637]


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var opening := Dialogue.prepare(state, BAIMA, [[0x3682, LU_BU], [0x3683, CHEN_GONG], [0x3684, LU_BU]])
	if opening["error"] == OK:
		opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return opening


static func opening_orders(state: GameState, terrain: RefCounted) -> Dictionary:
	return advance(state, terrain)


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var court := History.realm(state, state.person_force(CAO_CAO))
	var soldiers: int = state.building(DONGE).soldiers
	if court != null and soldiers >= 3000 and History.realm(state, state.building(DUNQIU).owner) != court:
		var result := Sortie.attack(state, terrain, court.id, Vector2i(DONGE, DUNQIU), DONGE_ROSTER, mini(20000, soldiers), 2, 20)
		if result["error"] != OK:
			return result
	return {"error": OK, "events": []}


static func garrison_encounter(state: GameState, _terrain: RefCounted, army: GameState.Army, site: int) -> Dictionary:
	var cao := History.realm(state, state.person_force(CAO_CAO))
	var lu := History.realm(state, state.person_force(LU_BU))
	if state.lu_bu_guandu_illusion_seen or site != DUNQIU or cao == null or lu == null \
			or History.realm(state, army.owner) != cao or History.realm(state, state.building(site).owner) != lu:
		return {"error": OK, "events": []}
	var units := History.realm_military(state, lu.id).filter(func(unit: RefCounted) -> bool:
		return unit is GameState.Army and unit.military_status == 1)
	if units.is_empty():
		return {"error": OK, "events": []}
	var result := Dialogue.prepare(state, DUNQIU, [[0x368e, CAO_CAO, cao.id], [0x368f, LU_BU]])
	if result["error"] == OK:
		var feedback: Array[Dictionary] = []
		for unit: GameState.Army in units:
			feedback.append_array(History.apply_disorder(state, unit, cao.id, 30))
		Dialogue.insert_feedback(result, 0, feedback)
		state.lu_bu_guandu_illusion_seen = true
		result["resume_combat"] = true
	return result


static func building_entered(state: GameState, site: int, force: int) -> Dictionary:
	if site != HULAO or (state.lu_bu_relics & (GOLD_INLAID_JAR | DRAGON_JAR)) != GOLD_INLAID_JAR \
			or History.realm(state, force) != History.realm(state, state.player_force):
		return {"error": OK, "events": []}
	var result := Dialogue.prepare(state, HULAO, [[0x3685, CHEN_GONG], [0x3686, LU_BU], [0x3687, CHEN_GONG], [0x061c],
		[0x3688, NAN_DOU, -1], [0x3689, LU_BU], [0x368a, NAN_DOU, -1], [0x368b, LU_BU]])
	if result["error"] == OK:
		result["events"][0]["messages"][3]["still_id"] = 158
		result["events"][0]["lu_bu_relic"] = DRAGON_JAR
		state.lu_bu_relics |= DRAGON_JAR
	return result


static func settle(state: GameState) -> GameState.Outcome:
	var court := History.realm(state, state.person_force(LU_BU))
	if state.persons[LU_BU].status != 0 or court == null:
		return GameState.Outcome.DEFEAT
	if [YE, PUYANG, GUANDU].all(func(site: int) -> bool: return History.realm(state, state.building(site).owner) == court):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var won := outcome == GameState.Outcome.VICTORY
	var lines := [[0x3767], [0x3690, LU_BU], [0x3691, CHEN_GONG], [0x3692, LU_BU], [0x3693]] if won \
		else [[0x374e, NAN_DOU, -1], [0x3753]]
	var result := Dialogue.prepare(state, BAIMA, lines)
	if result["error"] == OK:
		if won:
			result["events"][0]["messages"][0]["still_id"] = 284
		else:
			result["events"][0]["messages"].back()["still_id"] = 290
	return result


static func next_route(_state: GameState) -> int:
	return 30
