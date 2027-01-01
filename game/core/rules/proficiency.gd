extends RefCounted
## Awards earned through the shared officer proficiency rule.


static func award(state: GameState, officer: GameState.Person, group: int, base: int) -> void:
	var old := officer.proficiency[group]
	var limit := state.proficiency_limit(officer.id, group)
	if old >= limit:
		return
	var gain := base * (3 if (officer.proficiency_talents & (8 << group)) != 0 else 1)
	if state.companion_proficiency_scaled:
		gain = gain * clampi(4 - old / 250, 1, 4) / 3
	officer.proficiency[group] = mini(limit, old + gain)


static func award_unit(state: GameState, source: RefCounted, group: int, base: int) -> void:
	for id: int in source.officers:
		award(state, state.persons[id], group, base)
