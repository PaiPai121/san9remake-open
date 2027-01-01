extends RefCounted
## Cao Cao's escape from the ambush at Wan and his return to the city.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")
const TrialDuel := preload("res://core/sim/trial_duel.gd")
const Health := preload("res://core/rules/officer_health.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")

const CAO_CAO := 326
const CAO_ANG := 318
const ZHANG_XIU := 399
const HU_CHEER := 192
const DIAN_WEI := 458
const LIU_BIAO := 622
const GUO_JIA := 60
const XUN_YU := 244
const YU_JI := 678
const REPORTER := 695
const XUCHANG := 13
const WAN := 27
const XIANGYANG := 29
const XINYE := 135
const HUYANG := 137
const START := Vector3i(197, 5, 1)
const LIU_BIAO_REINFORCEMENTS := Vector3i(197, 6, 1)
const DEADLINE := 197 * 360 + 10 * 30
const GUIDE_MESSAGE := 0x371f


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var result := Dialogue.prepare(state, WAN, [[0x330e, REPORTER, -1], [0x330f, CAO_CAO],
		[0x3310, REPORTER, -1], [0x3311, CAO_CAO], [0x3312, ZHANG_XIU, 25], [0x3313, CAO_CAO],
		[0x331a, CAO_ANG], [0x331b, HU_CHEER, 25], [0x331c, CAO_ANG], [0x331d, HU_CHEER, 25],
		[0x331e, CAO_ANG], [0x331f, CAO_CAO]])
	if result["error"] != OK:
		return result
	result["events"][0]["messages"][6]["guide"] = GUIDE_MESSAGE
	var loss := Lifecycle.resolve_death(state, null, state.persons[CAO_ANG])
	if loss["error"] != OK:
		return loss
	result["events"].append_array(loss["events"])
	return result


static func settle(state: GameState) -> GameState.Outcome:
	var cao := History.realm(state, state.person_force(CAO_CAO))
	if cao == null or cao.ruler != CAO_CAO or state.persons[CAO_CAO].status != 0:
		return GameState.Outcome.DEFEAT
	if History.realm(state, state.cities[WAN].owner) == cao and History.realm(state, state.cities[XUCHANG].owner) == cao:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var liu := History.realm(state, state.person_force(LIU_BIAO))
	if liu == null or liu.ruler != LIU_BIAO:
		return idle
	if state.wan_liu_biao_arrived:
		for group: Array in [[XIANGYANG, [LIU_BIAO, 208, 375, 51, 105], 2, 21], [HUYANG, [166, 64, 113, 52, 176], 5, 23]]:
			var officers: Array[int] = []
			officers.assign(group[1])
			var relaunched := Sortie.attack(state, terrain, liu.id, Vector2i(group[0], XUCHANG), officers, 20000, group[2], group[3])
			if relaunched["error"] != OK:
				return relaunched
		return idle
	if Vector3i(state.year, state.month, state.day) != LIU_BIAO_REINFORCEMENTS:
		return idle
	var launched := Sortie.attack(state, terrain, liu.id, Vector2i(XIANGYANG, XUCHANG), [LIU_BIAO, 208, 375, 51, 105], 20000, 2, 21)
	if launched["error"] != OK:
		return launched
	if not launched.has("army"):
		return idle
	var zhang := History.realm(state, state.person_force(ZHANG_XIU))
	var zhang_force := zhang.id if zhang != null else -1
	var report := Dialogue.prepare(state, XIANGYANG, [[0x3320, REPORTER, -1], [0x3321, CAO_CAO],
		[0x3322, LIU_BIAO, liu.id], [0x3323, ZHANG_XIU, zhang_force]])
	if report["error"] == OK:
		state.wan_liu_biao_arrived = true
		History.adjust_morale(History.realm_military(state, zhang_force), 20)
		History.adjust_morale(History.realm_military(state, state.player_force), -20)
	return report


static func building_entered(state: GameState, location: int, force_id: int) -> Dictionary:
	var owner := History.realm(state, force_id)
	if location != XINYE or not state.yuan_shu_jade_seen or state.lu_bu_bronze_bird_seen or owner == null or owner.ruler != CAO_CAO:
		return {"error": OK, "events": []}
	var result := Dialogue.prepare(state, XINYE, [[0x3314, REPORTER, -1], [0x3315, CAO_CAO], [0x612],
		[0x3316, YU_JI, -1], [0x3317, REPORTER, -1], [0x3318, YU_JI, -1], [0x3319, CAO_CAO]])
	if result["error"] == OK:
		var event: Dictionary = result["events"][0]
		event["messages"][2]["still_id"] = 153
		event["lu_bu_bronze_bird"] = true
		state.lu_bu_bronze_bird_seen = true
	return result


static func duels(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if state.wan_liu_biao_duel_resolved:
		return idle
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	var rematch := state.wan_duel_rematch_date >= 0
	if rematch and date < state.wan_duel_rematch_date:
		return idle
	var hu: GameState.Army = state.armies.get(state.persons[HU_CHEER].location)
	var dian: GameState.Army = state.armies.get(state.persons[DIAN_WEI].location)
	if not TrialDuel.armies_in_contact(terrain, hu, dian) or HU_CHEER not in hu.officers or DIAN_WEI not in dian.officers:
		return idle
	var greetings := [[0x3330, 0], [0x3331, 1], [0x3332, 0]] if rematch else [[0x3324, 0], [0x3325, 1], [0x3326, 0], [0x3327, 1]]
	var closing := [[[0x3335, 1], [0x3336, 0]], []] if rematch else [[[0x3328, 1], [0x3329, 0]], []]
	var officers := Vector2i(HU_CHEER, DIAN_WEI)
	var owners := Vector2i(History.realm(state, hu.owner).id, History.realm(state, dian.owner).id)
	var result := TrialDuel.prepare(state, dian.position / 5, officers, owners, greetings, closing)
	if result["error"] != OK:
		return result
	var loser: int = result["loser"]
	if not rematch:
		Health.set_health(state.persons[officers[loser]], 7)
		state.wan_duel_rematch_date = date - date % 10 + 10
		return result
	var fallen_ids: Array[int] = [officers[loser]]
	if loser == 0:
		fallen_ids.append(DIAN_WEI)
	for id: int in fallen_ids:
		var fallen: GameState.Person = state.persons[id]
		var military := fallen.location
		var death := Lifecycle.resolve_death(state, terrain, fallen)
		if death["error"] != OK:
			return death
		if id == officers[loser]:
			result["events"].append_array(Feedback.duel_death(fallen, owners[loser], dian.position / 5))
		result["events"].append_array(death["events"])
		if not state.armies.has(military):
			result["events"].append({"type": "actor_removal", "army": military})
	state.wan_liu_biao_duel_resolved = true
	return result


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374b, YU_JI, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x3759], [0x3343, XUN_YU], [0x3344, CAO_CAO], [0x3345, GUO_JIA], [0x3346, CAO_CAO], [0x3347]]
		if state.wan_liu_biao_duel_resolved:
			lines = [[0x3759], [0x333c, GUO_JIA], [0x333d, CAO_CAO], [0x333e, GUO_JIA], [0x333f, CAO_CAO],
				[0x3340, GUO_JIA], [0x3341, CAO_CAO], [0x3342]]
	var result := Dialogue.prepare(state, WAN, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if outcome == GameState.Outcome.VICTORY:
			messages[0]["still_id"] = 284
		else:
			messages[1]["still_id"] = 290
	return result


static func next_route(state: GameState) -> int:
	return 9 if state.wan_liu_biao_duel_resolved else 8
