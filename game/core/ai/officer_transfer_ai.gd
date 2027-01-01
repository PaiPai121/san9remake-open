extends RefCounted
## Balance officer staffing between owned garrisons before other strategy orders.

const Frontier = preload("res://core/ai/frontier.gd")
const Travel = preload("res://core/commands/personnel_return.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")


static func staffing_targets(state: GameState, force_id: int) -> Dictionary:
	var source := CampaignLoader.region_reference(state.scenario_id)
	for id: int in source["buildings"].size():
		if int(source["buildings"][id]["owner"]) == force_id and source["buildings"][id]["can_station_officers"] and state.building(id) == null:
			return {}
	# Include officers on active missions and at unfinished sites, even
	# though those locations cannot receive a transfer.
	var owned := {}
	var population := 0
	var troops := 0
	var sites := {}
	for city: GameState.City in state.cities.values():
		if city.owner == force_id and city.military_status != 0:
			owned[city.id] = true
			population += city.military_population
			troops += city.soldiers + city.secondary_soldiers
			if not city.under_construction:
				sites[city.id] = city
	for facility: GameState.Facility in state.facilities.values():
		if facility.owner == force_id and facility.military_status != 0:
			owned[50 + facility.id] = true
			troops += facility.soldiers + facility.secondary_soldiers
			if not facility.under_construction and BuildingTypes.is_garrison_type(facility.building_type):
				sites[50 + facility.id] = facility
	for unit: GameState.Army in state.armies.values():
		if unit.owner == force_id:
			if unit.military_status != 0:
				owned[unit.id] = true
			troops += unit.soldiers + unit.secondary_soldiers
	var people := 0
	for person: GameState.Person in state.persons.values():
		if person.status >= 0 and person.status <= 3 and owned.has(person.location):
			people += 1
	var total := maxi(1, population / 2 + troops)
	var targets := {}
	for id: int in sites:
		var site: RefCounted = sites[id]
		var weight: int = site.soldiers + site.secondary_soldiers
		var minimum := 0
		if site is GameState.City:
			weight += site.military_population / 2
			minimum = 2 if site.major_city else 1
		elif site.soldiers > 0 and Frontier.is_ordinary_frontline(state, force_id, id):
			minimum = 1
		targets[id] = maxi(minimum, weight * people / total)
	return targets


static func run_turn(state: GameState, terrain: RefCounted, force_id: int, staffing: Dictionary) -> Dictionary:
	if staffing.is_empty():
		return {"error": ERR_UNAVAILABLE, "reason": "Officer transfer requires the force's staffing demand"}
	var donors: Array[int] = []
	var receivers: Array[int] = []
	var balance := {}
	for id: int in staffing:
		var site := state.building(id)
		var difference := int(site.officers.size()) - int(staffing[id])
		balance[id] = difference
		if difference < 0:
			receivers.append(id)
		elif difference > 0 and site.military_status == 1 and (site.military_flags & 0x400000) == 0:
			donors.append(id)
	receivers.sort_custom(func(a: int, b: int) -> bool: return balance[a] < balance[b] if balance[a] != balance[b] else a < b)
	donors.sort_custom(func(a: int, b: int) -> bool: return balance[a] > balance[b] if balance[a] != balance[b] else a < b)
	var events: Array[Dictionary] = []
	var force: GameState.Force = state.forces[force_id]
	var definitions := Definitions.new(state.scenario_id)
	for receiver: int in receivers:
		var receiver_frontier := Frontier.shares_border_with_ordinary_territory(state, force_id, receiver)
		for donor: int in donors:
			var count := mini(10, mini(-int(balance[receiver]), int(balance[donor])))
			if count <= 0:
				continue
			var available: Array[int] = []
			for person_id: int in state.building(donor).officers:
				if not state.persons[person_id].acted:
					available.append(person_id)
			if available.is_empty():
				continue
			var donor_frontier := Frontier.shares_border_with_ordinary_territory(state, force_id, donor)
			available.sort_custom(func(a: int, b: int) -> bool:
				var first: GameState.Person = state.persons[a]
				var second: GameState.Person = state.persons[b]
				var first_score := _priority(first, force, definitions, receiver < 50, receiver_frontier)
				var second_score := _priority(second, force, definitions, receiver < 50, receiver_frontier)
				if first_score != second_score:
					return first_score > second_score if receiver_frontier else first_score < second_score
				if _abilities(first) != _abilities(second):
					return _abilities(first) < _abilities(second) if donor_frontier else _abilities(first) > _abilities(second)
				return a < b)
			var selected := available.slice(0, count)
			var moved := Travel.transfer(state, terrain, donor, receiver, selected)
			if moved["error"] != OK:
				return moved
			balance[donor] -= selected.size()
			balance[receiver] += selected.size()
			events.append(moved["event"])
	return {"error": OK, "events": events}


static func _priority(person: GameState.Person, force: GameState.Force, definitions: RefCounted, city: bool, frontier: bool) -> int:
	var position_limit: int = definitions.soldier_limit(person, force)
	if city != frontier:
		return (position_limit if city else 0) + person.effective_strength - person.effective_politics + 115
	var maximum := maxi(maxi(person.effective_leadership, person.effective_strength), maxi(person.effective_intelligence, person.effective_politics))
	return position_limit + maximum


static func _abilities(person: GameState.Person) -> int:
	return person.effective_leadership + person.effective_strength + person.effective_intelligence + person.effective_politics


