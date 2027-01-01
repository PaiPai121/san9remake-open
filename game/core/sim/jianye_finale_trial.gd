extends RefCounted
## Lü Bu's final campaign against the alliance at Jianye.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const LU_BU := 642
const CHEN_GONG := 429
const DIAO_CHAN := 685
const LIU_BEI := 621
const ZHUGE_LIANG := 278
const SUN_QUAN := 349
const ZHOU_YU := 235
const NAN_DOU := 692
const SHOUCHUN := 21
const LUJIANG := 22
const JIANYE := 23
const WUJIANG := 120
const FULING := 123
const START := Vector3i(219, 1, 1)
const DEADLINE := 219 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x3736
const RELIEF: Array[int] = [95, 176, 376, ZHUGE_LIANG, 281]


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var opening := Dialogue.prepare(state, WUJIANG, [[0x3695, LU_BU], [0x3696, CHEN_GONG], [0x3697, LU_BU]])
	if opening["error"] != OK:
		return opening
	opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	if state.lu_bu_relics == 7:
		var blessing := Dialogue.prepare(state, WUJIANG, [[0x3698, NAN_DOU, -1], [0x3699, LU_BU],
			[0x369a, NAN_DOU, -1], [0x369b], [0x369c], [0x369d, LU_BU], [0x369e, NAN_DOU, -1]])
		if blessing["error"] != OK:
			return blessing
		History.maximize_readiness(state, state.player_force)
		opening["events"].append_array(blessing["events"])
	return opening


static func opening_orders(state: GameState, terrain: RefCounted) -> Dictionary:
	return advance(state, terrain)


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var liu := History.realm(state, state.person_force(LIU_BEI))
	var soldiers: int = state.cities[LUJIANG].soldiers
	if not state.jianye_illusion_seen and liu != null and soldiers >= 3000 and History.realm(state, state.cities[SHOUCHUN].owner) != liu:
		var sent := Sortie.attack(state, terrain, liu.id, Vector2i(LUJIANG, SHOUCHUN), RELIEF, mini(25000, soldiers), 5, 20)
		if sent["error"] != OK:
			return sent
	return {"error": OK, "events": []}


static func garrison_encounter(state: GameState, _terrain: RefCounted, army: GameState.Army, site: int) -> Dictionary:
	var lu := History.realm(state, state.person_force(LU_BU))
	var wu := History.realm(state, state.person_force(SUN_QUAN))
	if state.jianye_illusion_seen or site != FULING or wu == null or lu == null or History.realm(state, army.owner) != lu \
			or History.realm(state, state.building(site).owner) != wu or History.realm(state, state.cities[LUJIANG].owner) == lu:
		return {"error": OK, "events": []}
	var result := Dialogue.prepare(state, FULING, [[0x369f, ZHUGE_LIANG, state.person_force(LIU_BEI)], [0x36a0, ZHOU_YU, wu.id],
		[0x36a1, LU_BU]])
	if result["error"] == OK:
		History.insert_disorder(state, result, 2, ZHUGE_LIANG, state.person_force(LU_BU), 20)
		state.jianye_illusion_seen = true
	return result


static func building_entered(_state: GameState, _site: int, _force: int) -> Dictionary:
	return {"error": OK, "events": []}


static func building_captured(state: GameState, _terrain: RefCounted, site: int, former_ruler: int) -> Dictionary:
	var lu := History.realm(state, state.person_force(LU_BU))
	if not state.jianye_illusion_seen or state.jianye_diao_chan_seen or site != FULING or former_ruler != SUN_QUAN or lu == null \
			or History.realm(state, state.building(site).owner) != lu or History.realm(state, state.cities[LUJIANG].owner) == lu:
		return {"error": OK, "events": []}
	var result := Dialogue.prepare(state, FULING, [[0x36a2, DIAO_CHAN, -1], [0x36a3, LU_BU], [0x36a4, DIAO_CHAN, -1],
		[0x36a5, LU_BU], [0x36a6, CHEN_GONG], [0x36a7, LU_BU]])
	if result["error"] == OK:
		result["events"][0]["during_execution"] = true
		for unit: RefCounted in History.scripted_tactic_targets(state, state.person_force(LU_BU)):
			unit.military_status = 1
			unit.status_days = 0
		state.jianye_diao_chan_seen = true
	return result


static func settle(state: GameState) -> GameState.Outcome:
	var court := History.realm(state, state.person_force(LU_BU))
	if state.persons[LU_BU].status != 0 or court == null:
		return GameState.Outcome.DEFEAT
	if [JIANYE, SHOUCHUN].all(func(site: int) -> bool: return History.realm(state, state.cities[site].owner) == court):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var won := outcome == GameState.Outcome.VICTORY
	var lines := [[0x36a8, LU_BU], [0x36a9, CHEN_GONG], [0x36aa, LU_BU], [0x36ab]] if won \
		else [[0x374e, NAN_DOU, -1], [0x3753]]
	var result := Dialogue.prepare(state, WUJIANG, lines)
	if result["error"] == OK:
		result["events"][0]["messages"].back()["still_id"] = 288 if won else 290
	return result
