extends RefCounted

const Frontier = preload("res://core/ai/frontier.gd")
enum Skill { LEADERSHIP, STRENGTH, INTELLIGENCE, POLITICS, RAW_STRENGTH, RESERVE }


## Equal scores keep roster order. The final pass reserves by leadership,
## breaking ties by raw strength before falling back to roster order.
static func rank_officers(state: GameState, ids: Array[int], skill: Skill) -> void:
	if ids.size() < 2:
		return
	var ranks: Array[Vector3i] = []
	for index in ids.size():
		var person: GameState.Person = state.persons[ids[index]]
		var strength := person.effective_strength
		if skill == Skill.RAW_STRENGTH:
			ranks.append(Vector3i(-strength, 0, index))
			continue
		var total := strength + person.effective_intelligence + person.effective_politics + person.effective_leadership
		var ability := person.effective_leadership
		match skill:
			Skill.STRENGTH: ability = strength
			Skill.INTELLIGENCE: ability = person.effective_intelligence
			Skill.POLITICS: ability = person.effective_politics
		ranks.append(Vector3i(mini(total / 46, 10) - ability, -strength if skill == Skill.RESERVE else 0, index))
	ranks.sort()
	var roster := ids.duplicate()
	for index in ranks.size():
		ids[index] = roster[ranks[index].z]


## Training and repair share the frontier test and break ties by building ID.
static func rank_buildings(state: GameState, force_id: int, ids: Array[int], repair: bool) -> void:
	if ids.size() < 2:
		return
	var ranks: Array[Vector2i] = []
	for id in ids:
		var building := state.building(id)
		var score: int = building.max_durability - building.durability if repair else 100 - building.morale
		if not building.under_construction and building.building_type not in [10, 11, 12, 13, 14, 15, 16] and Frontier.is_frontier(state, force_id, id):
			score += 1000 if repair else 100
		ranks.append(Vector2i(-score, id))
	ranks.sort()
	for index in ranks.size():
		ids[index] = ranks[index].y
