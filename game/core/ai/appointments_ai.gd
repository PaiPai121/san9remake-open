extends RefCounted
## Reassign the civil and military offices available under the ruler's title.

const Definitions = preload("res://core/data/army_definitions.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const Estimates = preload("res://core/sim/force_estimates.gd")
const Advisor = preload("res://core/rules/advisor_appointment.gd")
const Ranks = preload("res://core/rules/officer_ranks.gd")

enum Focus { COURT, MILITARY, CIVIL }


static func appoint_advisor(state: GameState, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var advisor: GameState.Person
	var ordinary_officers := 0
	var loyal_officers: Array[GameState.Person] = []
	var ids := state.persons.keys()
	ids.sort()
	for id: int in ids:
		var person: GameState.Person = state.persons[id]
		if person.status not in [1, 2, 3]:
			continue
		if not Advisor.belongs_to(state, person, force):
			continue
		if person.status == 2:
			advisor = person
		elif person.status == 3:
			ordinary_officers += 1
		if person.force_affinity[force.parent_force] >= 80:
			loyal_officers.append(person)
	var events: Array[Dictionary] = []
	if ordinary_officers <= 4:
		return {"error": OK, "events": events}
	var requirement := 80 if advisor == null else clampi(advisor.effective_intelligence + 1, 80, 115)
	var best: GameState.Person
	var best_score := -0x7fffffff
	for person: GameState.Person in loyal_officers:
		if person.effective_intelligence < requirement or person.effective_intelligence > 115:
			continue
		var score := _advisor_score(state.year, person)
		if score > best_score:
			best = person
			best_score = score
	# The incumbent also competes by intelligence and years of service.
	if best == null or best.status != 3 or (advisor != null and _advisor_score(state.year, advisor) > best_score):
		return {"error": OK, "events": events}
	Advisor.apply(force, best, advisor, Advisor.loyalty_penalty(best, advisor, state.rng))
	events.append({"type": "advisor_appointment", "person": best.id, "force": force_id, "previous": advisor.id if advisor != null else -1})
	return {"error": OK, "events": events}


static func _advisor_score(year: int, person: GameState.Person) -> int:
	return person.effective_intelligence + mini(10, year - 129 - person.service_year_offset)


static func run_turn(state: GameState, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var offices := Definitions.new(state.scenario_id)
	var ranks: Array[int] = []
	for id: int in offices.rank_titles.size():
		var title: int = offices.rank_titles[id]
		if title >= maxi(0, force.rank):
			ranks.append(id)
	var candidates: Array[GameState.Person] = []
	var ids := state.persons.keys()
	ids.sort()
	for id: int in ids:
		var person: GameState.Person = state.persons[id]
		var owner: GameState.Force = state.forces.get(state.person_force(id))
		if owner == null or owner.ruler != force.ruler:
			continue
		var site: RefCounted = state.cities.get(person.location) if person.location < 50 else (
			state.facilities.get(person.location - 50) if person.location < 250 else state.armies.get(person.location))
		if person.status in [1, 2, 3] and site != null and (site.military_flags & 1) != 0:
			candidates.append(person)
		else:
			ranks.erase(person.rank)
	var appointments := {}
	if force.rank == 0:
		_fill(state, force_id, candidates, ranks.filter(func(rank: int) -> bool: return rank < 4), Focus.COURT, appointments)
	var military_ranks := ranks.filter(func(rank: int) -> bool: return int(offices.rank_attribute_bonuses[rank][1]) <= 0)
	_fill(state, force_id, candidates, military_ranks, Focus.MILITARY, appointments)
	if force.funds > Estimates.wages(state, force_id):
		var civil_ranks := ranks.filter(func(rank: int) -> bool: return int(offices.rank_limits[rank]) == 10000)
		_fill(state, force_id, candidates, civil_ranks, Focus.CIVIL, appointments)
	var sites := {}
	var events: Array[Dictionary] = []
	for id: int in appointments:
		var person: GameState.Person = state.persons[id]
		var rank: int = appointments[id]
		if rank == 76:
			rank = -1
		if rank == person.rank:
			continue
		Ranks.apply(state, offices, force_id, person, rank)
		sites[person.location] = true
		events.append({"type": "officer_appointment", "person": id, "rank": person.rank})
	for id: int in sites:
		if id < 250:
			var garrison: RefCounted = state.cities[id] if id < 50 else state.facilities[id - 50]
			Commander.select(state, garrison)
	return {"error": OK, "events": events}


static func _fill(state: GameState, force_id: int, candidates: Array[GameState.Person], ranks: Array[int], focus: Focus, appointments: Dictionary) -> void:
	candidates.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		var score_a := _priority(state, force_id, a, focus)
		var score_b := _priority(state, force_id, b, focus)
		return score_a > score_b or (score_a == score_b and a.id < b.id))
	for rank: int in ranks:
		if candidates.is_empty():
			break
		if rank in appointments.values():
			continue
		var person: GameState.Person = candidates.front()
		if focus == Focus.MILITARY and person.effective_leadership < 60:
			break
		if focus == Focus.CIVIL and maxi(person.effective_politics, person.effective_intelligence) < 70:
			break
		appointments[person.id] = rank
		candidates.pop_front()


static func _priority(state: GameState, force_id: int, person: GameState.Person, focus: Focus) -> int:
	var tenure := state.year - 129 - person.service_year_offset
	var loyalty := 5 if person.force_affinity[force_id] >= 150 else 0
	match focus:
		Focus.COURT: return person.effective_intelligence + person.effective_leadership + tenure + loyalty
		Focus.MILITARY: return person.effective_leadership + tenure + loyalty
		_: return person.effective_intelligence + person.effective_politics + tenure + loyalty
