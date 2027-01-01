extends RefCounted
## Single-officer missions to encourage or reinforce a field unit.

const Travel := preload("res://core/commands/personnel_return.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const Power := preload("res://core/rules/weapon_tactics.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const ENCOURAGE := 27
const REINFORCE := 28
const TROOPS := 3000


static func player_targets(state: GameState, terrain: RefCounted, city: RefCounted, order: int) -> Array[int]:
	var targets: Array[int] = []
	var region := CampaignLoader.region_reference(state.scenario_id)
	var adjacent: Array[int] = []
	adjacent.assign(region["city_graph"][city.district_id])
	for id: int in state.armies:
		var unit := target(state, city.owner, id)
		if unit == null or (order == ENCOURAGE and unit.morale >= 100 and unit.military_status in [1, 8]):
			continue
		var cell := unit.position / 5
		var location: int = terrain.region_location(cell.y * terrain.width + cell.x)
		if location == -1:
			continue
		var district := state.district_city(location, region["buildings"][location]["parent_city"])
		if district == city.district_id or district in adjacent:
			targets.append(id)
	targets.sort()
	return targets


static func envoys(state: GameState, city: RefCounted, order: int) -> Array[int]:
	var people: Array[int] = []
	if not Travel.can_depart(city) or (order == REINFORCE and city.soldiers < TROOPS):
		return people
	for id: int in city.officers:
		var officer: GameState.Person = state.persons[id]
		if not officer.acted and officer.status in [0, 1, 2, 3]:
			people.append(id)
	people.sort_custom(func(a: int, b: int) -> bool: return _envoy_priority(state.persons[a], order) > _envoy_priority(state.persons[b], order))
	return people


static func _envoy_priority(officer: GameState.Person, order: int) -> int:
	if order == REINFORCE:
		return officer.effective_leadership
	return officer.effective_intelligence * 256 + int(officer.skill_levels[28] == 2)


static func target(state: GameState, owner_id: int, target_id: int) -> GameState.Army:
	var unit: GameState.Army = state.armies.get(target_id)
	if unit == null or unit.military_status == 0 or (unit.military_flags & 10) != 8:
		return null
	if state.forces[owner_id].ruler != state.forces[unit.owner].ruler:
		return null
	return unit


static func capacity(state: GameState, unit: GameState.Army) -> int:
	return Definitions.new(state.scenario_id).soldier_limit(state.persons[unit.officers[0]], state.forces[unit.owner])


static func start(state: GameState, terrain: RefCounted, actor: GameState.Person, target_id: int, order: int) -> Dictionary:
	var origin_id := actor.location
	var origin := state.building(origin_id)
	if not Travel.can_depart(origin) or (order == REINFORCE and origin.soldiers < TROOPS) or actor.acted or actor.id not in origin.officers:
		return {"error": ERR_INVALID_PARAMETER}
	var receiver := target(state, origin.owner, target_id)
	if receiver == null:
		return {"error": ERR_INVALID_PARAMETER}
	var center: Vector2i = terrain.building_rect(state, origin_id).get_center()
	var days := Travel.days_between(center, receiver.position)
	var party := Travel.dispatch(state, origin_id, actor, order, center, days)
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No slot is available for the officer's field mission"}
	if order == REINFORCE:
		origin.soldiers -= TROOPS
		party.soldiers = TROOPS
		party.morale = origin.morale
	party.covert_target = target_id
	party.covert_roll = Travel.mission_roll(state, actor.id, target_id)
	return {"error": OK, "events": [{"type": "field_support_sent", "order": order, "party": party.id, "person": actor.id, "target": target_id}]}


static func advance(state: GameState, party: GameState.Army) -> void:
	var receiver := target(state, party.owner, party.covert_target)
	if receiver == null:
		party.personnel_days = 0
		return
	var goal := receiver.position
	party.position = Vector2i(Vector2(party.position).move_toward(Vector2(goal), 30.0).round())
	party.personnel_days = Travel.days_between(party.position, goal)


static func resolve(state: GameState, party: GameState.Army, actor: GameState.Person) -> Array[Dictionary]:
	var receiver := target(state, party.owner, party.covert_target)
	if receiver == null:
		return []
	if party.order_type == ENCOURAGE:
		return _encourage(state, party, actor, receiver)
	var before: int = receiver.soldiers
	var space := capacity(state, receiver) - before
	if space <= 0:
		return []
	var success := party.covert_roll < chance(actor, REINFORCE)
	var troops := party.soldiers if success else Power.ability_power(actor.effective_leadership) * party.soldiers / 200
	if before + troops > 0:
		receiver.morale = (receiver.morale * before + party.morale * troops) / (before + troops)
	var added := mini(space, troops)
	receiver.soldiers += added
	party.soldiers = 0
	var recovered := success and receiver.military_status not in [1, 8]
	if recovered:
		receiver.military_status = 1
		receiver.status_days = 0
	if state.forces[party.owner].parent_force == state.player_force:
		return Feedback.field_support_result(state, actor, receiver, true, success, party.position / 5, added, recovered)
	return [Feedback.ai_field_reinforcements(state, receiver, party.position / 5, recovered)]


static func chance(actor: GameState.Person, order: int) -> int:
	if order == REINFORCE:
		return (actor.effective_leadership - 30) * 5 / 4
	return (actor.effective_intelligence - 30) / 2 + (20 if actor.skill_levels[28] == 2 else 0)


static func _encourage(state: GameState, party: GameState.Army, actor: GameState.Person, receiver: GameState.Army) -> Array[Dictionary]:
	if receiver.military_status == 8:
		return []
	if party.covert_roll >= chance(actor, ENCOURAGE):
		receiver.morale = maxi(1, receiver.morale - state.rng.randi_range(1, 5))
		if state.forces[party.owner].parent_force == state.player_force:
			return Feedback.field_support_result(state, actor, receiver, false, false, party.position / 5)
		return []
	receiver.military_status = 8
	receiver.status_days = state.persons[receiver.officers[0]].effective_leadership / 10 + 3
	receiver.morale = mini(100, receiver.morale + 20)
	for id: int in receiver.officers:
		state.persons[id].timer_days = 0
	if state.forces[party.owner].parent_force == state.player_force:
		return Feedback.field_support_result(state, actor, receiver, false, true, party.position / 5)
	return [Feedback.ai_field_encouragement(state, receiver)]
