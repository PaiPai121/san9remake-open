extends RefCounted
const FieldSchemes = preload("res://core/commands/field_schemes.gd")
const FieldSupport = preload("res://core/commands/field_support.gd")
## Covert officer missions against rival officers and garrisons.

const Travel = preload("res://core/commands/personnel_return.gd")
const BuildingClasses = preload("res://core/sim/path_costs.gd")
const Health = preload("res://core/rules/officer_health.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const ActingRuler = preload("res://core/sim/acting_ruler.gd")
const Affinity = preload("res://core/rules/patrol.gd")
const DISCORD := 29
const SABOTAGE := 30
const RAID := 31
const INSTIGATION := 32


static func site(state: GameState, id: int) -> RefCounted:
	return state.cities.get(id) if id < 50 else state.facilities.get(id - 50)


static func garrison_targets(state: GameState, source: RefCounted, order := SABOTAGE) -> Array[int]:
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var parent_city: int = source.district_id
	var districts: Array[int] = [parent_city]
	for adjacent: Variant in reference["city_graph"][parent_city]:
		districts.append(int(adjacent))
	var attacker: GameState.Force = state.forces[state.forces[source.owner].parent_force]
	var targets: Array[int] = []
	for id in range(250):
		var building := state.building(id)
		if building == null or not _occupied_target(building):
			continue
		var parent: int = building.district_id
		if parent not in districts:
			continue
		var holder: GameState.Force = state.forces.get(building.owner)
		if holder == null:
			continue
		if order == RAID and holder.funds <= 0:
			continue
		var defender: GameState.Force = state.forces[holder.parent_force]
		if defender.ruler == attacker.ruler or (defender.relation_flags & 4) != 0:
			continue
		if attacker.relation_link == defender.id or defender.relation_link == attacker.id:
			continue
		if (attacker.relation_flags & 0x30) != 0 and (defender.relation_flags & 0x30) != 0:
			continue
		targets.append(id)
	return targets


static func garrison_envoys(state: GameState, source: RefCounted) -> Array[int]:
	var people: Array[int] = []
	if state.head_mode == 9 or not Travel.can_depart(source):
		return people
	for id: int in source.officers:
		var officer: GameState.Person = state.persons[id]
		if not officer.acted and officer.status in [0, 1, 2, 3]:
			people.append(id)
	people.sort_custom(func(a: int, b: int) -> bool: return state.persons[a].effective_strength > state.persons[b].effective_strength)
	return people


static func _occupied_target(building: RefCounted) -> bool:
	return building.military_status != 0 and not building.under_construction and building.building_type in range(17) \
		and BuildingClasses.BUILDING_CLASSES[building.building_type] <= 6


static func can_target(state: GameState, building: RefCounted, order := SABOTAGE) -> bool:
	return _occupied_target(building) and building.durability >= (50 if order == SABOTAGE else 1) \
		and (building.commander < 0 or state.persons[building.commander].effective_leadership <= 90)


static func chance(state: GameState, actor: GameState.Person, target: RefCounted) -> int:
	if target.durability <= 100:
		return 0
	var leadership: int = state.persons[target.commander].effective_leadership if target.commander >= 0 else 0
	return mini(50, actor.effective_strength - leadership * 2 / 3 - 20)


static func raid_chance(state: GameState, actor: GameState.Person, target: RefCounted) -> int:
	if state.forces[target.owner].funds <= 0:
		return 0
	var leadership: int = state.persons[target.commander].effective_leadership if target.commander >= 0 else 0
	return mini(25, actor.effective_strength - target.soldiers / 1000 - (leadership * 2 + 30) / 3)


static func _rescue_candidates(state: GameState, force_id: int, target_id: int) -> Array[GameState.Person]:
	var candidates: Array[GameState.Person] = []
	for person: GameState.Person in state.persons.values():
		if person.status != 4 or person.location != target_id:
			continue
		var allegiance: GameState.Force = state.forces.get(person.prisoner_force)
		if allegiance != null and allegiance.parent_force == force_id:
			candidates.append(person)
	return candidates


static func _rescue_chance(actor: GameState.Person, prisoners: Array[GameState.Person]) -> int:
	return actor.effective_strength / 20 + prisoners.size() if not prisoners.is_empty() else 0


static func _raid_treasure(state: GameState, target: RefCounted) -> GameState.Treasure:
	var cheapest: GameState.Treasure
	for officer_id: int in target.officers:
		for item: GameState.Treasure in Treasures.held_by(state, officer_id):
			if cheapest == null or item.value < cheapest.value:
				cheapest = item
	return cheapest


static func _treasure_chance(state: GameState, actor: GameState.Person, item: GameState.Treasure, rng: RandomNumberGenerator) -> int:
	if item == null:
		return 0
	var holder: GameState.Person = state.persons[item.owner]
	var best_ability := maxi(maxi(holder.effective_strength, holder.effective_leadership), maxi(holder.effective_intelligence, holder.effective_politics))
	var chance := actor.effective_strength - 2 * item.value - best_ability
	return chance if chance > 0 and rng.randi_range(0, 99) < 50 else 0


static func raid_forecast(state: GameState, actor: GameState.Person, target: RefCounted, target_id: int, rng: RandomNumberGenerator) -> int:
	var force: GameState.Force = state.forces[state.person_force(actor.id)]
	var prisoners := _rescue_candidates(state, force.parent_force, target_id)
	return maxi(maxi(_treasure_chance(state, actor, _raid_treasure(state, target), rng), _rescue_chance(actor, prisoners)), raid_chance(state, actor, target))


static func roll(state: GameState, actor_id: int, target_site: int) -> int:
	return Travel.mission_roll(state, actor_id, target_site if target_site < 50 else target_site - 50)


static func discord_chance(state: GameState, actor: GameState.Person, target: GameState.Person) -> int:
	var chance := actor.effective_intelligence - target.effective_intelligence + (7 - target.honor) * 5
	if state.companion_personnel_affinity and chance > 0:
		var corps: GameState.Force = state.forces[state.person_force(target.id)]
		var ruler := realm_ruler(state, corps.parent_force)
		var distance := Affinity.compatibility_distance(target.compatibility, ruler.compatibility)
		chance -= maxi(0, 10 - distance) * 4
	return mini(40, chance)


static func discord_envoys(state: GameState, city: RefCounted) -> Array[int]:
	var ids: Array[int] = []
	if state.head_mode == 9 or not Travel.can_depart(city):
		return ids
	for id: int in city.officers:
		if not state.persons[id].acted:
			ids.append(id)
	ids.sort_custom(func(a: int, b: int) -> bool: return state.persons[a].effective_intelligence > state.persons[b].effective_intelligence)
	return ids


static func discord_targets(state: GameState, city: RefCounted) -> Array[int]:
	var ids: Array[int] = []
	var attacker: GameState.Force = state.forces[state.forces[city.owner].parent_force]
	for officer: GameState.Person in state.persons.values():
		if discord_defender(state, attacker, officer) != null:
			ids.append(officer.id)
	ids.sort_custom(func(a: int, b: int) -> bool: return state.persons[a].effective_intelligence < state.persons[b].effective_intelligence)
	return ids


static func discord_defender(state: GameState, attacker: GameState.Force, target: GameState.Person) -> GameState.Force:
	if target.status not in [1, 2, 3]:
		return null
	var owner: GameState.Force = state.forces.get(state.person_force(target.id))
	if owner == null:
		return null
	var defender: GameState.Force = state.forces[owner.parent_force]
	if defender.ruler == attacker.ruler or target.force_affinity[defender.id] == 0:
		return null
	if (attacker.relation_flags & 0x30) != 0 and (defender.relation_flags & 0x30) != 0:
		return null
	if attacker.relation_link == defender.id or defender.relation_link == attacker.id:
		return null
	return defender


static func start_discord(state: GameState, terrain: RefCounted, actor: GameState.Person, target: GameState.Person) -> Dictionary:
	var origin_id := actor.location
	var origin := site(state, origin_id)
	if state.head_mode == 9 or not Travel.can_depart(origin) or actor.acted or not origin.officers.has(actor.id):
		return {"error": ERR_INVALID_PARAMETER}
	var attacker: GameState.Force = state.forces[state.forces[origin.owner].parent_force]
	if discord_defender(state, attacker, target) == null:
		return {"error": ERR_INVALID_PARAMETER}
	var center: Vector2i = terrain.building_rect(state, origin_id).get_center()
	var days := Travel.days_between(center, person_position(state, terrain, target))
	var party := Travel.dispatch(state, origin_id, actor, DISCORD, center, days)
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No personnel slot is available"}
	party.covert_target = target.id
	party.covert_roll = Travel.mission_roll(state, actor.id, target.id)
	return {"error": OK, "events": [{"type": "covert_mission", "order": DISCORD, "party": party.id, "person": actor.id, "target": target.id}]}


static func instigation_chance(actor: GameState.Person, ruler: GameState.Person, advisor_intelligence: int) -> int:
	return mini(40, actor.effective_intelligence - (ruler.effective_intelligence + advisor_intelligence) / 2)


static func instigation_roll(state: GameState, actor_id: int, defender_id: int, other_id: int) -> int:
	return Travel.mission_roll(state, actor_id, 1 + defender_id * 50 + other_id)


static func instigation_realms(state: GameState, city: RefCounted) -> Array[int]:
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var attacker: GameState.Force = state.forces[state.forces[city.owner].parent_force]
	var candidates: Array[int] = []
	var represented := false
	for id in range(50):
		var ruler := realm_ruler(state, id)
		if ruler == null or ruler.status != 0 or ruler.id == attacker.ruler:
			continue
		var force: GameState.Force = state.forces.get(id)
		var flags: int = force.relation_flags if force != null else reference["forces"][id]["relation_flags"]
		if (flags & 4) != 0 or ((flags & 0x30) != 0 and (attacker.relation_flags & 0x30) != 0):
			continue
		if attacker.relation_link == id or (force != null and force.relation_link == attacker.id):
			continue
		if realm_officers(state, id, reference).size() < 2:
			continue
		candidates.append(id)
		represented = represented or force != null
	return candidates if represented and candidates.size() >= 2 else []


static func start_instigation(state: GameState, terrain: RefCounted, actor: GameState.Person, defender_id: int, other_id: int) -> Dictionary:
	var origin := state.building(actor.location)
	if state.head_mode == 9 or not Travel.can_depart(origin) or actor.acted or not origin.officers.has(actor.id):
		return {"error": ERR_INVALID_PARAMETER}
	var root: int = state.forces[origin.owner].parent_force
	if other_id not in range(50) or defender_id not in range(50) or other_id in [root, defender_id] or defender_id == root:
		return {"error": ERR_INVALID_PARAMETER}
	if not state.forces.has(defender_id) and not state.forces.has(other_id):
		return {"error": ERR_INVALID_PARAMETER}
	var ruler := realm_ruler(state, defender_id)
	if ruler == null or ruler.status != 0 or realm_ruler(state, other_id) == null:
		return {"error": ERR_INVALID_PARAMETER}
	var center: Vector2i = terrain.building_rect(state, actor.location).get_center()
	var days := Travel.days_between(center, person_position(state, terrain, ruler))
	var party := Travel.dispatch(state, actor.location, actor, INSTIGATION, center, days)
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No personnel slot is available"}
	party.covert_target = defender_id
	party.covert_other_force = other_id
	party.covert_roll = instigation_roll(state, actor.id, defender_id, other_id)
	return {"error": OK, "events": [{"type": "covert_mission", "order": INSTIGATION, "party": party.id, "person": actor.id, "target": defender_id, "other_force": other_id}]}


static func start(state: GameState, terrain: RefCounted, actor: GameState.Person, target_id: int, order := SABOTAGE) -> Dictionary:
	var origin_id := actor.location
	var origin := site(state, origin_id)
	var target := site(state, target_id)
	if state.head_mode == 9 or target == null or not Travel.can_depart(origin) or actor.acted or not origin.officers.has(actor.id):
		return {"error": ERR_INVALID_PARAMETER}
	if not _occupied_target(target) or not state.forces.has(origin.owner) or not state.forces.has(target.owner):
		return {"error": ERR_UNAVAILABLE, "reason": "The mission requires an occupied rival building"}
	if state.forces[origin.owner].parent_force == state.forces[target.owner].parent_force:
		return {"error": ERR_INVALID_PARAMETER}
	var center: Vector2i = terrain.building_rect(state, origin_id).get_center()
	var days := Travel.travel_days(state, terrain, center, target_id)
	if days > 30:
		return {"error": ERR_UNAVAILABLE, "reason": "The target exceeds the dispatch range"}
	var party := Travel.dispatch(state, origin_id, actor, order, center, days)
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No personnel slot is available"}
	party.covert_target = target_id
	party.covert_roll = roll(state, actor.id, target_id)
	return {"error": OK, "events": [{"type": "covert_mission", "order": order, "party": party.id, "person": actor.id, "site": target_id}]}


static func advance(state: GameState, party: GameState.Army, terrain: RefCounted) -> void:
	if party.order_type in [FieldSupport.ENCOURAGE, FieldSupport.REINFORCE]:
		FieldSupport.advance(state, party)
		return
	if party.order_type in [FieldSchemes.FALSE_REPORT, FieldSchemes.DISRUPTION]:
		FieldSchemes.advance(state, party)
		return
	if party.order_type == INSTIGATION:
		var ruler := realm_ruler(state, party.covert_target)
		if ruler == null or ruler.status != 0:
			party.personnel_days = 0
			return
		_approach_person(state, party, terrain, ruler)
		return
	if party.order_type == DISCORD:
		var target: GameState.Person = state.persons[party.covert_target]
		var attacker: GameState.Force = state.forces[state.forces[party.owner].parent_force]
		if discord_defender(state, attacker, target) == null:
			party.personnel_days = 0
			return
		_approach_person(state, party, terrain, target)
		return
	if party.personnel_days <= 0:
		return
	var destination: Vector2i = terrain.building_rect(state, party.covert_target).get_center()
	party.position = Vector2i(Vector2(party.position).lerp(Vector2(destination), 1.0 / party.personnel_days).round())
	party.personnel_days -= 1


static func arrive(state: GameState, party: GameState.Army, terrain: RefCounted) -> Dictionary:
	var home := site(state, party.personnel_site)
	if home.owner != party.owner or home.military_status == 0 or terrain == null:
		return {"error": ERR_UNAVAILABLE, "reason": "The officer needs its receiving garrison"}
	var actor: GameState.Person = state.persons[party.officers[0]]
	var attacker: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var events: Array[Dictionary] = []
	if party.order_type in [FieldSchemes.FALSE_REPORT, FieldSchemes.DISRUPTION]:
		events = FieldSchemes.resolve(state, terrain, party, actor)
	elif party.order_type in [FieldSupport.ENCOURAGE, FieldSupport.REINFORCE]:
		events = FieldSupport.resolve(state, party, actor)
	elif party.order_type == DISCORD:
		var target: GameState.Person = state.persons[party.covert_target]
		var defender := discord_defender(state, attacker, target)
		if defender != null:
			events = _apply_discord(state, party, actor, target, attacker, defender)
	elif party.order_type == INSTIGATION:
		events = _apply_instigation(state, party, actor, attacker)
	else:
		var target := site(state, party.covert_target)
		var target_owner: GameState.Force = state.forces.get(target.owner)
		if target_owner != null and target_owner.parent_force != attacker.id and target.military_status != 0 and not target.under_construction:
			if party.order_type == SABOTAGE:
				events = _apply_sabotage(state, party, target, actor, attacker, state.forces[target_owner.parent_force])
			else:
				var result := _apply_raid(state, terrain, party, target, actor, attacker, target_owner)
				if result["error"] != OK:
					return result
				events.assign(result["events"])
	begin_return(state, terrain, party)
	return {"error": OK, "events": events}


static func begin_return(state: GameState, terrain: RefCounted, party: GameState.Army) -> void:
	party.order_type = 37
	party.covert_target = -1
	party.covert_other_force = -1
	party.covert_roll = -1
	party.personnel_days = Travel.travel_days(state, terrain, party.position, party.personnel_site)
	var actor: GameState.Person = state.persons[party.officers[0]]
	actor.formation_position = 9
	actor.timer_days = 0


static func _approach_person(state: GameState, party: GameState.Army, terrain: RefCounted, person: GameState.Person) -> void:
	var position := person_position(state, terrain, person)
	party.position = Vector2i(Vector2(party.position).move_toward(Vector2(position), 30.0).round())
	party.personnel_days = Travel.days_between(party.position, position)


static func person_position(state: GameState, terrain: RefCounted, person: GameState.Person) -> Vector2i:
	if person.location >= 250:
		return state.armies[person.location].position
	if state.building(person.location) != null:
		return terrain.building_rect(state, person.location).get_center()
	var center: Array = CampaignLoader.region_reference(state.scenario_id)["buildings"][person.location]["center"]
	return Vector2i(center[0], center[1])


static func realm_officers(state: GameState, force_id: int, reference: Dictionary) -> Array[GameState.Person]:
	var officers: Array[GameState.Person] = []
	var nationwide := CampaignLoader.is_nationwide(state.campaign_id)
	for person: GameState.Person in state.persons.values():
		if person.status not in [0, 1, 2, 3]:
			continue
		var owner_id := state.person_force(person.id)
		if owner_id >= 0 and state.forces[owner_id].parent_force == force_id:
			officers.append(person)
		elif not nationwide and owner_id < 0 and person.location in range(250) and site(state, person.location) == null:
			owner_id = int(reference["buildings"][person.location]["owner"])
			if owner_id >= 0 and int(reference["forces"][owner_id]["parent"]) == force_id:
				officers.append(person)
	return officers


static func realm_ruler(state: GameState, force_id: int) -> GameState.Person:
	var force: GameState.Force = state.forces.get(force_id)
	if force != null:
		return state.persons[force.ruler] if force.parent_force == force.id else null
	if CampaignLoader.is_nationwide(state.campaign_id):
		return null
	var source: Dictionary = CampaignLoader.region_reference(state.scenario_id)["forces"][force_id]
	return state.persons.get(int(source["ruler"])) if source["valid"] and int(source["parent"]) == force_id else null


static func _apply_instigation(state: GameState, party: GameState.Army, actor: GameState.Person, attacker: GameState.Force) -> Array[Dictionary]:
	var defender_id := party.covert_target
	var other_id := party.covert_other_force
	var ruler := realm_ruler(state, defender_id)
	var other := realm_ruler(state, other_id)
	if ruler == null or ruler.status != 0 or other == null or other.status != 0:
		return []
	if ruler.id in [attacker.ruler, other.id] or other.id == attacker.ruler:
		return []
	var region := CampaignLoader.region_reference(state.scenario_id)
	var defender: GameState.Force = state.forces.get(defender_id)
	var flags := defender.relation_flags if defender != null else int(region["forces"][defender_id]["relation_flags"])
	if ((flags & 0x30) != 0 and (attacker.relation_flags & 0x30) != 0) or attacker.relation_link == defender_id or (defender != null and defender.relation_link == attacker.id):
		return []
	var advisor := 60
	var speaker: GameState.Person
	for person: GameState.Person in realm_officers(state, defender_id, region):
		if person.status == 2:
			advisor = person.effective_intelligence
		if person.status in [1, 2, 3] and (speaker == null or person.force_affinity[defender_id] < speaker.force_affinity[defender_id]):
			speaker = person
	if speaker == null:
		return []
	var both_controlled := _player_controls(state, defender_id) and _player_controls(state, other_id)
	var succeeded := not both_controlled and party.covert_roll < instigation_chance(actor, ruler, advisor)
	if succeeded:
		var prior := relationship(state, region, defender_id, other_id)
		var change := mini(20, 100 - prior)
		if change != 0:
			_set_relation(state, defender_id, other_id, clampi(prior - change, 0, 100))
		if not state.companion_instigation_preserve_loyalty and state.rng.randi_range(0, 99) < 100 - speaker.effective_intelligence:
			speaker.force_affinity[defender_id] = maxi(0, int(speaker.force_affinity[defender_id]) - state.rng.randi_range(3, 4))
		state.practice_ability(actor, "intelligence")
	else:
		_change_relation(state, attacker, defender_id, -state.rng.randi_range(1, 3))
	var square := party.position / 5
	var events: Array[Dictionary] = []
	if not state.companion_instigation_hide_notice and _player_controls(state, defender_id):
		events.append(Feedback.instigation_notice(speaker, defender_id, realm_name(state, region, other_id), square))
	if _player_controls(state, attacker.id) or _player_controls(state, other_id if succeeded else defender_id):
		events.append(Feedback.instigation_result(actor, attacker.id, realm_name(state, region, defender_id), square, succeeded))
	events.append({"type": "instigation_finished", "target": defender_id, "other_force": other_id, "person": actor.id, "success": succeeded})
	return events


static func _player_controls(state: GameState, force_id: int) -> bool:
	var force: GameState.Force = state.forces.get(force_id)
	return force != null and (force.id == state.player_force or (force.relation_flags & 1) != 0)


static func relationship(state: GameState, reference: Dictionary, source_id: int, target_id: int) -> int:
	var source: GameState.Force = state.forces.get(source_id)
	if source != null:
		return source.relations[target_id]
	var target: GameState.Force = state.forces.get(target_id)
	var initial_reverse := String(reference["forces"][target_id]["relations_hex"]).hex_decode()
	if target != null and target.relations[source_id] != initial_reverse[source_id]:
		return target.relations[source_id]
	return String(reference["forces"][source_id]["relations_hex"]).hex_decode()[target_id]


static func _apply_discord(state: GameState, party: GameState.Army, actor: GameState.Person, target: GameState.Person, attacker: GameState.Force, defender: GameState.Force) -> Array[Dictionary]:
	var region := CampaignLoader.region_reference(state.scenario_id)
	var blamed := attacker.id if state.companion_discord_true_actor else _discord_suspect(state, region, attacker.id, defender)
	var previous := int(target.force_affinity[defender.id])
	var succeeded := party.covert_roll < discord_chance(state, actor, target)
	_change_relation(state, defender, blamed if succeeded else attacker.id, -state.rng.randi_range(1, 3))
	if succeeded:
		target.force_affinity[defender.id] = maxi(0, previous - state.rng.randi_range(4, 6) + target.honor / 5)
		state.practice_ability(actor, "intelligence")
	var name := realm_name(state, region, blamed)
	var events := Feedback.discord(state, actor, target, attacker, defender, name, party.position / 5, succeeded, previous)
	events.append({"type": "discord_finished", "target": target.id, "person": actor.id, "success": succeeded, "blamed": blamed})
	return events


static func _discord_suspect(state: GameState, region: Dictionary, attacker_id: int, defender: GameState.Force) -> int:
	var nationwide := CampaignLoader.is_nationwide(state.campaign_id)
	var blamed := attacker_id
	var lowest := 101
	var original_defender_relations := String(region["forces"][defender.id]["relations_hex"]).hex_decode()
	for id: int in range(50):
		if id in [attacker_id, defender.id]:
			continue
		var force: GameState.Force = state.forces.get(id)
		var original: Dictionary = region["forces"][id]
		var eligible: bool = (force.parent_force == id and (force.relation_flags & 4) == 0) if force != null else (
			not nationwide and original["valid"] and original["parent"] == id and original["ordinary"])
		if not eligible:
			continue
		var relation := int(defender.relations[id])
		if force != null:
			relation = force.relations[defender.id]
		elif relation == original_defender_relations[id]:
			# Until the local edge changes, the external force's initial
			# opinion can differ from the defender's.
			relation = String(original["relations_hex"]).hex_decode()[defender.id]
		if relation < lowest:
			blamed = id
			lowest = relation
	return blamed


static func realm_name(state: GameState, region: Dictionary, force_id: int) -> PackedByteArray:
	if state.forces.has(force_id):
		return state.force_name_bytes(force_id)
	var source: Dictionary = region["forces"][force_id]
	var name := String(source["country_name_hex"]).hex_decode()
	if name.is_empty():
		var ruler: GameState.Person = state.persons[int(source["ruler"])]
		name = ruler.surname_code + ruler.given_name_code
	return name


static func _apply_sabotage(state: GameState, party: GameState.Army, target: RefCounted, actor: GameState.Person, attacker: GameState.Force, defender: GameState.Force) -> Array[Dictionary]:
	var rate := chance(state, actor, target)
	var succeeded := party.covert_roll < rate
	preload("res://core/sim/xinye_siege_tutorial.gd").record_sabotage(state, attacker.parent_force, party.covert_target, succeeded)
	var old_durability: int = target.durability
	var provisions: GameState.Force = state.forces[target.owner]
	var old_food := provisions.food
	if succeeded:
		var burn_food: bool = state.companion_battle["sabotage_burn_food"]
		var strength := actor.effective_strength
		var ability := maxi(1, mini(strength, 60) / 3 * 2) + maxi(0, mini(strength, 80) - 60) + maxi(0, strength * 2 - 160)
		var loss := mini(old_durability - 10, old_durability / 50 + ability / (14 if burn_food else 7) - 3 + state.rng.randi_range(0, 4))
		target.durability -= maxi(0, loss)
		if state.rng.randi_range(0, 99) < (60 if burn_food else 3):
			var exposure: int = (target.soldiers + target.secondary_soldiers) * ability
			exposure = (exposure * 0x28624dd3) >> 39 if burn_food else exposure / 2000
			provisions.food = maxi(0, old_food - exposure - state.rng.randi_range(0, 99))
		state.practice_ability(actor, "strength")
	else:
		_apply_failure(state, actor, attacker, defender, party.covert_roll - rate)
	var events := Feedback.sabotage(state, actor, target, attacker, defender, succeeded, old_durability, old_food)
	if succeeded:
		events.push_front({"type": "sabotage_effect", "building": party.covert_target, "square": target.cell})
	events.append({"type": "sabotage_finished", "site": party.covert_target, "person": actor.id, "success": succeeded})
	return events


static func _apply_raid(state: GameState, terrain: RefCounted, party: GameState.Army, target: RefCounted, actor: GameState.Person, attacker: GameState.Force, defender: GameState.Force) -> Dictionary:
	var roll := party.covert_roll
	var realm: GameState.Force = state.forces[defender.parent_force]
	var item := _raid_treasure(state, target)
	var prisoners := _rescue_candidates(state, attacker.id, party.covert_target)
	var rate := raid_chance(state, actor, target)
	var events: Array[Dictionary]
	var outcome := {"type": "raid_finished", "site": party.covert_target, "person": actor.id, "success": true, "gold": 0}
	var gold := 0
	if roll < _treasure_chance(state, actor, item, state.rng):
		events = Feedback.raid_treasure(state, actor, target, attacker, realm, item)
		Treasures.give(state, item, actor.id)
		party.raid_treasure = item.id
		outcome["item"] = item.id
	elif roll < _rescue_chance(actor, prisoners):
		var prisoner := prisoners[state.rng.randi_range(0, prisoners.size() - 1)]
		var home := Travel.closest_owned_site(state, party.position, prisoner.prisoner_force)
		if state.building(home) == null:
			return {"error": ERR_UNAVAILABLE, "reason": "The freed officer requires a receiving garrison", "person": prisoner.id, "site": home}
		var returning := Travel.to_site(state, terrain, home, target.cell, [prisoner.id])
		if returning["error"] != OK:
			return returning
		ActingRuler.release_status(state, prisoner)
		events = Feedback.raid_rescue(state, actor, target, attacker, realm, prisoner)
		outcome["rescued"] = prisoner.id
	elif roll < rate:
		var available: int = (target.soldiers + target.secondary_soldiers) / 80 + state.rng.randi_range(10, 59)
		gold = mini(defender.funds, mini(available, 1000000 - attacker.funds))
		defender.funds -= gold
		attacker.funds += gold
		events = Feedback.raid(state, actor, target, attacker, defender, true, gold)
		outcome["gold"] = gold
	else:
		_apply_failure(state, actor, attacker, realm, roll - rate)
		events = Feedback.raid(state, actor, target, attacker, defender, false, 0)
		outcome["success"] = false
	if outcome["success"]:
		state.practice_ability(actor, "strength")
		events.push_front({"type": "raid_effect", "building": party.covert_target, "square": target.cell})
	events.append(outcome)
	return {"error": OK, "events": events}


static func _apply_failure(state: GameState, actor: GameState.Person, attacker: GameState.Force, defender: GameState.Force, margin: int) -> void:
	Health.set_health(actor, mini(7, actor.health + margin / 10))
	_change_relation(state, defender, attacker.id, -state.rng.randi_range(1, 3))


static func _change_relation(state: GameState, force: GameState.Force, other_id: int, change: int) -> void:
	_set_relation(state, force.id, other_id, maxi(0, force.relations[other_id] + change))


static func _set_relation(state: GameState, force_id: int, other_id: int, value: int) -> void:
	if state.forces.has(force_id):
		state.forces[force_id].relations[other_id] = value
	if state.forces.has(other_id):
		state.forces[other_id].relations[force_id] = value
