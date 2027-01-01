extends RefCounted
## Materialize selected registry entries for one start, then resolve their
## opening compatibility, residence and allegiance.

const Registration := preload("res://core/commands/officer_registration.gd")
const Encoding := preload("res://core/data/original_text_encoding.gd")
const Patrol := preload("res://core/rules/patrol.gd")
const Commander := preload("res://core/rules/city_commander.gd")

const MAX_NEW_FORCES := 8
const FORCE_COLORS := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 36, 10, 11, 12, 13, 14, 15, 16, 17, 18,
	19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 43, 42, 47, 38, 39,
	34, 41, 45, 37, 44, 48, 46, 35, 40, 49]


static func free_force_slots(state: GameState) -> Array[int]:
	var slots: Array[int] = []
	for id in 50:
		if not state.forces.has(id):
			slots.append(id)
			if slots.size() == MAX_NEW_FORCES:
				break
	return slots


static func city_available(city: GameState.City) -> bool:
	return city.military_status != 0 and city.owner < 0 and city.id not in range(45, 50)


static func valid_courts(state: GameState, setup: Dictionary) -> bool:
	var courts: Dictionary = setup.get("courts", {})
	if courts.is_empty():
		return true
	var slots := free_force_slots(state)
	var rulers := {}
	var cities := {}
	for id: int in courts:
		var first_seat: Dictionary = courts[id]
		var ruler: int = first_seat["ruler"]
		var city: GameState.City = state.cities.get(first_seat["city"])
		var record: Dictionary = setup["records"].get(ruler, {})
		if id not in slots or record.is_empty() or not eligible(record, state.year, state.head_mode, true) \
				or city == null or not city_available(city) or rulers.has(ruler) or cities.has(city.id):
			return false
		rulers[ruler] = true
		cities[city.id] = true
	return true


static func eligible(record: Dictionary, year: int, mode: int, deploying := false) -> bool:
	if mode == 1:
		return true
	var age: int = year + 1 - record["birth_year"]
	return age <= 90 and (not deploying or age >= 15)


static func start(state: GameState, setup: Dictionary) -> void:
	if setup.is_empty():
		return
	var records: Dictionary = setup["records"]
	var appearances: Array = setup["appearances"]
	var placements: Dictionary = setup["placements"]
	var courts: Dictionary = setup.get("courts", {})
	var founders := {}
	for id: int in courts:
		founders[courts[id]["ruler"]] = id
	var ids: Array[int] = []
	for id: int in records:
		var record: Dictionary = records[id]
		if (not appearances.has(id) and not placements.has(id) and not founders.has(id)) or not eligible(record, state.year, state.head_mode):
			continue
		var officer := Registration.person_from_record(id, record, state.persons)
		officer.compatibility = 150
		state.persons[id] = officer
		state.registered_officer_texts[str(id)] = {
			"courtesy": Encoding.encode(record["courtesy"]).hex_encode(),
			"biography": Encoding.encode(record["biography"], true).hex_encode(),
		}
		ids.append(id)
	ids.sort()
	for id in ids:
		_resolve_affinity(state, records, id, [])
	for id: int in founders:
		var force_id: int = founders[id]
		_found_court(state, force_id, state.persons[id], state.cities[courts[force_id]["city"]])
	var residences: Array[int] = []
	for site in range(184):
		if site not in range(45, 50) and state.building(site) != null:
			residences.append(site)
	var unresolved := ids.duplicate()
	for id: int in founders:
		unresolved.erase(id)
	for attempt in ids.size():
		for id in unresolved.duplicate():
			if _place_officer(state, state.persons[id], placements.get(id, {}), residences):
				unresolved.erase(id)
		if unresolved.is_empty():
			break
	for id in unresolved:
		var orphan: GameState.Person = state.persons[id]
		orphan.status = 8


static func _found_court(state: GameState, id: int, ruler: GameState.Person, seat: GameState.City) -> void:
	var force := GameState.Force.new()
	force.id = id
	force.parent_force = id
	force.ruler = ruler.id
	force.relation_flags = 0xf00
	force.relation_link = -1
	force.base_reputation = 100
	force.ai_orders_enabled = true
	force.color = FORCE_COLORS[id]
	force.emblem = ruler.emblem
	force.rank = 8
	force.relations.resize(50)
	force.relations.fill(50)
	for other: GameState.Force in state.forces.values():
		other.relations[id] = 50
	force.funds = 3000 + 2 * DevelopmentRules.projected_yield(state, seat, DevelopmentRules.COMMERCE)
	force.food = 30000 + 2 * DevelopmentRules.projected_yield(state, seat, DevelopmentRules.AGRICULTURE)
	state.forces[id] = force
	ruler.status = 0
	ruler.location = seat.id
	seat.owner = id
	Commander.make_commander(state, seat, ruler.id)
	force.reputation = ReputationRules.calculate(state, id)
	var recruits := seat.military_population / 10
	seat.military_population -= recruits
	seat.soldiers = mini(seat.max_garrison, seat.soldiers + mini(12000, recruits + 5000))
	seat.morale = 40 + roundi(sqrt(force.reputation))

static func _resolve_affinity(state: GameState, records: Dictionary, id: int, chain: Array[int]) -> int:
	var officer: GameState.Person = state.persons[id]
	if officer.compatibility < 150:
		return officer.compatibility
	var reference := _person(state, records[id]["affinity_officer"])
	var parent := _person(state, officer.parent)
	if reference == null:
		reference = parent
	if reference == null or reference.id == id or reference.id in chain:
		officer.compatibility = state.rng.randi_range(0, 149)
	elif reference.compatibility == 150:
		chain.append(id)
		officer.compatibility = _resolve_affinity(state, records, reference.id, chain)
		chain.pop_back()
	else:
		officer.compatibility = reference.compatibility
	if parent != null:
		officer.kinship_group = parent.kinship_group if parent.kinship_group >= 0 else parent.id
	return officer.compatibility


static func _person(state: GameState, id: int) -> GameState.Person:
	var person: GameState.Person = state.persons.get(id)
	return person if person != null and not person.surname_code.is_empty() else null


static func _place_officer(state: GameState, officer: GameState.Person, assignment: Dictionary, residences: Array[int]) -> bool:
	var site_id: int = assignment.get("city", -1)
	var serving: bool = assignment.get("serving", false)
	if site_id < 0 and state.scenario_id == 18 and officer.character_key in [664, 665]:
		site_id = 17 if officer.character_key == 664 else 28
		serving = true
	var is_deployed := site_id >= 0
	if not is_deployed:
		var parent := _person(state, officer.parent)
		if parent != null and parent.status != 8:
			site_id = parent.location
			if state.building(site_id) == null:
				return false
		elif not residences.is_empty():
			site_id = residences[state.rng.randi_range(0, residences.size() - 1)]
	var site = state.building(site_id)
	if site == null:
		return false
	officer.location = site_id
	var unborn := state.head_mode != 1 and state.year < officer.birth_year_offset + 144
	if unborn:
		officer.status = 6 if is_deployed else 7
	elif is_deployed:
		officer.status = 5
		var corps: GameState.Force = state.forces.get(site.owner)
		if serving and corps != null:
			var realm: GameState.Force = state.forces[corps.parent_force]
			var ruler: GameState.Person = state.persons[realm.ruler]
			var distance := Patrol.compatibility_distance(officer.compatibility, ruler.compatibility)
			officer.status = 3
			officer.service_year_offset = state.year - 130
			officer.force_affinity[realm.id] = 95 - distance / 2 + state.rng.randi_range(0, 4)
			site.officers.append(officer.id)
			Commander.select(state, site)
	else:
		officer.status = 6
	return true
