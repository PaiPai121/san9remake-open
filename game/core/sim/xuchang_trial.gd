extends RefCounted
## The final battle with Liu Biao and Zhang Xiu in Cao Cao's trial story.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const Duel := preload("res://core/sim/trial_duel.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const CAO_CAO := 326
const LIU_BIAO := 622
const ZHANG_XIU := 399
const XIAHOU_DUN := 82
const XUN_YU := 244
const GUO_JIA := 60
const QIANG_KING := 660
const YU_JI := 678
const XUCHANG := 13
const XINYE := 28
const JIANGXIA := 31
const HENAN := 102
const START := Vector3i(200, 1, 1)
const QIANG_ARRIVAL := Vector3i(200, 2, 11)
const DEADLINE := 200 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x3722


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	for force: GameState.Force in state.forces.values():
		force.relation_flags &= ~4
	var opening := Dialogue.prepare(state, XINYE, [[0x33aa, CAO_CAO], [0x33ab, XUN_YU], [0x33ac, CAO_CAO]])
	if opening["error"] != OK:
		return opening
	opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	var bonus := History.three_relic_bonus(state, 0x33ad, YU_JI, CAO_CAO)
	if not bonus.is_empty():
		var gift := Dialogue.prepare(state, XINYE, bonus)
		if gift["error"] != OK:
			return gift
		opening["events"].append_array(gift["events"])
	var sortie := Dialogue.prepare(state, JIANGXIA, [[0x33bb, XUN_YU], [0x33bc, CAO_CAO], [0x33bd, XIAHOU_DUN], [0x33be, CAO_CAO]])
	if sortie["error"] != OK:
		return sortie
	opening["events"].append_array(sortie["events"])
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var cao := History.realm(state, state.person_force(CAO_CAO))
	if cao == null or cao.ruler != CAO_CAO or state.persons[CAO_CAO].status != 0:
		return GameState.Outcome.DEFEAT
	if [XUCHANG, XINYE, JIANGXIA].all(func(city: int) -> bool: return History.realm(state, state.cities[city].owner) == cao):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var calendar := Vector3i(state.year, state.month, state.day)
	var qiang := History.realm(state, state.person_force(QIANG_KING))
	var camp := state.building(HENAN)
	if qiang == null or qiang.ruler != QIANG_KING or History.realm(state, camp.owner) != qiang:
		return idle
	var repeat := state.xuchang_qiang_arrived
	if not repeat and calendar != QIANG_ARRIVAL and not History.army_near(state, terrain, state.player_force, XINYE, 5):
		return idle
	if camp.soldiers < (3000 if repeat else 20000):
		return idle
	var sent := Sortie.attack(state, terrain, qiang.id, Vector2i(HENAN, XUCHANG), [QIANG_KING, 664], mini(20000, camp.soldiers), Definitions.QIANG, 26)
	if sent["error"] != OK:
		return sent
	if not sent.has("army") or repeat:
		return idle
	var liu := state.person_force(LIU_BIAO)
	var report := Dialogue.prepare(state, HENAN, [[0x33b7, XUN_YU], [0x33b8, CAO_CAO], [0x33b9, LIU_BIAO, liu], [0x33ba, CAO_CAO]])
	if report["error"] != OK:
		return report
	state.xuchang_qiang_arrived = true
	History.adjust_morale(History.realm_military(state, state.player_force), -20)
	History.adjust_morale(History.realm_military(state, liu), 20)
	return report


static func building_entered(_state: GameState, _location: int, _force: int) -> Dictionary:
	return {"error": OK, "events": []}


static func encounter(state: GameState, terrain: RefCounted, attacker: GameState.Army, defender: GameState.Army) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if state.xuchang_zhang_xiu_dueled or not Duel.armies_in_contact(terrain, attacker, defender):
		return idle
	var xiahou := attacker if XIAHOU_DUN in attacker.officers else defender
	var zhang := defender if xiahou == attacker else attacker
	if XIAHOU_DUN not in xiahou.officers or ZHANG_XIU not in zhang.officers:
		return idle
	var square := xiahou.position / 5
	var officers := Vector2i(XIAHOU_DUN, ZHANG_XIU)
	var owners := Vector2i(History.realm(state, xiahou.owner).id, History.realm(state, zhang.owner).id)
	var duel := Duel.prepare(state, square, officers, owners, [[0x33bf, 0], [0x33c0, 1]], [[[0x33c4, 1], [0x33c5, 0]], []])
	if duel["error"] != OK:
		return duel
	var error := Duel.resolve_deaths(state, terrain, duel, officers, owners, square)
	if error != OK:
		return {"error": error}
	state.xuchang_zhang_xiu_dueled = true
	return duel


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374b, YU_JI, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x33cb, CAO_CAO], [0x33cc, GUO_JIA], [0x33cd, CAO_CAO], [0x33ce]]
	var result := Dialogue.prepare(state, XUCHANG, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		messages.back()["still_id"] = 286 if outcome == GameState.Outcome.VICTORY else 290
	return result


static func next_route(_state: GameState) -> int:
	return -1
