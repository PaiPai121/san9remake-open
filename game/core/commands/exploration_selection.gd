extends PatrolSelection
## Officers and a common target selected for exploration.

const Exploration = preload("res://core/commands/exploration.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Transfer = preload("res://core/commands/transfer_selection.gd")

var terrain: RefCounted
var destinations: Array[int] = []
var destination := -1


func _init(campaign: GameState, force: int, city: int, map_terrain: RefCounted, multi := false) -> void:
	super(campaign, force, city)
	terrain = map_terrain
	single_selection = not multi
	selector_variant = "companion_exploration" if multi else "patrol"
	candidates = Exploration.candidates(state, city_id, force_id)
	candidates.sort_custom(func(a: int, b: int) -> bool: return state.persons[a].effective_politics > state.persons[b].effective_politics)
	selected.assign(candidates.slice(0, 1))
	for id: int in terrain.building_rects.keys() + terrain.construction_districts.keys():
		if Exploration.can_search_site(state, force_id, id):
			destinations.append(id)
	destinations.sort()
	if destinations.size() == 1:
		destination = destinations[0]


func can_add() -> bool:
	return single_selection or selector_selected.size() < 850 - state.armies.size()


func city_targets() -> Array[int]:
	return destinations.filter(func(id: int) -> bool: return id < 50)


func facility_targets() -> Array[int]:
	return destinations.filter(func(id: int) -> bool: return id >= 50)


func army_targets() -> Array[int]:
	return []


func destination_name(id: int) -> PackedByteArray:
	var site := CampaignLoader.exploration_site(state, id)
	if site == null:
		return PackedByteArray()
	return site.name_code if site.building_type < 0 else Transfer.site_name(state, id)


func days_to(id: int) -> int:
	return Exploration.mission_days(state, terrain, city_id, id)


func can_execute() -> bool:
	return state.is_command_phase() and not selector_open and not selected.is_empty() and selected.size() <= 850 - state.armies.size() and destination in destinations


func prepare() -> Dictionary:
	if not can_execute():
		return {"error": ERR_UNAVAILABLE}
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	for person_id in selected:
		var result := Exploration.start_at_site(candidate, city_id, person_id, destination, terrain)
		if result["error"] != OK:
			return result
	var speech := Feedback.exploration_departure(candidate, candidate.persons[selected[0]], force_id, destination)
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "events": [speech]}


func _sort_key(person_id: int, selected_order: bool) -> int:
	return super._sort_key(person_id, selected_order) if single_selection else state.persons[person_id].effective_politics
