extends RefCounted
## Choose an envoy and a captured officer for the release request.

const Negotiation = preload("res://core/commands/prisoner_negotiation.gd")


static func run_turn(state: GameState, terrain: RefCounted, force_id: int) -> Dictionary:
	var prisoners: Array[GameState.Person] = []
	var priority := {}
	var waiting := {}
	for party: GameState.Army in state.armies.values():
		if party.order_type == Negotiation.ORDER and party.owner == force_id:
			waiting[party.prisoner_request] = true
	for prisoner: GameState.Person in state.persons.values():
		if prisoner.status != 4 or prisoner.prisoner_force != force_id or waiting.has(prisoner.id):
			continue
		var holder := Negotiation.holding_force(state, prisoner)
		if holder < 0 or holder == force_id:
			continue
		prisoners.append(prisoner)
		priority[prisoner.id] = Negotiation.prisoner_strength(prisoner)[3] * 460 + Negotiation.total_strength(prisoner)
	if prisoners.is_empty():
		return {"error": OK, "events": []}
	prisoners.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		return priority[a.id] > priority[b.id] if priority[a.id] != priority[b.id] else a.id < b.id)
	var emissaries: Array[GameState.Person] = []
	for city: GameState.City in state.cities.values():
		if city.owner != force_id or city.military_status != 1 or (city.military_flags & 0x400000) != 0:
			continue
		for id: int in city.officers:
			var envoy: GameState.Person = state.persons[id]
			if not envoy.acted and envoy.effective_politics in range(45, 116):
				emissaries.append(envoy)
	emissaries.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		return a.effective_politics > b.effective_politics if a.effective_politics != b.effective_politics else a.id < b.id)
	for prisoner: GameState.Person in prisoners:
		var holder: GameState.Force = state.forces[Negotiation.holding_force(state, prisoner)]
		for envoy: GameState.Person in emissaries:
			if holder.id == state.player_force:
				var best := Negotiation.prisoner_strength(prisoner)[3]
				if state.rng.randi_range(0, best + 19) < 20:
					continue
			elif Negotiation.terms_for_ai(state, envoy, prisoner, holder)["terms"] == Negotiation.Terms.REFUSE:
				continue
			return Negotiation.start(state, terrain, state.cities[envoy.location], envoy, prisoner)
	return {"error": OK, "events": []}
