extends RefCounted
## Temporary tactics follow the current owner of a treasure and the officer's
## current court. Only a learned tactic survives the loss of either source.


static func levels(state: GameState, person: GameState.Person) -> Array[int]:
	var available := person.skill_levels.duplicate()
	for tactic in available.size():
		if available[tactic] == 1:
			available[tactic] = 0
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var force: GameState.Force = state.forces.get(state.person_force(person.id))
	if force != null:
		for tactic: int in reference["forces"][force.parent_force]["provided_tactics"]:
			available[tactic] = maxi(available[tactic], 1)
	var grants: Dictionary = reference["treasure_tactics"]
	for id: String in grants:
		var item: GameState.Treasure = state.treasures.get(int(id))
		if item != null and item.owner == person.id:
			var tactic := int(grants[id])
			available[tactic] = maxi(available[tactic], 1)
	return available


static func learn(state: GameState, person: GameState.Person, tactic: int) -> bool:
	if person.skill_levels[tactic] == 2:
		return false
	if levels(state, person)[tactic] == 0:
		person.tactic_count += 1
	person.skill_levels[tactic] = 2
	return true
