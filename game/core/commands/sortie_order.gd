extends RefCounted
## Prepares a city sortie from confirmed composition choices. The caller
## presents the original confirmation and adopts the returned snapshot.

const Launch = preload("res://core/commands/army_launch.gd")
const ArmyOrder = preload("res://core/commands/army_order.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const Departure = preload("res://core/rules/sortie_feedback.gd")
const Feedback = preload("res://core/rules/arrival_feedback.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")


static func prepare_city_attack(selection: RefCounted, target_city: int) -> Dictionary:
	return prepare_city_sortie(selection, target_city, false)


static func prepare_city_sortie(selection: RefCounted, target_city: int, allow_advance := true) -> Dictionary:
	if target_city not in selection.city_targets():
		return {"error": ERR_INVALID_PARAMETER}
	return prepare_sortie(selection, target_city, allow_advance)


static func validate_sortie(selection: RefCounted, target_id: int) -> Error:
	# Run the same launch checks before showing warnings, without serializing a discarded result.
	return _prepare_candidate(selection, target_id, true)["error"]


static func prepare_sortie(selection: RefCounted, target_id: int, allow_advance := true, caller_id := -1) -> Dictionary:
	var plan := _prepare_candidate(selection, target_id, allow_advance)
	if plan["error"] != OK:
		return plan
	var candidate: GameState = plan["candidate"]
	plan.erase("candidate")
	if caller_id >= 0:
		var speech := Departure.prepare(candidate, plan["army"], caller_id)
		if speech["error"] != OK:
			return {"error": speech["error"], "reason": "Sortie departure speech is unavailable"}
		candidate.rng.state = speech["rng_after"]
		speech["type"] = "sortie_speech"
		plan["events"].append(speech)
	plan["after"] = candidate.to_snapshot()
	return plan


static func _prepare_candidate(selection: RefCounted, target_id: int, allow_advance: bool) -> Dictionary:
	var state: GameState = selection.state
	var intercept := target_id >= 250
	var qualified: bool = target_id in selection.army_targets() if intercept else selection.can_target_building(target_id)
	if not selection.can_execute() or not qualified:
		return {"error": ERR_INVALID_PARAMETER}
	var location: int = selection.city_id
	var source := state.building(location)
	var target: RefCounted = state.armies[target_id] if intercept else state.building(target_id)
	var obstacle := target is GameState.Facility and BuildingTypes.is_obstacle_type(target.building_type)
	var unoccupied := not intercept and BuildingTypes.is_unoccupied_garrison(target)
	if source.owner != selection.force_id or (not obstacle and not unoccupied and not state.forces.has(target.owner)):
		return {"error": ERR_UNAVAILABLE}
	var owner: GameState.Force = state.forces[source.owner]
	var target_force: GameState.Force = state.forces.get(target.owner)
	if owner.parent_force != owner.id or (target_force != null and not state.forces.has(target_force.parent_force)):
		return {"error": ERR_UNAVAILABLE}
	var friendly := not obstacle and target_force != null and target_force.parent_force == owner.id
	if friendly and not allow_advance:
		return {"error": ERR_UNAVAILABLE}
	var eligibility := Launch.eligibility(state, selection.force_id, selection.city_id)
	if eligibility["error"] != OK or not eligibility.get("available", false):
		return {"error": ERR_UNAVAILABLE}
	for person_id: int in selection.selected:
		if person_id not in eligibility["people"]:
			return {"error": ERR_UNAVAILABLE}
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	var launched := Launch.launch(candidate, selection.city_id, selection.selected, selection.soldiers,
		selection.formation, false, false, selection.ship, selection.assignments())
	if launched["error"] != OK:
		return launched
	var army_id: int = launched["army"]
	var error: Error
	if intercept:
		error = ArmyOrder.assign_intercept(candidate, army_id, target_id, null)
	elif friendly:
		error = ArmyOrder.assign_friendly_advance(candidate, army_id, target_id, selection.departure_delay)
	else:
		error = ArmyOrder.assign_building_attack(candidate, army_id, target_id)
	if error != OK:
		return {"error": error}
	var army: GameState.Army = candidate.armies[army_id]
	army.route_waypoint = selection.route_waypoint
	army.military_flags |= 0x10000
	for setting: Array in [[selection.attack_nearby, 0x1000], [selection.allow_retreat, 0x2000],
		[selection.pursue, 0x4000], [selection.attack_after, 0x8000]]:
		if setting[0]:
			army.military_flags |= int(setting[1])
	army.movement_delay = selection.departure_delay
	candidate.forces[source.owner].funds -= selection.cost()
	var city := candidate.building(location)
	var previous_commander: int = city.commander
	Commander.select(candidate, city)
	var events := []
	if city.commander >= 0 and city.commander != previous_commander and (city.military_flags & 2) == 0:
		var notice := Feedback.commander_change(candidate, location)
		if notice["error"] != OK:
			return notice
		events.append({"type": "commander_notice", "city": location, "square": city.cell,
			"force": owner.parent_force, "dialog": notice["dialog"], "report": notice["report"]})
	return {"error": OK, "before": simulation.before, "candidate": candidate, "army": army_id, "events": events, "buildings": [location]}
