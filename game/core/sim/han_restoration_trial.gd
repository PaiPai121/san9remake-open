extends RefCounted
## The defense of Chang'an and the final campaign against Cao Pi.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const LIU_BEI := 621
const LIU_SHAN := 616
const ZHUGE_LIANG := 278
const CAO_PI := 330
const CAO_ZHI := 322
const EMPEROR_XIAN := 677
const QIANG_KING := 660
const QIANG_AIDE := 664
const ZUO_CI := 682
const REPORTER := 695
const CHANGAN := 16
const HENAN := 102
const WUGUAN := 106
const WUZHANGYUAN := 110
const START := Vector3i(226, 7, 1)
const DEADLINE := 227 * 360 + 3 * 30
const GUIDE_MESSAGE := 0x3732


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	for force: GameState.Force in state.forces.values():
		force.relation_flags &= ~4
	var opening := Dialogue.prepare(state, CHANGAN, [[0x3634, LIU_BEI], [0x3635, EMPEROR_XIAN, -1],
		[0x3636, LIU_BEI], [0x3637, EMPEROR_XIAN, -1]])
	if opening["error"] != OK:
		return opening
	opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	var bonus := History.shu_relic_bonus(state, 0x3638)
	if not bonus.is_empty():
		var reward := Dialogue.prepare(state, CHANGAN, bonus)
		if reward["error"] != OK:
			return reward
		opening["events"].append_array(reward["events"])
	return opening


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var shu := History.realm(state, state.person_force(LIU_BEI))
	var qiang := History.realm(state, state.person_force(QIANG_KING))
	var camp := state.building(WUZHANGYUAN)
	if state.han_restoration_qiang_deployed or shu == null or History.realm(state, state.building(HENAN).owner) != shu \
			or qiang == null or camp.soldiers < 3000:
		return idle
	var officers: Array[int] = [QIANG_KING, 661, 662, 663, QIANG_AIDE]
	var attack := Sortie.attack(state, terrain, qiang.id, Vector2i(WUZHANGYUAN, CHANGAN), officers,
		mini(20000, camp.soldiers), 17, 26)
	if attack["error"] != OK:
		return attack
	if not attack.has("army"):
		return idle
	var warning := Dialogue.prepare(state, WUZHANGYUAN, [[0x3640, QIANG_KING, qiang.id], [0x3641, QIANG_AIDE, qiang.id],
		[0x3642, LIU_BEI], [0x3643, ZHUGE_LIANG]])
	if warning["error"] == OK:
		History.adjust_morale(History.realm_military(state, shu.id), -20)
		History.adjust_morale(History.realm_military(state, state.person_force(CAO_PI)), 20)
		state.han_restoration_qiang_deployed = true
	return warning


static func building_entered(state: GameState, site: int, force: int) -> Dictionary:
	var shu := History.realm(state, force)
	if site != WUGUAN or state.han_restoration_curse_seen or shu == null or shu.ruler != LIU_BEI:
		return {"error": OK, "events": []}
	var wei := state.person_force(CAO_PI)
	var result := Dialogue.prepare(state, WUGUAN, [[0x3644, CAO_ZHI, wei], [0x3645, CAO_PI, wei],
		[0x3646, CAO_ZHI, wei], [0x3647, CAO_PI, wei], [0x3648, CAO_ZHI, wei], [0x3649, CAO_PI, wei],
		[0x364a, CAO_ZHI, wei], [0x3745], [0x364b, CAO_PI, wei], [0x364c, REPORTER, wei], [0x364d, CAO_PI, wei]])
	if result["error"] == OK:
		result["events"][0]["messages"][7]["portrait_id"] = state.persons[CAO_ZHI].portrait
		History.insert_disorder(state, result, 9, ZHUGE_LIANG, wei, 40)
		state.han_restoration_curse_seen = true
	return result


static func settle(state: GameState) -> GameState.Outcome:
	if state.persons[LIU_BEI].status != 0 or History.realm(state, state.person_force(LIU_BEI)) == null:
		return GameState.Outcome.DEFEAT
	var heir_realm := History.realm(state, state.person_force(LIU_SHAN))
	if state.persons[CAO_PI].status != 0 and heir_realm != null \
			and History.realm(state, state.cities[CHANGAN].owner) == heir_realm:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var won := outcome == GameState.Outcome.VICTORY
	var lines := [[0x364e, EMPEROR_XIAN, -1], [0x364f, LIU_BEI], [0x3650, ZHUGE_LIANG],
		[0x3651, EMPEROR_XIAN, -1], [0x3652]] if won else [[0x374d, ZUO_CI, -1], [0x3753]]
	var result := Dialogue.prepare(state, CHANGAN, lines)
	if result["error"] == OK:
		result["events"][0]["messages"].back()["still_id"] = 289 if won else 290
	return result
