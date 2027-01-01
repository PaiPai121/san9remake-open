extends RefCounted
## The three Yuan brothers fight over Hebei.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")

const LU_BU := 642
const CHEN_GONG := 429
const YUAN_XI := 12
const YUAN_SHANG := 15
const YUAN_TAN := 18
const NAN_DOU := 692
const NANPI := 3
const PINGYUAN := 4
const YE := 5
const GAOTANG := 66
const START := Vector3i(202, 1, 1)
const DEADLINE := 202 * 360 + 6 * 30
const GUIDE_MESSAGE := 0x3734
const GRANARY_JAR := 1
const GOLD_INLAID_JAR := 2


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var opening := Dialogue.prepare(state, PINGYUAN, [[0x3668, YUAN_XI], [0x3669, LU_BU], [0x366a, LU_BU]])
	if opening["error"] == OK:
		opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return opening


static func advance(_state: GameState, _terrain: RefCounted) -> Dictionary:
	return {"error": OK, "events": []}


static func building_entered(state: GameState, site: int, force: int) -> Dictionary:
	if site != GAOTANG or (state.lu_bu_relics & (GRANARY_JAR | GOLD_INLAID_JAR)) != GRANARY_JAR \
			or History.realm(state, force) != History.realm(state, state.player_force):
		return {"error": OK, "events": []}
	var result := Dialogue.prepare(state, GAOTANG, [[0x366b, CHEN_GONG], [0x366c, LU_BU], [0x366d, CHEN_GONG], [0x061e],
		[0x366e, NAN_DOU, -1], [0x366f, LU_BU], [0x3670, NAN_DOU, -1], [0x3671, LU_BU]])
	if result["error"] == OK:
		result["events"][0]["messages"][3]["still_id"] = 159
		result["events"][0]["lu_bu_relic"] = GOLD_INLAID_JAR
		state.lu_bu_relics |= GOLD_INLAID_JAR
	return result


static func building_captured(state: GameState, terrain: RefCounted, site: int, former_ruler: int) -> Dictionary:
	var tan := site == NANPI and former_ruler == YUAN_TAN and not state.ye_yuan_tan_fell
	var shang := site == YE and former_ruler == YUAN_SHANG and not state.ye_yuan_shang_fell
	if (not tan and not shang) or History.realm(state, state.building(site).owner) != History.realm(state, state.player_force):
		return {"error": OK, "events": []}
	var fallen: GameState.Person = state.persons[former_ruler]
	var surviving := YUAN_SHANG if tan else YUAN_TAN
	var first := 0x3672 if tan else 0x3677
	var rival_force := 27 if tan else 7
	var farewell := Dialogue.prepare(state, site, [[first, former_ruler, rival_force], [first + 1, YUAN_XI],
		[first + 2, former_ruler, rival_force], [first + 3, YUAN_XI]])
	if farewell["error"] != OK:
		return farewell
	var death: Dictionary = Feedback.ruler_death(fallen, rival_force, state.building(site).cell)["messages"][0]
	death["portrait_id"] = fallen.portrait
	farewell["events"][0]["messages"].insert(3, death)
	if fallen.status in [4, 5, 6]:
		var resolved := Lifecycle.resolve_death(state, terrain, fallen)
		if resolved["error"] != OK:
			return resolved
		farewell["events"].append_array(resolved["events"].filter(func(event: Dictionary) -> bool:
			return event["type"] != "officer_death"))
	var survivor: GameState.Person = state.persons[surviving]
	if survivor.status == 0:
		History.adjust_morale(History.realm_military(state, state.person_force(surviving)), 20)
	if tan:
		state.ye_yuan_tan_fell = true
	else:
		state.ye_yuan_shang_fell = true
	return farewell


static func settle(state: GameState) -> GameState.Outcome:
	var court := History.realm(state, state.person_force(LU_BU))
	if state.persons[LU_BU].status != 0 or court == null:
		return GameState.Outcome.DEFEAT
	if [YE, NANPI, PINGYUAN].all(func(site: int) -> bool: return History.realm(state, state.cities[site].owner) == court):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var won := outcome == GameState.Outcome.VICTORY
	var lines := [[0x3766], [0x367d, CHEN_GONG], [0x367e, LU_BU], [0x367f, CHEN_GONG], [0x3680]] if won \
		else [[0x374e, NAN_DOU, -1], [0x3753]]
	var result := Dialogue.prepare(state, PINGYUAN, lines)
	if result["error"] == OK:
		if won:
			result["events"][0]["messages"][0]["still_id"] = 284
		else:
			result["events"][0]["messages"].back()["still_id"] = 290
	return result


static func next_route(_state: GameState) -> int:
	return 29
