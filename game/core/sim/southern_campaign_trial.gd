extends RefCounted
## The southern expedition, Meng Huo's repeated defeats and Wanwen's illness.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")
const Prisoners := preload("res://core/sim/prisoners.gd")
const Orders := preload("res://core/commands/army_order.gd")
const Support := preload("res://core/rules/support_tactics.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")

const LIU_SHAN := 616
const ZHUGE_LIANG := 278
const MA_SU := 498
const WEI_YAN := 119
const GUAN_SUO := 103
const MENG_HUO := 552
const MENG_YOU := 556
const NANMAN_KING := 670
const HUA_TUO := 679
const ZUO_CI := 682
const REPORTER := 695
const CHENGDU := 40
const JIANNING := 42
const YUNNAN := 43
const NANMAN := 49
const ZHUTI := 176
const WANWEN := 178
const TAIDENG := 179
const START := Vector3i(224, 3, 1)
const FIRST_SORTIE := 224 * 360 + 2 * 30 + 20
const DEADLINE := 224 * 360 + 8 * 30
const GUIDE_MESSAGE := 0x372e
const MENG_COLUMN: Array[int] = [MENG_HUO, MENG_YOU, 238, 373, 547]


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	for force: GameState.Force in state.forces.values():
		force.relation_flags &= ~4
	var opening := Dialogue.prepare(state, JIANNING, [[0x358b, MA_SU], [0x358c, ZHUGE_LIANG], [0x358d, MA_SU], [0x358e, ZHUGE_LIANG]])
	if opening["error"] == OK:
		opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var shu := History.realm(state, state.person_force(LIU_SHAN))
	if shu == null or shu.ruler != LIU_SHAN or state.persons[LIU_SHAN].status != 0:
		return GameState.Outcome.DEFEAT
	if History.realm(state, state.cities[CHENGDU].owner) == shu and History.realm(state, state.cities[JIANNING].owner) == shu \
			and (state.shu_southern_captures == 7 or History.realm(state, state.cities[NANMAN].owner) == shu):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	var wave := state.shu_southern_captures
	var meng := History.realm(state, state.person_force(MENG_HUO))
	if date < FIRST_SORTIE or wave >= 7 or meng == null or meng.ruler != MENG_HUO or state.cities[YUNNAN].soldiers < 15000:
		return idle
	var sent := Sortie.attack(state, terrain, meng.id, Vector2i(YUNNAN, JIANNING), MENG_COLUMN, 10000, 11, 26)
	if sent["error"] != OK:
		return sent
	if not sent.has("army"):
		return idle
	var line := 0x3595 + 4 * wave
	return Dialogue.prepare(state, YUNNAN, [[line, MENG_HUO, meng.id], [line + 1, MENG_YOU, meng.id],
		[line + 2, WEI_YAN], [line + 3, ZHUGE_LIANG]])


static func army_defeated(state: GameState, terrain: RefCounted, defeated: GameState.Army, victor_id: int) -> Dictionary:
	var victor: RefCounted = state.armies.get(victor_id) if victor_id >= 250 else state.building(victor_id)
	var shu := History.realm(state, state.person_force(ZHUGE_LIANG))
	var previous := state.shu_southern_captures
	if defeated == null or MENG_HUO not in defeated.officers or previous >= 7 or victor == null or shu == null \
			or History.realm(state, victor.owner) != shu:
		return {"error": OK, "events": []}
	var meng := History.realm(state, defeated.owner)
	var line := 0x35b1 + 3 * previous
	var capture := Dialogue.prepare(state, JIANNING, [[line, ZHUGE_LIANG], [line + 1, MENG_HUO, meng.id], [line + 2, ZHUGE_LIANG]])
	if capture["error"] != OK:
		return capture
	capture["events"][0]["square"] = defeated.position / 5
	capture["events"][0]["during_execution"] = true
	for id: int in defeated.officers:
		var person: GameState.Person = state.persons[id]
		if person.status == 4:
			var released := Prisoners.release(state, terrain, shu, person)
			if released["error"] != OK:
				return released
	state.shu_southern_captures += 1
	if state.shu_southern_captures == 7:
		shu.relations[meng.id] = 100
		meng.relations[shu.id] = 100
		for army: GameState.Army in state.armies.values():
			var owner := History.realm(state, army.owner)
			if army.order_type != 38 or owner not in [shu, meng]:
				continue
			var rival := meng if owner == shu else shu
			var objective: RefCounted = state.armies.get(army.target_army) if army.target_army >= 250 else state.building(army.target_building)
			if objective != null and History.realm(state, objective.owner) == rival:
				var recalled := Orders.assign_return(state, army.id, terrain)
				if recalled != OK:
					return {"error": recalled, "army": army.id}
	return capture


static func building_entered(state: GameState, site: int, force: int) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var court := History.realm(state, force)
	if court == null or court.ruler != LIU_SHAN:
		return idle
	match site:
		ZHUTI:
			return inkstone_at(state, site, 0x358f)
		WANWEN:
			if state.shu_wanwen_illusion_seen or History.realm(state, state.building(TAIDENG).owner) == court:
				return idle
			var trap := Dialogue.prepare(state, WANWEN, [[0x35c6, GUAN_SUO], [0x35c7, ZHUGE_LIANG],
				[0x35c8, REPORTER], [0x35c9, NANMAN_KING, state.person_force(NANMAN_KING)]])
			if trap["error"] == OK:
				var garrison := state.building(WANWEN)
				var feedback := History.apply_disorder(state, garrison, state.person_force(NANMAN_KING), 30)
				Dialogue.insert_feedback(trap, 0, feedback)
				state.shu_wanwen_illusion_seen = true
			return trap
		TAIDENG:
			var garrison := state.building(WANWEN)
			if not state.shu_wanwen_illusion_seen or History.realm(state, garrison.owner) != court or garrison.military_status != 6:
				return idle
			var cure := Dialogue.prepare(state, WANWEN, [[0x35ca, HUA_TUO, -1], [0x35cb, ZHUGE_LIANG], [0x35cc, HUA_TUO, -1],
				[0x35cd, ZHUGE_LIANG], [0x35ce, HUA_TUO, -1], [0x35cf, ZHUGE_LIANG], [0x35d0, NANMAN_KING, state.person_force(NANMAN_KING)]])
			if cure["error"] == OK:
				var treatment := Feedback.map_tactic_effect(garrison, Support.HEAL)
				Dialogue.insert_feedback(cure, 5, [treatment])
				garrison.military_status = 1
				garrison.status_days = 0
			return cure
	return idle


static func inkstone_at(state: GameState, site: int, line: int) -> Dictionary:
	if not state.shu_ox_lamp_seen or state.shu_beast_inkstone_seen:
		return {"error": OK, "events": []}
	var treasure := Dialogue.prepare(state, site, [[line, REPORTER, -1], [line + 1, ZHUGE_LIANG], [0x0622],
		[line + 2, ZUO_CI, -1], [line + 3, REPORTER, -1], [line + 4, ZUO_CI, -1], [line + 5, ZHUGE_LIANG]])
	if treasure["error"] == OK:
		treasure["events"][0]["messages"][2]["still_id"] = 161
		treasure["events"][0]["shu_beast_inkstone"] = true
		state.shu_beast_inkstone_seen = true
	return treasure


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var won := outcome == GameState.Outcome.VICTORY
	var lines := [[0x374d, ZUO_CI, -1], [0x3753]]
	var submitted := state.shu_southern_captures == 7
	if won:
		lines = [[0x35d1, MENG_HUO, state.person_force(MENG_HUO)], [0x35d3, MENG_HUO, state.person_force(MENG_HUO)],
			[0x35d2, NANMAN_KING, state.person_force(NANMAN_KING)], [0x377f], [0x35d4]] if submitted \
			else [[0x3763], [0x35d5, MA_SU], [0x35d6, ZHUGE_LIANG], [0x35d7]]
	var result := Dialogue.prepare(state, JIANNING, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if won:
			messages[3 if submitted else 0]["still_id"] = 284
		messages.back()["still_id"] = 286 if won else 290
	return result


static func next_route(state: GameState) -> int:
	return 24 if state.shu_southern_captures == 7 else 25
