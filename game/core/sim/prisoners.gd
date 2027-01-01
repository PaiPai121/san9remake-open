extends RefCounted
## Check escape attempts by prisoners held inside a garrison at period opening.

const Return = preload("res://core/commands/personnel_return.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const FreeOfficers = preload("res://core/sim/free_officers.gd")
const ActingRuler = preload("res://core/sim/acting_ruler.gd")


static func release(state: GameState, terrain: RefCounted, holder: GameState.Force, officer: GameState.Person) -> Dictionary:
	var holding := state.building(officer.location)
	var escort: GameState.Army = state.armies.get(officer.location)
	if holding == null and escort == null:
		return {"error": ERR_UNAVAILABLE, "reason": "Release requires the represented holding site or escort", "person": officer.id}
	var square: Vector2i = holding.cell if holding != null else escort.position / 5
	var region := CampaignLoader.region_reference(state.scenario_id)
	var prior := allegiance(state, region, officer.prisoner_force)
	if prior >= 0 and not state.forces.has(prior):
		return {"error": ERR_UNAVAILABLE, "reason": "Prisoner returns to an unrepresented force", "person": officer.id}
	var destination := _receiving_site(state, terrain, region, prior, square) if prior >= 0 else -1
	if destination < 0:
		var origin: int = officer.location if holding != null else terrain.region_location(square.y * terrain.width + square.x)
		var error := FreeOfficers.release(state, officer, origin)
		if error != OK:
			return {"error": error, "reason": "Release requires the prisoner's free-officer destination"}
		officer.acted = true
	else:
		if state.building(destination) == null:
			return {"error": ERR_UNAVAILABLE, "reason": "Prisoner returns outside the campaign region", "site": destination}
		var returned := Return.to_site(state, terrain, destination, square, [officer.id])
		if returned["error"] != OK:
			return returned
		ActingRuler.release_status(state, officer)
	officer.force_affinity[holder.id] = mini(255, int(officer.force_affinity[holder.id]) + officer.honor / 5)
	return {"error": OK, "destination": destination, "allegiance": prior, "square": square}


static func _receiving_site(state: GameState, terrain: RefCounted, region: Dictionary, prior: int, origin: Vector2i) -> int:
	var destination := -1
	var distance := 0x7fffffff
	var from := origin * 5 + Vector2i(2, 2)
	for id in region["buildings"].size():
		var row: Dictionary = region["buildings"][id]
		var site := state.building(id)
		var owner := int(row["owner"]) if site == null else int(site.owner)
		if allegiance(state, region, owner) != prior:
			continue
		if site == null:
			if not row["can_station_officers"]:
				continue
		elif site.military_status == 0 or site.under_construction or site.building_type in [10, 11, 12, 13, 14, 15, 16]:
			continue
		var center: Vector2i = terrain.building_rect(state, id).get_center() if site != null else Vector2i(int(row["center"][0]), int(row["center"][1]))
		var candidate := roundi(Vector2(from).distance_to(Vector2(center)))
		if candidate < distance:
			destination = id
			distance = candidate
	return destination


static func allegiance(state: GameState, region: Dictionary, id: int) -> int:
	if id not in range(50):
		return -1
	var force: GameState.Force = state.forces.get(id)
	if force != null:
		return force.parent_force
	return int(region["forces"][id]["parent"]) if region["forces"][id]["valid"] else -1


static func attempt_escape(state: GameState, terrain: RefCounted) -> Dictionary:
	var eligible: Array[GameState.Person] = []
	for officer: GameState.Person in state.persons.values():
		if officer.status == 4 and state.cities.has(officer.location):
			eligible.append(officer)
	eligible.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		return a.id < b.id if a.effective_strength == b.effective_strength else a.effective_strength > b.effective_strength)
	var escaped := 0
	var events: Array[Dictionary] = []
	for officer: GameState.Person in eligible:
		var strength := officer.effective_strength
		var agility := maxi(1, mini(strength, 60) / 3 * 2) + maxi(0, mini(strength, 80) - 60) + maxi(0, strength * 2 - 160)
		if state.rng.randi_range(0, 99) >= agility / 20 + 2:
			continue
		var holding: GameState.City = state.cities[officer.location]
		var previous: GameState.Force = state.forces.get(officer.prisoner_force)
		if state.forces[holding.owner].parent_force == state.player_force or (previous != null and previous.parent_force == state.player_force):
			events.append(Feedback.prisoner_escape(state, officer, holding))
		if officer.prisoner_force < 0:
			var freed := FreeOfficers.release(state, officer, holding.id)
			if freed != OK:
				return {"error": freed, "reason": "The escaped prisoner needs a free-officer destination"}
		else:
			var destination := _nearest_city(state, holding.cell, officer.prisoner_force)
			if destination == null or terrain == null:
				return {"error": ERR_UNAVAILABLE, "reason": "Prisoner escape requires its receiving city"}
			var returned := Return.to_city(state, terrain, destination, holding.cell, [officer.id])
			if returned["error"] != OK:
				return returned
			ActingRuler.release_status(state, officer)
			officer.acted = false
		escaped += 1
		if escaped == 3:
			break
	return {"error": OK, "events": events}


static func _nearest_city(state: GameState, origin: Vector2i, force: int) -> GameState.City:
	var nearest: GameState.City
	var distance := 0
	for city: GameState.City in state.cities.values():
		if city.owner != force or city.military_status == 0 or city.under_construction:
			continue
		var next_distance := origin.distance_squared_to(city.cell)
		if nearest == null or next_distance < distance or (next_distance == distance and city.id < nearest.id):
			nearest = city
			distance = next_distance
	return nearest
