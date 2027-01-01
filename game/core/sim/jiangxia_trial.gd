extends RefCounted
## The siege of Jiangxia and Liao Hua's attempt to bring relief from Yongan.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const SUN_QUAN := 349
const LU_MENG := 643
const LU_XUN := 590
const LIU_BEI := 621
const GUAN_YU := 95
const GUAN_PING := 116
const LIAO_HUA := 630
const MI_FANG := 518
const FU_SHIREN := 524
const GUAN_LU := 680
const REPORTER := 695
const LUJIANG := 22
const JIANGXIA := 31
const YONGAN := 37
const POYANG := 131
const HUYANG := 137
const START := Vector3i(219, 7, 1)
const DESERTION := 219 * 360 + 6 * 30 + 10
const SHANYUE_SORTIE := DESERTION + 10
const DEADLINE := 220 * 360
const GUIDE_MESSAGE := 0x3727


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var liu := state.person_force(LIU_BEI)
	var opening := Dialogue.prepare(state, LUJIANG, [[0x3477, LU_MENG], [0x3478, LU_XUN], [0x3479, LU_MENG], [0x347a, LU_XUN],
		[0x3485, GUAN_YU, liu], [0x3486, LIAO_HUA, liu], [0x3487, GUAN_YU, liu], [0x3488, REPORTER, -1], [0x3489, LU_XUN]])
	if opening["error"] == OK:
		var messages: Array = opening["events"][0]["messages"]
		messages[3]["guide_after"] = GUIDE_MESSAGE
		messages[4]["focus"] = JIANGXIA
		state.jiangxia_breakout_seen = true
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var sun := History.realm(state, state.person_force(SUN_QUAN))
	if sun == null or sun.ruler != SUN_QUAN or state.persons[SUN_QUAN].status != 0:
		return GameState.Outcome.DEFEAT
	if History.realm(state, state.cities[JIANGXIA].owner) == sun and History.realm(state, state.cities[LUJIANG].owner) == sun:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array[Dictionary] = []
	var liu := History.realm(state, state.person_force(LIU_BEI))
	if liu == null or liu.ruler != LIU_BEI:
		return {"error": OK, "events": events}
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	var defenders: GameState.City = state.cities[JIANGXIA]
	if date >= DESERTION and MI_FANG in defenders.officers and FU_SHIREN in defenders.officers:
		var desertion := Dialogue.prepare(state, JIANGXIA, [[0x3481, FU_SHIREN, liu.id], [0x3482, MI_FANG, liu.id],
			[0x3483, GUAN_PING, liu.id], [0x3484, GUAN_YU, liu.id]])
		if desertion["error"] != OK:
			return desertion
		for id: int in [MI_FANG, FU_SHIREN]:
			var departed := Lifecycle.resolve_death(state, terrain, state.persons[id])
			if departed["error"] != OK:
				return departed
		events.append_array(desertion["events"])
	if date >= SHANYUE_SORTIE and not state.jiangxia_shanyue_deployed and state.building(POYANG).soldiers >= 40000:
		var shanyue := Sortie.shanyue_attack(state, terrain, Vector2i(POYANG, LUJIANG))
		if shanyue["error"] != OK:
			return shanyue
		if shanyue.has("army"):
			var invasion := Dialogue.prepare(state, POYANG, [[0x348a, LU_XUN], [0x348b, SUN_QUAN], [0x348c, LU_XUN]])
			if invasion["error"] != OK:
				return invasion
			events.append_array(invasion["events"])
			History.adjust_morale(History.realm_military(state, liu.id), 20)
			History.adjust_morale(History.realm_military(state, state.player_force), -20)
			state.jiangxia_shanyue_deployed = true
	if state.jiangxia_liao_hua_arrived and not state.jiangxia_relief_deployed:
		var relief := _relieve_jiangxia(state, terrain, liu.id)
		if relief["error"] != OK:
			return relief
		events.append_array(relief["events"])
	return {"error": OK, "events": events}


static func _relieve_jiangxia(state: GameState, terrain: RefCounted, force: int) -> Dictionary:
	if state.cities[YONGAN].soldiers < 105000 or History.realm(state, state.cities[JIANGXIA].owner) != state.forces[force]:
		return {"error": OK, "events": []}
	var first: Array[int] = [LIU_BEI, 278, 176, 502, 376]
	var second: Array[int] = [416, 540, 119]
	if not (first + second).all(func(id: int) -> bool: return id in state.cities[YONGAN].officers):
		return {"error": OK, "events": []}
	var led := Sortie.reinforce(state, terrain, force, Vector2i(YONGAN, JIANGXIA), first, 55000, 6, 20)
	if led["error"] != OK:
		return led
	if not led.has("army"):
		return {"error": OK, "events": []}
	var support := Sortie.reinforce(state, terrain, force, Vector2i(YONGAN, JIANGXIA), second, 50000, 6, 20)
	if support["error"] != OK:
		return support
	var relief := Dialogue.prepare(state, YONGAN, [[0x3491, REPORTER, -1], [0x3492, LIU_BEI, force],
		[0x3493, GUAN_YU, force], [0x3494, LU_XUN]])
	if relief["error"] == OK:
		History.adjust_morale(History.realm_military(state, force), 20)
		History.adjust_morale(History.realm_military(state, state.player_force), -20)
		state.jiangxia_relief_deployed = true
	return relief


static func army_arrived(state: GameState, army: GameState.Army, destination: int) -> Dictionary:
	var liu := History.realm(state, army.owner)
	if destination != YONGAN or LIAO_HUA not in army.officers or state.jiangxia_liao_hua_arrived or state.jiangxia_liao_hua_defeated \
			or liu == null or liu.ruler != LIU_BEI or History.realm(state, state.cities[YONGAN].owner) != liu:
		return {"error": OK, "events": []}
	var arrival := Dialogue.prepare(state, YONGAN, [[0x348d, LIAO_HUA, liu.id], [0x348e, REPORTER, -1],
		[0x348f, GUAN_YU, liu.id], [0x3490, LU_XUN]])
	if arrival["error"] == OK:
		state.jiangxia_liao_hua_arrived = true
	return arrival


static func army_defeated(state: GameState, _terrain: RefCounted, defeated: GameState.Army) -> Dictionary:
	if defeated == null or LIAO_HUA not in defeated.officers or not state.jiangxia_breakout_seen \
			or state.jiangxia_liao_hua_arrived or state.jiangxia_liao_hua_defeated:
		return {"error": OK, "events": []}
	var disaster := Dialogue.prepare(state, JIANGXIA, [[0x376b, LU_XUN], [0x376c, LIAO_HUA, defeated.owner],
		[0x376d, REPORTER, -1], [0x376e, GUAN_PING, defeated.owner], [0x376f, GUAN_YU, defeated.owner]])
	if disaster["error"] == OK:
		state.cities[JIANGXIA].soldiers = state.cities[JIANGXIA].soldiers * 3 / 10
		state.jiangxia_liao_hua_defeated = true
	return disaster


static func building_entered(state: GameState, location: int, force: int) -> Dictionary:
	var sun := History.realm(state, force)
	if location != HUYANG or sun == null or sun.ruler != SUN_QUAN or not state.hefei_lamp_seen or state.xiangyang_jade_seen:
		return {"error": OK, "events": []}
	var scene := Dialogue.prepare(state, HUYANG, [[0x347b, REPORTER, -1], [0x0616], [0x347c, SUN_QUAN],
		[0x347d, GUAN_LU, -1], [0x347e, REPORTER, -1], [0x347f, GUAN_LU, -1], [0x3480, SUN_QUAN]])
	if scene["error"] == OK:
		var report: Dictionary = scene["events"][0]
		report["messages"][1]["still_id"] = 155
		report["xiangyang_jade"] = true
		state.xiangyang_jade_seen = true
	return scene


static func conclude(state: GameState, terrain: RefCounted) -> Dictionary:
	if state.jiangxia_relief_deployed or state.persons[GUAN_YU].status == 8:
		return {"error": OK, "events": []}
	return Lifecycle.resolve_death(state, terrain, state.persons[GUAN_YU])


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374c, GUAN_LU, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x375e], [0x3496, SUN_QUAN], [0x3497, LU_MENG], [0x3498, SUN_QUAN], [0x3499]]
		if not state.jiangxia_relief_deployed:
			var liu := state.person_force(LIU_BEI)
			lines = [[0x375e], [0x373b, REPORTER, -1], [0x373c, LU_XUN], [0x373d, GUAN_YU, liu],
				[0x373e, SUN_QUAN], [0x373f, GUAN_YU, liu], [0x3740, SUN_QUAN], [0x3741, GUAN_YU, liu],
				[0x349a, SUN_QUAN], [0x349b, LU_XUN], [0x349c, REPORTER, -1], [0x349d, LU_XUN], [0x349e, SUN_QUAN], [0x349f]]
	var result := Dialogue.prepare(state, JIANGXIA, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if outcome == GameState.Outcome.VICTORY:
			messages[0]["still_id"] = 284
			messages.back()["still_id"] = 286
		else:
			messages[1]["still_id"] = 290
	return result


static func next_route(state: GameState) -> int:
	return 18 if state.jiangxia_relief_deployed else 19
