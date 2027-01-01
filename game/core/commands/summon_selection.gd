extends "res://core/commands/patrol_selection.gd"
## Orders selected officers from their current garrisons to the calling site.

const Travel = preload("res://core/commands/personnel_return.gd")
const Transfer = preload("res://core/commands/transfer_selection.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Feedback = preload("res://core/rules/transfer_feedback.gd")

var terrain: RefCounted


func _init(campaign: GameState, force: int, city: int, map_terrain: RefCounted) -> void:
	super(campaign, force, city)
	terrain = map_terrain
	selector_variant = "summon"
	candidates = available_officers(campaign, force, city)
	selected.clear()
	if candidates.size() == 1:
		selected.assign(candidates)


static func available_officers(state: GameState, force_id: int, destination: int) -> Array[int]:
	var candidates: Array[int] = []
	if state.companion_no_personnel_relocation:
		return candidates
	var ruler: GameState.Person = state.persons[state.forces[force_id].ruler]
	for source: int in Transfer.available_destinations(state, force_id, destination):
		var garrison := state.building(source)
		if garrison.military_status != 1 or (garrison.military_flags & 0x400000) != 0:
			continue
		for id: int in garrison.officers:
			var officer: GameState.Person = state.persons[id]
			if officer.status in [2, 3] and not officer.acted:
				candidates.append(id)
		if ruler.status == 0 and ruler.location == source and not ruler.acted:
			candidates.push_front(ruler.id)
	return candidates


func arrival_days(person: GameState.Person) -> int:
	return Travel.travel_days(state, terrain, terrain.building_rect(state, person.location).get_center(), city_id)


func can_add() -> bool:
	return selector_selected.size() < candidates.size()


func can_execute() -> bool:
	return state.is_command_phase() and not state.companion_no_personnel_relocation and not selector_open and not selected.is_empty()


func prepare() -> Dictionary:
	if not can_execute():
		return {"error": ERR_UNAVAILABLE}
	var available := available_officers(state, force_id, city_id)
	var groups := {}
	for id: int in selected:
		if id not in available:
			return {"error": ERR_INVALID_PARAMETER}
		var source: int = state.persons[id].location
		if not groups.has(source):
			var officers: Array[int] = []
			groups[source] = officers
		groups[source].append(id)
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	var definitions := Definitions.new(state.scenario_id)
	var priorities := func(a: int, b: int) -> bool:
		return definitions.commander_priority(state.persons[a]) > definitions.commander_priority(state.persons[b])
	var sources := groups.keys()
	sources.sort()
	var buildings: Array[int] = []
	for source: int in sources:
		var officers: Array[int] = groups[source]
		officers.sort_custom(priorities)
		var sent := Travel.transfer(candidate, terrain, source, city_id, officers, Travel.SUMMON)
		if sent["error"] != OK:
			return sent
		buildings.append_array(sent["event"]["buildings"])
	var speakers := selected.duplicate()
	speakers.sort_custom(priorities)
	var speaker: GameState.Person = state.persons[speakers[0]]
	var ruler: GameState.Person = state.persons[state.forces[force_id].ruler]
	var speech := Feedback.prepare(candidate.rng, speaker, ruler, force_id, Transfer.site_name(state, city_id))
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "events": [speech], "buildings": buildings}


func _sort_key(person_id: int, _selected_order: bool) -> int:
	return 250 - state.persons[person_id].location
