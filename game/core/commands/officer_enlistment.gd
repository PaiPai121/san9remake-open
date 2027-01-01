extends RefCounted
## An emissary visits a free, imprisoned or foreign officer.

const Compatibility = preload("res://core/rules/patrol.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Travel = preload("res://core/commands/personnel_return.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const FieldAllegiance = preload("res://core/sim/field_allegiance.gd")
const GarrisonAllegiance = preload("res://core/sim/garrison_allegiance.gd")
const Guandu = preload("res://core/sim/guandu.gd")


static func envoys(state: GameState, city: RefCounted) -> Array[int]:
	var available: Array[int] = []
	if state.head_mode == 9 or not Travel.can_depart(city):
		return available
	for id: int in city.officers:
		var officer: GameState.Person = state.persons[id]
		if not officer.acted and officer.status in [0, 1, 2, 3]:
			available.append(id)
	available.sort_custom(func(a: int, b: int) -> bool:
		return state.persons[a].effective_politics > state.persons[b].effective_politics)
	return available


static func player_targets(state: GameState, city: RefCounted) -> Array[int]:
	var available: Array[int] = []
	var region := CampaignLoader.region_reference(state.scenario_id)
	var scores := {}
	for person: GameState.Person in state.persons.values():
		var allegiance: GameState.Force = state.forces.get(state.person_force(person.id))
		if allegiance != null and allegiance.ruler == person.id:
			continue
		if _local_target(state, region, city.owner, person):
			if state.building(person.location) == null:
				continue
		elif _foreign_officer(state, city.owner, person) < 0:
			continue
		available.append(person.id)
		scores[person.id] = -1 if allegiance == null else mini(100, person.force_affinity[allegiance.parent_force])
	available.sort_custom(func(a: int, b: int) -> bool:
		var first: GameState.Person = state.persons[a]
		var second: GameState.Person = state.persons[b]
		if first.status != second.status and (first.status >= 4 or second.status >= 4):
			return (6 if first.status == 4 else first.status) > (6 if second.status == 4 else second.status)
		return scores[a] < scores[b])
	return available


static func loyalty(state: GameState, person: GameState.Person) -> int:
	var force: GameState.Force = state.forces.get(state.person_force(person.id))
	return -1 if force == null else mini(100, person.force_affinity[force.parent_force])


static func arrival_days(state: GameState, origin: int, target: GameState.Person) -> int:
	return Travel.days_between(_center(state, origin), _officer_position(state, target))


static func targets(state: GameState, force_id: int) -> Array[GameState.Person]:
	var region := CampaignLoader.region_reference(state.scenario_id)
	var result: Array[GameState.Person] = []
	for person: GameState.Person in state.persons.values():
		if _local_target(state, region, force_id, person):
			result.append(person)
	result.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool: return a.id < b.id)
	return result


static func _local_target(state: GameState, region: Dictionary, force_id: int, person: GameState.Person) -> bool:
	var site := person.location
	if person.status not in [4, 5] or site < 0 or site >= 250:
		return false
	var building: Dictionary = region["buildings"][site]
	if not building["valid"]:
		return false
	var root: int = state.forces[force_id].parent_force
	var owner_root := _root(state, region, _owner(state, region, site))
	if owner_root == root:
		return true
	if person.status != 5 or (owner_root >= 0 and not building["empty"]):
		return false
	var parent := state.district_city(site, building["parent_city"])
	return _root(state, region, _owner(state, region, parent)) in [-1, root]


static func rival_targets(state: GameState, force_id: int, rival_id: int) -> Array[GameState.Person]:
	var result: Array[GameState.Person] = []
	if rival_id < 0 or not state.forces.has(rival_id):
		return result
	for person: GameState.Person in state.persons.values():
		if _foreign_officer(state, force_id, person) != rival_id or person.force_affinity[rival_id] > 90:
			continue
		result.append(person)
	result.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		return a.force_affinity[rival_id] < b.force_affinity[rival_id] if a.force_affinity[rival_id] != b.force_affinity[rival_id] else a.id < b.id)
	return result


static func chance(state: GameState, actor: GameState.Person, target: GameState.Person) -> int:
	if not Guandu.prepare(state, actor, target).is_empty():
		return 100
	return _ordinary_chance(state, actor, target)


static func _ordinary_chance(state: GameState, actor: GameState.Person, target: GameState.Person) -> int:
	var force: GameState.Force = state.forces[state.person_force(actor.id)]
	var own: GameState.Force = state.forces[force.parent_force]
	var affinity := int(target.force_affinity[own.id])
	if affinity < 50:
		return 0
	var region := CampaignLoader.region_reference(state.scenario_id)
	var other := _root(state, region, state.person_force(target.id))
	var other_reputation := 0
	var other_ruler := -1
	var other_loyalty := 70
	if other >= 0:
		var rival: GameState.Force = state.forces.get(other)
		other_reputation = rival.reputation if rival != null else int(region["forces"][other]["reputation"])
		other_ruler = rival.ruler if rival != null else int(region["forces"][other]["ruler"])
		other_loyalty = int(target.force_affinity[other])
	if target.status != 4 and other_loyalty >= 100:
		return 0
	var other_distance := _distance(state, target, other_ruler)
	var own_distance := _distance(state, target, own.ruler)
	var affinity_difference := other_distance - own_distance
	var affinity_modifier := affinity_difference / 5
	if state.companion_personnel_affinity and affinity_difference < 0:
		affinity_modifier = -((4 - affinity_difference) / 5) * 4
	var legacy := maxi(100 - actor.politics, 0) if actor.character_key == 0x24 else 0
	var prisoner_bonus := 30 if target.status == 4 else 0
	return (own.reputation - other_reputation) / 50 + affinity_modifier - target.honor - other_loyalty + legacy + prisoner_bonus + actor.effective_politics - 37 + affinity


static func roll(state: GameState, actor_id: int, target_id: int) -> int:
	return Travel.mission_roll(state, actor_id, target_id)


static func start(state: GameState, garrison: RefCounted, actor: GameState.Person, target: GameState.Person, solicit_rival := false) -> Dictionary:
	if not Travel.can_depart(garrison) or actor.acted or actor.status not in [0, 1, 2, 3] or not garrison.officers.has(actor.id):
		return {"error": ERR_INVALID_PARAMETER}
	if not state.forces.has(garrison.owner):
		return {"error": ERR_INVALID_PARAMETER}
	var eligible := _foreign_officer(state, garrison.owner, target) >= 0 if solicit_rival else _local_target(state, CampaignLoader.region_reference(state.scenario_id), garrison.owner, target)
	if not eligible:
		return {"error": ERR_INVALID_PARAMETER}
	var site: int = garrison.id if garrison is GameState.City else garrison.id + 50
	var origin := _center(state, site)
	var days := arrival_days(state, site, target)
	var party := Travel.dispatch(state, site, actor, 24, origin, days)
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No slot is available for the emissary"}
	party.enlistment_target = target.id
	party.enlistment_roll = roll(state, actor.id, target.id)
	return {"error": OK, "events": [{"type": "enlistment", "party": party.id, "person": actor.id, "target": target.id, "city": party.source_city}]}


static func advance(state: GameState, party: GameState.Army) -> void:
	var target: GameState.Person = state.persons[party.enlistment_target]
	if _foreign_officer(state, party.owner, target) < 0 and (target.status not in [4, 5] or target.location not in range(250)):
		party.personnel_days = 0
		return
	var destination := _officer_position(state, target)
	party.position = Vector2i(Vector2(party.position).move_toward(Vector2(destination), 30.0).round())
	party.personnel_days = Travel.days_between(party.position, destination)


static func arrive(state: GameState, party: GameState.Army, terrain: RefCounted) -> Dictionary:
	var home := state.building(party.personnel_site)
	if home.owner != party.owner or home.military_status == 0 or terrain == null:
		return {"error": ERR_UNAVAILABLE, "reason": "An emissary needs its receiving garrison"}
	var actor: GameState.Person = state.persons[party.officers[0]]
	var target: GameState.Person = state.persons[party.enlistment_target]
	var force: GameState.Force = state.forces[party.owner]
	var rival_id := _foreign_officer(state, force.id, target)
	var recruited := false
	var notices: Array[Dictionary] = []
	var changed_buildings: Array[int] = []
	if rival_id >= 0 or _local_target(state, CampaignLoader.region_reference(state.scenario_id), force.id, target):
		var guandu := Guandu.prepare(state, actor, target, terrain)
		recruited = not guandu.is_empty() or party.enlistment_roll < _ordinary_chance(state, actor, target)
		if not guandu.is_empty():
			var historical := Guandu.resolve(state, terrain, guandu, target, party.position / 5)
			if historical["error"] != OK:
				return historical
			notices.append(historical["event"])
			changed_buildings.append_array(guandu["garrisons"])
		var root: GameState.Force = state.forces[force.parent_force]
		var rival: GameState.Force = state.forces.get(rival_id)
		var military := _command_of(state, target) if recruited and rival != null else null
		var report := Feedback.commander_enlistment(state, root, rival, target, military, _officer_position(state, target) / 5) if military != null else {}
		var illustrated: bool = military != null and not military is GameState.Army and (military.military_flags & 1) != 0
		if root.id == state.player_force or (root.relation_flags & 1) != 0:
			var notice := Feedback.enlistment_result(state, root, actor, target, party.position / 5, recruited)
			if not report.is_empty():
				notice["messages"][-1] = report
			if illustrated:
				notice["messages"].append(Feedback.garrison_enlistment_scene(state, root, rival, military))
			notices.append(notice)
		else:
			if not report.is_empty():
				notices.append(report)
			if illustrated:
				var scene := Feedback.garrison_enlistment_scene(state, root, rival, military)
				notices.append({"type": "enlistment_result", "force": root.id, "square": military.cell, "messages": [scene]})
		var distance := _distance(state, target, root.ruler)
		if rival != null:
			var friction := state.rng.randi_range(0, 2) + (5 if military != null else (3 if recruited else 1))
			var relation := maxi(0, rival.relations[root.id] - friction)
			root.relations[rival_id] = relation
			rival.relations[root.id] = relation
			if recruited and military == null and root.id != state.player_force and (root.relation_flags & 1) == 0:
				notices.append_array(Feedback.foreign_enlistment(state, root, rival, target, _officer_position(state, target) / 5))
		if recruited:
			var prior_force := rival_id if rival_id >= 0 else target.prisoner_force
			if state.forces.has(prior_force) and state.forces[prior_force].ruler == target.id:
				return {"error": ERR_UNAVAILABLE, "reason": "A captive ruler requires a succession decision"}
			if military != null:
				var transfer := FieldAllegiance.defect(state, terrain, military, root, true) if military is GameState.Army else GarrisonAllegiance.accept_enlistment(state, terrain, target, root)
				if transfer["error"] != OK:
					return transfer
				notices.append_array(transfer["events"])
				changed_buildings.assign(transfer.get("buildings", []))
			else:
				_join_envoy(state, party, target, root.id, prior_force, distance, rival != null)
			state.practice_ability(actor, "politics")
		elif state.rng.randi_range(0, 99) < (45 if state.companion_personnel_affinity else 75) - distance:
			target.force_affinity[root.id] = mini(255, int(target.force_affinity[root.id]) + 1)
	for member: int in party.officers:
		state.persons[member].formation_position = 9
		state.persons[member].timer_days = 0
	party.order_type = 37
	party.enlistment_target = -1
	party.enlistment_roll = -1
	party.personnel_days = Travel.travel_days(state, terrain, party.position, party.personnel_site)
	return {"error": OK, "notices": notices, "event": {"type": "enlistment_finished", "party": party.id,
		"person": actor.id, "target": target.id, "recruited": recruited, "dependent_buildings": changed_buildings}}


static func _command_of(state: GameState, officer: GameState.Person) -> RefCounted:
	if officer.location < 250:
		var site := state.building(officer.location)
		return site if site != null and site.commander == officer.id else null
	var army: GameState.Army = state.armies[officer.location]
	return army if (army.military_flags & 2) == 0 and army.officers[0] == officer.id else null


static func _join_envoy(state: GameState, party: GameState.Army, target: GameState.Person, force_id: int, prior_force: int, distance: int, solicited: bool) -> void:
	if solicited:
		var site := state.building(target.location)
		if site != null:
			site.officers.erase(target.id)
			Commander.select(state, site)
		else:
			var unit: GameState.Army = state.armies[target.location]
			unit.officers.erase(target.id)
			if unit.officers.is_empty():
				state.armies.erase(unit.id)
	if target.rank >= 0:
		Definitions.new(state.scenario_id).remove_rank(target)
	target.status = 3
	target.location = party.id
	target.prisoner_force = -1
	target.service_year_offset = maxi(state.year - 130, 0)
	target.home_site = -1
	target.force_affinity[force_id] = 75 + (50 - distance) / 2
	if prior_force >= 0 and prior_force != force_id:
		target.force_affinity[prior_force] = 45
	party.officers.append(target.id)


static func _foreign_officer(state: GameState, force_id: int, person: GameState.Person) -> int:
	if person.status not in [1, 2, 3]:
		return -1
	var allegiance := state.person_force(person.id)
	if allegiance < 0 or not state.forces.has(allegiance):
		return -1
	var source: GameState.Force = state.forces[force_id]
	var foreign: GameState.Force = state.forces[allegiance]
	var root: GameState.Force = state.forces[source.parent_force]
	return foreign.parent_force if foreign.parent_force != root.id and root.relation_link != foreign.parent_force and state.forces[foreign.parent_force].relation_link != root.id else -1


static func _officer_position(state: GameState, officer: GameState.Person) -> Vector2i:
	return state.armies[officer.location].position if officer.location >= 250 else _center(state, officer.location)


static func _center(state: GameState, id: int) -> Vector2i:
	var source: Array = CampaignLoader.region_reference(state.scenario_id)["buildings"][id]["center"]
	return Vector2i(int(source[0]), int(source[1]))


static func _owner(state: GameState, region: Dictionary, id: int) -> int:
	if id < 0:
		return -1
	var site: RefCounted = state.cities.get(id) if id < 50 else state.facilities.get(id - 50)
	return site.owner if site != null else state.vacant_owner(id, region["buildings"][id])


static func _root(state: GameState, region: Dictionary, id: int) -> int:
	if id < 0 or id >= 50:
		return -1
	var force: GameState.Force = state.forces.get(id)
	return force.parent_force if force != null else int(region["forces"][id]["parent"]) if region["forces"][id]["valid"] else -1


static func _distance(state: GameState, target: GameState.Person, ruler: int) -> int:
	return Compatibility.compatibility_distance(target.compatibility, state.persons[ruler].compatibility) if state.persons.has(ruler) else 50
