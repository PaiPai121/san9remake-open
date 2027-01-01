extends "res://core/commands/patrol_selection.gd"
## Selects the destination and officers for a transfer between owned garrisons.

const Travel = preload("res://core/commands/personnel_return.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const Feedback = preload("res://core/rules/transfer_feedback.gd")
const BuildingNames = preload("res://core/data/building_names.gd")

var terrain: RefCounted
var destinations: Array[int]
var destination := -1


func _init(campaign: GameState, force: int, city: int, map_terrain: RefCounted) -> void:
	super(campaign, force, city)
	terrain = map_terrain
	selector_variant = "transfer"
	candidates = available_officers(state, force_id, city_id)
	selected.clear()
	if candidates.size() == 1:
		selected.assign(candidates)
	destinations = available_destinations(state, force_id, city_id)
	if destinations.size() == 1:
		destination = destinations[0]


static func available_officers(campaign: GameState, force: int, source: int) -> Array[int]:
	var site := campaign.building(source)
	var officers: Array[int] = []
	if campaign.companion_no_personnel_relocation or site == null or site.owner != force or site.military_status in [0, 6] or (site.military_flags & 0x400000) != 0:
		return officers
	for id: int in site.officers:
		if not campaign.persons[id].acted:
			officers.append(id)
	return officers


static func available_destinations(campaign: GameState, force: int, source: int) -> Array[int]:
	var sites: Array[int] = []
	var realm: int = campaign.forces[force].parent_force
	for group: Dictionary in [campaign.cities, campaign.facilities]:
		for site: RefCounted in group.values():
			var id: int = site.id if site is GameState.City else 50 + site.id
			var owner: GameState.Force = campaign.forces.get(site.owner)
			if id == source or owner == null or owner.parent_force != realm or site.military_status == 0 or site.under_construction:
				continue
			if site.building_type in range(BuildingTypes.BUILDING_CLASSES.size()) and int(BuildingTypes.BUILDING_CLASSES[site.building_type]) <= 6:
				sites.append(id)
	sites.sort()
	return sites


func can_add() -> bool:
	return selector_selected.size() < candidates.size()


func can_execute() -> bool:
	return state.is_command_phase() and not state.companion_no_personnel_relocation and not selector_open and not selected.is_empty() and destination in destinations


func travel_days() -> int:
	return days_to(destination)


func days_to(target: int) -> int:
	return -1 if target < 0 else Travel.travel_days(state, terrain, terrain.building_rect(state, city_id).get_center(), target)


func destination_name(id: int) -> PackedByteArray:
	return site_name(state, id)


static func site_name(campaign: GameState, id: int) -> PackedByteArray:
	return BuildingNames.short_name(campaign.building(id))


func city_targets() -> Array[int]:
	return destinations.filter(func(id: int) -> bool: return id < 50)


func facility_targets() -> Array[int]:
	return destinations.filter(func(id: int) -> bool: return id >= 50)


func army_targets() -> Array[int]:
	return []


func prepare() -> Dictionary:
	if not can_execute() or destination not in available_destinations(state, force_id, city_id):
		return {"error": ERR_UNAVAILABLE}
	var available := available_officers(state, force_id, city_id)
	var people: Array[int] = selected.duplicate()
	if people.any(func(id: int) -> bool: return id not in available):
		return {"error": ERR_INVALID_PARAMETER}
	var definitions := Definitions.new(state.scenario_id)
	people.sort_custom(func(a: int, b: int) -> bool:
		return definitions.commander_priority(state.persons[a]) > definitions.commander_priority(state.persons[b]))
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var moved := Travel.transfer(candidate, terrain, city_id, destination, people)
	if moved["error"] != OK:
		return moved
	var speaker: GameState.Person = state.persons[people[0]]
	var ruler: GameState.Person = state.persons[state.forces[force_id].ruler]
	var speech := Feedback.prepare(candidate.rng, speaker, ruler, force_id, destination_name(destination))
	if speech.is_empty():
		return {"error": ERR_UNAVAILABLE}
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "event": moved["event"], "events": [speech], "buildings": moved["event"]["buildings"]}


func _sort_key(person_id: int, _selected_order: bool) -> int:
	var person: GameState.Person = state.persons[person_id]
	var rank := 78 if person.status == 0 else (77 - person.rank if person.rank >= 0 else 0)
	return (10 - person.status) * 0x100000 + rank * 0x400 + person.effective_leadership + person.effective_strength + person.effective_intelligence + person.effective_politics
