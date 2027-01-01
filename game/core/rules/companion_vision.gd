extends RefCounted
## Visibility and estimates from the Companion's map fog settings.

const MIN_SCOUT_TROOPS := 1024
const REPORTED_INVASION := 0x20000
const Advisor := preload("res://core/rules/advisor_appointment.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")


static func active(state: GameState) -> bool:
	return state.player_force >= 0 and state.forces.has(state.player_force) and state.companion_fog["enabled"]


static func player_owned(state: GameState, owner: int) -> bool:
	var viewer: GameState.Force = state.forces.get(state.player_force)
	var force: GameState.Force = state.forces.get(owner)
	return viewer != null and force != null and force.parent_force == viewer.parent_force


static func observers(state: GameState, positions: Dictionary = {}) -> Array[Dictionary]:
	var sources: Array[Dictionary] = []
	if not active(state):
		return sources
	var sites := state.cities.keys() + state.facilities.keys().map(func(id: int) -> int: return id + 50) + state.armies.keys()
	sites.sort()
	for id: int in sites:
		var unit := military_at(state, id)
		if not player_owned(state, unit.owner) or unit.military_status == 0 or unit.soldiers < MIN_SCOUT_TROOPS:
			continue
		if unit is GameState.Army:
			if (unit.military_flags & 11) != 8 or unit.movement_delay > 0:
				continue
		elif unit.under_construction:
			continue
		var kind := "army" if id >= 250 else "city" if id < 50 else "facility"
		var radius: int = state.companion_fog[kind]
		# Rounded distance <= radius iff integer squared distance < (radius + 0.5)^2.
		sources.append({"id": id, "center": position(unit, id, positions), "limit": radius * (radius + 1)})
	return sources


static func observing_site(unit: RefCounted, id: int, sources: Array[Dictionary], positions: Dictionary = {}) -> int:
	var center := position(unit, id, positions)
	for source: Dictionary in sources:
		if center.distance_squared_to(source["center"]) <= source["limit"]:
			return source["id"]
	return -1


static func visible(state: GameState, id: int, sources: Array[Dictionary], positions: Dictionary = {}) -> bool:
	var unit := military_at(state, id)
	return unit != null and (not active(state) or player_owned(state, unit.owner) \
		or (not (unit is GameState.Army) or unit.movement_delay == 0) and observing_site(unit, id, sources, positions) >= 0)


static func report_visible(event: Dictionary, in_sight: Callable) -> bool:
	var subjects: Array = event.get("report_subjects", event.get("battle_actors", []))
	return subjects.is_empty() or subjects.any(in_sight)


static func advisor_warnings(state: GameState) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if not active(state) or state.head_mode not in [0, 1]:
		return events
	var advisor := Advisor.current(state, state.forces[state.player_force])
	if advisor == null:
		return events
	var chance: int = Advisor.confidence(state, advisor) * int(state.companion_fog["advisor"]) / 6
	var attackers := {}
	var ids := state.armies.keys()
	ids.sort()
	for id: int in ids:
		var army: GameState.Army = state.armies[id]
		if army.order_type != 38 or (army.military_flags & (REPORTED_INVASION | 8)) != 8 or player_owned(state, army.owner):
			continue
		var target := state.building(army.target_building)
		if target == null or not player_owned(state, target.owner):
			continue
		army.military_flags |= REPORTED_INVASION
		var force: int = state.forces[army.owner].parent_force
		if not attackers.has(force) and state.rng.randi_range(0, 99) < chance:
			events.append(Feedback.invasion_warning(state, advisor, force, target))
		attackers[force] = true
	return events


static func estimate(state: GameState, id: int, observer: int, actual: int, officers := false) -> int:
	if observer < 0:
		return 0
	var seed := (id + 1) * (observer + 1) * (state.season() + 1)
	var error: int = seed % (state.companion_fog["error_percent"] + 1)
	var offset := actual * error / 100
	return actual - offset if seed & (2 if officers else 1) else actual + offset


static func military_at(state: GameState, id: int) -> RefCounted:
	return state.armies.get(id) if id >= 250 else state.building(id)


static func position(unit: RefCounted, id: int, positions: Dictionary) -> Vector2i:
	if unit is GameState.Army:
		return positions.get(id, unit.position)
	return unit.cell * 5 + Vector2i(2, 2)
