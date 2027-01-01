extends RefCounted
## The automatic military-district work uses the same command as manual delegation.

const Assignment := preload("res://core/commands/corps_assignment.gd")
const Frontier := preload("res://core/ai/frontier.gd")
const CITY_AREAS := "res://imported/development/corps_city_targets.json"


static func run_turn(state: GameState, root: int) -> Dictionary:
	var force: GameState.Force = state.forces[root]
	if force.parent_force != root or (force.relation_flags & 4) != 0 or root == state.player_force or (force.relation_flags & 1) != 0:
		return {"error": OK, "events": []}
	var children := Assignment.corps_ids(state, root)
	var merge_all := state.companion_no_ai_corps
	if merge_all and children.is_empty():
		return {"error": OK, "events": []}
	var cities := _ruled_cities(state, root)
	if children.is_empty() and cities.size() < 7:
		return {"error": OK, "events": []}
	var events: Array[Dictionary] = []
	var organize := not merge_all and cities.size() >= 7
	var areas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CITY_AREAS))["provinces"] if organize else {}
	var districts := _districts(state, root, cities, areas) if organize else {}
	for corps: int in children:
		if organize and _retains_district(state, corps, areas, districts):
			continue
		var plan := Assignment.apply_to_candidate(state, corps, [], -1, Assignment.Policy.DELEGATE, -1, Vector2i.ZERO, true, root)
		if plan["error"] != OK:
			return plan
		events.append({"type": "ai_corps_dissolved", "force": root, "corps": corps, "buildings": plan["buildings"]})
	if not organize:
		return {"error": OK, "events": events}
	var available := mini(cities.size() / 7 + 1, 7) - Assignment.corps_ids(state, root).size()
	if available <= 0:
		return {"error": OK, "events": events}
	if not events.is_empty():
		districts = _districts(state, root, cities, areas)
	var plans: Array = districts.values()
	plans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var first: int = a["cities"].size() + a["frontier"]
		var second: int = b["cities"].size() + b["frontier"]
		return first > second if first != second else a["cities"][0] < b["cities"][0])
	for district: Dictionary in plans:
		if available <= 0:
			break
		if district["cities"].size() < 2 or district["frontier"] == 0 or district["leader"] or district["governor"] == -1:
			continue
		var sites: Array[int] = []
		sites.assign(district["cities"])
		var supplies := _supplies(state, root, sites, cities)
		var plan := Assignment.apply_to_candidate(state, -1, sites, district["governor"], Assignment.Policy.DELEGATE, -1, supplies, false, root)
		if plan["error"] == ERR_UNAVAILABLE:
			break  # All military-district slots are in use.
		if plan["error"] != OK:
			return plan
		events.append({"type": "ai_corps_created", "force": root, "corps": plan["corps"], "buildings": plan["buildings"]})
		available -= 1
	return {"error": OK, "events": events}


static func _ruled_cities(state: GameState, root: int) -> Array[int]:
	var cities: Array[int] = []
	for city: GameState.City in state.cities.values():
		var owner: GameState.Force = state.forces.get(city.owner)
		if city.military_status != 0 and owner != null and owner.parent_force == root:
			cities.append(city.id)
	cities.sort()
	return cities


static func _districts(state: GameState, root: int, cities: Array[int], areas: Dictionary) -> Dictionary:
	var districts := {}
	var frontier := {}
	for id: int in cities:
		var area: String = areas[str(id)]
		if not districts.has(area):
			districts[area] = {"cities": [], "frontier": 0, "leader": false, "governor": -1, "priority": -1}
		districts[area]["cities"].append(id)
		frontier[id] = Frontier.is_ordinary_frontline(state, root, id)
	for person: GameState.Person in state.persons.values():
		if person.status not in [0, 1, 2, 3]:
			continue
		var owner: GameState.Force = state.forces.get(state.person_force(person.id))
		if owner == null or owner.parent_force != root:
			continue
		var party: GameState.Army = state.armies.get(person.location)
		var home := state.building(party.service_site() if party != null else person.location)
		if home == null:
			continue
		var city: int = home.city if home is GameState.Facility else home.id
		if city not in frontier:
			continue
		var district: Dictionary = districts[areas[str(city)]]
		district["leader"] = district["leader"] or person.status in [0, 1]
		district["frontier"] += int(frontier[city])
		if party != null or not home is GameState.City or home.commander != person.id or person.status == 0:
			continue
		var priority := 1000 * (77 - person.rank if person.rank >= 0 else 0) + 850 - person.id
		if priority > district["priority"]:
			district["priority"] = priority
			district["governor"] = person.id
	return districts


static func _retains_district(state: GameState, corps: int, areas: Dictionary, districts: Dictionary) -> bool:
	var governor: GameState.Person = state.persons[state.forces[corps].ruler]
	var seat: GameState.City = state.cities.get(governor.location)
	if seat == null or seat.owner != corps or seat.commander != governor.id:
		return false
	var cities := _ruled_cities(state, state.forces[corps].parent_force)
	var served := cities.filter(func(id: int) -> bool: return state.cities[id].owner == corps)
	var district: Dictionary = districts[areas[str(seat.id)]]
	var ruler: GameState.Person = state.persons[state.forces[state.forces[corps].parent_force].ruler]
	var party: GameState.Army = state.armies.get(ruler.location)
	var post := state.building(party.service_site() if party != null else ruler.location)
	var seat_of_realm: int = post.city if post is GameState.Facility else (post.id if post != null else -1)
	return district["frontier"] > 0 and served.size() >= 2 and served == district["cities"] and seat_of_realm not in served


static func _supplies(state: GameState, root: int, sites: Array[int], cities: Array[int]) -> Vector2i:
	var court: GameState.Force = state.forces[root]
	var holdings := Assignment.district_totals(state, root, -1, sites)
	var all_soldiers := holdings[1].y
	for corps: int in Assignment.corps_ids(state, root):
		for unit: RefCounted in state.cities.values() + state.facilities.values() + state.armies.values():
			if unit.owner == corps and unit.military_status != 0:
				all_soldiers += unit.soldiers + unit.secondary_soldiers
	var root_cities := cities.filter(func(id: int) -> bool: return state.cities[id].owner == root).size()
	return Vector2i(court.funds * holdings[0].x / maxi(1, holdings[1].x),
		court.food * holdings[0].y / all_soldiers if all_soldiers > 0 else court.food * sites.size() / root_cities)
