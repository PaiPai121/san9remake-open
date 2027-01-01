extends RefCounted
## Select an available emissary, then rank the people that emissary can visit.

const Enlistment = preload("res://core/commands/officer_enlistment.gd")
const Compatibility = preload("res://core/rules/patrol.gd")
const Travel = preload("res://core/commands/personnel_return.gd")


static func run_turn(state: GameState, force_id: int, solicit_rival := false) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var root: GameState.Force = state.forces[force.parent_force]
	if root.ai_efficiency_reduced and state.rng.randi_range(0, 99) < 50:
		return {"error": OK, "events": []}
	var targets := Enlistment.rival_targets(state, force_id, force.ai_rival_force) if solicit_rival else Enlistment.targets(state, force_id)
	if targets.is_empty():
		return {"error": OK, "events": []}
	if solicit_rival:
		var guarded: bool = CampaignLoader.region_reference(state.scenario_id)["forces"][force.ai_rival_force]["guarded_against_intrigue"]
		if guarded and state.rng.randi_range(0, 99) < 75:
			return {"error": OK, "events": []}
	var advisor: GameState.Person
	for person: GameState.Person in state.persons.values():
		if person.status == 2 and state.person_force(person.id) == root.id:
			advisor = person
			break
	var sites := state.cities.keys()
	for facility: int in state.facilities:
		sites.append(facility + 50)
	sites.sort()
	var fallback_envoy: GameState.Person
	var fallback_garrison: RefCounted
	var allow_fallback := not solicit_rival and state.companion_ai_captive_enlistment and not state.companion_personnel_affinity
	for id: int in sites:
		var garrison := state.building(id)
		if garrison.owner != force_id or not Travel.can_depart(garrison):
			continue
		var emissaries: Array[GameState.Person] = []
		for officer_id: int in garrison.officers:
			var officer: GameState.Person = state.persons[officer_id]
			if not officer.acted and officer.effective_politics in range(45 if solicit_rival else 35, 116):
				emissaries.append(officer)
		emissaries.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
			return a.effective_politics > b.effective_politics or (a.effective_politics == b.effective_politics and a.id < b.id))
		if allow_fallback and not emissaries.is_empty():
			var first := emissaries[0]
			if fallback_envoy == null or first.effective_politics > fallback_envoy.effective_politics \
					or (first.effective_politics == fallback_envoy.effective_politics and first.id < fallback_envoy.id):
				fallback_envoy = first
				fallback_garrison = garrison
		for actor: GameState.Person in emissaries:
			var best: GameState.Person
			var best_score := -0x7fffffff
			for target: GameState.Person in targets:
				var score := Enlistment.chance(state, actor, target)
				var suitability := score
				if advisor != null:
					var intelligence := advisor.effective_intelligence
					var confidence := 60 + maxi(0, intelligence - 70) + maxi(0, intelligence - 90)
					var roll := Enlistment.roll(state, actor.id, target.id)
					suitability = 100 if (roll < score) == (roll < confidence) else 0
				if suitability >= 20 and score > best_score:
					best_score = score
					best = target
					if solicit_rival:
						break
			if best != null:
				return Enlistment.start(state, garrison, actor, best, solicit_rival)
	if fallback_envoy != null:
		var captive := _fallback_captive(state, state.persons[root.ruler], targets)
		if captive != null:
			return Enlistment.start(state, fallback_garrison, fallback_envoy, captive)
	return {"error": OK, "events": []}


static func _fallback_captive(state: GameState, ruler: GameState.Person, targets: Array[GameState.Person]) -> GameState.Person:
	var chosen: GameState.Person
	var highest_ability := 0
	for target: GameState.Person in targets:
		if target.status != 4:
			continue
		var former: GameState.Force = state.forces.get(target.prisoner_force)
		if former == null:
			continue
		var court: GameState.Force = state.forces[former.parent_force]
		if court.id != state.player_force and (court.relation_flags & 1) == 0:
			continue
		if target.effective_strength < 60 and target.effective_intelligence < 65 \
				and target.effective_politics < 60 and target.effective_leadership < 65:
			continue
		if Compatibility.compatibility_distance(target.compatibility, ruler.compatibility) >= 20:
			continue
		var ability := maxi(maxi(target.effective_strength, target.effective_intelligence),
			maxi(target.effective_politics, target.effective_leadership))
		if ability > highest_ability:
			chosen = target
			highest_ability = ability
	return chosen
