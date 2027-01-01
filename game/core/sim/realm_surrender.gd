extends RefCounted
## Transfer the garrisons and officers of a court that capitulates.

const Agreement = preload("res://core/rules/relief_agreement.gd")
const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Compatibility = preload("res://core/rules/patrol.gd")
const Officers = preload("res://core/sim/free_officers.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const Orders = preload("res://core/commands/army_order.gd")
const Travel = preload("res://core/commands/personnel_return.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const Imperial = preload("res://core/sim/imperial_court.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Coalition = preload("res://core/sim/coalition_lifecycle.gd")


static func absorb(state: GameState, terrain: RefCounted, winner: GameState.Force, losing: GameState.Force) -> Dictionary:
	var lost: Array[int] = []
	for court: GameState.Force in state.forces.values():
		if court.parent_force == losing.id:
			lost.append(court.id)
	var redirected := Gift.end_hostilities(state, terrain, winner.id, losing.id)
	if redirected["error"] != OK:
		return redirected
	var imperial_site := state.building(Imperial.site_id(state))
	var former_protector: int = imperial_site.owner if imperial_site != null else -1
	var officers: Array[int] = []
	var garrisons: Array[int] = []
	var troops: Array[int] = []
	var events: Array[Dictionary] = []
	var former_ruler: GameState.Person = state.persons[losing.ruler]
	var ruler_site := state.building(former_ruler.location)
	var ruler_square: Vector2i = ruler_site.cell if ruler_site != null else state.armies[former_ruler.location].position / 5
	var dissolution := Coalition.court_lost(state, losing, ruler_square)
	if not dissolution.is_empty():
		events.append(dissolution)
	for id in 250:
		var site := state.building(id)
		if site == null or site.owner not in lost:
			continue
		var released := Defeat.release_prisoners(state, terrain, id, site.cell * 5 + Vector2i(2, 2))
		if released != OK:
			return {"error": released, "reason": "A captive of the surrendering court needs a receiving garrison", "site": id}
		officers.append_array(site.officers)
		garrisons.append(id)
	for army: GameState.Army in state.armies.values():
		if army.owner in lost:
			officers.append_array(army.officers)
			troops.append(army.id)
	var ruler: GameState.Person = state.persons[winner.ruler]
	var ranks := Definitions.new(state.scenario_id)
	for id: int in officers:
		var officer: GameState.Person = state.persons[id]
		var in_field := officer.location >= 250
		var military: RefCounted = state.armies[officer.location] if in_field else state.building(officer.location)
		if state.rng.randi_range(0, 99) >= int(officer.force_affinity[losing.id]):
			var origin: int = military.source_city if in_field else officer.location
			military.officers.erase(officer.id)
			if not in_field and military.commander == officer.id:
				military.commander = -1
			officer.force_affinity[winner.id] -= clampi(int(officer.force_affinity[winner.id]) - 45, 0, 5)
			var freed := Officers.release(state, officer, origin)
			if freed != OK:
				return {"error": freed, "person": id}
		else:
			ranks.remove_rank(officer)
			officer.status = 3
			officer.service_year_offset = state.year - 130
			officer.force_affinity[winner.id] = 75 + (50 - Compatibility.compatibility_distance(officer.compatibility, ruler.compatibility)) / 2
	for id: int in garrisons:
		var site := state.building(id)
		site.owner = winner.id
		site.combat_target = -1
		site.military_flags &= ~0x400004
		Commander.select(state, site)
		if site is GameState.City:
			var old_order: int = site.order
			var relative := winner.reputation - losing.reputation
			var assessed := old_order + relative
			var limit := 150 + winner.reputation + state.rng.randi_range(0, 49)
			site.order = clampi(mini(mini(assessed, limit), old_order + 300), 0, site.max_order)
			if state.player_force in [winner.id, losing.id] and absi(relative) >= 100 and (relative < 0) == (site.order < old_order):
				var report := Feedback.reception(state, site, winner, relative > 0)
				report["square"] = site.cell
				report["force"] = winner.id
				report["style"] = 2
				events.append(report)
	for id: int in troops:
		var unit: GameState.Army = state.armies[id]
		unit.owner = winner.id
		var field := (unit.military_flags & 2) == 0
		var receiving := Travel.receiving_site(state, unit)
		if state.building(receiving) == null:
			return {"error": ERR_UNAVAILABLE, "reason": "Officers from a surrendering army need a receiving garrison", "army": id}
		if field:
			var square := unit.position / 5
			var district: int = terrain.region_location(square.y * terrain.width + square.x)
			var reference := CampaignLoader.region_reference(state.scenario_id)
			var city: GameState.City = state.cities.get(state.district_city(district, reference["buildings"][district]["parent_city"])) if district >= 0 else null
			if city == null:
				var origin := state.building(unit.source_city)
				city = state.cities[origin.city] if origin is GameState.Facility else origin
			var dispersed := Defeat.disperse(state, terrain, unit, city)
			if dispersed != OK:
				return {"error": dispersed, "army": id}
			events.append({"type": "actor_removal", "army": id})
		else:
			var released := Defeat.release_prisoners(state, terrain, id, unit.position)
			if released != OK:
				return {"error": released, "reason": "A captive in the surrendering party needs a receiving garrison", "army": id}
			if not unit.officers.is_empty():
				var returned := Travel.to_site(state, terrain, receiving, unit.position / 5, unit.officers)
				if returned["error"] != OK:
					return returned
			state.armies.erase(id)
		var cleared := Orders.clear_departing_target(state, terrain, id)
		if cleared != OK:
			return {"error": cleared, "army": id}
	Imperial.record_transfer(state, former_protector)
	for court_id: int in lost:
		var former: GameState.Force = state.forces[court_id]
		winner.funds = mini(1000000, winner.funds + former.funds)
		winner.food = mini(1000000, winner.food + former.food)
		for officer: GameState.Person in state.persons.values():
			officer.force_affinity[court_id] = 0
			if officer.prisoner_force == court_id:
				officer.prisoner_force = -1
				officer.service_year_offset = 0
		for court: GameState.Force in state.forces.values():
			if court.ai_rival_force == former.id:
				court.ai_rival_force = -1
			if court.relation_link == former.id:
				Agreement.clear(court)
		state.command_force_order.erase(court_id)
		state.forces.erase(court_id)
	winner.reputation = Reputation.calculate(state, winner.id)
	return {"error": OK, "events": events, "buildings": garrisons}
