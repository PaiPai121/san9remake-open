extends RefCounted
## Lu Xun's defense of Jiangling and Liu Bei's withdrawal through Yongan.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const SUN_QUAN := 349
const LU_XUN := 590
const LIU_BEI := 621
const HUANG_ZHONG := 176
const ZHUGE_LIANG := 278
const MA_LIANG := 507
const NANMAN_RULER := 670
const GUAN_LU := 680
const REPORTER := 695
const JIANGLING := 30
const YONGAN := 37
const ZITONG := 39
const YILING := 145
const GUANGHAN := 173
const START := Vector3i(222, 1, 1)
const RETREAT_DAY := 222 * 360 + 2 * 30 + 10
const NANMAN_SORTIE := 222 * 360 + 4 * 30 + 20
const DEADLINE := 222 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x372a


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var lines := [[0x34e6, SUN_QUAN], [0x34e7, LU_XUN], [0x34e8, SUN_QUAN], [0x34e9, LU_XUN], [0x34ea, SUN_QUAN]]
	var bonus := History.sun_relic_bonus(state, 0x34eb)
	lines.append_array(bonus)
	var opening := Dialogue.prepare(state, JIANGLING, lines)
	if opening["error"] == OK:
		opening["events"][0]["messages"][4]["guide_after"] = GUIDE_MESSAGE
		if not bonus.is_empty():
			History.maximize_readiness(state, state.player_force)
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var sun := History.realm(state, state.person_force(SUN_QUAN))
	if sun == null or sun.ruler != SUN_QUAN or state.persons[SUN_QUAN].status != 0:
		return GameState.Outcome.DEFEAT
	var liu := History.realm(state, state.person_force(LIU_BEI))
	if History.realm(state, state.cities[JIANGLING].owner) == sun and (liu == null or liu.ruler != LIU_BEI \
			or [YILING, YONGAN, ZITONG].all(func(site: int) -> bool: return History.realm(state, state.building(site).owner) != liu)):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array[Dictionary] = []
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	var liu := History.realm(state, state.person_force(LIU_BEI))
	if not state.yiling_huang_zhong_fell and HUANG_ZHONG in state.building(YILING).officers:
		var death := _huang_zhong_death(state, terrain, state.building(YILING).owner)
		if death["error"] != OK:
			return death
		events.append_array(death["events"])
	if date >= RETREAT_DAY and not state.yiling_retreat_started and liu != null and liu.ruler == LIU_BEI:
		var retreat := Sortie.reinforce(state, terrain, liu.id, Vector2i(YONGAN, ZITONG), [LIU_BEI, MA_LIANG], 20000, 6, 20)
		if retreat["error"] != OK:
			return retreat
		if retreat.has("army"):
			var orders := Dialogue.prepare(state, YONGAN, [[0x34f9, ZHUGE_LIANG, liu.id], [0x34fa, LIU_BEI, liu.id],
				[0x34fb, ZHUGE_LIANG, liu.id], [0x34fc, REPORTER, -1], [0x34fd, LU_XUN]])
			if orders["error"] != OK:
				return orders
			events.append_array(orders["events"])
			state.yiling_retreat_started = true
	if not state.yiling_nanman_deployed and (date >= NANMAN_SORTIE or state.yiling_liu_bei_arrived):
		var ruler := History.realm(state, state.person_force(NANMAN_RULER))
		var guanghan := state.building(GUANGHAN)
		if ruler != null and ruler.ruler == NANMAN_RULER and NANMAN_RULER in guanghan.officers:
			var officers: Array[int] = [NANMAN_RULER]
			for id: int in guanghan.officers:
				if state.persons[id].portrait == 685:
					officers.append(id)
			var arrival := Sortie.attack(state, terrain, ruler.id, Vector2i(GUANGHAN, ZITONG), officers, 20000, 19, 26)
			if arrival["error"] != OK:
				return arrival
			if arrival.has("army"):
				var allies := Dialogue.prepare(state, GUANGHAN, [[0x3504, LIU_BEI, liu.id if liu != null else -1],
					[0x3505, NANMAN_RULER, ruler.id], [0x3506, ZHUGE_LIANG, liu.id if liu != null else -1],
					[0x3507, SUN_QUAN], [0x3508, LU_XUN]])
				if allies["error"] != OK:
					return allies
				events.append_array(allies["events"])
				History.adjust_morale(History.realm_military(state, liu.id if liu != null else -1), -20)
				History.adjust_morale(History.realm_military(state, state.player_force), 20)
				state.yiling_nanman_deployed = true
	return {"error": OK, "events": events}


static func army_arrived(state: GameState, army: GameState.Army, destination: int) -> Dictionary:
	var liu := History.realm(state, army.owner)
	if destination != ZITONG or LIU_BEI not in army.officers or state.yiling_liu_bei_arrived \
			or liu == null or liu.ruler != LIU_BEI or History.realm(state, state.cities[ZITONG].owner) != liu:
		return {"error": OK, "events": []}
	var arrival := Dialogue.prepare(state, ZITONG, [[0x3500, LIU_BEI, liu.id], [0x3501, SUN_QUAN], [0x3502, LU_XUN], [0x3503, SUN_QUAN]])
	if arrival["error"] == OK:
		state.yiling_liu_bei_arrived = true
	return arrival


static func army_defeated(state: GameState, terrain: RefCounted, defeated: GameState.Army) -> Dictionary:
	if defeated == null or HUANG_ZHONG not in defeated.officers or state.yiling_huang_zhong_fell:
		return {"error": OK, "events": []}
	return _huang_zhong_death(state, terrain, defeated.owner)


static func _huang_zhong_death(state: GameState, terrain: RefCounted, force: int) -> Dictionary:
	var scene := Dialogue.prepare(state, YILING, [[0x34f3, HUANG_ZHONG, force], [0x34f4, LIU_BEI, force],
		[0x34f5, HUANG_ZHONG, force], [0x34f6, LIU_BEI, force], [0x34f7, HUANG_ZHONG, force], [0x34f8, LIU_BEI, force]])
	if scene["error"] != OK:
		return scene
	var huang: GameState.Person = state.persons[HUANG_ZHONG]
	if huang.status != 8:
		var death := Lifecycle.resolve_death(state, terrain, huang)
		if death["error"] != OK:
			return death
	var liu := History.realm(state, force)
	if liu != null:
		History.adjust_morale(History.realm_military(state, liu.id), -20)
	var feedback: Array[Dictionary] = []
	var source_force := state.person_force(LU_XUN)
	for id: int in [521, 224]:
		var position: int = state.persons[id].location
		var unit = state.armies.get(position) if position >= 250 else state.building(position)
		if unit != null:
			feedback.append_array(History.apply_disorder(state, unit, source_force, 20))
	Dialogue.insert_feedback(scene, 6, feedback)
	state.yiling_huang_zhong_fell = true
	return scene


static func building_entered(_state: GameState, _location: int, _force: int) -> Dictionary:
	return {"error": OK, "events": []}


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374c, GUAN_LU, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x3509, SUN_QUAN], [0x350a, LU_XUN], [0x350b, SUN_QUAN], [0x350c, LU_XUN], [0x350d]]
	var result := Dialogue.prepare(state, JIANGLING, lines)
	if result["error"] == OK:
		result["events"][0]["messages"].back()["still_id"] = 287 if outcome == GameState.Outcome.VICTORY else 290
	return result
