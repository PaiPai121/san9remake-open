extends RefCounted
## Rank assets of the rival and the officers available to target them.

const Mission = preload("res://core/commands/covert_mission.gd")
const Travel = preload("res://core/commands/personnel_return.gd")
const Frontier = preload("res://core/ai/frontier.gd")
const Advisor = preload("res://core/rules/advisor_appointment.gd")


static func run_turn(state: GameState, terrain: RefCounted, force_id: int, order: int) -> Dictionary:
	if (order == Mission.DISCORD and state.companion_no_ai_discord) or (order == Mission.SABOTAGE and state.companion_no_ai_sabotage):
		return {"error": OK, "events": []}
	var force: GameState.Force = state.forces[force_id]
	var root: GameState.Force = state.forces[force.parent_force]
	if root.ai_efficiency_reduced and state.rng.randi_range(0, 99) < 50:
		return {"error": OK, "events": []}
	if not state.forces.has(force.ai_rival_force):
		return {"error": OK, "events": []}
	var reference := CampaignLoader.region_reference(state.scenario_id)
	if order in [Mission.DISCORD, Mission.INSTIGATION] and reference["forces"][force.ai_rival_force]["guarded_against_intrigue"] and state.rng.randi_range(0, 99) < 75:
		return {"error": OK, "events": []}
	var officers := _available_officers(state, force)
	if officers.is_empty():
		return {"error": OK, "events": []}
	var confidence := -1
	for person: GameState.Person in state.persons.values():
		if person.status == 2 and state.person_force(person.id) == root.id:
			confidence = Advisor.confidence(state, person)
			break
	if order == Mission.DISCORD:
		return _dispatch_discord(state, terrain, force, root, officers, confidence)
	if order == Mission.INSTIGATION:
		return _dispatch_instigation(state, terrain, root, force.ai_rival_force, officers, confidence, reference)
	var targets: Array[int] = []
	for id: int in range(250):
		var building := Mission.site(state, id)
		if building == null:
			var original: Dictionary = reference["buildings"][id]
			if int(original["owner"]) == force.ai_rival_force and original["can_station_officers"]:
				return {"error": ERR_UNAVAILABLE, "reason": "A rival building is outside the campaign", "site": id}
			continue
		var owner: GameState.Force = state.forces.get(building.owner)
		if owner != null and owner.parent_force == force.ai_rival_force and Mission.can_target(state, building, order):
			targets.append(id)
	targets.sort_custom(func(a: int, b: int) -> bool:
		var score_a := _target_priority(state, a, order)
		var score_b := _target_priority(state, b, order)
		return score_a > score_b or (score_a == score_b and a < b))
	for id: int in targets:
		var officer := _best_officer(state, terrain, officers, id, order, confidence)
		if officer != null:
			return Mission.start(state, terrain, officer, id, order)
	return {"error": OK, "events": []}


static func _dispatch_instigation(state: GameState, terrain: RefCounted, root: GameState.Force, rival_id: int, officers: Array[GameState.Person], confidence: int, reference: Dictionary) -> Dictionary:
	var rival: GameState.Force = state.forces[rival_id]
	var members := Mission.realm_officers(state, rival_id, reference)
	if members.size() < 2:
		return {"error": OK, "events": []}
	var second_id := -1
	var weakest := 256
	for neighbor_id: int in Frontier.neighboring_realms(state, rival_id):
		var neighbor: GameState.Force = state.forces.get(neighbor_id)
		var source: Dictionary = reference["forces"][neighbor_id]
		var ruler: int = neighbor.ruler if neighbor != null else int(source["ruler"])
		if ruler == root.ruler or rival.relations[neighbor_id] == 0:
			continue
		var opinion := Mission.relationship(state, reference, neighbor_id, rival_id)
		if opinion < weakest:
			second_id = neighbor_id
			weakest = opinion
	if second_id < 0:
		return {"error": OK, "events": []}
	var first_ruler: GameState.Person = state.persons[rival.ruler]
	var second: GameState.Force = state.forces.get(second_id)
	var second_ruler_id := second.ruler if second != null else int(reference["forces"][second_id]["ruler"])
	var second_ruler: GameState.Person = state.persons[second_ruler_id]
	var first_position := Mission.person_position(state, terrain, first_ruler)
	var second_position := Mission.person_position(state, terrain, second_ruler)
	var eligible: Array[GameState.Person] = []
	for officer: GameState.Person in officers:
		if officer.location >= 50 or officer.effective_intelligence not in range(45, 116):
			continue
		var origin: Vector2i = terrain.building_rect(state, officer.location).get_center()
		if mini(Travel.days_between(origin, first_position), Travel.days_between(origin, second_position)) <= 30:
			eligible.append(officer)
	if eligible.is_empty():
		return {"error": OK, "events": []}
	var best := _instigation_officer(state, eligible, first_ruler, members, rival_id, second_id, confidence)
	if best != null:
		return Mission.start_instigation(state, terrain, best, rival_id, second_id)
	if not _can_instigate_against(root, second, second_id, reference):
		return {"error": OK, "events": []}
	members = Mission.realm_officers(state, second_id, reference)
	if members.size() < 2:
		return {"error": OK, "events": []}
	best = _instigation_officer(state, eligible, second_ruler, members, second_id, rival_id, confidence)
	if best == null:
		return {"error": OK, "events": []}
	return Mission.start_instigation(state, terrain, best, second_id, rival_id)


static func _can_instigate_against(root: GameState.Force, target: GameState.Force, target_id: int, reference: Dictionary) -> bool:
	var flags := target.relation_flags if target != null else int(reference["forces"][target_id]["relation_flags"])
	if (flags & 4) != 0:
		return false
	if (root.relation_flags & 0x30) != 0:
		if (flags & 0x40) != 0:
			return true
		if (flags & 0x30) != 0:
			return false
	return root.relation_link != target_id and (target == null or target.relation_link != root.id) and root.relations[target_id] < 60


static func _instigation_officer(state: GameState, officers: Array[GameState.Person], ruler: GameState.Person, members: Array[GameState.Person], defender_id: int, other_id: int, confidence: int) -> GameState.Person:
	var advisor := 60
	for member: GameState.Person in members:
		if member.status == 2:
			advisor = member.effective_intelligence
			break
	var best: GameState.Person
	for officer: GameState.Person in officers:
		var chance := Mission.instigation_chance(officer, ruler, advisor)
		var suitability := chance
		if confidence >= 0:
			var roll := Mission.instigation_roll(state, officer.id, defender_id, other_id)
			suitability = 100 if (roll < chance) == (roll < confidence) else 0
		if suitability >= 20 and (best == null or officer.effective_intelligence > best.effective_intelligence or (officer.effective_intelligence == best.effective_intelligence and officer.id < best.id)):
			best = officer
	return best


static func _dispatch_discord(state: GameState, terrain: RefCounted, force: GameState.Force, root: GameState.Force, officers: Array[GameState.Person], confidence: int) -> Dictionary:
	officers.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		return a.effective_intelligence < b.effective_intelligence or (a.effective_intelligence == b.effective_intelligence and a.id < b.id))
	var ids := state.persons.keys()
	ids.sort()
	for id: int in ids:
		var target: GameState.Person = state.persons[id]
		if target.effective_intelligence > 90 or target.force_affinity[force.ai_rival_force] < 70:
			continue
		var defender := Mission.discord_defender(state, root, target)
		if defender == null or defender.id != force.ai_rival_force:
			continue
		var best: GameState.Person
		var best_score := -0x7fffffff
		for actor: GameState.Person in officers:
			if actor.effective_intelligence < 45 or actor.effective_intelligence > 115:
				continue
			var score := Mission.discord_chance(state, actor, target)
			var suitability := score
			if confidence >= 0:
				var roll := Travel.mission_roll(state, actor.id, target.id)
				suitability = 100 if (roll < score) == (roll < confidence) else 0
			if suitability >= 20 and score > best_score:
				best = actor
				best_score = score
		if best != null:
			return Mission.start_discord(state, terrain, best, target)
	return {"error": OK, "events": []}


static func _target_priority(state: GameState, id: int, order: int) -> int:
	var building := Mission.site(state, id)
	if order == Mission.SABOTAGE:
		return building.durability
	return -int(state.persons[building.commander].effective_leadership) if building.commander >= 0 else 0


static func _available_officers(state: GameState, force: GameState.Force) -> Array[GameState.Person]:
	var officers: Array[GameState.Person] = []
	for group: Dictionary in [state.cities, state.facilities]:
		for garrison: RefCounted in group.values():
			var owner: GameState.Force = state.forces.get(garrison.owner)
			if owner == null or owner.ruler != force.ruler or not Travel.can_depart(garrison):
				continue
			for id: int in garrison.officers:
				var actor: GameState.Person = state.persons[id]
				if not actor.acted:
					officers.append(actor)
	return officers


static func _best_officer(state: GameState, terrain: RefCounted, officers: Array[GameState.Person], target_id: int, order: int, confidence: int) -> GameState.Person:
	var target := Mission.site(state, target_id)
	var best: GameState.Person
	var best_score := -0x7fffffff
	for actor: GameState.Person in officers:
		var center: Vector2i = terrain.building_rect(state, actor.location).get_center()
		if Travel.travel_days(state, terrain, center, target_id) > 30:
			continue
		var score := Mission.raid_chance(state, actor, target) if order == Mission.RAID else Mission.chance(state, actor, target)
		var suitability := score
		if confidence >= 0:
			var roll := Mission.roll(state, actor.id, target_id)
			var forecast := Mission.raid_forecast(state, actor, target, target_id, state.rng) if order == Mission.RAID else score
			suitability = 100 if (roll < forecast) == (roll < confidence) else 0
		if suitability >= 20 and (best == null or score > best_score or (score == best_score and actor.id < best.id)):
			best = actor
			best_score = score
	return best
