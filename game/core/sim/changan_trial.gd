extends RefCounted
## The Chang'an offensive, the Qiang relief and Emperor Xian at Shangxian.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")
const Relics := preload("res://core/sim/southern_campaign_trial.gd")

const LIU_BEI := 621
const ZHUGE_LIANG := 278
const GUAN_XING := 102
const CAO_PI := 330
const EMPEROR_XIAN := 677
const QIANG_KING := 660
const QIANG_AIDE := 664
const ZUO_CI := 682
const CHANGAN := 16
const TIANSHUI := 18
const HANZHONG := 38
const QIANG := 47
const SHANGXIAN := 105
const WEIXING := 152
const YANGPING := 156
const START := Vector3i(225, 4, 1)
const RELIEF_DATE := 225 * 360 + 4 * 30 + 10
const DEADLINE := 225 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x372f


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	for force: GameState.Force in state.forces.values():
		force.relation_flags &= ~4
	var opening := Dialogue.prepare(state, YANGPING, [[0x35d9, LIU_BEI], [0x35da, ZHUGE_LIANG], [0x35db, LIU_BEI]])
	if opening["error"] == OK:
		opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var shu := History.realm(state, state.person_force(LIU_BEI))
	if shu == null or shu.ruler != LIU_BEI or state.persons[LIU_BEI].status != 0:
		return GameState.Outcome.DEFEAT
	if [CHANGAN, TIANSHUI, HANZHONG].all(func(site: int) -> bool: return History.realm(state, state.cities[site].owner) == shu):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	var qiang := History.realm(state, state.person_force(QIANG_KING))
	if state.changan_qiang_deployed or date < RELIEF_DATE or qiang == null or qiang.ruler != QIANG_KING or state.cities[QIANG].soldiers < 40000:
		return idle
	var roster: Array[int] = [QIANG_KING, 661, 662, 663, QIANG_AIDE]
	var sent := Sortie.attack(state, terrain, qiang.id, Vector2i(QIANG, HANZHONG), roster, 20000, 17, 26)
	if sent["error"] != OK:
		return sent
	if not sent.has("army"):
		return idle
	var warning := Dialogue.prepare(state, QIANG, [[0x35e7, QIANG_KING, qiang.id], [0x35e8, QIANG_AIDE, qiang.id],
		[0x35e9, GUAN_XING], [0x35ea, LIU_BEI]])
	if warning["error"] == OK:
		state.changan_qiang_deployed = true
		History.adjust_morale(History.realm_military(state, state.player_force), -20)
		History.adjust_morale(History.realm_military(state, state.person_force(CAO_PI)), 20)
	return warning


static func building_entered(state: GameState, site: int, force: int) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var court := History.realm(state, force)
	if court == null or court.ruler != LIU_BEI:
		return idle
	if site == WEIXING and state.shu_ox_lamp_seen and not state.shu_beast_inkstone_seen:
		return Relics.inkstone_at(state, site, 0x35dc)
	if site != SHANGXIAN or state.changan_emperor_rescued:
		return idle
	var audience := Dialogue.prepare(state, SHANGXIAN, [[0x35e2, LIU_BEI], [0x35e3, EMPEROR_XIAN, -1],
		[0x35e4, LIU_BEI], [0x35e5, EMPEROR_XIAN, -1], [0x35e6, LIU_BEI]])
	if audience["error"] == OK:
		History.adjust_morale(History.realm_military(state, court.id), 100)
		state.changan_emperor_rescued = true
	return audience


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var won := outcome == GameState.Outcome.VICTORY
	var lines := [[0x374d, ZUO_CI, -1], [0x3753]]
	if won:
		lines = [[0x3764], [0x35eb, EMPEROR_XIAN, -1], [0x35ec, LIU_BEI], [0x35ed, EMPEROR_XIAN, -1], [0x35ee]] \
			if state.changan_emperor_rescued else [[0x3764], [0x35ef, LIU_BEI], [0x35f0, ZHUGE_LIANG], [0x35f1]]
	var result := Dialogue.prepare(state, CHANGAN, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if won:
			messages[0]["still_id"] = 284
		messages.back()["still_id"] = 286 if won else 290
	return result


static func next_route(state: GameState) -> int:
	return 27 if state.changan_emperor_rescued else 26
