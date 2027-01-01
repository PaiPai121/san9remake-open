extends RefCounted
## Sun Quan and Liu Bei's campaign against Xu and the revenge duel with Cao Pi.

const Defeat := preload("res://core/sim/army_defeat.gd")
const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const Duel := preload("res://core/sim/trial_duel.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const SUN_QUAN := 349
const LIU_BEI := 621
const LU_XUN := 590
const CAO_PI := 330
const GUAN_LU := 680
const XUCHANG := 13
const JIANGXIA := 31
const XICHENG := 36
const START := Vector3i(220, 1, 1)
const DEADLINE := 220 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x3728


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var liu := state.person_force(LIU_BEI)
	var lines := [[0x34a1, SUN_QUAN], [0x34a2, LIU_BEI, liu], [0x34a3, LU_XUN], [0x34a4, SUN_QUAN]]
	var bonus := History.sun_relic_bonus(state, 0x34a5)
	lines.append_array(bonus)
	var opening := Dialogue.prepare(state, JIANGXIA, lines)
	if opening["error"] == OK:
		var messages: Array = opening["events"][0]["messages"]
		messages[3]["guide_after"] = GUIDE_MESSAGE
		if not bonus.is_empty():
			History.maximize_readiness(state, state.player_force)
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var sun := History.realm(state, state.person_force(SUN_QUAN))
	if sun == null or sun.ruler != SUN_QUAN or state.persons[SUN_QUAN].status != 0:
		return GameState.Outcome.DEFEAT
	var xu := History.realm(state, state.cities[XUCHANG].owner)
	if History.realm(state, state.cities[JIANGXIA].owner) == sun and (xu == sun or (xu != null and xu.ruler == LIU_BEI)):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var liu := History.realm(state, state.person_force(LIU_BEI))
	if liu != null and liu.ruler == LIU_BEI:
		var sent := Sortie.attack(state, terrain, liu.id, Vector2i(XICHENG, XUCHANG), [LIU_BEI, 278, 502, 176, 376], 40000, 5, 22)
		if sent["error"] != OK:
			return sent
	return {"error": OK, "events": []}


static func building_entered(_state: GameState, _location: int, _force: int) -> Dictionary:
	return {"error": OK, "events": []}


static func encounter(state: GameState, terrain: RefCounted, first: GameState.Army, second: GameState.Army) -> Dictionary:
	var sun := first if SUN_QUAN in first.officers else second
	var cao := second if sun == first else first
	if state.cao_revenge_duel_seen or SUN_QUAN not in sun.officers or CAO_PI not in cao.officers \
			or not Duel.armies_in_contact(terrain, sun, cao):
		return {"error": OK, "events": []}
	var farewell := [[0x34b2, 1], [0x34b3, 0]]
	var result := Duel.prepare(state, sun.position / 5, Vector2i(SUN_QUAN, CAO_PI), Vector2i(sun.owner, cao.owner),
		[[0x34ad, 0], [0x34ae, 1]], [farewell, farewell])
	if result["error"] != OK:
		return result
	var region := Defeat.dispersal_destination(state, terrain, cao, History.square(cao, terrain))
	if region["error"] != OK:
		return region
	var removed := Defeat.disperse(state, terrain, cao, region["region"])
	if removed != OK:
		return {"error": removed}
	var death := Lifecycle.resolve_death(state, terrain, state.persons[CAO_PI])
	if death["error"] != OK:
		return death
	result["events"].append({"type": "actor_removal", "army": cao.id})
	History.adjust_morale(History.realm_military(state, state.player_force), 100)
	state.cao_revenge_duel_seen = true
	return result


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374c, GUAN_LU, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x34b9, SUN_QUAN], [0x34ba, LU_XUN], [0x34bb, SUN_QUAN], [0x34bc]]
	var result := Dialogue.prepare(state, XUCHANG, lines)
	if result["error"] == OK:
		result["events"][0]["messages"].back()["still_id"] = 287 if outcome == GameState.Outcome.VICTORY else 290
	return result
