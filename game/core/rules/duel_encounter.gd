extends RefCounted
## Select officers and resolve an eligible duel between independent field armies.

const Round = preload("res://core/rules/duel_round.gd")
const Officers = preload("res://core/rules/battle_officers.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const Naval = preload("res://core/rules/naval_tactics.gd")


static func resolve(state: GameState, terrain: RefCounted, attacker: GameState.Army, defender: GameState.Army) -> Dictionary:
	if not _can_challenge(terrain, attacker, defender):
		return {}
	var initiators: Array[GameState.Person] = []
	var defenders: Array[GameState.Person] = []
	var front_rank := 0
	for id: int in attacker.officers:
		var officer: GameState.Person = state.persons[id]
		if officer.health > 0 or Officers.combat_row(officer, attacker) != 0:
			continue
		front_rank += 1
		if officer.disposition != 3 and _ready(officer):
			initiators.append(officer)
	for id: int in defender.officers:
		var officer: GameState.Person = state.persons[id]
		if officer.health == 0 and Officers.combat_row(officer, defender) == 0:
			defenders.append(officer)
	if initiators.is_empty() or defenders.is_empty():
		return {}
	var chance := Round.challenge_chance(front_rank, attacker.formation == 3)
	if state.rng.randi_range(0, 99) >= chance:
		return {}
	var challenger := _strongest(initiators)
	var opponent := _strongest(defenders)
	if opponent.effective_strength > Round.challenge_limit(challenger):
		return {}
	var left := _lineup(state, attacker, challenger)
	var right := _lineup(state, defender, opponent)
	var result := Round.fight(left, right, state.rng.randi_range)
	var final := Round.morale_result(result["stamina"], Vector2i(left.size(), right.size()), result["entered"])
	result["winner"] = final.x
	result["morale"] = final.y
	var armies := [attacker, defender]
	for side in 2:
		var army: GameState.Army = armies[side]
		var change := mini(army.morale, final.y) * (1 if side == final.x else -1)
		if change != 0:
			army.morale = clampi(army.morale + change, 1, 100)
	return result


static func _can_challenge(terrain: RefCounted, attacker: GameState.Army, defender: GameState.Army) -> bool:
	return (attacker.order_type in range(38, 53) and defender.order_type in range(38, 53)
		and attacker.soldiers > 0 and defender.soldiers > 0
		and ((attacker.military_flags | defender.military_flags) & 3) == 0
		and (attacker.military_flags & 0x300000) == 0
		and attacker.formation != 27 and defender.formation != 27
		and not Naval.on_water(terrain, attacker) and not Naval.on_water(terrain, defender)
		and Geometry.subcell_rect(attacker, terrain).grow(5).intersects(Geometry.subcell_rect(defender, terrain)))


static func _ready(person: GameState.Person) -> bool:
	return person.health == 0 and person.timer_days < 1 and not person.acted


static func _strongest(candidates: Array[GameState.Person]) -> GameState.Person:
	var strongest: GameState.Person = candidates[0]
	for candidate in candidates:
		if candidate.effective_strength > strongest.effective_strength:
			strongest = candidate
	return strongest


static func _lineup(state: GameState, army: GameState.Army, lead: GameState.Person) -> Array[GameState.Person]:
	var lineup: Array[GameState.Person] = [lead]
	for id: int in army.officers:
		var person: GameState.Person = state.persons[id]
		if not _ready(person) or Officers.combat_row(person, army) != 0:
			continue
		var chance := Officers.follow_up_chance(lead, person, army.formation, state.story_mode, 2, state)
		if state.rng.randi_range(0, 99) >= chance or person == lead:
			continue
		# The original stable, descending strength sort runs before the lead is moved to the front.
		var position := lineup.size()
		while position > 1 and lineup[position - 1].effective_strength < person.effective_strength:
			position -= 1
		lineup.insert(position, person)
	return lineup
