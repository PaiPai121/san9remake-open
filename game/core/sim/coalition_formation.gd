extends RefCounted
## Quarterly proposal, optional player consent, and the common treaty effects.

const Alliance = preload("res://core/sim/coalition_lifecycle.gd")
const Frontier = preload("res://core/ai/frontier.gd")
const Orders = preload("res://core/commands/army_order.gd")
const Engagement = preload("res://core/sim/engagement.gd")
const Agreement = preload("res://core/rules/relief_agreement.gd")
const Corps = preload("res://core/commands/corps_assignment.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const History = preload("res://core/sim/historical_battle.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const Text = preload("res://core/rules/battle_feedback.gd")
const PROVINCES := "res://imported/development/corps_city_targets.json"
const NOTICE := "res://imported/messages/sound_27.wav"


static func propose(state: GameState, elapsed_days: int) -> Dictionary:
	var coefficient := state.companion_anti_player_coefficient
	if (not CampaignLoader.is_nationwide(state.campaign_id) or elapsed_days < 360 or state.scenario_countdown != 0
			or state.head_mode in [2, 9] or state.rng.randi_range(0, 3 - coefficient / 4) != 0):
		return {}
	var courts := state.forces.keys()
	courts.sort()
	courts = courts.filter(func(id: int) -> bool:
		var force: GameState.Force = state.forces[id]
		return force.parent_force == id and ((force.relation_flags & 4) == 0 or id == state.player_force))
	var holdings := {}
	for id: int in courts:
		holdings[id] = {"cities": 0, "strength": 0, "wounded": 0, "officers": 0, "provinces": {}}
	var provinces: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROVINCES))["provinces"]
	for building: RefCounted in state.cities.values() + state.facilities.values():
		var owner := _root(state, building)
		if building.military_status == 0 or not holdings.has(owner):
			continue
		var record: Dictionary = holdings[owner]
		record["strength"] += building.soldiers
		record["wounded"] += building.secondary_soldiers
		var city_id: int = building.id if building is GameState.City else building.city
		if provinces.has(str(city_id)):
			record["provinces"][provinces[str(city_id)]] = true
		if building is GameState.City:
			record["strength"] += building.military_population
			record["cities"] += 1
	for unit: GameState.Army in state.armies.values():
		var owner := _root(state, unit)
		if unit.military_status != 0 and holdings.has(owner):
			holdings[owner]["strength"] += unit.soldiers
			holdings[owner]["wounded"] += unit.secondary_soldiers
	if coefficient > 0:
		for officer: GameState.Person in state.persons.values():
			if officer.status not in [0, 1, 2, 3]:
				continue
			var root := state.person_force(officer.id)
			if holdings.has(root):
				holdings[root]["officers"] += 1
	var largest := -1
	var city_count := 0
	var combined_strength := 0
	var weakest := -1
	var prestige := 30
	for id: int in courts:
		var force: GameState.Force = state.forces[id]
		var record: Dictionary = holdings[id]
		if coefficient == 0 and record["strength"] > 300000 and record["cities"] > city_count:
			largest = id
			city_count = record["cities"]
		elif coefficient > 0 and record["cities"] >= 9 and int(record["strength"]) + int(record["wounded"]) > 300000:
			var score := int(record["strength"]) + int(record["wounded"]) + int(record["cities"]) * 12500 + int(record["officers"]) * 5000
			if score > combined_strength:
				largest = id
				combined_strength = score
		if record["strength"] > 200000 and force.base_reputation < prestige:
			weakest = id
			prestige = force.base_reputation
	if coefficient > 0 and holdings.has(state.player_force):
		var cities: int = holdings[state.player_force]["cities"]
		if cities >= 2 and state.rng.randi_range(0, 99) < (cities - 1) * coefficient * 5:
			largest = state.player_force
	var proposals: Array[Dictionary] = []
	for target: int in [largest, weakest]:
		if target < 0:
			continue
		var members := _members(state, target, courts, holdings)
		if members.size() >= 3:
			proposals.append({"target": target, "members": members})
	if proposals.is_empty():
		return {}
	return proposals[0] if proposals.size() == 1 else proposals[state.rng.randi_range(0, 1)]


static func _members(state: GameState, target: int, courts: Array, holdings: Dictionary) -> Array[int]:
	var result: Array[int] = []
	var opposing: GameState.Force = state.forces[target]
	var ruler: GameState.Person = state.persons[opposing.ruler]
	var adjacent := Frontier.neighboring_realms(state, target)
	var provinces := (holdings[target]["provinces"] as Dictionary).keys()
	for id: int in courts:
		if id == target or opposing.relations[id] >= 60:
			continue
		var candidate: GameState.Person = state.persons[state.forces[id].ruler]
		if ruler.parent == candidate.id or candidate.parent == ruler.id:
			continue
		if id in adjacent or provinces.any(func(province: String) -> bool: return holdings[id]["provinces"].has(province)):
			result.append(id)
	return result


static func settle(state: GameState, terrain: RefCounted, proposal: Dictionary, participant_choice: int) -> Dictionary:
	var target: GameState.Force = state.forces[proposal["target"]]
	var members: Array[int] = []
	members.assign(proposal["members"])
	var player: GameState.Force = state.forces.get(state.player_force)
	if player != null and player != target:
		members.erase(player.id)
		if participant_choice < 0:
			return _confirmation(state, player, target, members)
		if participant_choice == 1:
			members.append(player.id)
	var target_name := _name(state, target)
	var target_position := _ruler_square(state, target)
	if members.size() < 2:
		return {"error": OK, "events": [_event(-1, target_position, [History.dialog(9396, NOTICE, {0x1fc9: target_name})])]}
	members.sort()
	var leader: GameState.Force = state.forces[members[0]]
	for id: int in members:
		var member: GameState.Force = state.forces[id]
		member.relation_flags |= Alliance.MEMBER
		if member.reputation >= leader.reputation:
			leader = member
	state.scenario_countdown = state.companion_coalition_periods
	target.relation_flags |= Alliance.TARGET
	leader.relation_flags |= Alliance.LEADER
	leader.base_reputation = mini(1000, leader.base_reputation + 25)
	leader.reputation = Reputation.calculate(state, leader.id)
	var cleared := _end_conflicts(state, terrain, target, members)
	if cleared != OK:
		return {"error": cleared, "reason": "Coalition membership requires revoking conflicting orders"}
	for first in members.size():
		var other: GameState.Force = state.forces[members[first]]
		Agreement.set_relation(other, target, clampi(int(other.relations[target.id]) - 20, 0, 35))
		for second in range(first + 1, members.size()):
			var partner: GameState.Force = state.forces[members[second]]
			Agreement.set_relation(other, partner, clampi(int(other.relations[partner.id]) + 20, 60, 100))
	var names := {0x1fc9: _name(state, leader), 0x20c9: target_name,
		0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()}
	var opening := History.dialog(9391, "", names)
	opening["still_id"] = 66
	var speech := {"type": "officer_dialogue", "speaker": leader.ruler, "force": leader.id,
		"text": History.dialog(9392, "", {0x1fc9: target_name})["text"]}
	var notices: Array[Dictionary] = [opening, speech,
		History.dialog(9393, NOTICE, {0x1fc7: _court_name(state, leader)}),
		History.dialog(9395, NOTICE, {0x1fc7: _court_name(state, target)})]
	Journal.coalition_formed(state, leader, target, members)
	return {"error": OK, "events": [_event(leader.id, _ruler_square(state, leader), notices)]}


static func _confirmation(state: GameState, player: GameState.Force, target: GameState.Force, other_members: Array[int]) -> Dictionary:
	var warning: Array[PackedByteArray] = []
	if player.relation_link == target.id or target.relation_link == player.id:
		warning.append(History.dialog(6070, "", {0x1fc7: _court_name(state, target)})["text"])
	for id: int in other_members:
		var member: GameState.Force = state.forces[id]
		if ((player.relation_link == id and _root(state, state.building(player.relief_target)) != target.id)
				or (member.relation_link == player.id and _root(state, state.building(member.relief_target)) != target.id)):
			warning.append(History.dialog(9418, "", {0x1fc7: _court_name(state, member)})["text"])
	if state.armies.values().any(func(unit: GameState.Army) -> bool:
			return (_root(state, unit) == player.id and (unit.military_flags & 3) == 0
				and (_order_target(state, unit) in other_members or _root(state, _military(state, unit.combat_target)) in other_members))):
		warning.append(History.dialog(9419)["text"])
	if state.forces.values().any(func(force: GameState.Force) -> bool:
			return force.parent_force == player.id and _policy_target(state, force) in other_members):
		warning.append(History.dialog(9421)["text"])
	return {"error": ERR_BUSY, "choice": "coalition", "target": target.id, "warnings": warning,
		"question": History.dialog(9390, "", {0x1fc9: _name(state, player), 0x20c9: _name(state, target)})["text"]}


static func _end_conflicts(state: GameState, terrain: RefCounted, target: GameState.Force, members: Array[int]) -> Error:
	for court: GameState.Force in state.forces.values():
		if court.relief_periods > 0:
			var issuer: GameState.Force = state.forces[court.relation_link]
			var member := court if issuer == target and court.id in members else issuer if court == target and issuer.id in members else null
			if member != null:
				Agreement.penalize(state, member, 20)
				Agreement.set_relation(member, target, int(member.relations[target.id]) - 20)
				Agreement.clear(court)
			elif court.id in members and issuer.id in members and _root(state, state.building(court.relief_target)) != target.id:
				Agreement.clear(court)
		if court.parent_force in members and _policy_target(state, court) in members:
			court.corps_policy = Corps.Policy.DELEGATE
			court.corps_target_force = -1
			court.corps_target_site = -1
	for unit: GameState.Army in state.armies.values():
		var owner := _root(state, unit)
		if owner not in members or (unit.military_flags & 3) != 0:
			continue
		var intent := _order_target(state, unit)
		if intent != owner and intent in members:
			var home := state.building(unit.source_city)
			var result := Orders.assign_return(state, unit.id, terrain) if Orders.can_advance_to(state, unit.owner, home) else Orders._assign(state, unit, -1, -1, terrain)
			if result != OK:
				return result
		else:
			var contact := _root(state, _military(state, unit.combat_target))
			if contact != owner and contact in members:
				var cleared := Engagement.prepare_clear(state, terrain, unit.id)
				if cleared["error"] != OK:
					return cleared["error"]
				Engagement.apply(state, cleared)
				unit.combat_target = -1
				unit.waypoint = -1
	for site: RefCounted in state.cities.values() + state.facilities.values():
		var owner := _root(state, site)
		var contact := _root(state, _military(state, site.combat_target))
		if owner != contact and owner in members and contact in members:
			site.combat_target = -1
			site.military_flags &= ~4
	return OK


static func _order_target(state: GameState, unit: GameState.Army) -> int:
	if unit.order_type != 38:
		return -1
	return _root(state, _military(state, unit.target_army if unit.target_army >= 0 else unit.target_building))


static func _policy_target(state: GameState, force: GameState.Force) -> int:
	match force.corps_policy:
		Corps.Policy.CONQUER_REALM: return force.corps_target_force
		Corps.Policy.CONQUER_SITE: return _root(state, state.building(force.corps_target_site))
	return -1


static func _military(state: GameState, id: int) -> RefCounted:
	return state.armies.get(id) if id >= 250 else state.building(id)


static func _root(state: GameState, military: RefCounted) -> int:
	return int(state.forces[military.owner].parent_force) if military != null and state.forces.has(military.owner) else -1


static func _ruler_square(state: GameState, force: GameState.Force) -> Vector2i:
	var ruler: GameState.Person = state.persons[force.ruler]
	var site := state.building(ruler.location)
	return site.cell if site != null else state.armies[ruler.location].position / 5


static func _name(state: GameState, force: GameState.Force) -> PackedByteArray:
	return Text._name("military_inline_prefix", Text._officer_name(state.persons[force.ruler]))


static func _court_name(state: GameState, force: GameState.Force) -> PackedByteArray:
	return Text._name("name_inline_prefix", state.force_name_bytes(force.id))


static func _event(force: int, square: Vector2i, messages: Array[Dictionary]) -> Dictionary:
	return {"type": "coalition_formation", "force": force, "square": square, "messages": messages}
