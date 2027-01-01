extends RefCounted
## Sun Quan's defense of Chaisang and the two Red Cliffs endings.

const Defeat := preload("res://core/sim/army_defeat.gd")
const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const SUN_QUAN := 349
const ZHOU_YU := 235
const HUANG_GAI := 155
const CAO_CAO := 326
const XUN_YU := 244
const CHENG_YU := 446
const LIU_BEI := 621
const ZHUGE_LIANG := 278
const GUAN_YU := 95
const GUAN_LU := 680
const REPORTER := 695
const CHAISANG := 26
const XIANGYANG := 29
const JIANGLING := 30
const GAOCHANG := 133
const LUKOU := 134
const XIAKOU := 149
const START := Vector3i(208, 10, 1)
const LIU_BEI_RELIEF := 209 * 360 + 30
const DEADLINE := 209 * 360 + 3 * 30
const GUIDE_MESSAGE := 0x3723


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var liu := state.person_force(LIU_BEI)
	var start := Dialogue.prepare(state, CHAISANG, [[0x33d1, SUN_QUAN], [0x33d2, ZHUGE_LIANG, liu],
		[0x33d3, ZHOU_YU], [0x33d4, HUANG_GAI], [0x33d5, ZHOU_YU], [0x33d6, ZHUGE_LIANG, liu]])
	if start["error"] == OK:
		start["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return start


static func settle(state: GameState) -> GameState.Outcome:
	var sun := History.realm(state, state.person_force(SUN_QUAN))
	if sun == null or sun.ruler != SUN_QUAN or state.persons[SUN_QUAN].status != 0:
		return GameState.Outcome.DEFEAT
	var xiangyang := History.realm(state, state.cities[XIANGYANG].owner)
	if state.red_cliffs_huarong or (xiangyang != null and xiangyang.ruler == LIU_BEI) \
		or (xiangyang == sun and History.realm(state, state.cities[CHAISANG].owner) == sun):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var outcome := {"error": OK, "events": []}
	var cao := History.realm(state, state.person_force(CAO_CAO))
	var liu := History.realm(state, state.person_force(LIU_BEI))
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	if liu != null and liu.ruler == LIU_BEI and not state.red_cliffs_liu_bei_arrived and (date >= LIU_BEI_RELIEF or state.red_cliffs_cao_repulsed):
		var sent := Sortie.attack(state, terrain, liu.id, Vector2i(XIAKOU, JIANGLING), [GUAN_YU, 116, 230], 20000, 5, 21)
		if sent["error"] != OK:
			return sent
		if sent.has("army"):
			var cao_force := cao.id if cao != null else -1
			outcome = Dialogue.prepare(state, XIAKOU, [[0x33e4, REPORTER, -1], [0x33e5, SUN_QUAN], [0x33e7, CAO_CAO, cao_force]])
			if outcome["error"] != OK:
				return outcome
			state.red_cliffs_liu_bei_arrived = true
			History.adjust_morale(History.realm_military(state, state.player_force), 20)
			History.adjust_morale(History.realm_military(state, cao_force), -20)
	var camp := state.building(LUKOU)
	if cao == null or cao.ruler != CAO_CAO or History.realm(state, camp.owner) != cao:
		return outcome
	for wave: Array in [[[422, 550, 66, 58, 49], 30000, 2], [[279, 395, 57, CHENG_YU, 480], 30000, 2],
			[[6, 314, 323, 597, 626], 30000, 2], [[CAO_CAO, 137, XUN_YU, 430, 532], 40000, 5]]:
		if camp.soldiers < 3000:
			break
		var officers: Array[int] = []
		officers.assign(wave[0])
		var sent := Sortie.attack(state, terrain, cao.id, Vector2i(LUKOU, CHAISANG), officers, mini(wave[1], camp.soldiers), wave[2], 20)
		if sent["error"] != OK:
			return sent
	return outcome


static func building_entered(state: GameState, location: int, force: int) -> Dictionary:
	var sun := History.realm(state, force)
	if location != GAOCHANG or sun == null or sun.ruler != SUN_QUAN or state.red_cliffs_censer_seen:
		return {"error": OK, "events": []}
	var scene := Dialogue.prepare(state, GAOCHANG, [[0x33d7, REPORTER, -1], [0x061a], [0x33d8, SUN_QUAN],
		[0x33d9, GUAN_LU, -1], [0x33da, SUN_QUAN], [0x33db, GUAN_LU, -1], [0x33dc, SUN_QUAN]])
	if scene["error"] == OK:
		var report: Dictionary = scene["events"][0]
		report["messages"][1]["still_id"] = 157
		report["red_cliffs_censer"] = true
		state.red_cliffs_censer_seen = true
	return scene


static func army_defeated(state: GameState, _terrain: RefCounted, defeated: GameState.Army) -> Dictionary:
	if defeated != null and CAO_CAO in defeated.officers:
		state.red_cliffs_cao_repulsed = true
	return {"error": OK, "events": []}


static func encounter(state: GameState, terrain: RefCounted, first: GameState.Army, second: GameState.Army) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var cao := History.realm(state, state.person_force(CAO_CAO))
	if cao == null or cao.ruler != CAO_CAO:
		return idle
	var northern := first if History.realm(state, first.owner) == cao else second
	var southern := second if northern == first else first
	if History.realm(state, northern.owner) != cao:
		return idle
	if not state.red_cliffs_huarong and CAO_CAO in northern.officers and GUAN_YU in southern.officers:
		var release := _release_cao_cao(state, northern.position / 5)
		if release["error"] != OK or release["events"].is_empty():
			return release
		var region := Defeat.dispersal_destination(state, terrain, southern, History.square(southern, terrain))
		if region["error"] != OK:
			return region
		var disbanded := Defeat.disperse(state, terrain, southern, region["region"])
		if disbanded != OK:
			return {"error": disbanded}
		release["events"].append({"type": "actor_removal", "army": southern.id})
		return release
	if state.red_cliffs_fire or HUANG_GAI not in southern.officers:
		return idle
	return _feigned_defection(state, cao.id, southern.position / 5)


static func _feigned_defection(state: GameState, cao: int, square: Vector2i) -> Dictionary:
	var talks := Dialogue.prepare(state, CHAISANG, [[0x33dd, XUN_YU, cao], [0x33de, CAO_CAO, cao],
		[0x33df, CHENG_YU, cao], [0x33e0, HUANG_GAI], [0x33e1, CAO_CAO, cao], [0x33e2, HUANG_GAI], [0x33e3, REPORTER, -1]])
	if talks["error"] != OK:
		return talks
	talks["events"][0]["square"] = square
	History.insert_disorder(state, talks, 4, ZHOU_YU, state.person_force(CAO_CAO), 30)
	state.red_cliffs_fire = true
	return talks


static func garrison_encounter(state: GameState, _terrain: RefCounted, army: GameState.Army, location: int) -> Dictionary:
	var jiangling: GameState.City = state.cities[JIANGLING]
	if not state.red_cliffs_huarong and location == JIANGLING and CAO_CAO in army.officers and GUAN_YU in jiangling.officers:
		return _release_cao_cao(state, jiangling.cell)
	return {"error": OK, "events": []}


static func _release_cao_cao(state: GameState, square: Vector2i) -> Dictionary:
	var liu := History.realm(state, state.person_force(LIU_BEI))
	var cao := History.realm(state, state.person_force(CAO_CAO))
	if liu == null or liu.ruler != LIU_BEI or cao == null or cao.ruler != CAO_CAO:
		return {"error": OK, "events": []}
	var release := Dialogue.prepare(state, JIANGLING, [[0x33e8, CAO_CAO, cao.id], [0x33e9, GUAN_YU, liu.id],
		[0x33ea, CAO_CAO, cao.id], [0x33eb, GUAN_YU, liu.id], [0x33ec, CAO_CAO, cao.id], [0x33ed, GUAN_YU, liu.id],
		[0x33ee, REPORTER, -1], [0x33ef, GUAN_YU, liu.id], [0x33f0, CAO_CAO, cao.id], [0x33f1, SUN_QUAN],
		[0x33f2, ZHOU_YU], [0x33f3, SUN_QUAN]])
	if release["error"] == OK:
		release["events"][0]["square"] = square
		liu.relations[cao.id] = 100
		cao.relations[liu.id] = 100
		state.red_cliffs_huarong = true
	return release


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374c, GUAN_LU, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x375a], [0x33f9, SUN_QUAN], [0x33fa, ZHOU_YU], [0x33fb, SUN_QUAN], [0x33fc]]
		if state.red_cliffs_huarong:
			lines = [[0x3776], [0x33f4, ZHOU_YU], [0x33f5, SUN_QUAN], [0x33f6, ZHOU_YU], [0x33f7, SUN_QUAN], [0x33f8]]
	var result := Dialogue.prepare(state, CHAISANG, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if outcome == GameState.Outcome.VICTORY:
			messages[0]["still_id"] = 284
			messages.back()["still_id"] = 286
		else:
			messages[1]["still_id"] = 290
	return result


static func next_route(state: GameState) -> int:
	return 11 if state.red_cliffs_huarong else 10
