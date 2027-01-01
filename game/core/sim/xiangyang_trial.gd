extends RefCounted
## Sun Quan's northern expedition, the Shanyue attack and Cao Pi's ambush.

const Defeat := preload("res://core/sim/army_defeat.gd")
const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const Duel := preload("res://core/sim/trial_duel.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const SUN_QUAN := 349
const SUN_SHANGXIANG := 356
const ZHAO_YUN := 376
const GAN_NING := 113
const LU_SU := 647
const LU_MENG := 643
const CAO_PI := 330
const WEN_PIN := 532
const LIU_BEI := 621
const GUAN_LU := 680
const REPORTER := 695
const CHAISANG := 26
const XIANGYANG := 29
const YONGAN := 37
const POYANG := 131
const LONGZHONG := 138
const HANJIN := 139
const HANCHANG := 166
const START := Vector3i(214, 5, 1)
const CAO_PI_SORTIE := 214 * 360 + 4 * 30 + 20
const SHANYUE_SORTIE := 214 * 360 + 5 * 30 + 20
const DEADLINE := 214 * 360 + 10 * 30
const GUIDE_MESSAGE := 0x3726


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var liu := state.person_force(LIU_BEI)
	var opening := Dialogue.prepare(state, YONGAN, [[0x3449, SUN_SHANGXIANG, liu], [0x344a, ZHAO_YUN, liu],
		[0x344b, SUN_SHANGXIANG, liu], [0x344c, ZHAO_YUN, liu], [0x344d, SUN_SHANGXIANG, liu], [0x344e, ZHAO_YUN, liu],
		[0x3455, GAN_NING], [0x3456, SUN_QUAN], [0x3457, GAN_NING], [0x3458, SUN_QUAN]])
	if opening["error"] == OK:
		var messages: Array = opening["events"][0]["messages"]
		messages[5]["guide_after"] = GUIDE_MESSAGE
		messages[6]["focus"] = HANJIN
	return opening


static func settle(state: GameState) -> GameState.Outcome:
	var sun := History.realm(state, state.person_force(SUN_QUAN))
	if sun == null or sun.ruler != SUN_QUAN or state.persons[SUN_QUAN].status != 0:
		return GameState.Outcome.DEFEAT
	var xiangyang := History.realm(state, state.cities[XIANGYANG].owner)
	if (xiangyang == sun or (xiangyang != null and xiangyang.ruler == LIU_BEI)) and History.realm(state, state.cities[CHAISANG].owner) == sun:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array[Dictionary] = []
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	if date >= CAO_PI_SORTIE and not state.xiangyang_cao_pi_deployed:
		var heroine: GameState.Army = state.armies.get(state.persons[SUN_SHANGXIANG].location)
		var cao := History.realm(state, state.person_force(CAO_PI))
		if heroine != null and History.is_field_unit(heroine) and cao != null:
			var sent := Sortie.attack(state, terrain, cao.id, Vector2i(LONGZHONG, heroine.id), [CAO_PI, WEN_PIN], 25000, 0, 20, 0xf000)
			if sent["error"] != OK:
				return sent
			if sent.has("army"):
				var warning := Dialogue.prepare(state, LONGZHONG, [[0x374a, CAO_PI, cao.id]])
				if warning["error"] != OK:
					return warning
				events.append_array(warning["events"])
				state.xiangyang_cao_pi_deployed = true
	if date >= SHANYUE_SORTIE and not state.xiangyang_shanyue_deployed:
		var assault := _send_shanyue(state, terrain)
		if assault["error"] != OK:
			return assault
		events.append_array(assault["events"])
	return {"error": OK, "events": events}


static func _send_shanyue(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var sent := Sortie.shanyue_attack(state, terrain, Vector2i(POYANG, CHAISANG))
	if sent["error"] != OK:
		return sent
	if not sent.has("army"):
		return idle
	var invasion := Dialogue.prepare(state, POYANG, [[0x3459, GAN_NING], [0x345a, SUN_QUAN], [0x345b, GAN_NING], [0x345c, SUN_QUAN]])
	if invasion["error"] == OK:
		History.adjust_morale(History.realm_military(state, state.player_force), -20)
		var cao := History.realm(state, state.person_force(CAO_PI))
		if cao != null:
			History.adjust_morale(History.realm_military(state, cao.id), 20)
		state.xiangyang_shanyue_deployed = true
	return invasion


static func encounter(state: GameState, terrain: RefCounted, first: GameState.Army, second: GameState.Army) -> Dictionary:
	var heroine := first if SUN_SHANGXIANG in first.officers else second
	var cao := second if heroine == first else first
	if state.xiangyang_sun_shangxiang_fell or SUN_SHANGXIANG not in heroine.officers or CAO_PI not in cao.officers \
			or not Duel.armies_in_contact(terrain, heroine, cao):
		return {"error": OK, "events": []}
	var square := heroine.position / 5
	var duel := Duel.prepare(state, square, Vector2i(SUN_SHANGXIANG, CAO_PI), Vector2i(heroine.owner, cao.owner),
		[[0x345d, 0], [0x345e, 1]], [[], []])
	if duel["error"] != OK:
		return duel
	var scene := Dialogue.prepare(state, XIANGYANG, [[0x3469, SUN_SHANGXIANG, heroine.owner], [0x346a, CAO_PI, cao.owner],
		[0x346b, SUN_QUAN], [0x346c, REPORTER, -1], [0x346d, SUN_SHANGXIANG, heroine.owner]])
	if scene["error"] != OK:
		return scene
	var ambush: Dictionary = scene["events"][0]
	ambush["square"] = square
	ambush["during_execution"] = true
	var region := Defeat.dispersal_destination(state, terrain, heroine, History.square(heroine, terrain))
	if region["error"] != OK:
		return region
	var removed := Defeat.disperse(state, terrain, heroine, region["region"])
	if removed != OK:
		return {"error": removed}
	var death := Lifecycle.resolve_death(state, terrain, state.persons[SUN_SHANGXIANG])
	if death["error"] != OK:
		return death
	var response := Dialogue.prepare(state, HANJIN, [[0x346e, SUN_QUAN]])
	if response["error"] != OK:
		return response
	duel["events"].append(ambush)
	duel["events"].append({"type": "actor_removal", "army": heroine.id})
	duel["events"].append_array(response["events"])
	History.adjust_morale(History.realm_military(state, state.player_force), 100)
	state.xiangyang_sun_shangxiang_fell = true
	return duel


static func building_entered(state: GameState, location: int, force: int) -> Dictionary:
	var sun := History.realm(state, force)
	if location != HANCHANG or sun == null or sun.ruler != SUN_QUAN or not state.hefei_lamp_seen or state.xiangyang_jade_seen:
		return {"error": OK, "events": []}
	var scene := Dialogue.prepare(state, HANCHANG, [[0x344f, REPORTER, -1], [0x0616], [0x3450, SUN_QUAN],
		[0x3451, GUAN_LU, -1], [0x3452, REPORTER, -1], [0x3453, GUAN_LU, -1], [0x3454, SUN_QUAN]])
	if scene["error"] == OK:
		var report: Dictionary = scene["events"][0]
		report["messages"][1]["still_id"] = 155
		report["xiangyang_jade"] = true
		state.xiangyang_jade_seen = true
	return scene


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374c, GUAN_LU, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		lines = [[0x375d], [0x3473, SUN_QUAN], [0x3474, LU_MENG], [0x3475]]
		if state.xiangyang_sun_shangxiang_fell:
			lines = [[0x375d], [0x346f, SUN_QUAN], [0x3470, LU_SU], [0x3471, SUN_QUAN], [0x3472]]
	var result := Dialogue.prepare(state, XIANGYANG, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if outcome == GameState.Outcome.VICTORY:
			messages[0]["still_id"] = 284
			messages.back()["still_id"] = 286
		else:
			messages[1]["still_id"] = 290
	return result


static func next_route(state: GameState) -> int:
	return 16 if state.xiangyang_sun_shangxiang_fell else 17
