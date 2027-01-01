extends RefCounted
## Zhuge Liang's response to the Wei–Wu alliance after the southern expedition.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const LIU_SHAN := 616
const ZHUGE_LIANG := 278
const MA_SU := 498
const JIANG_WAN := 253
const SUN_QUAN := 349
const LU_XUN := 590
const CAO_RUI := 311
const SIMA_YI := 213
const MENG_HUO := 552
const NANMAN_KING := 670
const NANMAN_AIDE := 674
const ZUO_CI := 682
const JIANGLING := 30
const YONGAN := 37
const CHENGDU := 40
const MAICHENG := 141
const JIANGJIN := 146
const WUXIAN := 155
const LINJIANG := 174
const START := Vector3i(226, 10, 1)
const RELIEF_DATE := 226 * 360 + 10 * 30 + 10
const DEADLINE := 227 * 360 + 6 * 30
const GUIDE_MESSAGE := 0x3730


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	for force: GameState.Force in state.forces.values():
		force.relation_flags &= ~4
	var opening := Dialogue.prepare(state, CHENGDU, [[0x35f3, ZHUGE_LIANG], [0x35f4, MA_SU], [0x35f5, ZHUGE_LIANG]])
	if opening["error"] != OK:
		return opening
	opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	var bonus := History.shu_relic_bonus(state, 0x35f6)
	if not bonus.is_empty():
		var reward := Dialogue.prepare(state, CHENGDU, bonus)
		if reward["error"] != OK:
			return reward
		opening["events"].append_array(reward["events"])
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var shu := History.realm(state, state.person_force(LIU_SHAN))
	if shu == null or shu.ruler != LIU_SHAN or state.persons[LIU_SHAN].status != 0:
		return GameState.Outcome.DEFEAT
	var jiangling := History.realm(state, state.cities[JIANGLING].owner)
	if History.realm(state, state.cities[YONGAN].owner) == shu and jiangling != null \
			and jiangling.ruler in [LIU_SHAN, MENG_HUO, NANMAN_KING]:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array = []
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	if date < RELIEF_DATE:
		return {"error": OK, "events": events}
	if not state.shu_rematch_south_deployed:
		var south := _southern_aid(state, terrain)
		if south["error"] != OK:
			return south
		events.append_array(south["events"])
	if not state.shu_rematch_south_deployed or state.shu_rematch_wei_deployed:
		return {"error": OK, "events": events}
	var relief := _wei_aid(state, terrain)
	if relief["error"] != OK:
		return relief
	events.append_array(relief["events"])
	return {"error": OK, "events": events}


static func _southern_aid(state: GameState, terrain: RefCounted) -> Dictionary:
	var lines: Array = []
	var meng := History.realm(state, state.person_force(MENG_HUO))
	var nanman := History.realm(state, state.person_force(NANMAN_KING))
	var meng_garrison := state.building(WUXIAN)
	if meng != null and meng_garrison.soldiers >= 20000:
		var soldiers := mini(30000, meng_garrison.soldiers)
		var sent := Sortie.attack(state, terrain, meng.id, Vector2i(WUXIAN, JIANGLING), [MENG_HUO, 556, 238, 373, 547], soldiers, 11, 20)
		if sent["error"] != OK:
			return sent
		if sent.has("army"):
			lines.append([0x3603, MENG_HUO, meng.id])
	if nanman != null and state.building(LINJIANG).soldiers >= 20000:
		var sent := Sortie.attack(state, terrain, nanman.id, Vector2i(LINJIANG, JIANGLING),
			[NANMAN_KING, 671, 672, 673, NANMAN_AIDE], 20000, 19, 26)
		if sent["error"] != OK:
			return sent
		if sent.has("army"):
			lines.append_array([[0x3604, NANMAN_KING, nanman.id], [0x3605, NANMAN_AIDE, nanman.id]])
	if lines.is_empty():
		return {"error": OK, "events": []}
	var wu: int = state.person_force(SUN_QUAN)
	lines.append_array([[0x3606, ZHUGE_LIANG], [0x3607, SUN_QUAN, wu], [0x3608, LU_XUN, wu]])
	var arrival := Dialogue.prepare(state, YONGAN, lines)
	if arrival["error"] == OK:
		state.shu_rematch_south_deployed = true
	return arrival


static func _wei_aid(state: GameState, terrain: RefCounted) -> Dictionary:
	var wei := History.realm(state, state.person_force(CAO_RUI))
	if wei == null or wei.ruler != CAO_RUI:
		return {"error": OK, "events": []}
	for column: Array in [[[SIMA_YI, 279, 395, 83, 73], 2], [[323, 626, 519, 366, 38], 8]]:
		var roster: Array[int] = []
		roster.assign(column[0])
		var garrison := state.building(MAICHENG)
		if garrison.soldiers <= 5000:
			continue
		var soldiers := mini(35000, garrison.soldiers - 5000)
		var sent := Sortie.attack(state, terrain, wei.id, Vector2i(MAICHENG, YONGAN), roster, soldiers, column[1], 20, 0x8000)
		if sent["error"] != OK:
			return sent
	var warning := Dialogue.prepare(state, MAICHENG, [[0x3609, SIMA_YI, wei.id], [0x360a, LU_XUN, state.person_force(SUN_QUAN)], [0x360b, ZHUGE_LIANG]])
	if warning["error"] == OK:
		state.shu_rematch_wei_deployed = true
	return warning


static func building_entered(state: GameState, site: int, force: int) -> Dictionary:
	var court := History.realm(state, force)
	if site != JIANGJIN or state.shu_rematch_dilu_seen or court == null or court.ruler != LIU_SHAN:
		return {"error": OK, "events": []}
	var horse := Dialogue.prepare(state, site, [[0x35fe, ZHUGE_LIANG], [0x35ff, JIANG_WAN], [0x3600, ZHUGE_LIANG],
		[0x3601, JIANG_WAN], [0x3602, ZHUGE_LIANG], [0x0572]])
	if horse["error"] == OK:
		horse["events"][0]["messages"].back()["still_id"] = 73
		History.adjust_morale(History.realm_military(state, court.id), 100)
		state.shu_rematch_dilu_seen = true
	return horse


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var won := outcome == GameState.Outcome.VICTORY
	var lines := [[0x360c, LIU_SHAN], [0x360d, ZHUGE_LIANG], [0x360e, LIU_SHAN], [0x360f, ZHUGE_LIANG], [0x3610]] \
		if won else [[0x374d, ZUO_CI, -1], [0x3753]]
	var result := Dialogue.prepare(state, YONGAN, lines)
	if result["error"] == OK:
		result["events"][0]["messages"].back()["still_id"] = 289 if won else 290
	return result
