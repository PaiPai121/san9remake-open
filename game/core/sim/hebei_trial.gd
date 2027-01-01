extends RefCounted
## The northern battle in Cao Cao's trial story.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const Duel := preload("res://core/sim/trial_duel.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const CAO_CAO := 326
const LIU_BEI := 621
const GUAN_YU := 95
const YAN_LIANG := 118
const WEN_CHOU := 531
const YUAN_SHAO := 16
const YUAN_TAN := 18
const SUN_CE := 351
const XUN_YU := 244
const GUO_JIA := 60
const YU_JI := 678
const NANPI := 3
const PINGYUAN := 4
const BEIHAI := 8
const ANPING := 54
const START := Vector3i(200, 9, 1)
const REINFORCEMENTS := Vector3i(200, 9, 11)
const DEADLINE := 201 * 360 + 5 * 30
const GUIDE_MESSAGE := 0x3720


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var yuan := state.person_force(YUAN_SHAO)
	var opening := Dialogue.prepare(state, NANPI, [[0x3349, YUAN_SHAO, yuan], [0x334a, 138, yuan],
		[0x334b, YUAN_SHAO, yuan], [0x334c, 68, yuan], [0x334d, YUAN_SHAO, yuan]])
	if opening["error"] != OK:
		return opening
	var report := History.three_relic_bonus(state, 0x334e, YU_JI, CAO_CAO)
	report.append_array([[0x335c, 695, -1], [0x335d, CAO_CAO], [0x335e, YUAN_TAN, yuan], [0x335f, CAO_CAO]])
	var defense := Dialogue.prepare(state, BEIHAI, report)
	if defense["error"] != OK:
		return defense
	defense["events"][0]["messages"][0]["guide"] = GUIDE_MESSAGE
	opening["events"].append_array(defense["events"])
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var cao := History.realm(state, state.person_force(CAO_CAO))
	if cao == null or cao.ruler != CAO_CAO or state.persons[CAO_CAO].status != 0:
		return GameState.Outcome.DEFEAT
	var liu := History.realm(state, state.person_force(LIU_BEI))
	if History.realm(state, state.cities[BEIHAI].owner) == cao and [NANPI, PINGYUAN].all(func(city: int) -> bool:
		var owner := History.realm(state, state.cities[city].owner)
		return owner != null and (owner == cao or (owner == liu and liu.ruler == LIU_BEI))):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if state.hebei_sun_ce_arrived or Vector3i(state.year, state.month, state.day) != REINFORCEMENTS:
		return idle
	var sun := History.realm(state, state.person_force(SUN_CE))
	var mustering := state.building(ANPING)
	if sun == null or sun.ruler != SUN_CE or History.realm(state, mustering.owner) != sun \
		or mustering.military_status in [0, 6] or mustering.soldiers < 35000:
		return idle
	var deployed := false
	for group: Array in [[[SUN_CE, 235, 370, 349, 363], 15000], [[155, 453, 257, 232, 111], 20000]]:
		var officers: Array[int] = []
		officers.assign(group[0])
		var launch := Sortie.attack(state, terrain, sun.id, Vector2i(ANPING, BEIHAI), officers, group[1], 5, 23)
		if launch["error"] != OK:
			return launch
		deployed = deployed or launch.has("army")
	if not deployed:
		return idle
	var yuan := state.person_force(YUAN_SHAO)
	var report := Dialogue.prepare(state, ANPING, [[0x3358, XUN_YU], [0x3359, CAO_CAO], [0x335a, YUAN_SHAO, yuan], [0x335b, CAO_CAO]])
	if report["error"] == OK:
		state.hebei_sun_ce_arrived = true
		History.adjust_morale(History.realm_military(state, state.player_force), -20)
		History.adjust_morale(History.realm_military(state, yuan), 100)
	return report


static func building_entered(_state: GameState, _location: int, _force: int) -> Dictionary:
	return {"error": OK, "events": []}


static func encounter(state: GameState, terrain: RefCounted, attacker: GameState.Army, defender: GameState.Army) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var challenger := WEN_CHOU if state.hebei_yan_liang_dueled else YAN_LIANG
	if state.hebei_wen_chou_dueled or not Duel.armies_in_contact(terrain, attacker, defender):
		return idle
	var guan := attacker if GUAN_YU in attacker.officers else defender
	var yuan := defender if guan == attacker else attacker
	if GUAN_YU not in guan.officers or challenger not in yuan.officers:
		return idle
	var greeting := [[0x3360, 0], [0x3361, 1]] if challenger == YAN_LIANG else [[0x336c, 0], [0x336d, 1]]
	var closing := [[0x3366, 0], [0x3367, 1]] if challenger == YAN_LIANG else [[0x3371, 1], [0x3372, 0]]
	var officers := Vector2i(challenger, GUAN_YU)
	var owners := Vector2i(History.realm(state, yuan.owner).id, History.realm(state, guan.owner).id)
	var square := guan.position / 5
	var result := Duel.prepare(state, square, officers, owners, greeting, [[], closing])
	if result["error"] != OK:
		return result
	var death := Duel.resolve_deaths(state, terrain, result, officers, owners, square, challenger)
	if death != OK:
		return {"error": death}
	if challenger == YAN_LIANG:
		state.hebei_yan_liang_dueled = true
	else:
		state.hebei_wen_chou_dueled = true
	return result


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374b, YU_JI, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x3378, CAO_CAO], [0x3379, XUN_YU], [0x337a, CAO_CAO], [0x337b, GUO_JIA], [0x337c, CAO_CAO], [0x337d]]
	var result := Dialogue.prepare(state, BEIHAI, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		messages.back()["still_id"] = 286 if outcome == GameState.Outcome.VICTORY else 290
	return result


static func next_route(_state: GameState) -> int:
	return -1
