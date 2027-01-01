extends RefCounted
## The court dismisses its own officers and releases selected captives together.

const Executions = preload("res://core/commands/prisoner_execution.gd")
const Prisoners = preload("res://core/sim/prisoners.gd")
const FreeOfficers = preload("res://core/sim/free_officers.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const ActingRuler = preload("res://core/sim/acting_ruler.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const SortieLesson := preload("res://core/sim/xinye_sortie_tutorial.gd")


static func candidates(state: GameState, court: GameState.Force) -> Array[int]:
	var result: Array[int] = []
	if state.head_mode == 9:
		return result
	for id in 250:
		var site := state.building(id)
		var owner: GameState.Force = state.forces.get(site.owner) if site != null else null
		if owner == null or state.forces[owner.parent_force].ruler != court.ruler:
			continue
		for officer: int in site.officers:
			if state.persons[officer].status in [1, 2, 3]:
				result.append(officer)
	result.append_array(Executions.candidates(state, court))
	return result


static func prepare(state: GameState, terrain: RefCounted, selected: Array[int]) -> Dictionary:
	var court: GameState.Force = state.forces[state.player_force]
	var available := candidates(state, court)
	if not state.is_command_phase() or selected.is_empty() or selected.any(func(id: int) -> bool: return id not in available):
		return {"error": ERR_INVALID_PARAMETER}
	var next := GameState.from_snapshot(state.to_snapshot())
	var messages := Feedback.officer_dismissal(next, selected)
	var events: Array[Dictionary] = []
	var acting_officer := -1
	var acting_site := Vector2i.ZERO
	for id: int in selected:
		var officer: GameState.Person = next.persons[id]
		if officer.status == 4:
			var holding_site := officer.location
			var release := Prisoners.release(next, terrain, next.forces[court.id], officer)
			if release["error"] != OK:
				return release
			SortieLesson.record_prisoner_choice(next, holding_site, SortieLesson.PrisonerChoice.RELEASE)
		else:
			var site := next.building(officer.location)
			var error := FreeOfficers.release(next, officer, officer.location)
			if error != OK:
				return {"error": error, "person": officer.id}
			officer.force_affinity[court.id] = 45
			officer.acted = true
			site.officers.erase(officer.id)
			if site.commander == officer.id:
				site.commander = -1
				Commander.select(next, site)
			if next.forces[court.id].ruler == officer.id:
				acting_officer = officer.id
				acting_site = site.cell
	if acting_officer >= 0:
		var appointment := ActingRuler.appoint(next, next.forces[court.id], acting_officer, false, acting_site)
		if appointment["error"] != OK:
			return appointment
		events.append_array(appointment["events"])
	return {"error": OK, "campaign": next, "messages": messages, "events": events}
