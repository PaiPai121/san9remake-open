extends RefCounted
## Zhuge Liang's suppression of the Yizhou rebellion.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")
const Allegiance := preload("res://core/sim/field_allegiance.gd")

const LIU_SHAN := 616
const ZHUGE_LIANG := 278
const E_HUAN := 61
const GAO_DING := 177
const ZHU_BAO := 242
const YONG_KAI := 559
const MENG_HUO := 552
const MENG_YOU := 556
const WEI_YAN := 119
const LU_KAI := 635
const ZUO_CI := 682
const REPORTER := 695
const CHENGDU := 40
const JIANNING := 42
const YUNNAN := 43
const WANWEN := 178
const YONGCHANG := 180
const START := Vector3i(223, 10, 1)
const NANMAN_DECISION := 223 * 360 + 11 * 30
const DEADLINE := 224 * 360 + 3 * 30
const GUIDE_MESSAGE := 0x372c
const NANMAN_COLUMN: Array[int] = [MENG_HUO, MENG_YOU, 238, 373, 547]


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var opening := Dialogue.prepare(state, CHENGDU, [[0x3547, LIU_SHAN], [0x3548, ZHUGE_LIANG], [0x3549, LIU_SHAN]])
	if opening["error"] == OK:
		opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var shu := History.realm(state, state.person_force(LIU_SHAN))
	if shu == null or shu.ruler != LIU_SHAN or state.persons[LIU_SHAN].status != 0:
		return GameState.Outcome.DEFEAT
	if History.realm(state, state.cities[JIANNING].owner) == shu and History.realm(state, state.building(YONGCHANG).owner) == shu:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func army_defeated(state: GameState, _terrain: RefCounted, defeated: GameState.Army, victor_id: int) -> Dictionary:
	var victor: RefCounted = state.armies.get(victor_id) if victor_id >= 250 else state.building(victor_id)
	var shu := History.realm(state, state.person_force(ZHUGE_LIANG))
	if defeated == null or E_HUAN not in defeated.officers or state.shu_rebel_audience_seen or victor == null \
			or shu == null or History.realm(state, victor.owner) != shu:
		return {"error": OK, "events": []}
	var audience := Dialogue.prepare(state, CHENGDU, [[0x377d, REPORTER], [0x3550, ZHUGE_LIANG], [0x3552, ZHUGE_LIANG],
		[0x3553, REPORTER], [0x3551, E_HUAN], [0x3555, ZHUGE_LIANG], [0x377e, ZHUGE_LIANG], [0x3554, E_HUAN]])
	if audience["error"] == OK:
		audience["events"][0]["square"] = defeated.position / 5
		audience["events"][0]["during_execution"] = true
		state.shu_rebel_audience_seen = true
	return audience


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array = []
	var rebels := History.realm(state, state.person_force(YONG_KAI))
	var shu := History.realm(state, state.person_force(LIU_SHAN))
	var nanman := History.realm(state, state.person_force(MENG_HUO))
	if state.shu_rebel_audience_seen and not state.shu_rebels_joined:
		var former := rebels.id if rebels != null else -1
		var scene := Dialogue.prepare(state, JIANNING, [[0x3556, GAO_DING, former], [0x3557, E_HUAN, former],
			[0x3558, GAO_DING, former], [0x3559, E_HUAN, former], [0x355a, ZHU_BAO, former], [0x355b, YONG_KAI, former]])
		if scene["error"] != OK:
			return scene
		events.append_array(scene["events"])
		for id: int in [GAO_DING, E_HUAN]:
			var joined := Allegiance.accept_scripted_officer(state, terrain, state.persons[id], shu)
			if joined["error"] != OK:
				return joined
			events.append_array(joined["events"])
		state.shu_rebels_joined = true
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	if state.shu_nanman_decided or date < NANMAN_DECISION or nanman == null or nanman.ruler != MENG_HUO:
		return {"error": OK, "events": events}
	var former := rebels.id if rebels != null else -1
	var lines: Array
	var stays_home := state.shu_rebels_joined and date == NANMAN_DECISION
	if stays_home:
		lines = [[0x355c, MENG_HUO, nanman.id], [0x355d, MENG_YOU, nanman.id], [0x355e, YONG_KAI, former],
			[0x355f, WEI_YAN], [0x3560, ZHUGE_LIANG]]
	else:
		var sent := Sortie.attack(state, terrain, nanman.id, Vector2i(YUNNAN, JIANNING), NANMAN_COLUMN, 55000, 11, 26)
		if sent["error"] != OK:
			return sent
		if not sent.has("army"):
			return {"error": OK, "events": events}
		lines = [[0x3561, MENG_HUO, nanman.id], [0x3562, MENG_YOU, nanman.id], [0x3563, WEI_YAN], [0x3564, ZHUGE_LIANG]]
	var response := Dialogue.prepare(state, YUNNAN, lines)
	if response["error"] != OK:
		return response
	var morale := 20 if stays_home else -20
	History.adjust_morale(History.realm_military(state, shu.id), morale)
	if rebels != null:
		History.adjust_morale(History.realm_military(state, rebels.id), -morale)
	state.shu_nanman_decided = true
	events.append_array(response["events"])
	return {"error": OK, "events": events}


static func building_entered(state: GameState, site: int, force: int) -> Dictionary:
	return ox_lamp_at(state, site, WANWEN, force, LIU_SHAN, 0x354a)


static func ox_lamp_at(state: GameState, site: int, discovery_site: int, force: int, ruler: int, message: int) -> Dictionary:
	var court := History.realm(state, force)
	if site != discovery_site or court == null or court.ruler != ruler or not state.shu_abacus_seen or state.shu_ox_lamp_seen:
		return {"error": OK, "events": []}
	var treasure := Dialogue.prepare(state, site, [[message, REPORTER, -1], [message + 1, ZHUGE_LIANG], [0x0620],
		[message + 2, ZUO_CI, -1], [message + 3, REPORTER, -1], [message + 4, ZUO_CI, -1], [message + 5, ZHUGE_LIANG]])
	if treasure["error"] == OK:
		treasure["events"][0]["messages"][2]["still_id"] = 160
		treasure["events"][0]["shu_ox_lamp"] = true
		state.shu_ox_lamp_seen = true
	return treasure


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var won := outcome == GameState.Outcome.VICTORY
	var lines := [[0x3761], [0x3565, LU_KAI], [0x3566, ZHUGE_LIANG], [0x3567, LU_KAI], [0x3568, ZHUGE_LIANG], [0x3569]] \
		if won else [[0x374d, ZUO_CI, -1], [0x3753]]
	var result := Dialogue.prepare(state, YONGCHANG, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if won:
			messages[0]["still_id"] = 284
		messages.back()["still_id"] = 286 if won else 290
	return result


static func next_route(_state: GameState) -> int:
	return 22
