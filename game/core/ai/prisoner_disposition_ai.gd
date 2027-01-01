extends RefCounted
## The ordinary ruler considers execution candidates before release candidates.

const Enlistment = preload("res://core/commands/officer_enlistment.gd")
const Compatibility = preload("res://core/rules/patrol.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Execution = preload("res://core/commands/prisoner_execution.gd")
const Prisoners = preload("res://core/sim/prisoners.gd")


static func run_turn(state: GameState, terrain: RefCounted, force_id: int, successors: Dictionary = {}) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var ruler: GameState.Person = state.persons[force.ruler]
	var region := CampaignLoader.region_reference(state.scenario_id)
	var candidates: Array[Dictionary] = []
	for person: GameState.Person in state.persons.values():
		if person.status != 4 or _holder(state, region, person.location) != force.ruler:
			continue
		var allegiance := Prisoners.allegiance(state, region, person.prisoner_force)
		var relation: int = force.relations[allegiance] if allegiance >= 0 else 100
		var can_enlist := Enlistment.chance(state, ruler, person) > 0
		var total := person.effective_leadership + person.effective_strength + person.effective_intelligence + person.effective_politics
		if relation < 10 and can_enlist:
			var chance := 40 - relation
			var player_prisoner: bool = allegiance == state.player_force or (state.forces.has(allegiance) and (state.forces[allegiance].relation_flags & 1) != 0)
			if player_prisoner and state.companion_protect_player_prisoners:
				continue
			if not player_prisoner:
				chance /= 10
			candidates.append({"officer": person, "execute": true, "chance": chance, "score": total})
		elif not can_enlist:
			var accomplished := maxi(maxi(person.effective_leadership, person.effective_strength), maxi(person.effective_intelligence, person.effective_politics)) >= 90
			var distant := Compatibility.compatibility_distance(person.compatibility, ruler.compatibility) > 40
			if relation >= 60 or (relation < 40 and distant and not accomplished):
				candidates.append({"officer": person, "execute": false, "chance": 50, "score": total})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["execute"] != b["execute"]:
			return a["execute"]
		return a["score"] < b["score"] if a["score"] != b["score"] else a["officer"].id < b["officer"].id)
	for candidate: Dictionary in candidates:
		if state.rng.randi_range(0, 99) >= candidate["chance"]:
			continue
		if candidate["execute"]:
			var person: GameState.Person = candidate["officer"]
			var origin := state.building(person.location)
			if origin == null and not state.armies.has(person.location):
				return {"error": ERR_UNAVAILABLE, "reason": "Execution requires the represented holding garrison", "person": person.id}
			var square: Vector2i = origin.cell if origin != null else state.armies[person.location].position / 5
			var allegiance := Prisoners.allegiance(state, region, person.prisoner_force)
			var result := Execution.execute(state, terrain, force, person, successors)
			if result["error"] != OK:
				return result
			var visible: bool = allegiance == state.player_force or (state.forces.has(allegiance) and (state.forces[allegiance].relation_flags & 1) != 0)
			if not visible:
				return {"error": OK, "events": []}
			if successors.has(person.id):
				result["events"] = result["events"].filter(func(event: Dictionary) -> bool: return event["type"] != "officer_death")
			result["events"].push_front({"type": "officer_death", "officer": person.id, "force": allegiance,
				"square": square, "messages": [Feedback.prisoner_execution_notice(state, force, person)]})
			return result
		return _release(state, terrain, force, candidate["officer"])
	return {"error": OK, "events": []}


static func _release(state: GameState, terrain: RefCounted, force: GameState.Force, person: GameState.Person) -> Dictionary:
	var released := Prisoners.release(state, terrain, force, person)
	if released["error"] != OK:
		return released
	var receiver: GameState.Force = state.forces.get(released["allegiance"])
	var event := {"type": "prisoner_released", "force": force.id, "person": person.id, "destination": released["destination"]}
	if receiver != null and (receiver.id == state.player_force or (receiver.relation_flags & 1) != 0):
		event["square"] = released["square"]
		event["messages"] = [Feedback.prisoner_released(state, force, receiver, person)]
	return {"error": OK, "events": [event]}


static func _holder(state: GameState, region: Dictionary, id: int) -> int:
	var site: RefCounted = state.building(id) if id < 250 else state.armies.get(id)
	var owner := int(site.owner) if site != null else (int(region["buildings"][id]["owner"]) if id in range(250) else -1)
	var realm := Prisoners.allegiance(state, region, owner)
	if realm < 0:
		return -1
	var force: GameState.Force = state.forces.get(realm)
	return force.ruler if force != null else int(region["forces"][realm]["ruler"])
