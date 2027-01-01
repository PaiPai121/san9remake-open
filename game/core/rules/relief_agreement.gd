extends RefCounted
## A court promises to act against a named objective for nineteen periods.

const Feedback = preload("res://core/rules/battle_feedback.gd")
const Reputation = preload("res://core/rules/reputation.gd")

const PERIODS := 19


static func accept(state: GameState, requester: GameState.Force, recipient: GameState.Force, target: int) -> Array[Dictionary]:
	var notices: Array[Dictionary] = []
	if recipient.relief_periods > 0:
		notices.append_array(end(state, recipient))
	set_relation(requester, recipient, maxi(40, int(requester.relations[recipient.id]) + 10))
	recipient.relation_link = requester.id
	recipient.relief_target = target
	recipient.relief_periods = PERIODS
	return notices


static func advance(state: GameState) -> Array[Dictionary]:
	var notices: Array[Dictionary] = []
	for recipient: GameState.Force in state.forces.values():
		if recipient.relief_periods <= 0:
			continue
		recipient.relief_periods -= 1
		if recipient.relief_periods == 0:
			notices.append_array(end(state, recipient))
	return notices


static func clear(recipient: GameState.Force) -> void:
	recipient.relation_link = -1
	recipient.relief_target = -1
	recipient.relief_periods = 0


static func end(state: GameState, recipient: GameState.Force) -> Array[Dictionary]:
	var requester: GameState.Force = state.forces[recipient.relation_link]
	var ruler: GameState.Person = state.persons[recipient.ruler]
	var site := state.building(ruler.location)
	var army: GameState.Army = state.armies.get(ruler.location)
	var square: Vector2i = army.position / 5 if army != null else (site.cell if site != null else state.building(recipient.relief_target).cell)
	var losses := penalize(state, recipient, 20)
	set_relation(requester, recipient, int(recipient.relations[requester.id]) - 20)
	clear(recipient)
	if state.player_force not in [requester.id, recipient.id]:
		return []
	return [Feedback.relief_expired(state, recipient.id, requester.id, square, losses.x != 0,
		losses.y != 0 and recipient.id == state.player_force)]


static func penalize(state: GameState, court: GameState.Force, reputation: int, loyalty_divisor := 1) -> Vector2i:
	var before := court.base_reputation
	court.base_reputation = maxi(0, court.base_reputation - reputation)
	court.reputation = Reputation.calculate(state, court.id)
	var loyalty_fell := false
	for officer: GameState.Person in state.persons.values():
		var force: GameState.Force = state.forces.get(state.person_force(officer.id))
		if officer.status not in [1, 2, 3] or force == null or force.parent_force != court.id:
			continue
		var change := mini(int(officer.force_affinity[court.id]), officer.honor / loyalty_divisor)
		officer.force_affinity[court.id] -= change
		loyalty_fell = loyalty_fell or change > 0
	return Vector2i(before - court.base_reputation, int(loyalty_fell))


static func set_relation(first: GameState.Force, second: GameState.Force, relation: int) -> void:
	first.relations[second.id] = clampi(relation, 0, 100)
	second.relations[first.id] = first.relations[second.id]
