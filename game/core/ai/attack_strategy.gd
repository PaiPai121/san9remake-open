extends RefCounted
## The Companion's campaign-level groups and its threshold for automatic sorties.

const Alliance := preload("res://core/sim/coalition_lifecycle.gd")
const FAVORED_RULERS := [36, 59, 60, 61, 62, 63, 64]


# The 2014 Companion converts both endpoints to an intensive coefficient of zero.
static func disorder_chance(friendship: int, ambition: int, coefficient: int) -> int:
	var gap := 60 - friendship
	if gap <= 0:
		return 0
	if coefficient == 0 or coefficient == 10:
		return mini(100, gap / 2 + 7 * maxi(0, ambition - 5))
	return mini(100, (gap * 16) >> (10 - coefficient))


static func accepts_city(state: GameState, corps: GameState.Force, realm_id: int) -> bool:
	if not state.companion_ai_disorder_enabled or realm_id == state.player_force or realm_id == corps.ai_rival_force:
		return true
	var target: GameState.Force = state.forces[realm_id]
	if target.relation_flags & 1:
		return true
	var source: GameState.Force = state.forces[corps.parent_force]
	var leader: GameState.Person = state.persons[corps.ruler]
	var chance := disorder_chance(source.relations[realm_id], leader.ambition, state.companion_ai_disorder)
	return chance > 0 and state.rng.randi_range(0, 99) < chance


static func refresh(state: GameState) -> void:
	if not state.companion_personality_offense:
		return
	var day := (state.year - 130) * 360 + (state.month - 1) * 30 + state.day - 1
	var previous: int = state.companion_attack_groups["day"]
	if previous == day or (previous >= 0 and day % 45 != 0):
		return
	var ordinary: Array[int] = []
	var favored: Array[int] = []
	var reduced: Array[int] = []
	var strength := {}
	for force: GameState.Force in state.forces.values():
		if force.id != force.parent_force or force.id == state.player_force:
			continue
		if (force.relation_flags & 4) != 0:
			favored.append(force.id)
		else:
			ordinary.append(force.id)
			strength[force.id] = 0
	if ordinary.size() < 4:
		favored.append_array(ordinary)
		state.companion_attack_groups = {"day": day, "favored_bonus": 10, "favored": favored, "reduced": reduced}
		return
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for military: RefCounted in group.values():
			var owner: GameState.Force = state.forces.get(military.owner)
			if owner != null and strength.has(owner.parent_force) and military.military_status != 0:
				strength[owner.parent_force] += military.soldiers
	var ranked: Array[int] = []
	for id in ordinary:
		var ruler: GameState.Person = state.persons[state.forces[id].ruler]
		if ruler.character_key in FAVORED_RULERS:
			favored.append(id)
		else:
			ranked.append(id)
	ranked.sort_custom(func(a: int, b: int) -> bool:
		return a < b if strength[a] == strength[b] else strength[a] > strength[b])
	var midpoint := ranked.size() / 2
	favored.append_array(ranked.slice(0, midpoint))
	reduced.append_array(ranked.slice(midpoint))
	if reduced.is_empty():
		ordinary.sort_custom(func(a: int, b: int) -> bool:
			return a < b if strength[a] == strength[b] else strength[a] < strength[b])
		var weakest := ordinary[0]
		favored.erase(weakest)
		reduced.append(weakest)
	state.companion_attack_groups = {"day": day, "favored_bonus": 25, "favored": favored, "reduced": reduced}


static func may_attack_garrison(state: GameState, source: int, target: int) -> bool:
	if not state.forces.has(source) or not state.forces.has(target):
		return false
	var a: GameState.Force = state.forces[state.forces[source].parent_force]
	var corps: GameState.Force = state.forces[target]
	var b: GameState.Force = state.forces[corps.parent_force]
	if a.id == b.id or (b.relation_flags & 4) != 0:
		return false
	if (a.relation_flags & (Alliance.MEMBER | Alliance.LEADER)) != 0:
		if (b.relation_flags & Alliance.TARGET) != 0:
			return true
		if (b.relation_flags & (Alliance.MEMBER | Alliance.LEADER)) != 0:
			return false
	return a.relation_link != corps.id and corps.relation_link != a.id and a.relations[b.id] < 60


static func permits(state: GameState, force: GameState.Force, source: GameState.City, target: RefCounted, usable: int, defense: int) -> bool:
	if not state.companion_personality_offense:
		return usable > defense * (150 if force.ai_efficiency_reduced else 125) / 100
	var target_force: GameState.Force = state.forces.get(target.owner)
	if target_force == null:
		return true
	var court: GameState.Force = state.forces[force.parent_force]
	var opponent: GameState.Force = state.forces[target_force.parent_force]
	if (court.relation_flags & (Alliance.LEADER | Alliance.MEMBER)) != 0 and (opponent.relation_flags & Alliance.TARGET) != 0:
		return usable > defense * 75 / 100
	var ruler: GameState.Person = state.persons[court.ruler]
	if ruler.character_key == 3:
		return usable > defense
	var governor: GameState.Person = state.persons[force.ruler]
	var ratio := 115 + governor.disposition * 10
	if court.id in state.companion_attack_groups["favored"]:
		return usable > defense * (ratio + int(state.companion_attack_groups["favored_bonus"])) / 100
	return usable > defense * ratio / 100 or (court.id in state.companion_attack_groups["reduced"] and source.soldiers >= 70000 \
		and state.rng.randi_range(0, 99) < ruler.ambition + 5)
