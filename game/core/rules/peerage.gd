extends RefCounted
## Force rank and the loyalty raised by a promotion.

const Reputation = preload("res://core/rules/reputation.gd")


static func grant(state: GameState, force: GameState.Force, rank: int, trust: int, include_prisoners := true) -> bool:
	force.rank = rank
	force.base_reputation = mini(1000, force.base_reputation + trust)
	force.reputation = Reputation.calculate(state, force.id)
	var bonus: int = CampaignLoader.region_reference(state.scenario_id)["peerage_loyalty"][rank]
	var rewarded := false
	for person: GameState.Person in state.persons.values():
		if person.status not in [1, 2, 3, 4] or (person.status == 4 and not include_prisoners):
			continue
		var holding: GameState.Force = state.forces.get(state.person_force(person.id))
		if holding == null or holding.parent_force != force.id:
			continue
		var before := int(person.force_affinity[force.id])
		person.force_affinity[force.id] = mini(255, before + bonus)
		rewarded = rewarded or int(person.force_affinity[force.id]) > before
	return rewarded
