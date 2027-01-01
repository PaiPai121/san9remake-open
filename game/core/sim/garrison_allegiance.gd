extends RefCounted
## A district's surrounding forces can draw away an isolated garrison.

const BuildingTypes = preload("res://core/sim/path_costs.gd")
const Capture = preload("res://core/sim/garrison_capture.gd")
const Collapse = preload("res://core/sim/force_collapse.gd")
const Corps = preload("res://core/commands/corps_assignment.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const Compatibility = preload("res://core/rules/patrol.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const ImperialCourt = preload("res://core/sim/imperial_court.gd")
const Officers = preload("res://core/sim/free_officers.gd")
const Orders = preload("res://core/commands/army_order.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const Return = preload("res://core/commands/personnel_return.gd")
const Spoils = preload("res://core/sim/battle_spoils.gd")


static func settle(state: GameState, terrain: RefCounted, source: Dictionary, location: int) -> Dictionary:
	var garrison := state.building(location)
	var owner: GameState.Force = state.forces.get(garrison.owner)
	if owner == null or garrison.military_status == 0 or garrison.under_construction or not _is_garrison(garrison):
		return {"error": OK, "events": []}
	var former: GameState.Force = state.forces[owner.parent_force]
	if (former.relation_flags & 4) != 0:
		return {"error": OK, "events": []}
	var district := state.district_city(location, source["buildings"][location]["parent_city"])
	var head: GameState.Person = state.persons.get(garrison.commander)
	var capital: GameState.City = state.cities[district]
	if head == null and garrison.officers.is_empty():
		# An unstaffed site may follow its parent city's owner when no unit
		# remains in the district on behalf of the old owner.
		var district_owner: GameState.Force = state.forces.get(capital.owner)
		if location < 50 or district_owner == null or district_owner.parent_force == former.id or (district_owner.relation_flags & 4) != 0:
			return {"error": OK, "events": []}
		if terrain == null:
			return {"error": ERR_INVALID_PARAMETER, "reason": "Garrison allegiance requires the district map", "military": location}
		for unit: GameState.Army in _district_armies(state, terrain, source, district):
			if state.forces[unit.owner].parent_force == former.id:
				return {"error": OK, "events": []}
		for site: GameState.Facility in state.facilities.values():
			if site != garrison and site.city == district and site.owner == former.id and _is_garrison(site) and not site.under_construction:
				return {"error": OK, "events": []}
		return _transfer(state, terrain, source, location, former, district_owner, head)
	if head == null or (head.status != 0 and head.honor >= 15) or (head.status == 0 and former.id == state.player_force):
		return {"error": OK, "events": []}
	var rivals: Array[int] = []
	for id: int in source["city_graph"][district]:
		var town: GameState.City = state.cities.get(id)
		if town == null and not source["buildings"][id]["valid"]:
			continue
		if town != null and town.military_status == 0:
			continue
		var neighbor := int(source["buildings"][id]["owner"]) if town == null else town.owner
		if not hostile(state, source, former, neighbor):
			return {"error": OK, "events": []}
		var parent := _parent_force(state, source, neighbor)
		if parent >= 0 and parent not in rivals:
			rivals.append(parent)
	for site: GameState.Facility in state.facilities.values():
		if site.city != district or site.military_status == 0 or not _is_garrison(site) or site.under_construction or not hostile(state, source, former, site.owner):
			continue
		var parent := _parent_force(state, source, site.owner)
		if parent not in rivals:
			rivals.append(parent)
	if rivals.is_empty():
		return {"error": OK, "events": []}
	var target_id := rivals[0]
	for rival: int in rivals:
		if _reputation(state, source, rival) > _reputation(state, source, target_id):
			target_id = rival
	var target: GameState.Force = state.forces.get(target_id)
	if target != null and (target.relation_flags & 4) != 0:
		return {"error": OK, "events": []}
	var present := int(head.force_affinity[former.id])
	var future := int(head.force_affinity[target_id])
	var honor := head.honor
	if head.status == 0:
		honor = head.ambition
		if honor >= 15:
			return {"error": OK, "events": []}
		present = 255
		future = 0
	var friendly: int = capital.soldiers + capital.secondary_soldiers if _parent_force(state, source, capital.owner) == former.id else 0
	var opposing: int = capital.soldiers + capital.secondary_soldiers if _parent_force(state, source, capital.owner) == target_id else 0
	if terrain != null:
		for unit: GameState.Army in _district_armies(state, terrain, source, district):
			var unit_owner: int = state.forces[unit.owner].parent_force
			if unit_owner == former.id:
				if head.status == 0:
					return {"error": OK, "events": []}
				friendly += unit.soldiers + unit.secondary_soldiers
			elif unit_owner == target_id:
				opposing += unit.soldiers + unit.secondary_soldiers
	var chance := (_reputation(state, source, target_id) - former.reputation) * ((19 - honor) / 5) / 50 + (future - present) / 2 + opposing / maxi(1000, friendly)
	if chance <= 0 or state.rng.randi_range(0, 99) >= chance:
		return {"error": OK, "events": []}
	if target == null or terrain == null:
		return {"error": ERR_UNAVAILABLE, "reason": "A garrison's new allegiance requires a represented force and district", "military": location, "force": target_id}
	if head.status == 0 or head.id == former.ruler:
		return {"error": ERR_UNAVAILABLE, "reason": "A ruler's surrender requires its realm transition", "military": location}
	return _transfer(state, terrain, source, location, former, target, head)


static func accept_enlistment(state: GameState, terrain: RefCounted, head: GameState.Person, target: GameState.Force) -> Dictionary:
	var site := state.building(head.location)
	var former: GameState.Force = state.forces[state.forces[site.owner].parent_force]
	return _transfer(state, terrain, CampaignLoader.region_reference(state.scenario_id), head.location, former, target, head, true)


static func _transfer(state: GameState, terrain: RefCounted, source: Dictionary, location: int, former: GameState.Force, target: GameState.Force, head: GameState.Person, solicited := false) -> Dictionary:
	var garrison := state.building(location)
	var last_city := garrison is GameState.City and Capture.refuge(state, terrain, source, location, former.id, true) < 0
	if last_city:
		var available := Collapse.check_last_city(state, former, location, source)
		if available["error"] != OK:
			return available
	var followers: Array[int] = []
	var departing: Array[int] = []
	if head != null:
		followers.append(head.id)
	for id: int in garrison.officers:
		if head != null and id == head.id:
			continue
		var officer: GameState.Person = state.persons[id]
		var loyalty := int(officer.force_affinity[former.id])
		var chance := ((target.reputation - former.reputation) / 50 - loyalty + 100) * (16 - officer.honor) / 2
		if loyalty < 100 and chance > 0 and state.rng.randi_range(0, 99) < chance:
			followers.append(id)
		else:
			departing.append(id)
	if not departing.is_empty():
		var refuge := Capture.refuge(state, terrain, source, location, garrison.owner, false)
		if refuge < 0 and garrison.owner != former.id:
			refuge = Capture.refuge(state, terrain, source, location, former.id, false)
		if refuge >= 0:
			if state.building(refuge) == null:
				return {"error": ERR_UNAVAILABLE, "reason": "A loyal garrison officer must travel outside the represented area", "building": refuge}
			var returned := Return.to_site(state, terrain, refuge, garrison.cell, departing)
			if returned["error"] != OK:
				return returned
		else:
			for id: int in departing:
				var released := Officers.release(state, state.persons[id], location)
				if released != OK:
					return {"error": released, "person": id}
	var liberated := Defeat.release_prisoners(state, terrain, location, garrison.cell * 5 + Vector2i(2, 2))
	if liberated != OK:
		return {"error": liberated, "reason": "A released prisoner requires a represented home", "military": location}
	var events: Array[Dictionary] = []
	var noticed := former.id == state.player_force or target.id == state.player_force
	if noticed and not solicited:
		events.append(Feedback.garrison_defected(state, former, target, garrison, head, followers))
	var imperial := state.building(ImperialCourt.site_id(state))
	var previous_imperial_owner: int = imperial.owner if imperial != null else -1
	if state.forces.has(previous_imperial_owner):
		previous_imperial_owner = state.forces[previous_imperial_owner].parent_force
	Spoils.transfer(state, garrison, target.id, true)
	var changed := Corps.withdraw_before_city_loss(state, location)
	if location not in changed:
		changed.append(location)
	garrison.owner = target.id
	garrison.officers.assign(followers)
	garrison.commander = -1
	garrison.combat_target = -1
	garrison.military_flags &= ~0x400004
	var definitions := Definitions.new(state.scenario_id)
	var ruler: GameState.Person = state.persons[target.ruler]
	for id: int in followers:
		var officer: GameState.Person = state.persons[id]
		definitions.remove_rank(officer)
		officer.status = 3
		officer.service_year_offset = state.year - 130
		officer.force_affinity[target.id] = 75 + (50 - Compatibility.compatibility_distance(officer.compatibility, ruler.compatibility)) / 2
		if solicited:
			officer.force_affinity[former.id] = 45
	Commander.select(state, garrison)
	if garrison is GameState.City:
		var old_order: int = garrison.order
		var acceptance := 150 + target.reputation + state.rng.randi_range(0, 49)
		var reputation_change := target.reputation - former.reputation
		garrison.order = clampi(mini(mini(old_order + reputation_change, acceptance), old_order + 300), 0, garrison.max_order)
		if noticed and ((garrison.order >= old_order and reputation_change >= 100) or (garrison.order <= old_order and reputation_change <= -100)):
			var reception := Feedback.reception(state, garrison, target, reputation_change > 0)
			if solicited:
				reception.merge({"force": target.id, "square": garrison.cell})
				events.append(reception)
			else:
				events[0]["messages"].append(reception)
		for site: GameState.Facility in state.facilities.values():
			if site.city == location and source["buildings"][site.id + 50]["inherits_owner"]:
				site.owner = target.id
				if site.id + 50 not in changed:
					changed.append(site.id + 50)
	for unit: GameState.Army in state.armies.values():
		if state.forces[unit.owner].parent_force == target.id and (unit.military_flags & 2) == 0 and unit.order_type == 38 and unit.target_building in changed:
			var recalled := Orders.assign_return(state, unit.id, terrain)
			if recalled != OK:
				return {"error": recalled, "army": unit.id}
	var redirected := Capture.redirect_displaced_units(state, terrain, changed, former.id if last_city else -1)
	if redirected["error"] != OK:
		return redirected
	ImperialCourt.record_transfer(state, previous_imperial_owner)
	former.reputation = Reputation.calculate(state, former.id)
	target.reputation = Reputation.calculate(state, target.id)
	if last_city:
		var retired := Collapse.collapse(state, terrain, former, garrison.cell, source)
		if retired["error"] != OK:
			return retired
		events.append_array(retired["events"])
	return {"error": OK, "events": events, "buildings": changed}


static func hostile(state: GameState, source: Dictionary, former: GameState.Force, other_id: int) -> bool:
	if other_id < 0 or (not state.forces.has(other_id) and not source["forces"][other_id]["valid"]):
		return false
	var root := _parent_force(state, source, other_id)
	var other: GameState.Force = state.forces.get(root)
	var ruler := other.ruler if other != null else int(source["forces"][root]["ruler"])
	var flags := other.relation_flags if other != null else int(source["forces"][root]["relation_flags"])
	return former.ruler != ruler and ((former.relation_flags & 0x30) == 0 or (flags & 0x30) == 0) \
		and former.relation_link != root and (other == null or other.relation_link != former.id) and former.relations[root] < 40


static func _parent_force(state: GameState, source: Dictionary, id: int) -> int:
	var force: GameState.Force = state.forces.get(id)
	return force.parent_force if force != null else (int(source["forces"][id]["parent"]) if id >= 0 else -1)


static func _reputation(state: GameState, source: Dictionary, id: int) -> int:
	var force: GameState.Force = state.forces.get(id)
	return force.reputation if force != null else int(source["forces"][id]["reputation"])


static func _district_armies(state: GameState, terrain: RefCounted, source: Dictionary, district: int) -> Array[GameState.Army]:
	var units: Array[GameState.Army] = []
	for unit: GameState.Army in state.armies.values():
		if (unit.military_flags & 3) != 0 or unit.military_status == 0:
			continue
		var cell := unit.position / 5
		var region: int = terrain.region_location(cell.y * terrain.width + cell.x)
		if region >= 0 and state.district_city(region, source["buildings"][region]["parent_city"]) == district:
			units.append(unit)
	return units


static func _is_garrison(site: RefCounted) -> bool:
	return site.building_type in range(17) and BuildingTypes.BUILDING_CLASSES[site.building_type] not in [7, 8, 9, 10]
