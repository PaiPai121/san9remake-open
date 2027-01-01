extends RefCounted
## 興師雪恨, the first stage of the Cao family story.

const Dialogue = preload("res://core/sim/scripted_dialogue.gd")
const Launch = preload("res://core/commands/army_launch.gd")
const Orders = preload("res://core/commands/army_order.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const BEIPING := 1
const XIAPI := 11
const CHENLIU := 10
const XIAOPEI := 12
const DONGWU := 79
const QIAOXIAN := 91
const PUYANG := 9
const CAO_CAO := 326
const TAO_QIAN := 471
const GUO_JIA := 60
const YU_JI := 678
const REPORTER := 695
const MESSENGER := 244
const XIAHOU_DUN := 82
const LU_MIRROR := 96
const RELIEF_OFFICERS: Array[int] = [621, 95, 416, 376, 117]
const START := Vector3i(193, 7, 1)
const DEADLINE := 194 * 360
const GUIDE_MESSAGE := 0x371b


static func applies(state: GameState) -> bool:
	return state.campaign_id == "trial_01"


static func introduction_pending(state: GameState) -> bool:
	return applies(state) and not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var cao := state.person_force(CAO_CAO)
	var tao := state.person_force(TAO_QIAN)
	return Dialogue.prepare(state, XIAPI, [[0x327d, CAO_CAO, cao], [0x327e, TAO_QIAN, tao],
		[0x327f, CAO_CAO, cao], [0x3280, TAO_QIAN, tao]])


static func settle(state: GameState) -> GameState.Outcome:
	var cao := _active_force(state, CAO_CAO)
	if cao < 0:
		return GameState.Outcome.DEFEAT
	var owner: GameState.Force = state.forces.get(state.cities[CHENLIU].owner)
	if owner != null and owner.parent_force == cao and _active_force(state, TAO_QIAN) < 0:
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func building_entered(state: GameState, location: int, force_id: int) -> Dictionary:
	if not applies(state) or state.xuzhou_mirror_seen or location != QIAOXIAN:
		return {"error": OK, "events": []}
	var cao := _active_force(state, CAO_CAO)
	var force: GameState.Force = state.forces.get(force_id)
	if force == null or force.parent_force != cao:
		return {"error": OK, "events": []}
	var result := Dialogue.prepare(state, QIAOXIAN, [[0x3281, REPORTER, -1], [0x3282, CAO_CAO, cao],
		[0x3283, YU_JI, -1], [0x3284, REPORTER, -1], [0x3285, YU_JI, -1], [0x3286, CAO_CAO, cao]])
	if result["error"] == OK:
		var event: Dictionary = result["events"][0]
		Dialogue.insert_treasure(result, state, 2, LU_MIRROR, 168)
		event["xuzhou_mirror"] = true
		state.xuzhou_mirror_seen = true
	return result


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var reinforcement := reinforce(state, terrain)
	if reinforcement["error"] != OK or not reinforcement["events"].is_empty():
		return reinforcement
	return truce_offer(state)


static func reinforce(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if state.xuzhou_reinforcements_arrived:
		return idle
	var cao := _active_force(state, CAO_CAO)
	var captured: GameState.Force = state.forces.get(state.cities[XIAOPEI].owner)
	if captured == null or captured.parent_force != cao or state.building(DONGWU).military_status == 0:
		return idle
	var beiping: GameState.City = state.cities[BEIPING]
	var liu := _active_force(state, RELIEF_OFFICERS[0])
	var source: GameState.Force = state.forces.get(beiping.owner)
	if source == null or source.parent_force != liu or beiping.military_status in [0, 6] or beiping.soldiers < 20000:
		return idle
	if not RELIEF_OFFICERS.all(func(id: int) -> bool: return id in beiping.officers):
		return idle
	var relief := Dialogue.prepare(state, DONGWU,
		[[0x3287, REPORTER, -1], [0x3288, 621, liu], [0x3289, CAO_CAO, cao],
		[0x328a, 95, liu], [0x328b, 416, liu], [0x328c, 376, liu], [0x328d, CAO_CAO, cao],
		[0x328e, TAO_QIAN, _active_force(state, TAO_QIAN)]])
	if relief["error"] != OK:
		return relief
	var launched := Launch.launch(state, BEIPING, RELIEF_OFFICERS, 20000, 4, false, false, 20)
	if launched["error"] != OK:
		return launched
	var army: GameState.Army = state.armies[launched["army"]]
	army.position = terrain.building_rect(state, DONGWU).get_center()
	army.military_flags |= 0x10000
	var ordered := Orders.assign_city_attack(state, army.id, XIAOPEI, terrain)
	if ordered != OK:
		return {"error": ordered}
	var tao := _active_force(state, TAO_QIAN)
	for unit: GameState.Army in state.armies.values():
		var order := 52 if unit.military_status in [4, 7] else unit.order_type
		if unit.military_status != 0 and order in range(38, 53):
			_raise_morale(state, unit, cao, tao)
	for site: RefCounted in state.cities.values() + state.facilities.values():
		if site.military_status != 0 and not site.under_construction and BuildingTypes.is_garrison_type(site.building_type):
			_raise_morale(state, site, cao, tao)
	state.xuzhou_reinforcements_arrived = true
	return relief


static func _raise_morale(state: GameState, military: RefCounted, cao: int, tao: int) -> void:
	var owner: GameState.Force = state.forces.get(military.owner)
	if owner != null and owner.parent_force in [cao, tao]:
		military.morale = mini(100, military.morale + 20)


static func truce_offer(state: GameState) -> Dictionary:
	if not state.xuzhou_reinforcements_arrived or state.xuzhou_truce_offered:
		return {"error": OK, "events": []}
	var cao := _active_force(state, CAO_CAO)
	var xiapi: Vector2i = state.cities[XIAPI].cell
	var at_xiapi := false
	for unit: GameState.Army in state.armies.values():
		var order := 52 if unit.military_status in [4, 7] else unit.order_type
		var owner: GameState.Force = state.forces.get(unit.owner)
		if unit.military_status != 0 and order in range(38, 53) and owner != null and owner.parent_force == cao:
			if roundi(Vector2((unit.position / 5) - xiapi).length()) <= 5:
				at_xiapi = true
				break
	if not at_xiapi:
		return {"error": OK, "events": []}
	var offer := Dialogue.prepare(state, XIAPI, [[0x328f, MESSENGER, -1], [0x3290, CAO_CAO, cao], [0x3291]])
	if offer["error"] == OK:
		var event: Dictionary = offer["events"][0]
		var question: Dictionary = event["messages"].pop_back()
		event["xuzhou_truce"] = question["text"]
		state.xuzhou_truce_offered = true
	return offer


static func truce_reply(state: GameState, accept: bool) -> Dictionary:
	var cao := _active_force(state, CAO_CAO)
	var lines := [[0x3293, CAO_CAO, cao], [0x3294, TAO_QIAN, _active_force(state, TAO_QIAN)]] if accept else [[0x3292, CAO_CAO, cao]]
	return Dialogue.prepare(state, XIAPI, lines)


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	match outcome:
		GameState.Outcome.VICTORY:
			var lines := [[0x377c], [0x3295, CAO_CAO], [0x3296, XIAHOU_DUN], [0x3297]] if state.xuzhou_truce_accepted else \
				[[0x3754], [0x3298, CAO_CAO], [0x3299, GUO_JIA], [0x329a, CAO_CAO],
				[0x329b, GUO_JIA], [0x329c, CAO_CAO], [0x329d]]
			var result := Dialogue.prepare(state, XIAPI, lines)
			if result["error"] == OK:
				result["events"][0]["messages"][0]["still_id"] = 284
				if state.xuzhou_truce_accepted:
					result["events"][0]["messages"][2]["focus"] = PUYANG
			return result
		GameState.Outcome.DEFEAT, GameState.Outcome.TIME_LIMIT:
			var result := Dialogue.prepare(state, XIAPI, [[0x374b, YU_JI, -1], [0x3753]])
			if result["error"] == OK:
				result["events"][0]["messages"][1]["still_id"] = 290
			return result
	return {"error": ERR_INVALID_PARAMETER}


static func next_route(state: GameState) -> int:
	return 1 if state.xuzhou_truce_accepted else 0


static func _active_force(state: GameState, id: int) -> int:
	var person: GameState.Person = state.persons[id]
	if person.status not in [0, 1, 2, 3]:
		return -1
	var force: GameState.Force = state.forces.get(state.person_force(id))
	return force.parent_force if force != null else -1
