extends RefCounted
## A court may execute a single captive held in any of its garrisons.

const Lifecycle = preload("res://core/sim/officer_lifecycle.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const SortieLesson := preload("res://core/sim/xinye_sortie_tutorial.gd")
const Reputation := preload("res://core/rules/reputation.gd")


static func candidates(state: GameState, force: GameState.Force) -> Array[int]:
	var result: Array[int] = []
	if state.head_mode == 9:
		return result
	for person: GameState.Person in state.persons.values():
		if person.status != 4:
			continue
		var site := state.building(person.location)
		var owner: GameState.Force = state.forces.get(site.owner) if site != null else null
		if owner != null and state.forces[owner.parent_force].ruler == force.ruler:
			result.append(person.id)
	result.sort_custom(func(a: int, b: int) -> bool:
		return state.persons[a].location < state.persons[b].location if state.persons[a].location != state.persons[b].location else a < b)
	return result


static func prepare(state: GameState, terrain: RefCounted, person_id: int) -> Dictionary:
	var court: GameState.Force = state.forces[state.player_force]
	if not state.is_command_phase() or person_id not in candidates(state, court):
		return {"error": ERR_INVALID_PARAMETER}
	var next := GameState.from_snapshot(state.to_snapshot())
	var person: GameState.Person = next.persons[person_id]
	var holding_site := person.location
	var messages := Feedback.prisoner_execution(next, person)
	var executioner: GameState.Force = next.forces[court.id]
	var prior: GameState.Force = next.forces.get(person.prisoner_force)
	var former_realm: GameState.Force = next.forces.get(prior.parent_force) if prior != null else null
	var ordinary_captive := former_realm == null or person.id not in [former_realm.ruler, former_realm.captive_ruler]
	var maximum_ability := maxi(maxi(person.effective_leadership, person.effective_strength), maxi(person.effective_intelligence, person.effective_politics))
	var result := execute(next, terrain, executioner, person)
	if result["error"] == OK:
		if ordinary_captive and next.companion_battle["execution_reputation_loss"]:
			executioner.base_reputation = maxi(0, executioner.base_reputation - maxi(2, maximum_ability / 12))
			executioner.reputation = Reputation.calculate(next, executioner.id)
		SortieLesson.record_prisoner_choice(next, holding_site, SortieLesson.PrisonerChoice.EXECUTE)
		result["campaign"] = next
		result["messages"] = messages
	return result


static func execute(state: GameState, terrain: RefCounted, court: GameState.Force, person: GameState.Person, choices: Dictionary = {}) -> Dictionary:
	var prior: GameState.Force = state.forces.get(person.prisoner_force)
	var realm: GameState.Force = state.forces[prior.parent_force] if prior != null else null
	var result := Lifecycle.resolve_death(state, terrain, person, choices)
	if result["error"] != OK or realm == null or realm.id == court.id:
		return result
	var relation := maxi(0, int(realm.relations[court.id]) - state.rng.randi_range(5, 7))
	court.relations[realm.id] = relation
	realm.relations[court.id] = relation
	for relative: GameState.Person in state.persons.values():
		if state.person_force(relative.id) != realm.id or relative.status not in [0, 1, 2, 3]:
			continue
		var change := 5 * (int(relative.parent == person.id) + int(relative.kinship_group >= 0 and relative.kinship_group == person.kinship_group))
		relative.force_affinity[court.id] = maxi(0, int(relative.force_affinity[court.id]) - change)
	return result
