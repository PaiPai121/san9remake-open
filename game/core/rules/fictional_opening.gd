extends RefCounted
## Apply the original alternate opening to the live scenario roster.


static func prepare(state: GameState, region: Dictionary) -> void:
	var buildings: Array = region["buildings"]
	var forces: Array = region["forces"]
	var possible_sites: Array[int] = []
	for id in range(184):
		if id not in range(45, 50) and buildings[id]["valid"]:
			possible_sites.append(id)
	for id in range(700):
		var person: GameState.Person = state.persons.get(id)
		if person == null or person.status < 0:
			continue
		person.honor = state.rng.randi_range(0, 15)
		person.ambition = state.rng.randi_range(0, 15)
		person.disposition = state.rng.randi_range(0, 3)
		person.lifespan = state.rng.randi_range(0, 7)
		person.force_affinity.fill(50)
		var owner := state.person_force(id)
		if owner < 0 and person.status in [0, 1, 2, 3] and person.location in range(buildings.size()):
			var site: Dictionary = buildings[person.location]
			if site["valid"]:
				owner = int(site["owner"])
		if owner >= 0 and forces[owner]["valid"]:
			person.force_affinity[int(forces[owner]["parent"])] = state.rng.randi_range(80, 100)
		person.parent = -1
		person.kinship_group = person.id
		person.compatibility = state.rng.randi_range(0, 149)
		if person.status in [5, 6, 7]:
			person.location = possible_sites[state.rng.randi_range(0, possible_sites.size() - 1)]
	for force: GameState.Force in state.forces.values():
		if force.id == force.parent_force:
			force.relations.fill(50)
