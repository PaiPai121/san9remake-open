extends RefCounted
## Liu Bei's advance on Tianshui and Jiang Wei's submission at Longxi.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")
const Allegiance := preload("res://core/sim/field_allegiance.gd")
const Relics := preload("res://core/sim/yizhou_rebellion_trial.gd")

const LIU_BEI := 621
const ZHUGE_LIANG := 278
const ZHAO_YUN := 376
const CAO_PI := 330
const JIANG_WEI := 129
const MA_ZUN := 497
const XIAHOU_MAO := 84
const ZUO_CI := 682
const TIANSHUI := 18
const HANZHONG := 38
const ZIWU := 108
const JIETING := 111
const LONGXI := 113
const START := Vector3i(222, 5, 1)
const AMBUSH_DATE := 222 * 360 + 4 * 30 + 10
const DEADLINE := 222 * 360 + 10 * 30
const GUIDE_MESSAGE := 0x372d


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var opening := Dialogue.prepare(state, HANZHONG, [[0x356b, LIU_BEI], [0x356c, ZHUGE_LIANG],
		[0x356d, LIU_BEI], [0x356e, ZHUGE_LIANG]])
	if opening["error"] == OK:
		opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var shu := History.realm(state, state.person_force(LIU_BEI))
	if shu == null or shu.ruler != LIU_BEI or state.persons[LIU_BEI].status != 0:
		return GameState.Outcome.DEFEAT
	if History.realm(state, state.cities[TIANSHUI].owner) == shu and History.realm(state, state.cities[HANZHONG].owner) == shu:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array = []
	if state.tianshui_jiang_wei_joined:
		return {"error": OK, "events": events}
	var shu := History.realm(state, state.person_force(LIU_BEI))
	var wei := History.realm(state, state.person_force(CAO_PI))
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	if wei != null and History.realm(state, state.cities[HANZHONG].owner) == shu \
			and (state.tianshui_jiang_wei_deployed or date >= AMBUSH_DATE):
		var sent := Sortie.attack(state, terrain, wei.id, Vector2i(ZIWU, HANZHONG), [JIANG_WEI], 10000, 6, 20)
		if sent["error"] != OK:
			return sent
		if sent.has("army") and not state.tianshui_jiang_wei_deployed:
			var briefing := Dialogue.prepare(state, ZIWU, [[0x3575, LIU_BEI], [0x3576, ZHUGE_LIANG],
				[0x3577, ZHAO_YUN], [0x3578, ZHUGE_LIANG]])
			if briefing["error"] != OK:
				return briefing
			state.tianshui_jiang_wei_deployed = true
			events.append_array(briefing["events"])
	if not state.tianshui_jiang_wei_deployed or History.realm(state, state.building(LONGXI).owner) != shu:
		return {"error": OK, "events": events}
	var former := wei.id if wei != null else -1
	var dialogue := Dialogue.prepare(state, LONGXI, [[0x3579, ZHUGE_LIANG], [0x357a, JIANG_WEI, former],
		[0x357b, ZHUGE_LIANG], [0x357c, LIU_BEI], [0x357d, JIANG_WEI, former], [0x357e, MA_ZUN, former], [0x357f, XIAHOU_MAO, former]])
	if dialogue["error"] != OK:
		return dialogue
	var recruited := Allegiance.accept_scripted_officer(state, terrain, state.persons[JIANG_WEI], shu)
	if recruited["error"] != OK:
		return recruited
	state.tianshui_jiang_wei_joined = true
	events.append_array(dialogue["events"])
	events.append_array(recruited["events"])
	return {"error": OK, "events": events}


static func building_entered(state: GameState, site: int, force: int) -> Dictionary:
	return Relics.ox_lamp_at(state, site, JIETING, force, LIU_BEI, 0x356f)


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var won := outcome == GameState.Outcome.VICTORY
	var lines := [[0x374d, ZUO_CI, -1], [0x3753]]
	if won:
		lines = [[0x3762], [0x3580, JIANG_WEI], [0x3581, ZHUGE_LIANG], [0x3582, JIANG_WEI], [0x3583, ZHUGE_LIANG], [0x3584]] \
			if state.tianshui_jiang_wei_joined else [[0x3762], [0x3585, LIU_BEI], [0x3586, ZHUGE_LIANG], [0x3587, ZHAO_YUN], [0x3588, LIU_BEI], [0x3589]]
	var result := Dialogue.prepare(state, TIANSHUI, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if won:
			messages[0]["still_id"] = 284
		messages.back()["still_id"] = 286 if won else 290
	return result


static func next_route(_state: GameState) -> int:
	return 23
