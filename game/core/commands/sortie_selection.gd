extends RefCounted
## Mutable choices in the original sortie composition window. No campaign
## state is changed until the later confirmation and execution steps.

const TacticAvailability = preload("res://core/rules/tactic_availability.gd")
const Launch = preload("res://core/commands/army_launch.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Combat = preload("res://core/rules/combat_stats.gd")
const Path = preload("res://core/sim/campaign_path.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const Memory = preload("res://core/commands/sortie_memory.gd")
const Vision = preload("res://core/rules/companion_vision.gd")
const TACTIC_FAMILIES := [[2, 1, 0], [5, 4, 3], [8, 7, 6], [11, 10, 9], [26, 30, 29, 25, 22, 24, 23, 21, 28, 27]]
const OFFICER_MENTAL_ORDER := [30, 29, 28, 27, 26, 25, 24, 23, 22, 21]
const FORMATION_TACTIC_FAMILY := {0: 0, 1: 0, 3: 1, 4: 3, 6: 2, 7: 4, 8: 3}
const FORMATION_GROUPS := [[0, 1, 15, 18, 19], [2, 3, 16, 17], [2, 5, 6, 16], [4, 5, 8], [6, 7], [8, 9, 10, 11]]

var state: GameState
var single_selection := false
var force_id: int
var city_id: int
var definitions: RefCounted
var candidates: Array[int] = []
var selected: Array[int] = []
var selector_candidates: Array[int] = []
var selector_variant := "patrol"
var selector_selected: Array[int] = []
var selector_open := false
var land_choices: Array[int] = []
var ship_choices: Array[int] = []
var formation := -1
var ship := -1
var soldiers := 0
var maximum_soldiers := 0
var placements: Dictionary = {}
var tactics: Dictionary = {}
var attack_nearby := false
var allow_retreat := false
var pursue := false
var attack_after := false
var departure_delay := 0
var route_waypoint := -1
var remembered_leader := -1
var error: Error = OK


func _init(campaign: GameState, force: int, city: int) -> void:
	state = campaign
	force_id = force
	city_id = city
	definitions = Definitions.new(state.scenario_id, state)
	var eligibility: Dictionary = Launch.eligibility(state, force_id, city_id)
	if eligibility["error"] != OK or not eligibility.get("available", false):
		error = ERR_UNAVAILABLE
		return
	candidates.assign(eligibility["people"])
	if candidates.size() == 1:
		selected = candidates.duplicate()
		error = _refresh_choices()


func open_selector() -> bool:
	if selector_open or candidates.size() < 2:
		return false
	_sort_people(candidates)
	selector_candidates = candidates.duplicate()
	selector_selected = selected.duplicate()
	if selector_selected.is_empty() and state.companion_sortie_memory:
		for leader: int in Memory.leaders(state, candidates):
			var group := Memory.members(state, candidates, leader)
			if group.size() >= 3:
				selector_selected = group
				break
	selector_open = true
	return true


func can_add() -> bool:
	return selector_open and selector_selected.size() < 5


func toggle(person_id: int) -> bool:
	if not selector_open or not selector_candidates.has(person_id):
		return false
	if selector_selected.has(person_id):
		selector_selected.erase(person_id)
		return true
	if not can_add():
		return false
	selector_selected.append(person_id)
	return true


func select_all() -> void:
	for id: int in selector_candidates:
		if not selector_selected.has(id) and can_add():
			selector_selected.append(id)


func clear() -> void:
	if selector_open:
		selector_selected.clear()


func move_selected_first() -> void:
	if not selector_open:
		return
	var selected_count := selector_selected.size()
	while true:
		var first := 0
		while first < selector_candidates.size() and selector_selected.has(selector_candidates[first]):
			first += 1
		if first >= selected_count:
			return
		var next := first
		while next < selector_candidates.size() and not selector_selected.has(selector_candidates[next]):
			next += 1
		var previous := selector_candidates[first]
		selector_candidates[first] = selector_candidates[next]
		selector_candidates[next] = previous


func close_selector(accept: bool) -> void:
	if not selector_open or (accept and selector_selected.is_empty()):
		return
	if accept:
		candidates.assign(selector_candidates)
		selected.clear()
		for id: int in selector_candidates:
			if selector_selected.has(id):
				selected.append(id)
		_sort_people(selected)
		error = _refresh_choices()
	selector_candidates.clear()
	selector_selected.clear()
	selector_open = false


func select_formation(value: int) -> Error:
	if value not in land_choices:
		return ERR_INVALID_PARAMETER
	if value != formation:
		formation = value
		_reset_placements()
	return OK


func select_ship(value: int) -> Error:
	if value not in ship_choices:
		return ERR_INVALID_PARAMETER
	ship = value
	return OK


func select_tactic(person_id: int, tactic: int) -> Error:
	if person_id not in selected or tactic < -1 or tactic >= 41:
		return ERR_INVALID_PARAMETER
	if tactic != -1 and tactic not in tactic_choices(person_id):
		return ERR_UNAVAILABLE
	tactics[person_id] = tactic
	return OK


func tactic_choices(person_id: int) -> Array[int]:
	var choices: Array[int] = []
	if person_id not in selected:
		return choices
	var levels := TacticAvailability.levels(state, state.persons[person_id])
	for tactic in 31:
		if tactic not in [19, 20] and int(definitions.tactic_groups[tactic]) in [0, 1, 2, 3, 6, 7, 8] and levels[tactic] > 0:
			choices.append(tactic)
	return choices


func configure_formation_tactics() -> void:
	if FORMATION_TACTIC_FAMILY.has(formation):
		configure_tactics(FORMATION_TACTIC_FAMILY[formation])


func configure_tactics(family: int) -> void:
	for id: int in selected:
		var person: GameState.Person = state.persons[id]
		var priority: Array = TACTIC_FAMILIES[4 if person.intelligence - person.strength > 15 else family]
		var available := tactic_choices(id)
		for tactic: int in priority:
			if tactic in available:
				tactics[id] = tactic
				break


func cycle_officer_tactic(person_id: int, family: int, reverse: bool) -> void:
	var priority: Array = OFFICER_MENTAL_ORDER if family == 4 else TACTIC_FAMILIES[family]
	var available := tactic_choices(person_id)
	var choices := priority.filter(func(tactic: int) -> bool: return tactic in available)
	if not choices.is_empty():
		tactics[person_id] = _cycled(choices, tactics[person_id], reverse)


func cycle_formation(group: int, reverse: bool) -> void:
	var choices := land_choices.filter(func(value: int) -> bool: return value in FORMATION_GROUPS[group])
	if not choices.is_empty():
		var roster := _slot_roster()
		formation = _cycled(choices, formation, reverse)
		_place_roster(roster)


func cycle_ship(reverse: bool) -> void:
	if not ship_choices.is_empty():
		ship = _cycled(ship_choices, ship, reverse)


func recall_formation(reverse: bool) -> bool:
	if not state.companion_sortie_memory:
		return false
	var leaders := Memory.leaders(state, candidates)
	if leaders.is_empty():
		return false
	var leader := _cycled(leaders, remembered_leader, reverse)
	var roster := Memory.members(state, candidates, leader)
	var record: Dictionary = state.sortie_memory[str(leader)]
	selected = roster.duplicate()
	selected.erase(leader)
	selected.push_front(leader)
	tactics.clear()
	error = _refresh_choices()
	if error != OK:
		return false
	formation = int(record["formation"]) if int(record["formation"]) in land_choices else (6 if 6 in land_choices else land_choices[0])
	if int(record["ship"]) in ship_choices:
		ship = int(record["ship"])
	if int(record["soldiers"]) > 0:
		soldiers = mini(soldiers, int(record["soldiers"]))
	if bool(record["leave_first"]) and roster.size() <= 4:
		roster.push_front(-1)
	_place_roster(roster)
	remembered_leader = leader
	return true


func sort_placements(attribute: StringName) -> void:
	var roster: Array[int] = _slot_roster().filter(func(id: int) -> bool: return id >= 0)
	for index in range(1, roster.size()):
		var officer := roster[index]
		var score: int = state.persons[officer].get(attribute)
		var destination := index
		while destination > 0 and score > int(state.persons[roster[destination - 1]].get(attribute)):
			roster[destination] = roster[destination - 1]
			destination -= 1
		roster[destination] = officer
	_place_roster(roster)


func protect_strategist() -> void:
	var positions: Array = definitions.formation_positions[formation]
	var rear := positions.find_custom(func(position: int) -> bool: return position in range(3, 9))
	if rear < 0:
		return
	var people: Array[int] = _slot_roster().filter(func(id: int) -> bool: return id >= 0)
	var strategist := people[0]
	for id: int in people:
		if state.persons[id].intelligence > state.persons[strategist].intelligence:
			strategist = id
	people.erase(strategist)
	var roster: Array[int] = []
	for slot in maxi(rear + 1, selected.size()):
		roster.append(strategist if slot == rear else (-1 if people.is_empty() else people.pop_front()))
	_place_roster(roster)


func prefer_rear_placements() -> void:
	var positions: Array = definitions.formation_positions[formation]
	var people: Array[int] = _slot_roster().filter(func(id: int) -> bool: return id >= 0)
	var rear := positions.filter(func(position: int) -> bool: return position in range(3, 9)).size()
	var roster: Array[int] = []
	for index in positions.size():
		var eligible: bool = int(positions[index]) in range(3, 9) if selected.size() <= rear else index >= positions.size() - selected.size()
		roster.append(people.pop_front() if eligible and not people.is_empty() else -1)
	_place_roster(roster)


func _slot_roster() -> Array[int]:
	var result: Array[int] = []
	for position: int in definitions.formation_positions[formation]:
		var person: Variant = placements.find_key(position)
		result.append(-1 if person == null else int(person))
	return result


func _place_roster(roster: Array[int]) -> void:
	var positions: Array = definitions.formation_positions[formation]
	placements.clear()
	for index in roster.size():
		if roster[index] >= 0:
			placements[roster[index]] = int(positions[index])


static func _cycled(choices: Array, current: int, reverse: bool) -> int:
	var index := choices.find(current)
	return choices[0] if index < 0 else choices[posmod(index + (-1 if reverse else 1), choices.size())]


func assignments() -> Array:
	var result := []
	for person_id: int in selected:
		result.append({"position": int(placements[person_id]), "tactic": int(tactics[person_id])})
	return result


func set_soldiers(value: int) -> Error:
	if value < 0 or value > maximum_soldiers:
		return ERR_INVALID_PARAMETER
	soldiers = value
	return OK


## Final sortie settings are kept separate from the live campaign until the
## target and confirmation have both been accepted.
func set_orders(attack: bool, retreat: bool, pursuit: bool, after_attack: bool, delay: int) -> Error:
	if delay < 0 or delay > 9:
		return ERR_INVALID_PARAMETER
	attack_nearby = attack
	allow_retreat = retreat
	pursue = pursuit
	attack_after = after_attack
	departure_delay = delay
	return OK


func swap_placements(first: int, second: int) -> Error:
	if not placements.has(first) or not placements.has(second):
		return ERR_INVALID_PARAMETER
	var previous: int = placements[first]
	placements[first] = placements[second]
	placements[second] = previous
	return OK


func move_to_position(person_id: int, position: int) -> Error:
	if not placements.has(person_id):
		return ERR_INVALID_PARAMETER
	var permitted := false
	for value: Variant in definitions.formation_positions[formation]:
		if int(value) == position and position < 9:
			permitted = true
			break
	if not permitted:
		return ERR_INVALID_PARAMETER
	for other: int in placements:
		if other != person_id and int(placements[other]) == position:
			return swap_placements(person_id, other)
	placements[person_id] = position
	return OK


func cost() -> int:
	return int(definitions.formation_parameter(formation, "cost")) + int(definitions.formation_parameter(ship, "cost")) if formation >= 0 and ship >= 0 else 0


func preview(formation_id: int) -> Dictionary:
	if selected.is_empty() or formation_id < 0 or formation_id >= definitions.formation_combat.size():
		return {"error": ERR_INVALID_PARAMETER}
	var leader: GameState.Person = state.persons[selected[0]]
	var leadership := leader.effective_leadership
	var power := Combat._power(leadership, soldiers, 10, state.building(city_id).morale, 1)
	var skill := maxi(1, (mini(leadership, 60) / 3) * 2) + maxi(0, mini(leadership, 80) - 60) + maxi(0, leadership * 2 - 160)
	var skill_root := int(floor(sqrt(float(skill * 100)) + 0.5))
	var soldier_root := int(floor(sqrt(float(soldiers)) + 0.5))
	var wall := soldier_root * skill_root / 3000 + 1 + maxi(0, int(definitions.formation_parameter(formation_id, "wall")) - 2) / 9 * 3
	return {"error": OK, "values": [power * int(definitions.formation_parameter(formation_id, "attack")) * 2 / 25,
		power * int(definitions.formation_parameter(formation_id, "siege")) * 2 / 25, wall,
		power * int(definitions.formation_parameter(formation_id, "defense")) * 2 / 15, int(definitions.formation_parameter(formation_id, "speed"))]}


func can_execute() -> bool:
	return error == OK and not selector_open and not selected.is_empty() and formation >= 0 and ship >= 0 and soldiers > 0 and cost() <= state.forces[force_id].funds


func travel_days(terrain: RefCounted, target: int) -> Dictionary:
	return route_to(terrain, target, route_waypoint)


func route_to(terrain: RefCounted, target: int, waypoint: int) -> Dictionary:
	if not can_execute() or (waypoint >= 0 and not terrain.can_plot_waypoint(city_id, target, waypoint)):
		return {"error": ERR_INVALID_PARAMETER}
	var path := Path.new(terrain)
	var land := int(definitions.formation_parameter(formation, "speed"))
	var water := int(definitions.formation_parameter(ship, "speed"))
	if can_target_building(target):
		return path.building_travel_days(state, city_id, target, land, water, waypoint)
	if target in army_targets():
		return path.intercept_travel_days(state, city_id, target, land, water, waypoint)
	return {"error": ERR_INVALID_PARAMETER}


## City, facility and army targets retain their military-slot identifiers.
func can_target_building(target: int) -> bool:
	var site := state.building(target)
	if site == null or target == city_id or site.under_construction:
		return false
	if site.military_status == 0:
		return false
	if site is GameState.Facility and BuildingTypes.is_obstacle_type(site.building_type):
		return true
	if not BuildingTypes.is_garrison_type(site.building_type):
		return false
	if site.owner == -1:
		return BuildingTypes.is_unoccupied_garrison(site)
	var owner: GameState.Force = state.forces.get(site.owner)
	return owner != null and state.forces.has(owner.parent_force)


func city_targets() -> Array[int]:
	var result: Array[int] = []
	for id: int in state.cities:
		if can_target_building(id):
			result.append(id)
	result.sort()
	return result


func facility_targets() -> Array[int]:
	var result: Array[int] = []
	for id: int in state.facilities:
		if can_target_building(id + 50):
			result.append(id + 50)
	result.sort()
	return result


func army_targets() -> Array[int]:
	return hostile_army_targets(state, force_id)


static func hostile_army_targets(state: GameState, force_id: int) -> Array[int]:
	var result: Array[int] = []
	var observers := Vision.observers(state)
	for id: int in state.armies:
		var army: GameState.Army = state.armies[id]
		var root: int = state.forces[army.owner].parent_force if state.forces.has(army.owner) else -1
		if army.military_status != 0 and (army.military_flags & 10) == 8 and army.soldiers > 0 and root >= 0 \
				and root != state.forces[force_id].parent_force and Vision.visible(state, id, observers):
			result.append(id)
	result.sort()
	return result


func _refresh_choices() -> Error:
	var party_levels := {}
	for id: int in selected:
		var person: GameState.Person = state.persons[id]
		var levels := TacticAvailability.levels(state, person)
		party_levels[id] = levels
		if not tactics.has(id):
			var tactic := person.default_tactic
			if tactic >= 41:
				return ERR_UNAVAILABLE
			if tactic >= 0 and levels[tactic] < 0:
				return ERR_UNAVAILABLE
			tactics[id] = tactic if tactic >= 0 and levels[tactic] > 0 else -1
	land_choices.clear()
	ship_choices.clear()
	for index in Definitions.LAND_SORTIE_FORMATION_COUNT:
		var available := _has_required_tactic(index, party_levels)
		if available < 0:
			return ERR_UNAVAILABLE
		if available:
			land_choices.append(index)
	for index in range(20, 24):
		var available := _has_required_tactic(index, party_levels)
		if available < 0:
			return ERR_UNAVAILABLE
		if available:
			ship_choices.append(index)
	if formation not in land_choices:
		formation = 6 if 6 in land_choices else land_choices[0]
		_reset_placements()
	else:
		var kept := {}
		for id: int in selected:
			if placements.has(id):
				kept[id] = placements[id]
		placements = kept
		for id: int in selected:
			if not placements.has(id):
				for position: Variant in definitions.formation_positions[formation]:
					if int(position) < 9 and int(position) not in placements.values():
						placements[id] = int(position)
						break
	ship = ship_choices[0]
	var force: GameState.Force = state.forces[force_id]
	if not state.forces.has(force.parent_force):
		return ERR_UNAVAILABLE
	maximum_soldiers = mini(state.building(city_id).soldiers, definitions.soldier_limit(state.persons[selected[0]], state.forces[force.parent_force]))
	soldiers = maximum_soldiers
	return OK


func _has_required_tactic(formation_id: int, party_levels: Dictionary) -> int:
	if not Definitions.REQUIRED_TACTICS.has(formation_id):
		return 1
	var tactic: int = Definitions.REQUIRED_TACTICS[formation_id]
	var unknown := false
	for id: int in selected:
		var level: int = party_levels[id][tactic]
		if level > 0:
			return 1
		unknown = unknown or level < 0
	return -1 if unknown else 0


func _reset_placements() -> void:
	placements.clear()
	for index in selected.size():
		placements[selected[index]] = int(definitions.formation_positions[formation][index])


func _sort_people(people: Array[int]) -> void:
	for i in range(1, people.size()):
		var at := i
		while at > 0 and definitions.commander_priority(state.persons[people[at]]) > definitions.commander_priority(state.persons[people[at - 1]]):
			var previous := people[at - 1]
			people[at - 1] = people[at]
			people[at] = previous
			at -= 1
