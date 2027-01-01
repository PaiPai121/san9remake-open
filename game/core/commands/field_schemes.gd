extends RefCounted
## Officer missions against an independent army: 偽報 and 擾亂.

const Travel = preload("res://core/commands/personnel_return.gd")
const Weapon = preload("res://core/rules/weapon_tactics.gd")
const Engagement = preload("res://core/sim/engagement.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Vision := preload("res://core/rules/companion_vision.gd")
const FALSE_REPORT := 25
const DISRUPTION := 26


static func player_targets(state: GameState, terrain: RefCounted, city: RefCounted, order: int) -> Array[int]:
	var targets: Array[int] = []
	var region := CampaignLoader.region_reference(state.scenario_id)
	var adjacent: Array = region["city_graph"][city.district_id]
	var sender: GameState.Force = state.forces[state.forces[city.owner].parent_force]
	var observers := Vision.observers(state)
	for army: GameState.Army in state.armies.values():
		if army.military_status == 0 or (army.military_flags & 10) != 8 or (order == DISRUPTION and army.formation == 27) \
				or not Vision.visible(state, army.id, observers):
			continue
		var holder: GameState.Force = state.forces[state.forces[army.owner].parent_force]
		if holder.ruler == sender.ruler or (holder.relation_flags & 4) != 0 or sender.relation_link == holder.id or holder.relation_link == sender.id:
			continue
		if (sender.relation_flags & 0x30) != 0 and (holder.relation_flags & 0x30) != 0:
			continue
		var cell := army.position / 5
		var location: int = terrain.region_location(cell.y * terrain.width + cell.x)
		if location < 0:
			continue
		var district: int = state.district_city(location, region["buildings"][location]["parent_city"])
		if district == city.district_id or district in adjacent:
			targets.append(army.id)
	targets.sort()
	return targets


static func envoys(state: GameState, city: RefCounted) -> Array[int]:
	var available: Array[int] = []
	if state.head_mode == 9 or not Travel.can_depart(city):
		return available
	for id: int in city.officers:
		if not state.persons[id].acted:
			available.append(id)
	available.sort_custom(func(a: int, b: int) -> bool: return state.persons[a].effective_intelligence > state.persons[b].effective_intelligence)
	return available


static func defense_score(state: GameState, target: GameState.Army, order: int) -> int:
	if order == DISRUPTION:
		return state.persons[target.officers[0]].effective_leadership
	var intelligence := 0
	for id: int in target.officers:
		intelligence = maxi(intelligence, state.persons[id].effective_intelligence)
	return intelligence


static func chance(state: GameState, actor: GameState.Person, target: GameState.Army, order: int) -> int:
	if target.military_status != 1 and not (order == FALSE_REPORT and target.military_status == 5):
		return 0
	var defense := 0
	for id: int in target.officers:
		var person: GameState.Person = state.persons[id]
		if person.default_tactic == 22:
			return 0
		defense = maxi(defense, person.effective_intelligence if order == FALSE_REPORT else person.effective_leadership)
	var cap := 35 if order == FALSE_REPORT else 30
	var divisor := 2 if target.formation == 7 else 1
	return mini(cap, maxi(0, actor.effective_intelligence - defense + 10) * 3 / 4) / divisor


static func start(state: GameState, terrain: RefCounted, actor: GameState.Person, target: GameState.Army, order: int) -> Dictionary:
	var source := state.building(actor.location)
	if not Travel.can_depart(source) or actor.acted or actor.id not in source.officers:
		return {"error": ERR_INVALID_PARAMETER}
	var origin: Vector2i = terrain.building_rect(state, actor.location).get_center()
	var days := Travel.days_between(origin, target.position)
	var party := Travel.dispatch(state, actor.location, actor, order, origin, days)
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No personnel slot is available"}
	party.covert_target = target.id
	party.covert_roll = Travel.mission_roll(state, actor.id, target.id - 250)
	return {"error": OK, "events": [{"type": "covert_mission", "order": order, "party": party.id, "person": actor.id, "target": target.id}]}


static func advance(state: GameState, party: GameState.Army) -> void:
	var target: GameState.Army = state.armies.get(party.covert_target)
	if target == null or (target.military_flags & 10) != 8:
		party.personnel_days = 0
		return
	party.position = Vector2i(Vector2(party.position).move_toward(Vector2(target.position), 30.0).round())
	party.personnel_days = Travel.days_between(party.position, target.position)


static func resolve(state: GameState, terrain: RefCounted, party: GameState.Army, actor: GameState.Person) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var target: GameState.Army = state.armies.get(party.covert_target)
	if target == null or target.military_status == 0 or (target.military_flags & 10) != 8:
		return events
	var attacker: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var defender: GameState.Force = state.forces[state.forces[target.owner].parent_force]
	if attacker.id == defender.id:
		return events
	var false_report := party.order_type == FALSE_REPORT
	var probability := chance(state, actor, target, party.order_type)
	if probability > party.covert_roll:
		var plan := Engagement.prepare_clear(state, terrain, target.id)
		Engagement.apply(state, plan)
		target.combat_target = -1
		target.military_status = 4 if false_report else 5
		var duration := state.rng.randi_range(5, 7)
		var morale_loss := 0
		if false_report:
			target.waypoint = -1
		else:
			var intelligence := 0
			for id: int in target.officers:
				intelligence = maxi(intelligence, state.persons[id].effective_intelligence)
			duration = 20 - roundi(sqrt(Weapon.ability_power(intelligence)))
			morale_loss = mini(target.morale - 1, state.rng.randi_range(1, 3))
			target.morale -= morale_loss
		target.status_days = maxi(target.status_days, duration)
		events.append_array(Feedback.field_scheme(state, actor, target, attacker.id, party.order_type, true, morale_loss))
	elif probability > 0:
		events.append_array(Feedback.field_scheme(state, actor, target, attacker.id, party.order_type, false, 0))
	return events
