extends RefCounted
## Sun Quan's campaign for Jiangling and Sun Shangxiang's encounter with Zhang Fei.

const Defeat := preload("res://core/sim/army_defeat.gd")
const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const Duel := preload("res://core/sim/trial_duel.gd")
const Hefei := preload("res://core/sim/hefei_trial.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const SUN_QUAN := 349
const SUN_SHANGXIANG := 356
const ZHOU_YU := 235
const ZHANG_FEI := 416
const LIU_BEI := 621
const LIU_QI := 603
const LU_MENG := 643
const GUAN_LU := 680
const REPORTER := 695
const CHAISANG := 26
const JIANGLING := 30
const MAICHENG := 141
const HUARONG := 142
const JIANGJIN := 146
const XIAKOU := 149
const START := Vector3i(209, 4, 1)
const ZHANG_FEI_SORTIE := 209 * 360 + 3 * 30 + 10
const LIU_QI_SORTIE := 209 * 360 + 4 * 30
const CHALLENGE := LIU_QI_SORTIE + 10
const DEADLINE := 209 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x3725
const ATTACK_NEARBY_AND_PURSUE := 0x1000 | 0x4000 | 0x8000


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var opening := Dialogue.prepare(state, CHAISANG, [[0x341b, SUN_QUAN], [0x341c, SUN_SHANGXIANG],
		[0x341d, ZHOU_YU], [0x341e, SUN_SHANGXIANG]])
	if opening["error"] == OK:
		opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var sun := History.realm(state, state.person_force(SUN_QUAN))
	if sun == null or sun.ruler != SUN_QUAN or state.persons[SUN_QUAN].status != 0:
		return GameState.Outcome.DEFEAT
	if History.realm(state, state.cities[JIANGLING].owner) == sun and History.realm(state, state.cities[CHAISANG].owner) == sun:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array[Dictionary] = []
	var liu := History.realm(state, state.person_force(LIU_BEI))
	if liu == null or liu.ruler != LIU_BEI:
		return {"error": OK, "events": events}
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	if not state.jiangling_zhang_fei_deployed and date >= ZHANG_FEI_SORTIE and state.building(JIANGJIN).soldiers >= 25000:
		var sent := Sortie.attack(state, terrain, liu.id, Vector2i(JIANGJIN, CHAISANG),
			[ZHANG_FEI, 278, 272, 348, 516], 20000, 4, 22, ATTACK_NEARBY_AND_PURSUE)
		if sent["error"] != OK:
			return sent
		if sent.has("army"):
			var callout := Dialogue.prepare(state, JIANGJIN, [[0x3746, REPORTER, -1], [0x3747, ZHANG_FEI, liu.id], [0x3748, SUN_SHANGXIANG]])
			if callout["error"] != OK:
				return callout
			events.append_array(callout["events"])
			state.jiangling_zhang_fei_deployed = true
	if not state.jiangling_challenge_seen and date >= CHALLENGE and state.person_force(ZHANG_FEI) >= 0:
		var challenge := Dialogue.prepare(state, CHAISANG, [[0x3749, SUN_SHANGXIANG]])
		if challenge["error"] != OK:
			return challenge
		events.append_array(challenge["events"])
		state.jiangling_challenge_seen = true
	if not state.jiangling_liu_qi_deployed and (date >= LIU_QI_SORTIE or (
			History.realm(state, state.building(HUARONG).owner) == liu and History.army_near(state, terrain, state.player_force, HUARONG, 5))):
		var sent := Sortie.attack(state, terrain, liu.id, Vector2i(XIAKOU, CHAISANG),
			[LIU_QI, 2, 507, 116, 198], 20000, 5, 23, ATTACK_NEARBY_AND_PURSUE)
		if sent["error"] != OK:
			return sent
		if sent.has("army"):
			var relief := Dialogue.prepare(state, XIAKOU, [[0x3425, REPORTER, -1], [0x3426, SUN_QUAN],
				[0x3427, LIU_QI, liu.id], [0x3428, LIU_BEI, liu.id]])
			if relief["error"] != OK:
				return relief
			events.append_array(relief["events"])
			History.adjust_morale(History.realm_military(state, liu.id), 20)
			History.adjust_morale(History.realm_military(state, state.player_force), -20)
			state.jiangling_liu_qi_deployed = true
	return {"error": OK, "events": events}


static func building_entered(state: GameState, location: int, force: int) -> Dictionary:
	if location != MAICHENG:
		return {"error": OK, "events": []}
	return Hefei.lamp_at(state, MAICHENG, force, [[0x341f, REPORTER, -1], [0x0618], [0x3420, SUN_QUAN],
		[0x3421, GUAN_LU, -1], [0x3422, SUN_QUAN], [0x3423, GUAN_LU, -1], [0x3424, SUN_QUAN]])


static func encounter(state: GameState, terrain: RefCounted, first: GameState.Army, second: GameState.Army) -> Dictionary:
	var sun := first if SUN_SHANGXIANG in first.officers else second
	var liu := second if sun == first else first
	if state.jiangling_duel_seen or SUN_SHANGXIANG not in sun.officers or ZHANG_FEI not in liu.officers \
			or not Duel.armies_in_contact(terrain, sun, liu):
		return {"error": OK, "events": []}
	var square := sun.position / 5
	var duel := Duel.prepare(state, square, Vector2i(SUN_SHANGXIANG, ZHANG_FEI), Vector2i(sun.owner, liu.owner), [[0x3429, 0], [0x342a, 1]], [[], []])
	if duel["error"] != OK:
		return duel
	var release := Dialogue.prepare(state, JIANGLING, [[0x3435, ZHANG_FEI, liu.owner], [0x3436, SUN_SHANGXIANG],
		[0x3437, ZHANG_FEI, liu.owner], [0x3438, LIU_BEI, liu.owner], [0x3439, ZHANG_FEI, liu.owner],
		[0x343a, LIU_BEI, liu.owner], [0x343b, SUN_SHANGXIANG], [0x343c, LIU_BEI, liu.owner], [0x343d, SUN_SHANGXIANG]])
	if release["error"] != OK:
		return release
	var conversation: Dictionary = release["events"][0]
	conversation["square"] = square
	conversation["during_execution"] = true
	var region := Defeat.dispersal_destination(state, terrain, sun, History.square(sun, terrain))
	if region["error"] != OK:
		return region
	var removed := Defeat.disperse(state, terrain, sun, region["region"])
	if removed != OK:
		return {"error": removed}
	duel["events"].append(conversation)
	duel["events"].append({"type": "actor_removal", "army": sun.id})
	state.jiangling_duel_seen = true
	return duel


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374c, GUAN_LU, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x375c], [0x3443, SUN_QUAN], [0x3444, LU_MENG], [0x3445, SUN_QUAN], [0x3446, LU_MENG], [0x3447]]
		if state.jiangling_duel_seen:
			lines = [[0x375c], [0x343e, ZHOU_YU], [0x343f, SUN_QUAN], [0x3440, ZHOU_YU], [0x3441, SUN_QUAN], [0x3442]]
	var result := Dialogue.prepare(state, JIANGLING, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if outcome == GameState.Outcome.VICTORY:
			messages[0]["still_id"] = 284
			messages.back()["still_id"] = 286
		else:
			messages[1]["still_id"] = 290
	return result


static func next_route(state: GameState) -> int:
	return 14 if state.jiangling_duel_seen else 15
