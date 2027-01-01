extends RefCounted
## Candidate ordering and the change of ruler after a death.

const Commander = preload("res://core/rules/city_commander.gd")
const Compatibility = preload("res://core/rules/patrol.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Corps = preload("res://core/commands/corps_assignment.gd")
const ALIAS_PRIORITY := {3: 1, 4: 1, 66: 1, 36: 2, 61: 2, 64: 2, 5: 3, 27: 3, 32: 3, 38: 3, 60: 3, 62: 3, 63: 3, 74: 3, 68: 4, 520: 4, 530: 4}


static func candidates(state: GameState, realm: GameState.Force, predecessor: GameState.Person, player_list: bool) -> Array[int]:
	var ids: Array[int] = []
	var priorities := {}
	var ranking_ruler: GameState.Person = state.persons[realm.ruler]
	for person: GameState.Person in state.persons.values():
		if person == predecessor or person.status not in [0, 1, 2, 3]:
			continue
		var force: GameState.Force = state.forces.get(state.person_force(person.id))
		if force == null or force.parent_force != realm.id:
			continue
		ids.append(person.id)
		var total := person.effective_leadership + person.effective_strength + person.effective_intelligence + person.effective_politics
		if player_list:
			priorities[person.id] = [(10 - person.status) * 256 + (77 - person.rank if person.rank >= 0 else 0), 0, 0, total]
		else:
			var direct_relative := person.parent == ranking_ruler.id or ranking_ruler.parent == person.id
			var younger_relative := direct_relative and person.birth_year_offset > ranking_ruler.birth_year_offset
			var sibling := person.parent >= 0 and person.parent == ranking_ruler.parent
			var kin := person.kinship_group >= 0 and person.kinship_group == ranking_ruler.kinship_group
			var age := state.year - 129 - person.birth_year_offset
			priorities[person.id] = [(2 if younger_relative else 0) + (1 if sibling else 0), age if kin else 0, ALIAS_PRIORITY.get(person.character_key, 0), total]
	ids.sort_custom(func(a: int, b: int) -> bool:
		for index in 4:
			if priorities[a][index] != priorities[b][index]:
				return priorities[a][index] > priorities[b][index]
		return a < b)
	return ids


static func appoint(state: GameState, realm: GameState.Force, heir: GameState.Person, adjust_loyalty := true) -> Array[int]:
	var former: GameState.Person = state.persons[realm.ruler]
	if former != heir and former.status == 1:
		former.status = 3
	var buildings := Corps.dissolve_officer_corps(state, heir)
	heir.status = 0
	Definitions.new(state.scenario_id).remove_rank(heir)
	realm.ruler = heir.id
	realm.captive_ruler = -1
	var site := state.building(heir.location)
	if site != null:
		Commander.make_commander(state, site, heir.id)
	else:
		var army: GameState.Army = state.armies[heir.location]
		army.officers.erase(heir.id)
		army.officers.push_front(heir.id)
	if not adjust_loyalty:
		return buildings
	for person: GameState.Person in state.persons.values():
		var owner: GameState.Force = state.forces.get(state.person_force(person.id))
		if person != heir and owner != null and owner.parent_force == realm.id:
			var distance := Compatibility.compatibility_distance(person.compatibility, heir.compatibility)
			person.force_affinity[realm.id] = maxi(0, int(person.force_affinity[realm.id]) - distance / 2)
	return buildings
