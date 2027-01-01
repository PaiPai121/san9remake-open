extends RefCounted
## Assign cities, troops and supplies to a subordinate military governor.

enum Policy { DELEGATE, DEVELOP, CONQUER_REALM, CONQUER_SITE }

const Commander = preload("res://core/rules/city_commander.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const ArmyDefinitions = preload("res://core/data/army_definitions.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const TurnOrder = preload("res://core/sim/turn_order.gd")


static func corps_ids(state: GameState, parent: int) -> Array[int]:
	var ids: Array[int] = []
	for force: GameState.Force in state.forces.values():
		if force.id != parent and force.parent_force == parent:
			ids.append(force.id)
	return ids


static func city_choices(state: GameState, parent: int, corps_id := -1) -> Array[int]:
	var headquarters: GameState.Person = state.persons[state.forces[parent].ruler]
	var ids: Array[int] = []
	for city: GameState.City in state.cities.values():
		if city.military_status != 0 and city.id != headquarters.location and city.owner in [parent, corps_id] and city.owner >= 0:
			ids.append(city.id)
	return ids


static func governors(state: GameState, parent: int, corps_id: int, selected: Array[int]) -> Array[int]:
	var people: Array[int] = []
	var headquarters: int = state.persons[state.forces[parent].ruler].location
	for site: RefCounted in state.cities.values() + state.facilities.values():
		var city: int = site.id if site is GameState.City else site.city
		var id: int = site.id if site is GameState.City else site.id + 50
		if city not in selected or id == headquarters or city == headquarters or site.owner not in [parent, corps_id] or site.owner < 0:
			continue
		for officer: int in site.officers:
			if state.persons[officer].status in [1, 2, 3]:
				people.append(officer)
	if people.size() > 1:
		var definitions := ArmyDefinitions.new(state.scenario_id)
		people.sort_custom(func(a: int, b: int) -> bool:
			return definitions.commander_priority(state.persons[a]) > definitions.commander_priority(state.persons[b]))
	return people


static func available(state: GameState, parent: int) -> bool:
	if state.head_mode == 9 or not state.forces.has(parent):
		return false
	var assigned := corps_ids(state, parent)
	return not assigned.is_empty() or not governors(state, parent, -1, city_choices(state, parent)).is_empty()


static func available_supplies(state: GameState, parent: int, corps_id := -1) -> Vector2i:
	var court: GameState.Force = state.forces[parent]
	var prior: GameState.Force = state.forces.get(corps_id)
	return Vector2i(court.funds + (prior.funds if prior != null else 0), court.food + (prior.food if prior != null else 0))


## Gold follows officers; grain follows soldiers including the wounded.
static func suggested_supplies(stores: Vector2i, delegated: Vector2i, combined: Vector2i) -> Vector2i:
	return Vector2i(stores.x * delegated.x / combined.x if combined.x > 0 else 0,
		stores.y * delegated.y / combined.y if combined.y > 0 else 0)


static func district_totals(state: GameState, parent: int, corps_id: int, selected: Array[int]) -> Array[Vector2i]:
	var delegated := Vector2i.ZERO
	var combined := Vector2i.ZERO
	for military: RefCounted in state.cities.values() + state.facilities.values() + state.armies.values():
		if military.owner < 0 or military.owner not in [parent, corps_id] or military.military_status == 0:
			continue
		var city: int
		if military is GameState.City:
			city = military.id
		elif military is GameState.Facility:
			city = military.city
		else:
			var home := state.building(military.service_site())
			city = home.city if home is GameState.Facility else (home.id if home != null else military.source_city)
		var holdings := Vector2i(military.officers.size(), military.soldiers + military.secondary_soldiers)
		combined += holdings
		if city in selected:
			delegated += holdings
	return [delegated, combined]


static func can_target_realm(state: GameState, parent: int, target: int) -> bool:
	var enemy: GameState.Force = state.forces.get(target)
	if enemy == null or enemy.parent_force != target or parent == target:
		return false
	var court: GameState.Force = state.forces[parent]
	if court.relation_link == target or enemy.relation_link == parent:
		return false
	var both_in_coalition := (court.relation_flags & 0x30) != 0 and (enemy.relation_flags & 0x30) != 0
	return not both_in_coalition and court.relations[target] < 60


static func can_target_site(state: GameState, parent: int, target: int) -> bool:
	var site := state.building(target)
	if site == null or site.military_status == 0 or site.under_construction or BuildingTypes.BUILDING_CLASSES[site.building_type] >= 7:
		return false
	var owner: GameState.Force = state.forces.get(site.owner)
	return owner != null and can_target_realm(state, parent, owner.parent_force)


static func prepare(state: GameState, corps_id: int, selected: Array[int], governor: int, policy: int,
		target: int, supplies: Vector2i, dissolve := false, automatic_parent := -1) -> Dictionary:
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var result := apply_to_candidate(candidate, corps_id, selected, governor, policy, target, supplies, dissolve, automatic_parent)
	if result["error"] != OK:
		return result
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "buildings": result["buildings"],
		"corps": result["corps"], "governor": result["governor"]}


## AI already owns an isolated command batch. Discard that batch on error.
static func apply_to_candidate(state: GameState, corps_id: int, selected: Array[int], governor: int, policy: int,
		target: int, supplies: Vector2i, dissolve := false, automatic_parent := -1) -> Dictionary:
	if not state.is_command_phase():
		return {"error": ERR_BUSY}
	var parent := state.player_force if automatic_parent < 0 else automatic_parent
	var active := corps_ids(state, parent)
	if (dissolve and corps_id < 0) or (corps_id >= 0 and corps_id not in active):
		return {"error": ERR_INVALID_PARAMETER}
	if not dissolve:
		var allowed := city_choices(state, parent, corps_id)
		if selected.is_empty() or not selected.all(func(id: int) -> bool: return id in allowed):
			return {"error": ERR_INVALID_PARAMETER}
		if governor not in governors(state, parent, corps_id, selected) or policy not in range(4):
			return {"error": ERR_INVALID_PARAMETER}
		if policy == Policy.CONQUER_REALM and not can_target_realm(state, parent, target):
			return {"error": ERR_INVALID_PARAMETER}
		if policy == Policy.CONQUER_SITE and not can_target_site(state, parent, target):
			return {"error": ERR_INVALID_PARAMETER}
		var stores := available_supplies(state, parent, corps_id)
		if supplies != supplies.clamp(Vector2i.ZERO, stores.min(Vector2i(1000000, 1000000))):
			return {"error": ERR_INVALID_PARAMETER}
	var court: GameState.Force = state.forces[parent]
	var corps: GameState.Force = state.forces.get(corps_id)
	if corps == null:
		if active.size() >= 7:
			return {"error": ERR_UNAVAILABLE}
		corps_id = _available_slot(state)
		if corps_id < 0:
			return {"error": ERR_UNAVAILABLE}
		corps = GameState.Force.new()
		corps.id = corps_id
		corps.parent_force = parent
		corps.color = court.color
		corps.emblem = court.emblem
		corps.rank = -1
		corps.relation_link = -1
		corps.relations = court.relations.duplicate()
		corps.ai_orders_enabled = true
		corps.ai_efficiency_reduced = court.ai_efficiency_reduced
		state.forces[corps_id] = corps
	var previous_governor := corps.ruler
	var buildings: Array[int]
	if dissolve:
		buildings = dissolve(state, corps)
	else:
		buildings = _assign_holdings(state, parent, corps_id, selected)
		var stores := available_supplies(state, parent, corps_id)
		court.funds = mini(1000000, stores.x - supplies.x)
		court.food = mini(1000000, stores.y - supplies.y)
		if active.has(corps_id) and previous_governor != governor and state.persons[previous_governor].status == 1:
			state.persons[previous_governor].status = 3
		corps.ruler = governor
		state.persons[governor].status = 1
		corps.corps_policy = policy
		corps.corps_target_force = target if policy == Policy.CONQUER_REALM else -1
		corps.corps_target_site = target if policy == Policy.CONQUER_SITE else -1
		corps.funds = supplies.x
		corps.food = supplies.y
		corps.reputation = court.reputation
	for id: int in buildings:
		Commander.select(state, state.building(id))
	court.reputation = Reputation.calculate(state, parent)
	if automatic_parent < 0:
		state.command_force_order = TurnOrder.for_campaign(state)
	elif not dissolve and not state.command_force_order.has(corps_id):
		state.command_force_order.append(corps_id)
	return {"error": OK, "buildings": buildings,
		"corps": corps_id, "governor": previous_governor if dissolve else governor}


## A military governor who loses the last city returns the remaining command to the court.
static func withdraw_before_city_loss(state: GameState, location: int) -> Array[int]:
	var site := state.building(location)
	var corps: GameState.Force = state.forces.get(site.owner) if site != null else null
	if not site is GameState.City or corps == null or corps.parent_force == corps.id:
		return []
	for city: GameState.City in state.cities.values():
		if city.owner == corps.id and city.id != location and city.military_status != 0:
			return []
	return dissolve(state, corps)


static func dissolve_officer_corps(state: GameState, officer: GameState.Person) -> Array[int]:
	var corps: GameState.Force = state.forces[state.person_force(officer.id)]
	if corps.id != corps.parent_force:
		return dissolve(state, corps)
	return []


## A ruler who moves into a subordinate district takes command of the destination and its attached troops.
static func reassign_ruler_destination(state: GameState, station: RefCounted, location: int,
		district: GameState.Force, court: GameState.Force) -> Array[int]:
	station.owner = court.id
	for unit: GameState.Army in state.armies.values():
		if unit.owner == district.id and unit.service_site() == location:
			unit.owner = court.id
	var changed: Array[int] = [location]
	changed.append_array(repair_departed_governor(state, district))
	Commander.select(state, station)
	court.reputation = Reputation.calculate(state, court.id)
	return changed


static func repair_departed_governor(state: GameState, district: GameState.Force) -> Array[int]:
	if district.id == district.parent_force:
		return []
	var cities := state.cities.values().filter(func(city: GameState.City) -> bool: return city.owner == district.id and city.military_status != 0)
	if cities.is_empty():
		return dissolve(state, district)
	if state.person_force(district.ruler) == district.id:
		return []
	var remaining: Array[int] = []
	for officer: GameState.Person in state.persons.values():
		if officer.status in [1, 2, 3] and state.person_force(officer.id) == district.id:
			remaining.append(officer.id)
	var replacement := Commander.best_officer(state, remaining)
	if replacement < 0:
		return dissolve(state, district)
	var previous: GameState.Person = state.persons[district.ruler]
	if previous.status == 1:
		previous.status = 3
	var officer: GameState.Person = state.persons[replacement]
	district.ruler = officer.id
	officer.status = 1
	var seat := state.building(officer.location)
	if seat != null:
		Commander.make_commander(state, seat, officer.id)
	return []


static func dissolve(state: GameState, corps: GameState.Force) -> Array[int]:
	var parent := corps.parent_force
	var changed := _assign_holdings(state, parent, corps.id, [])
	var court: GameState.Force = state.forces[parent]
	court.funds = mini(1000000, court.funds + corps.funds)
	court.food = mini(1000000, court.food + corps.food)
	if state.persons[corps.ruler].status == 1:
		state.persons[corps.ruler].status = 3
	for force: GameState.Force in state.forces.values():
		if force.ai_rival_force == corps.id:
			force.ai_rival_force = parent if force.id != parent else -1
	state.command_force_order.erase(corps.id)
	state.forces.erase(corps.id)
	return changed


static func _available_slot(state: GameState) -> int:
	var source: Array = CampaignLoader.region_reference(state.scenario_id)["forces"]
	for id in source.size():
		if not source[id]["valid"] and not state.forces.has(id):
			return id
	return -1


static func _assign_holdings(state: GameState, parent: int, corps: int, selected: Array[int]) -> Array[int]:
	var changed: Array[int] = []
	for id in 250:
		var site := state.building(id)
		if site == null or site.owner not in [parent, corps] or site.military_status == 0:
			continue
		var district: int = id if id < 50 else site.city
		var owner := corps if district in selected else parent
		if site.owner != owner:
			site.owner = owner
			changed.append(id)
	for party: GameState.Army in state.armies.values():
		if party.owner not in [parent, corps]:
			continue
		var home := state.building(party.service_site())
		if home != null and home.owner in [parent, corps]:
			party.owner = home.owner
		elif party.owner == corps and selected.is_empty():
			party.owner = parent
	for officer: GameState.Person in state.persons.values():
		if officer.prisoner_force == corps and selected.is_empty():
			officer.prisoner_force = parent
	return changed
