extends RefCounted
## Officer parties travel between garrisons and to mission destinations.

const Commander = preload("res://core/rules/city_commander.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Corps = preload("res://core/commands/corps_assignment.gd")
const SUMMON := 21
const TRANSFER := 22


static func can_depart(garrison: RefCounted) -> bool:
	return garrison != null and garrison.military_status == 1 and not garrison.under_construction and (garrison.military_flags & 0x400000) == 0


static func dispatch(state: GameState, site_id: int, person: GameState.Person, order: int, origin: Vector2i, days: int) -> GameState.Army:
	return dispatch_party(state, site_id, [person.id], order, origin, days)


static func diplomatic_days(origin: Vector2i, destination: Vector2i) -> int:
	return maxi(10, (days_between(origin, destination) + 9) / 10 * 10)


static func dispatch_diplomat(state: GameState, site: int, envoy: GameState.Person, order: int, origin: Vector2i, destination: Vector2i) -> GameState.Army:
	var party := dispatch(state, site, envoy, order, origin, diplomatic_days(origin, destination))
	if party != null:
		party.diplomatic_destination = destination
	return party


static func advance_diplomat(party: GameState.Army, destination: Vector2i) -> Dictionary:
	if party.diplomatic_destination == Vector2i(-1, -1):
		party.diplomatic_destination = destination
	if party.personnel_days > 0:
		party.position = Vector2i(Vector2(party.position).lerp(Vector2(party.diplomatic_destination), 1.0 / party.personnel_days).round())
		party.personnel_days -= 1
	return {"error": OK, "events": []}


static func return_diplomat(state: GameState, terrain: RefCounted, party: GameState.Army, interrupted := false) -> Dictionary:
	var origin := party.diplomatic_destination if party.diplomatic_destination != Vector2i(-1, -1) else party.position
	var home := state.building(party.personnel_site)
	if home == null or home.owner != party.owner or home.military_status == 0 or home.under_construction:
		party.personnel_site = closest_owned_site(state, origin, party.owner)
		home = state.building(party.personnel_site)
		if home == null:
			return {"error": ERR_UNAVAILABLE, "reason": "The envoy needs a represented receiving garrison", "army": party.id}
	var events: Array[Dictionary] = []
	if interrupted and (party.owner == state.player_force or (state.forces[party.owner].relation_flags & 1) != 0):
		events.append(Feedback.diplomatic_interruption(state, party, home))
	var distance := travel_days(state, terrain, origin, party.personnel_site)
	party.personnel_days = interrupted_days(distance, party.personnel_days, true) if interrupted else distance
	party.position = origin
	party.diplomatic_destination = Vector2i(-1, -1)
	party.source_city = home.id if home is GameState.City else home.city
	party.target_building = party.source_city
	match party.order_type:
		33:
			party.gift_target = -1
			party.gift_roll = -1
		34:
			party.relief_recipient = -1
			party.relief_objective = -1
			party.relief_roll = -1
		35:
			party.prisoner_request = -1
			party.prisoner_holder = -1
		36:
			party.surrender_recipient = -1
			party.surrender_roll = -1
	party.order_type = 37
	var envoy: GameState.Person = state.persons[party.officers[0]]
	envoy.formation_position = 9
	envoy.timer_days = 0
	return {"error": OK, "events": events}


static func transfer(state: GameState, terrain: RefCounted, source: int, destination: int, people: Array[int], order := TRANSFER) -> Dictionary:
	var departure := state.building(source)
	var station := state.building(destination)
	var former: GameState.Force = state.forces.get(departure.owner) if departure != null else null
	var receiving: GameState.Force = state.forces.get(station.owner) if station != null else null
	if former == null or receiving == null or former.parent_force != receiving.parent_force or source == destination:
		return {"error": ERR_INVALID_PARAMETER}
	var origin: Vector2i = terrain.building_rect(state, source).get_center()
	var party := dispatch_party(state, source, people, order, origin, travel_days(state, terrain, origin, destination))
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No personnel slot is available"}
	party.target_building = destination
	var changed: Array[int] = []
	if former.id != receiving.id:
		if order == TRANSFER and former.id == former.parent_force and former.ruler in people:
			changed = Corps.reassign_ruler_destination(state, station, destination, receiving, former)
		else:
			party.owner = receiving.id
			changed = Corps.repair_departed_governor(state, former)
	return {"error": OK, "event": {"type": "officer_transfer", "party": party.id,
		"source": source, "destination": destination, "officers": people, "buildings": changed}}


static func dispatch_party(state: GameState, site_id: int, people: Array[int], order: int, origin: Vector2i, days: int) -> GameState.Army:
	var id := _available_slot(state)
	if id < 0:
		return null
	var site: RefCounted = state.cities[site_id] if site_id < 50 else state.facilities[site_id - 50]
	var party := GameState.Army.new()
	party.id = id
	party.owner = site.owner
	party.source_city = site_id if site_id < 50 else site.city
	party.target_building = party.source_city
	party.personnel_site = site_id
	party.position = origin
	party.formation = -1
	party.military_status = 1
	party.military_flags = 2 | 0x1000000
	party.order_type = order
	party.personnel_days = days
	party.officers.assign(people)
	for person_id: int in people:
		var person: GameState.Person = state.persons[person_id]
		person.acted = true
		person.location = id
		site.officers.erase(person_id)
		if site.commander == person_id:
			site.commander = -1
	Commander.select(state, site)
	state.armies[id] = party
	return party


static func _available_slot(state: GameState) -> int:
	for slot in range(250, 1100):
		if not state.armies.has(slot):
			return slot
	return -1


static func receiving_site(state: GameState, army: GameState.Army) -> int:
	var home := state.building(army.source_city)
	if home != null and home.owner == army.owner and home.military_status != 0:
		return army.source_city
	return closest_owned_site(state, army.position, army.owner)


static func closest_owned_site(state: GameState, position: Vector2i, owner: int, cities_only := false, represented_only := false) -> int:
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var origin := (position / 5) * 5 + Vector2i(2, 2)
	var closest := -1
	var distance := 0x7fffffff
	for id: int in (50 if cities_only else reference["buildings"].size()):
		var building := state.building(id)
		var entry: Dictionary = reference["buildings"][id]
		var center: Vector2i
		if building != null:
			if building.owner != owner or building.military_status == 0 or building.under_construction:
				continue
			if building.building_type in range(BuildingTypes.BUILDING_CLASSES.size()) and BuildingTypes.BUILDING_CLASSES[building.building_type] in [7, 8, 9, 10]:
				continue
			center = building.cell * 5 + Vector2i(2, 2)
		else:
			if represented_only or not entry["can_station_officers"] or int(entry["owner"]) != owner:
				continue
			center = Vector2i(int(entry["center"][0]), int(entry["center"][1]))
			center = (center / 5) * 5 + Vector2i(2, 2)
		var candidate := roundi(origin.distance_to(center))
		if candidate < distance:
			distance = candidate
			closest = id
	return closest


static func to_city(state: GameState, terrain: RefCounted, destination: GameState.City, origin_cell: Vector2i, people: Array[int]) -> Dictionary:
	return to_site(state, terrain, destination.id, origin_cell, people)


static func to_site(state: GameState, terrain: RefCounted, site_id: int, origin_cell: Vector2i, people: Array[int]) -> Dictionary:
	var id := _available_slot(state)
	if id < 0:
		return {"error": ERR_UNAVAILABLE, "reason": "No slot is available for the returning party"}
	var destination := state.building(site_id)
	var origin := origin_cell * 5 + Vector2i(2, 2)
	var party := GameState.Army.new()
	party.id = id
	party.owner = destination.owner
	party.source_city = site_id if site_id < 50 else destination.city
	party.target_building = party.source_city
	party.personnel_site = site_id
	party.position = origin
	party.formation = -1
	party.military_status = 1
	party.military_flags = 2 | 0x1000000
	party.order_type = 37
	party.personnel_days = travel_days(state, terrain, origin, site_id)
	party.officers.assign(people)
	for person_id: int in people:
		var person: GameState.Person = state.persons[person_id]
		person.location = id
		person.formation_position = 9
		person.timer_days = 0
	state.armies[id] = party
	return {"error": OK, "party": id}


static func travel_days(state: GameState, terrain: RefCounted, origin: Vector2i, site_id: int) -> int:
	var location: Rect2i = terrain.building_rect(state, site_id)
	return days_between(origin, location.get_center())


static func days_between(origin: Vector2i, destination: Vector2i) -> int:
	return (int(origin.distance_to(destination)) + 29) / 30


static func interrupted_days(distance: int, remaining: int, rounded_outbound: bool) -> int:
	if rounded_outbound:
		var rounded := maxi(10, (distance + 9) / 10 * 10)
		return mini(distance, rounded - remaining) if rounded >= remaining else distance
	return distance - remaining if distance >= remaining else distance


static func mission_roll(state: GameState, officer_id: int, target_id: int) -> int:
	var day := (state.year - 130) * 360 + (state.month - 1) * 30 + state.day - 1
	var choice := RandomNumberGenerator.new()
	choice.seed = (maxi(target_id, 1) + officer_id) * maxi(day, 1)
	return choice.randi_range(0, 99)
