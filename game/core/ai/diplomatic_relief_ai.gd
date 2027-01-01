extends RefCounted
## Find a court willing to campaign against the current strategic rival.

const Relief = preload("res://core/commands/diplomatic_relief.gd")
const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Frontier = preload("res://core/ai/frontier.gd")
const Position = preload("res://core/commands/covert_mission.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")


static func run_turn(state: GameState, terrain: RefCounted, force_id: int) -> Dictionary:
	var requester: GameState.Force = state.forces[force_id]
	var rival: GameState.Force = state.forces.get(requester.ai_rival_force)
	if rival == null or not Frontier.has_rival_garrison(state, force_id, rival.id, 10000):
		return {"error": OK, "events": []}
	if state.armies.values().any(func(party: GameState.Army) -> bool: return party.owner == force_id and party.order_type == Relief.ORDER):
		return {"error": OK, "events": []}
	var envoys: Array[GameState.Person] = []
	for city: GameState.City in state.cities.values():
		if city.owner == force_id:
			for id: int in Gift.envoys(state, city):
				var person: GameState.Person = state.persons[id]
				if person.effective_intelligence in range(50, 116):
					envoys.append(person)
	if envoys.is_empty():
		return {"error": OK, "events": []}
	var donors: Array[GameState.Force] = []
	for id: int in Relief.recipients(state, force_id):
		var donor: GameState.Force = state.forces[id]
		if donor.id == rival.id or donor.food < 2000 or (donor.relation_flags & 1) != 0:
			continue
		if donor.relation_link in [requester.id, rival.id] or requester.relation_link == donor.id or rival.relation_link == donor.id:
			continue
		if donor.relations[requester.id] < 40 or not _can_attack(donor, rival):
			continue
		if donor.id != state.player_force and donor.relations[requester.id] < 80 and Relief.hostages(state, requester, donor).is_empty():
			continue
		donors.append(donor)
	donors.sort_custom(func(a: GameState.Force, b: GameState.Force) -> bool:
		return int(a.relations[requester.id]) - int(a.relations[rival.id]) > int(b.relations[requester.id]) - int(b.relations[rival.id]))
	for donor: GameState.Force in donors:
		var target := _target(state, requester, rival, donor)
		if target < 0:
			continue
		var seat := Position.person_position(state, terrain, state.persons[donor.ruler])
		var distances: Dictionary[int, int] = {}
		for candidate: GameState.Person in envoys:
			if not distances.has(candidate.location):
				distances[candidate.location] = seat.distance_squared_to(Position.person_position(state, terrain, candidate))
		envoys.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
			var a_distance := distances[a.location]
			var b_distance := distances[b.location]
			return a_distance < b_distance if a_distance != b_distance else a.effective_politics > b.effective_politics)
		var envoy: GameState.Person = envoys[0]
		return Relief.start(state, terrain, state.cities[envoy.location], envoy, donor.id, target)
	return {"error": OK, "events": []}


static func _can_attack(donor: GameState.Force, rival: GameState.Force) -> bool:
	if (donor.relation_flags & 0x30) != 0 and (rival.relation_flags & 0x40) != 0:
		return true
	return (donor.relation_flags & rival.relation_flags & 0x70) == 0 and donor.relations[rival.id] < 60


static func _target(state: GameState, requester: GameState.Force, rival: GameState.Force, donor: GameState.Force) -> int:
	var priority := [0, 2, 6, 10, 4, 5, 3]
	var best := -1
	var rank := priority.size()
	for id: int in Relief.objectives(state, requester.id, donor.id):
		var site := state.building(id)
		var index := priority.find(int(BuildingTypes.BUILDING_CLASSES[site.building_type]))
		if index < 0 or index >= rank or state.forces[site.owner].parent_force != rival.id or site.soldiers < 10000:
			continue
		var district: int = id if id < 50 else site.city
		for source: GameState.City in state.cities.values():
			if source.military_status != 0 and state.forces.has(source.owner) and state.forces[source.owner].parent_force == donor.id and (source.id == district or source.id in CampaignLoader.strategic_neighbors(state, district)):
				best = id
				rank = index
				break
	return best
