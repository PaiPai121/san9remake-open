extends RefCounted
## City conscription and immediate accounting shared by command callers.

const Reputation = preload("res://core/rules/reputation.gd")
const RECRUITS_PER_GOLD := 10


static func candidates(state: GameState, city: GameState.City) -> Array[int]:
	var people: Array[int] = []
	if city.recruitment_done or city.soldiers >= city.max_garrison or city.military_population <= 0 or city.military_status != 1 or (city.military_flags & 0x400000) != 0:
		return people
	for id: int in city.officers:
		var person: GameState.Person = state.persons[id]
		if person.status in [0, 1, 2, 3] and not person.acted:
			people.append(id)
	return people


static func maximum(state: GameState, city: GameState.City, people: Array[int]) -> int:
	var leadership := 0
	for id: int in people:
		leadership += state.persons[id].effective_leadership
	var potential := (leadership * 100 / (people.size() + 4)) * 3 / 2
	return mini(maxi(0, city.max_garrison - city.soldiers), mini(potential, mini(city.military_population, state.forces[city.owner].funds * 20)))


static func player_maximum(state: GameState, city: GameState.City, people: Array[int]) -> int:
	return mini(maximum(state, city, people), state.forces[city.owner].funds * RECRUITS_PER_GOLD)


static func cost(recruits: int) -> int:
	return (recruits + RECRUITS_PER_GOLD - 1) / RECRUITS_PER_GOLD


static func commit_player(state: GameState, plan: Dictionary) -> Error:
	if state.to_snapshot() != plan["before"]:
		return ERR_BUSY
	var city: GameState.City = state.cities[plan["city"]]
	if city.owner != plan["force"] or city.owner != state.player_force or not state.is_command_phase():
		return ERR_UNAVAILABLE
	# The AI's recruitment ceiling allows more men than a player can pay for.
	if cost(plan["recruits"]) > state.forces[city.owner].funds:
		return ERR_INVALID_PARAMETER
	var result := execute(state, city, plan["people"], plan["recruits"])
	return result["error"] as Error


static func execute(state: GameState, city: GameState.City, people: Array[int], recruits: int) -> Dictionary:
	var available := candidates(state, city)
	if people.is_empty() or people.size() > 5:
		return {"error": ERR_INVALID_PARAMETER}
	var seen := {}
	for id: int in people:
		if not available.has(id) or seen.has(id):
			return {"error": ERR_INVALID_PARAMETER}
		seen[id] = true
	if recruits <= 0 or recruits > maximum(state, city, people):
		return {"error": ERR_INVALID_PARAMETER}
	var force: GameState.Force = state.forces[city.owner]
	var parent: GameState.Force = state.forces[force.parent_force]
	var price := cost(recruits)
	var morale := roundi(sqrt(float(parent.reputation))) + 40
	city.morale = (city.morale * city.soldiers + morale * recruits) / (city.soldiers + recruits)
	city.soldiers += recruits
	city.military_population -= recruits
	city.recruitment_done = true
	force.funds = maxi(force.funds - price, 0)
	parent.reputation = Reputation.calculate(state, parent.id)
	for id: int in people:
		state.persons[id].acted = true
	return {"error": OK, "events": [{"type": "recruitment", "city": city.id, "people": people.duplicate(), "recruits": recruits, "cost": price}]}
