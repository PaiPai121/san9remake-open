extends RefCounted
## Free officers periodically change their location using the original
## directed city graph and the valid buildings in each adjacent city.

const Commander = preload("res://core/rules/city_commander.gd")
const Compatibility = preload("res://core/rules/patrol.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const Definitions = preload("res://core/data/army_definitions.gd")


static func release(state: GameState, person: GameState.Person, origin: int) -> Error:
	var graph := CampaignLoader.region_reference(state.scenario_id)
	var home := person.home_site if person.home_site >= 0 else origin
	if home not in range(250):
		return ERR_INVALID_PARAMETER
	var city := state.district_city(home, graph["buildings"][home]["parent_city"])
	if city < 0:
		return ERR_UNAVAILABLE
	var sites := possible_locations(state, graph, city)
	if sites.is_empty():
		return ERR_UNAVAILABLE
	var definitions := Definitions.new(state.scenario_id)
	definitions.remove_rank(person)
	person.status = 5
	person.prisoner_force = -1
	person.acted = false
	_move(state, person, sites[state.rng.randi_range(0, sites.size() - 1)])
	return OK


static func wander(state: GameState) -> void:
	var graph := CampaignLoader.region_reference(state.scenario_id)
	var ids := state.persons.keys()
	ids.sort()
	for id: int in ids:
		var person: GameState.Person = state.persons[id]
		if person.status != 5 or state.rng.randi_range(0, 99) >= 50:
			continue
		var current := person.home_site if person.home_site >= 0 else person.location
		if current < 0 or current >= graph["buildings"].size():
			continue
		var city: int = state.district_city(current, graph["buildings"][current]["parent_city"])
		if city < 0:
			continue
		var locations := possible_locations(state, graph, city)
		if locations.is_empty():
			continue
		_move(state, person, locations[state.rng.randi_range(0, locations.size() - 1)])


## Visiting free officers with high affinity may offer to serve the local force.
static func offer_service(state: GameState) -> Dictionary:
	var events: Array[Dictionary] = []
	var ids := state.persons.keys()
	ids.sort()
	for id: int in ids:
		var person: GameState.Person = state.persons[id]
		if person.status != 5 or person.location < 0 or person.location >= 250:
			continue
		var building := _building(state, person.location)
		if building == null or building.military_status == 0 or (building.military_flags & 1) == 0:
			continue
		var category: int = BuildingTypes.BUILDING_CLASSES[building.building_type]
		if category > 6 or category == 1 or not state.forces.has(building.owner):
			continue
		var owner: GameState.Force = state.forces[building.owner]
		var root: GameState.Force = state.forces[owner.parent_force]
		var affinity: int = person.force_affinity[owner.parent_force]
		if affinity <= 49 or not owner.ai_orders_enabled or building.commander < 0:
			continue
		var commander: GameState.Person = state.persons[building.commander]
		var distance: int = Compatibility.compatibility_distance(person.compatibility, commander.compatibility)
		if state.rng.randi_range(0, 99) >= root.reputation / 25 - distance * 2 - 20 + affinity:
			continue
		if owner.id == state.player_force or (owner.relation_flags & 1) != 0:
			events.append({"type": "officer_audience", "officer": id, "commander": commander.id, "force": root.id, "site": person.location, "square": building.cell})
			continue
		var ruler: GameState.Person = state.persons[root.ruler]
		var ruler_distance: int = Compatibility.compatibility_distance(person.compatibility, ruler.compatibility)
		answer_audience(state, person.id, commander.id, root.id, state.rng.randi_range(0, 99) < 100 - roundi(sqrt(ruler_distance)))
	return {"error": OK, "events": events}


static func answer_audience(state: GameState, officer_id: int, commander_id: int, root_id: int, accept: bool) -> void:
	var person: GameState.Person = state.persons[officer_id]
	var site := _building(state, person.location)
	if accept:
		var commander: GameState.Person = state.persons[commander_id]
		var distance := Compatibility.compatibility_distance(person.compatibility, commander.compatibility)
		person.status = 3
		person.force_affinity[root_id] = 75 + maxi(0, 50 - distance) / 2
		site.officers.append(officer_id)
		Commander.select(state, site)
	else:
		person.force_affinity[root_id] = 45
		var adjacent: Array = CampaignLoader.region_reference(state.scenario_id)["graph"][person.location]
		if not adjacent.is_empty():
			_move(state, person, int(adjacent[state.rng.randi_range(0, adjacent.size() - 1)]))


static func possible_locations(state: GameState, graph: Dictionary, city: int) -> Array[int]:
	var locations: Array[int] = []
	var buildings: Array = graph["buildings"]
	for value: Variant in graph["city_graph"][city]:
		var neighbor := int(value)
		var live: GameState.City = state.cities.get(neighbor)
		if live != null and live.military_status == 0:
			continue
		var owner: int = live.owner if live != null else int(buildings[neighbor]["owner"])
		if not _accepts_free_officers(state, graph["forces"], owner):
			continue
		for id in buildings.size():
			if state.district_city(id, buildings[id]["parent_city"]) != neighbor:
				continue
			var building := _building(state, id)
			var valid: bool = building.military_status != 0 if building != null else bool(buildings[id]["valid"])
			if valid:
				locations.append(id)
	return locations


static func _building(state: GameState, id: int) -> RefCounted:
	return state.cities.get(id) if id < 50 else state.facilities.get(id - 50)


static func _move(state: GameState, person: GameState.Person, location: int) -> void:
	person.location = location
	person.home_site = -1
	person.service_year_offset = state.year - 130
	person.formation_position = 9
	person.timer_days = 0


static func _accepts_free_officers(state: GameState, forces: Array, owner: int) -> bool:
	for hop in 3:
		if owner < 0 or not bool(forces[owner]["valid"]):
			return true
		var force: GameState.Force = state.forces.get(owner)
		owner = force.parent_force if force != null else int(forces[owner]["parent"])
	if owner < 0 or not bool(forces[owner]["valid"]):
		return true
	var property: GameState.Force = state.forces.get(owner)
	return property.ai_orders_enabled if property != null else bool(forces[owner]["ordinary"])
